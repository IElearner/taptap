#!/usr/bin/env python3
"""Prepare explicitly DERIVED editable scenes from original frozen Urho files.

No Unity meshes are read. Original MDL/UANI/XML/images remain checksum-addressed
inputs; new .blend files are conversion workspaces, never recovered originals.
"""
import argparse
import hashlib
import json
import shutil
import subprocess
import sys
from pathlib import Path
import xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):return json.loads(p.read_text())
def prepare(dest,assets_root,inventory,catalog_path,roles,props,buildings):
 assert not dest.exists(),'Fresh output archive required';A=assets_root;frozen=read(inventory);T=frozen.get('files')or{r['path']:r for r in frozen['entries']};C=read(catalog_path);specs={}
 if not(roles or props or buildings):
  d=C['actors']['mobile']['utSerf'];specs['actor-utSerf']={'id':'actor-utSerf','kind':'skinned-character','model':d['model'],'materials':d['materials'],'animations':[d['clips']['idle']['file'],d['clips']['walk']['file']]}
  p=C['stations']['props']['shears'];specs['tool-shears']={'id':'tool-shears','kind':'multi-material-tool','model':p['model'],'materials':p['materials'],'animations':[]}
  prefab=C['resolvedBuildings']['htInn'][0]['prefab'];xml=ET.parse(A/prefab);component=next(x for x in xml.iter('component')if x.get('type')=='StaticModel');attrs={x.get('name'):x.get('value')for x in component.findall('attribute')};specs['building-inn-structure']={'id':'building-inn-structure','kind':'static-building-piece','model':attrs['Model'].split(';')[1],'materials':attrs['Material'].split(';')[1:],'animations':[],'adoptedPrefab':prefab}
 if roles or props or buildings:
  specs={}
  for role in roles:
   d=C['actors']['mobile'][role];name='actor-'+role;specs[name]={'id':name,'kind':'skinned-character','model':d['model'],'materials':d['materials'],'animations':[d['clips'][k]['file']for k in ['idle','walk']if k in d['clips']]}
  for prop in props:
   d=C['stations']['props'].get(prop)or C['props'][prop];name='prop-'+prop;specs[name]={'id':name,'kind':'prop','model':d['model'],'materials':d.get('materials')or[d['material']],'animations':[]}
  for building in buildings:
   prefab=C['resolvedBuildings'][building][0]['prefab'];component=next(x for x in ET.parse(A/prefab).getroot().iter('component')if x.get('type')=='StaticModel');attrs={x.get('name'):x.get('value')for x in component.findall('attribute')};name='building-'+building+'-first-piece';specs[name]={'id':name,'kind':'static-building-piece-not-whole-architecture','model':attrs['Model'].split(';')[1],'materials':attrs['Material'].split(';')[1:],'animations':[],'adoptedPrefab':prefab}
 files=[];seen=set();dest.mkdir(parents=True)
 def add(p,name,kind,original=None):
  if name in seen:return
  seen.add(name);out=dest/name;out.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(p,out);files.append({'target':name,'sha256':sha(p),'bytes':p.stat().st_size,'kind':kind,'original':original})
 pending=[]
 for spec in specs.values():pending.extend([spec['model'],*spec['materials'],*spec['animations']])
 while pending:
  name=pending.pop()
  if'Original/assets/'+name in seen:continue
  p=A/name;assert sha(p)==T['LegacyPublish/assets/'+name]['sha256'];add(p,'Original/assets/'+name,'verified-original-Urho-input-not-original-Blender',name)
  if p.suffix=='.xml':
   if ET.parse(p).getroot().tag=='material':
    out=dest/'Editable/Materials'/name;out.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(p,out)
   for tex in ET.parse(p).getroot().iter('texture'):
    if tex.get('name'):pending.append(tex.get('name'))
  if p.suffix.lower()in('.png','.jpg','.dds','.tga')and p.with_suffix('.xml').is_file():pending.append(p.with_suffix('.xml').relative_to(A).as_posix())
 for tool in ['native_editable_binary.py','native_editable_blender.py','native_editable_numeric.py','native_editable_maintain.py']:add(ROOT/'Tools'/tool,'maintenance-tools/'+tool,'new faithful derived conversion adapter')
 H=ROOT.parent/'Handoff';name='reference/authoring-support/docs/recovery/early-playtest-v1/actor-motion/native_rig.py';p=H/name
 if p.is_file():assert sha(p)==read(H/'manifests/handoff-files.json')['files'][name]
 else:
  p=ROOT/'ArtSource/Maintained/Production/LegacySource/docs/recovery/early-playtest-v1/actor-motion/native_rig.py';assert sha(p)=='ea4ae585ca43f66ab5fc7a35af977c24083691680b2d05a293ee4f48c63e3e8b'
 add(p,'maintenance-tools/original/native_rig.py','verified original numerical reference helper',name)
 add(ROOT/'ArtSource/Maintained/LICENSE.original-project','LICENSE.original-project','original project license')
 p=dest/'SPECS.json';p.write_text(json.dumps(specs,indent=2)+'\n');files.append({'target':p.name,'sha256':sha(p),'bytes':p.stat().st_size,'kind':'explicit derived conversion selection'})
 manifest={'schema':'merchant-knights-derived-editable-1','origin':'DERIVED_FROM_VERIFIED_ORIGINAL_URHO_NOT_RECOVERED_AUTHORING_SOURCE','originalAuthoringSourcesRecovered':False,'specs':list(specs),'files':files,'currentRuntimeAssetsChanged':False,'runtimeAdoptionAutomatic':False,'wholeGameSourceComplete':False,'validationPending':True};(dest/'MAINTENANCE_MANIFEST.json').write_text(json.dumps(manifest,indent=2)+'\n');print(json.dumps({'representatives':len(specs),'originalInputs':sum(r['kind'].startswith('verified-original-Urho')for r in files),'files':len(files)}))
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--prepare',type=Path,required=True);p.add_argument('--assets-root',type=Path,default=ROOT.parent/'LegacyPrivate/LegacyPublish/assets');p.add_argument('--inventory',type=Path,default=ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json');p.add_argument('--catalog',type=Path,default=ROOT/'.local-fixtures/runtime-catalog.json');p.add_argument('--role',action='append',default=[]);p.add_argument('--prop',action='append',default=[]);p.add_argument('--building',action='append',default=[]);a=p.parse_args();prepare(a.prepare.resolve(),a.assets_root.resolve(),a.inventory.resolve(),a.catalog.resolve(),a.role,a.prop,a.building)
if __name__=='__main__':main()
