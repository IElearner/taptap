#!/usr/bin/env python3
"""Enumerate original production object banks and shared SDK prop resources.
Default writes private fixtures only. --stage is opt-in and never launches Unity.
"""
import argparse,json,struct,shutil,subprocess
from pathlib import Path
import xml.etree.ElementTree as ET
from delivery_audit import ROOT,sha
from delivery_engine_builtin import prepare_box
parser=argparse.ArgumentParser();parser.add_argument('--stage',action='store_true');args=parser.parse_args()
from stables_contact_bundle import validate as validate_stables,stage_resources as stage_stables_resources
validate_stables(ROOT)
source=ROOT.parent/'LegacyPrivate/LegacyPublish/assets';manifest=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
catalog=json.loads((ROOT/'.local-fixtures/runtime-catalog.json').read_text());pending=[];records={};models={};materials={};prefabs={};animations={}
def reference(name):
 if name:pending.append(name)
def visit(row):
 if isinstance(row,dict):
  for key,value in row.items():
   if key in ('model','restoreModel','closedModel','prefab','scene','material','offMaterial')and isinstance(value,str):reference(value)
   elif key=='materials':pending.extend(value)
   elif isinstance(value,(list,dict)):visit(value)
 elif isinstance(row,list):
  for child in row:visit(child)
active_banks=list(catalog['production'].values())+[row['definition']['productionBank']for row in catalog.get('actorInteractions',{}).get('definitions',[])if row['definition'].get('productionBank')]
for bank in active_banks:
 for path in bank.get('interiorReplacements',{}).values():reference(path)
 for channel in ('materialPour','ingredientMotion','packageMotion','workSurfaceModels','toolModelMotion'):visit(bank.get(channel))
for rows in catalog['resolvedBuildings'].values():
 for row in rows:reference(row.get('prefab'))
for key in ('tools','fixtures','states'):visit(catalog['equipment'].get(key))
# Rest/phase fixtures selected by live CastStations, not historical sibling drafts.
for station in catalog['stations'].get('buildings',{}).values():
 for recipe in station.get('recipes',{}).values():
  visit(recipe.get('rest',{}).get('fixture'))
  visit(recipe.get('phaseStates',{}).get('fixture'))
reference('scheme1-v3/shared/Materials/TimberAndStone.xml')
reference('fishing-line-v1/Rod.mdl')
reference('fishing-line-v1/Float.mdl')
for definition in catalog['deposits'].values():
 for field in ('buildingPrefab','lodShellPrefab'):reference(definition.get(field))
prop_names=set()
for group in (catalog['props'],catalog['stations'].get('props',{}),catalog['equipment'].get('environmentProps',{})):
 prop_names.update(group)
def state_props(row):
 if isinstance(row,dict):
  for key,value in row.items():
   if isinstance(value,str)and '/'not in value and key not in ('space','version','mode'):prop_names.add(value)
   elif isinstance(value,(list,dict)):state_props(value)
 elif isinstance(row,list):
  for value in row:state_props(value)
state_props(catalog['equipment'].get('states',{}))
for bank in active_banks:
 if bank.get('toolModelMotion'):prop_names.add(bank['toolModelMotion']['prop'])
 if bank.get('packageMotion'):prop_names.add(bank['packageMotion']['prop'])
prop_names.add('bow')
encoded=json.dumps(sorted(prop_names))
program="assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();local names=cjson.decode([====["+encoded+"]====]);local props={};local A=require('scheme1.Assets');for _,name in ipairs(names)do props[name]=A.PropDefinition(name)end;local D=require('scheme1.DiningPortions');local animals=require('scheme1.AnimalModels');print(cjson.encode({props=props,dining=D.Resources(),animals={horse=animals.Pen('horse'),pig=animals.Pen('pig')},mounts={utScout=animals.Mount(require('scheme1.SkinnedActors').Definition('utScout')),utKnight=animals.Mount(require('scheme1.SkinnedActors').Definition('utKnight')),utVagabond=animals.Mount(require('scheme1.SkinnedActors').Definition('utVagabond'))},led={horse=animals.Led('horse'),pig=animals.Led('pig')}}))"
resolved=json.loads(subprocess.check_output([str(ROOT.parent/'Toolchain/bin/lua'),'-e',program],cwd=ROOT,text=True))
for kind,path in resolved['dining']:reference(path)
visit(resolved['animals'])
for group in ('animals','mounts','led'):
 visit(resolved[group])
 for definition in resolved[group].values():
  for field in ('lodModel','lodMaterial','gait'):reference(definition.get(field))
