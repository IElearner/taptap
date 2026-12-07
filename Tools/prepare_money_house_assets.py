#!/usr/bin/env python3
"""Exact original cashier, custom clips and all legal exchange payload dependencies."""
import argparse,json,struct,shutil,subprocess
from pathlib import Path
import xml.etree.ElementTree as ET
from delivery_audit import ROOT,sha
p=argparse.ArgumentParser();p.add_argument('--stage',action='store_true');a=p.parse_args()
source=ROOT.parent/'LegacyPrivate/LegacyPublish/assets';freeze=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
program="""assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/presentation_adapter.lua'))();local Skin=require('scheme1.SkinnedActors');local A=require('scheme1.Assets');local d=assert(Skin.Definition('utMoneyChanger','htMoneyHouse'));local names={tripoPlank=true,coinStack=true,rolledMap=true,sack=true,copper=true,horse=true,pig=true};local stations=require('scheme1.CastStations').Data();for ware in pairs(require('sim.Exchange').Rates)do local visual=stations.cargoVisuals[ware];names[visual and visual.prop or A.WareName(ware)]=true end;local props={};for name in pairs(names)do props[name]=assert(A.PropDefinition(name),name)end;local animations={};for _,name in ipairs({'walk','count_coins'})do local clip=d.clips[name];animations[#animations+1]=clip.file or(d.animationRoot or d.model:match('^(.*/)'))..name..'.ani'end;for _,name in ipairs({'carry','shelf','counter'})do animations[#animations+1]='tripo-cast-v1/service/money-house/'..name..'.ani'end;print(cjson.encode({actor=d,props=props,animations=animations}))"""
resolved=json.loads(subprocess.check_output([str(ROOT.parent/'Toolchain/bin/lua'),'-e',program],cwd=ROOT,text=True))
pending=[resolved['actor']['model'],*resolved['actor']['materials'],*resolved['animations']]
for d in resolved['props'].values():
 for key in ('model','prefab','scene','material'):
  if d.get(key):pending.append(d[key])
 pending.extend(d.get('materials',[]))
records={};models={};materials={};prefabs={};animations={}
def tree(e):return{'tag':e.tag,'attributes':e.attrib,'children':[tree(c)for c in e]}
def geometry_count(raw):
 assert raw[:4]==b'UMD2';at=4
 def take(fmt):
  nonlocal at
  v=struct.unpack_from('<'+fmt,raw,at);at+=struct.calcsize('<'+fmt);return v[0]if len(v)==1 else v
 for _ in range(take('I')):
  count,n=take('2I');stride=sum((4,4,8,12,16,4,4)[take('I')&255]for _ in range(n));take('2I');at+=count*stride
 for _ in range(take('I')):
  count,width=take('2I');at+=count*width
 return take('I')
while pending:
 name=pending.pop()
 if name in records:continue
 path=source/name;expected=freeze['LegacyPublish/assets/'+name];assert sha(path)==expected['sha256'],name;records[name]=dict(expected)
 if path.suffix=='.mdl':models[name]={'numGeometries':geometry_count(path.read_bytes())}
 elif path.suffix=='.ani':
  raw=path.read_bytes();assert raw[:4]==b'UANI';animations[name]={'duration':struct.unpack_from('<f',raw,raw.index(b'\0',4)+1)[0],'sha256':expected['sha256']}
 elif path.suffix=='.xml':
  xml=ET.parse(path).getroot();records[name]['xmlTag']=xml.tag
  if xml.tag=='material':materials[name]=True
  elif xml.tag in('node','scene'):prefabs[name]=tree(xml)
  for node in xml.iter():
   if node.tag=='texture'and node.get('name'):pending.append(node.get('name'))
   if node.tag=='attribute'and node.get('name')in('Model','Material'):pending.extend(x for x in node.get('value','').split(';')[1:]if x)
 elif path.suffix.lower()in('.png','.jpg','.tga')and path.with_suffix('.xml').is_file():pending.append(path.with_suffix('.xml').relative_to(source).as_posix())
fixture=ROOT/'.local-fixtures';fixture.mkdir(exist_ok=True)
(fixture/'money-house-data.json').write_text(json.dumps({'models':models,'materials':materials,'prefabs':prefabs,'animations':animations},separators=(',',':'))+'\n')
(fixture/'money-house-assets.json').write_text(json.dumps({'schema':'merchant-knights-source-money-house-1','files':records,'animations':animations},indent=2)+'\n')
if a.stage:
 for name,row in records.items():
  dest=ROOT/'UnityProject/Assets/Game/Imported/Legacy'/name;dest.parent.mkdir(parents=True,exist_ok=True)
  if dest.exists():assert sha(dest)==row['sha256']
  else:shutil.copyfile(source/name,dest)
 shutil.copyfile(fixture/'money-house-assets.json',ROOT/'UnityProject/Assets/Game/Imported/money-house-assets.json')
 resources=ROOT/'UnityProject/Assets/Game/Resources';shutil.copyfile(fixture/'money-house-data.json',resources/'LegacyMoneyHouseData.json');shutil.copyfile(ROOT/'Tools/money_house_recording.lua',resources/'LegacyMoneyHouse.lua.txt')
print('Original money-house:',len(models),'models,',len(animations),'clips,',len(records),'verified dependencies; staged',a.stage)
