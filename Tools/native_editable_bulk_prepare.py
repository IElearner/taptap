#!/usr/bin/env python3
"""Freeze actual actor bindings and complete selected prefab assemblies for editing.
Input is verified ORIGINAL Urho files. Never reads Unity Mesh/prefab conversions.
"""
import argparse
import hashlib
import json
import shutil
import sys
from pathlib import Path
import xml.etree.ElementTree as ET
import native_editable_binary as binary
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):return json.loads(p.read_text())
def main():
 p=argparse.ArgumentParser();p.add_argument('--destination',type=Path,required=True);p.add_argument('--assets-root',type=Path,default=ROOT/'UnityProject/Assets/Game/Imported/Legacy');p.add_argument('--inventory',type=Path,default=ROOT/'RebuildSource/FrozenRuntime/manifest.json');a=p.parse_args();dest=a.destination.resolve();assert not dest.exists();A=a.assets_root.resolve();freeze=read(a.inventory);index=freeze.get('files')or{r['path']:r for r in freeze['entries']};catalog=read(ROOT/'.local-fixtures/runtime-catalog.json');actors=read(ROOT/'.local-fixtures/native-editable-selected-bindings.json');specs={};models={};pending=set();bindings={'mobile':{},'byBuilding':{},'buildings':{},'productionBanks':{}};parsed={}
 def mdl(name):
  if name not in parsed:
   path=A/name;assert sha(path)==index['LegacyPublish/assets/'+name]['sha256'];parsed[name]=binary.model(path)
  return parsed[name]
 def add_model(name,materials,animations=(),available=None):
  info=mdl(name);assert len(materials)>=len(info['geometries']),'Missing original material geometry binding '+name
  if not info['bones']:animations=[]
  animations=list(dict.fromkeys(animations));key=json.dumps([name,materials,animations],separators=(',',':'));identity='model-'+hashlib.sha256(key.encode()).hexdigest()[:18]
  if identity not in specs:
   specs[identity]={'id':identity,'kind':'original-Urho-derived-model','model':name,'materials':materials,'animations':animations,'bones':len(info['bones']),'availableAnimations':available or{},'vertices':sum(v['count']for v in info['buffers']),'geometries':len(info['geometries']),'lodCounts':[len(g['lods'])for g in info['geometries']]};pending.update([name,*materials,*animations])
  if available:
   pending.update(available.values());specs[identity]['availableAnimationFiles']=sorted(set(specs[identity].get('availableAnimationFiles',[]))|set(available.values()))
  return identity
 for group in ['mobile','byBuilding']:
  for key,d in sorted(actors[group].items()):
   actual_clips={k:r['file']for k,r in d['clips'].items()if r.get('file')};animations=[actual_clips[k]for k in ['idle','walk']if k in actual_clips]
   row={'role':d['role'],'near':add_model(d['model'],d['materials'],animations,actual_clips),'mount':d.get('mount'),'mounted':d.get('mounted',False),'clipBindings':actual_clips}
   if d.get('lodModel'):row['lod']=add_model(d['lodModel'],d['lodMaterials'])
   if d.get('seatedModel'):
    s=d['seatedModel'];row['seated']=add_model(s['model'],s.get('materials')or d['materials'],animations,actual_clips)
   bindings[group][key]=row
 for kind,variants in sorted(catalog['resolvedBuildings'].items()):
  entries=[]
  for prefab in sorted({r['prefab']for r in variants}):
   identity='building-'+kind+'-'+hashlib.sha256(prefab.encode()).hexdigest()[:8];pending.add(prefab);xml=ET.parse(A/prefab).getroot();nodes=[];components=[]
   def visit(node,parent):
    index_node=len(nodes);attrs={e.get('name'):e.get('value')for e in node.findall('attribute')};nodes.append({'index':index_node,'parent':parent,'attributes':attrs,'xmlId':node.get('id')})
    for ci,component in enumerate(node.findall('component')):
     attr={e.get('name'):e.get('value')for e in component.findall('attribute')};record={'node':index_node,'componentIndex':ci,'type':component.get('type'),'attributes':attr}
     if component.get('type')in('StaticModel','AnimatedModel')and attr.get('Model'):
      model=attr['Model'].split(';',1)[1];materials=[v for v in attr.get('Material','').split(';')[1:]if v];override=catalog['production'].get(kind,{}).get('interiorReplacements',{}).get(model)
      record['modelSpec']=add_model(override or model,materials)
      if override:record['originalPrefabModelSpec']=add_model(model,materials);record['activeModelOverride']={'source':'original ProductionMotion.ApplyInterior','original':model,'selected':override}
     components.append(record)
    for child in node.findall('node'):visit(child,index_node)
   if xml.tag=='node':visit(xml,None)
   else:
    for node in xml.findall('node'):visit(node,None)
   specs[identity]={'id':identity,'kind':'complete-original-prefab-assembly','prefab':prefab,'building':kind,'nodes':nodes,'components':components,'animations':[]};entries.append({'assemblySpec':identity,'prefab':prefab,'recipeIndices':[r['recipeIndex']for r in variants if r['prefab']==prefab]})
  bindings['buildings'][kind]=entries
 for kind,bank in sorted(catalog['production'].items()):
  clips={key:row['file']for key,row in bank['clips'].items()if isinstance(row,dict)and row.get('file')};pending.update(clips.values());bindings['productionBanks'][kind]={'model':bank['model'],'sourceSHA256':bank.get('sourceSHA256'),'clips':clips,'originalAuthoringSourceRecovered':False,'editableActionBatchValidated':False}
 dest.mkdir(parents=True);files=[];seen=set();materials=[]
 def add(path,name,kind):
  if name in seen:return
  seen.add(name);out=dest/name;out.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(path,out);files.append({'target':name,'sha256':sha(path),'bytes':path.stat().st_size,'kind':kind})
 while pending:
  name=pending.pop()
  if'Original/assets/'+name in seen:continue
  path=A/name;expected=index['LegacyPublish/assets/'+name]['sha256'];assert sha(path)==expected,name;add(path,'Original/assets/'+name,'verified-original-Urho-input-not-original-Blender')
  if path.suffix=='.xml':
   xml=ET.parse(path).getroot()
   if xml.tag=='material':
    materials.append(name);out=dest/'Editable/Materials'/name;out.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(path,out)
   for tex in xml.iter('texture'):
    if tex.get('name'):pending.add(tex.get('name'))
  if path.suffix.lower()in('.png','.jpg','.jpeg','.dds','.tga')and path.with_suffix('.xml').is_file():pending.add(path.with_suffix('.xml').relative_to(A).as_posix())
 for name in ['native_editable_binary.py','native_editable_blender.py','native_editable_numeric.py','native_editable_assembly_blender.py','native_editable_bulk_worker.py','native_editable_bulk_maintain.py','native_editable_bulk_probe.py']:
  add(ROOT/'Tools'/name,'maintenance-tools/'+name,'faithful derived editing adapter')
 original=ROOT/'ArtSource/Maintained/Production/LegacySource/docs/recovery/early-playtest-v1/actor-motion/native_rig.py';assert sha(original)=='ea4ae585ca43f66ab5fc7a35af977c24083691680b2d05a293ee4f48c63e3e8b';add(original,'maintenance-tools/original/native_rig.py','verified original native numerical oracle');add(ROOT/'ArtSource/Maintained/LICENSE.original-project','LICENSE.original-project','original project license')
 for name,value in [('SPECS.json',specs),('BINDINGS.json',bindings)]:
  path=dest/name;path.write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n');files.append({'target':name,'sha256':sha(path),'bytes':path.stat().st_size,'kind':'actual selected source resolver/binding data'})
 summary={'mobileBindings':len(bindings['mobile']),'buildingActorBindings':len(bindings['byBuilding']),'buildingKinds':len(bindings['buildings']),'completePrefabAssemblies':sum(len(v)for v in bindings['buildings'].values()),'modelSpecs':sum(s['kind']!='complete-original-prefab-assembly'for s in specs.values()),'uniqueOriginalMDLs':len(parsed),'materials':len(materials),'productionBanks':len(bindings['productionBanks']),'productionClipBindings':sum(len(b['clips'])for b in bindings['productionBanks'].values()),'sourceResolver':'actual SkinnedActors.Definition and AnimalModels.RiderLOD; current resolvedBuildings prefab per recipe + original ProductionMotion.ApplyInterior'}
 manifest={'schema':'merchant-knights-bulk-derived-editable-1','origin':'DERIVED_FROM_VERIFIED_ORIGINAL_URHO_NOT_RECOVERED_AUTHORING_SOURCE','files':files,'sources':[],'summary':summary,'validationPending':True,'originalAuthoringSourceRecovered':False,'currentRuntimeAssetsChanged':False,'wholeGameSourceComplete':False};(dest/'MAINTENANCE_MANIFEST.json').write_text(json.dumps(manifest,indent=2)+'\n');print(json.dumps(summary))
if __name__=='__main__':main()