for definition in resolved['props'].values():
 visit(definition.get('equipmentBody'))
 for key in ('model','prefab','scene','material'):reference(definition.get(key))
 pending.extend(definition.get('materials',[]))
def tree(e):return dict(tag=e.tag,attributes=e.attrib,children=[tree(c)for c in e])
def geometry_count(raw):
 assert raw[:4]==b'UMD2';offset=4
 def take(fmt):
  nonlocal offset
  values=struct.unpack_from('<'+fmt,raw,offset);offset+=struct.calcsize('<'+fmt);return values[0]if len(values)==1 else values
 for _ in range(take('I')):
  count,n=take('2I');stride=sum((4,4,8,12,16,4,4)[take('I')&255]for _ in range(n));take('2I');offset+=count*stride
 for _ in range(take('I')):
  count,width=take('2I');offset+=count*width
 return take('I')
while pending:
 name=pending.pop()
 if name in records:continue
 path=source/name;expected=manifest['LegacyPublish/assets/'+name];assert sha(path)==expected['sha256'],name
 records[name]=dict(expected)
 if path.suffix=='.mdl':models[name]={'numGeometries':geometry_count(path.read_bytes())}
 elif path.suffix=='.ani':
  raw=path.read_bytes();assert raw[:4]==b'UANI';end=raw.index(b'\0',4);animations[name]={'duration':struct.unpack_from('<f',raw,end+1)[0],'sha256':expected['sha256']}
 elif path.suffix=='.xml':
  root=ET.parse(path).getroot();records[name]['xmlTag']=root.tag
  if root.tag=='material':materials[name]=True
  elif root.tag in ('node','scene'):prefabs[name]=tree(root)
  for e in root.iter():
   if e.tag=='texture'and e.get('name'):reference(e.get('name'))
   if e.tag=='attribute'and e.get('name')in('Model','Material'):pending.extend(x for x in e.get('value','').split(';')[1:]if x)
 elif path.suffix.lower()in('.png','.jpg','.jpeg','.tga'):
  config=path.with_suffix('.xml')
  if config.is_file():reference(config.relative_to(source).as_posix())
engine_box,engine_record=prepare_box();records['Models/Box.mdl']=engine_record;models['Models/Box.mdl']={'numGeometries':geometry_count(engine_box.read_bytes())}
output=ROOT/'.local-fixtures';output.mkdir(exist_ok=True)
(output/'production-object-data.json').write_text(json.dumps(dict(models=models,materials=materials,prefabs=prefabs,animations=animations),separators=(',',':'))+'\n')
(output/'production-object-assets.json').write_text(json.dumps(dict(schema='merchant-knights-production-object-assets-1',files=records,engineBuiltins={'Models/Box.mdl':engine_record}),indent=2)+'\n')
if args.stage:
 for name,row in records.items():
  target=ROOT/'UnityProject/Assets/Game/Imported/Legacy'/name;target.parent.mkdir(parents=True,exist_ok=True)
  if target.exists()and sha(target)!=row['sha256']:raise SystemExit('Refusing different staged original '+name)
  if not target.exists():shutil.copyfile(engine_box if name=='Models/Box.mdl'else source/name,target)
 shutil.copyfile(output/'production-object-assets.json',ROOT/'UnityProject/Assets/Game/Imported/production-object-assets.json')
 resources=ROOT/'UnityProject/Assets/Game/Resources';shutil.copyfile(output/'production-object-data.json',resources/'LegacyProductionObjectsData.json');shutil.copyfile(ROOT/'Tools/production_object_recording.lua',resources/'LegacyProductionObjects.lua.txt')
 stage_stables_resources(ROOT,resources)
 room=ROOT/'Tools/room_recording.lua'
 if room.is_file():
  from swine_room_bundle import compose
  (resources/'LegacyRooms.lua.txt').write_text(compose(ROOT))
print('Engine builtin verified: actual official UrhoX Models/Box.mdl; source hash, MIT license and unchanged geometry payload checked')
print('Prepared SDK references:',len(models),'models,',len(materials),'materials,',len(prefabs),'prefab/scene XML;',len(records),'verified dependencies; staged:',args.stage)
