#!/usr/bin/env python3
"""Resolve frozen DistantActors dependencies; never launch Unity or invent meshes.
Default: private verified metadata. --stage: unchanged originals + resource Lua/data.
"""
import argparse,json,struct,shutil,subprocess
from pathlib import Path
import xml.etree.ElementTree as ET
from delivery_audit import ROOT,sha
p=argparse.ArgumentParser();p.add_argument('--stage',action='store_true');a=p.parse_args()
source=ROOT.parent/'LegacyPrivate/LegacyPublish/assets';fixture=ROOT/'.local-fixtures';fixture.mkdir(exist_ok=True)
catalog=json.loads((fixture/'runtime-catalog.json').read_text())
identities={'actors':{'mobile':dict.fromkeys(catalog['actors']['mobile'],True),'byBuilding':{k:{'role':d.get('simulationRole',d['role'])}for k,d in catalog['actors']['byBuilding'].items()}},'props':dict.fromkeys(catalog['props'],True),'stations':{'props':dict.fromkeys(catalog['stations'].get('props',{}),True)},'production':{k:{'toolModelMotion':d['toolModelMotion']}for k,d in catalog['production'].items()if d.get('toolModelMotion')}}
identities['interactions']=[{k:row[k]for k in ('key','role','buildingKind','selectionPose')}for row in catalog.get('actorInteractions',{}).get('definitions',[])]
(fixture/'distant-actor-identities.json').write_text(json.dumps(identities,separators=(',',':')))
program="assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/spatial_math.lua'))();local f=assert(io.open('.local-fixtures/distant-actor-identities.json'));local c=cjson.decode(f:read('a'));f:close();local d=assert(loadfile('Tools/distant_actor_recording.lua'))().Dependencies(c);local o=assert(io.open('.local-fixtures/distant-actor-selection.json','w'));o:write(cjson.encode(d));o:close()"
subprocess.run([str(ROOT.parent/'Toolchain/bin/lua'),'-e',program],cwd=ROOT,check=True)
selection=json.loads((fixture/'distant-actor-selection.json').read_text());manifest=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
pending=[r['path']for r in selection['references']];records={};models={};materials={};mesh_lods=[];mesh_bounds={}
def geometry_count(raw):
 assert raw[:4]==b'UMD2';offset=4
 def take(fmt):
  nonlocal offset
  values=struct.unpack_from('<'+fmt,raw,offset);offset+=struct.calcsize('<'+fmt);return values[0]if len(values)==1 else values
 for _ in range(take('I')):
  count,n=take('2I');stride=sum((4,4,8,12,16,4,4)[take('I')&255]for _ in range(n));take('2I');offset+=count*stride
 for _ in range(take('I')):
  count,width=take('2I');offset+=count*width
 geometries=take('I');lods=[]
 for _ in range(geometries):
  mapping=take('I');offset+=mapping*4;count=take('I');lods.append(count);offset+=count*24
 assert take('I')==0,'Selected original static model has unsupported morph targets'
 assert take('I')==0,'Selected distant resource unexpectedly has a skeleton'
 return geometries,lods,list(take('6f'))
while pending:
 name=pending.pop()
 if name in records:continue
 assert not Path(name).is_absolute()and '..'not in Path(name).parts,'Unsafe original path '+name
 path=source/name;expected=manifest['LegacyPublish/assets/'+name];assert path.is_file(),'Missing original distant input '+name
 assert sha(path)==expected['sha256'],'Frozen original hash mismatch '+name
 records[name]=dict(expected)
 if path.suffix=='.mdl':
  count,lods,bounds=geometry_count(path.read_bytes());models[name]={'numGeometries':count}
  if any(n>1 for n in lods):mesh_bounds[name]=bounds
  for index,levels in enumerate(lods):
   if levels!=1:mesh_lods.append({'file':name,'geometry':index,'type':'multiple-mesh-lods','count':levels})
 elif path.suffix=='.xml':
  root=ET.parse(path).getroot();records[name]['xmlTag']=root.tag
  if root.tag=='material':materials[name]=True
  for e in root.iter():
   if e.tag=='texture'and e.get('name'):pending.append(e.get('name'))
   if e.tag=='attribute'and e.get('name')in('Model','Material'):pending.extend(x for x in e.get('value','').split(';')[1:]if x)
 elif path.suffix.lower()in('.png','.jpg','.jpeg','.tga'):
  config=path.with_suffix('.xml')
  if config.is_file():pending.append(config.relative_to(source).as_posix())
(ROOT/'Docs/validation/delivery-distant-static-geometry.json').write_text(json.dumps({'schema':'delivery-distant-static-geometry-1','models':len(models),'allSelectedModelsStatic':True,'allSelectedModelsStaticWithSingleMeshLod':not mesh_lods,'modelsWithAdditionalMeshLods':len(set(r['file']for r in mesh_lods)),'exceptions':mesh_lods,'geometryLodDistanceSelectionVerified':False,'unityVerified':False},indent=2)+'\n')
data={'models':models,'materials':materials,'prefabs':{}}
(fixture/'distant-actor-data.json').write_text(json.dumps(data,separators=(',',':'))+'\n')
output={'schema':'merchant-knights-distant-actor-assets-1','source':'Original Skinned.Definition + LodPose selected authored/grip/overview banks, AnimalModels.RiderLOD/Mount and PropDefinition','files':records,'meshLodBounds':mesh_bounds,'selectedClips':selection['selected']}
(fixture/'distant-actor-assets.json').write_text(json.dumps(output,indent=2)+'\n')
if a.stage:
 for name,row in records.items():
  target=ROOT/'UnityProject/Assets/Game/Imported/Legacy'/name;target.parent.mkdir(parents=True,exist_ok=True)
  if target.exists():assert sha(target)==row['sha256'],'Refusing overwrite different original '+name
  else:shutil.copyfile(source/name,target)
 shutil.copyfile(fixture/'distant-actor-assets.json',ROOT/'UnityProject/Assets/Game/Imported/distant-actor-assets.json')
 resources=ROOT/'UnityProject/Assets/Game/Resources'
 shutil.copyfile(fixture/'distant-actor-data.json',resources/'LegacyDistantActorsData.json')
 shutil.copyfile(ROOT/'Tools/distant_actor_recording.lua',resources/'LegacyDistantActors.lua.txt')
report={'schema':'delivery-distant-actor-inputs-1','models':len(models),'materials':len(materials),'files':len(records),'bytes':sum((source/n).stat().st_size for n in records),'selectedDefinitionClips':len(selection['selected']),'verifiedOriginalHashes':True,'staged':a.stage,'unityVerified':False}
(ROOT/'Docs/validation/delivery-distant-actor-inputs.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
