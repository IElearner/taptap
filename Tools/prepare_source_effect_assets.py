#!/usr/bin/env python3
"""Exact dependencies of the frozen crop and paid production effects. No GPU.
Default emits private verified metadata. --stage is explicit and never launches Unity.
"""
import argparse,json,shutil,struct
from pathlib import Path
import xml.etree.ElementTree as ET
from delivery_audit import ROOT,sha
p=argparse.ArgumentParser();p.add_argument('--stage',action='store_true');a=p.parse_args()
source=ROOT.parent/'LegacyPrivate/LegacyPublish/assets';freeze=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
crops=json.loads((source/'crop-care-v1/catalog.json').read_text());catalog=json.loads((ROOT/'.local-fixtures/runtime-catalog.json').read_text());pending=['crop-care-v1/Wheat.xml','production-feedback-v3/Fragments.xml'];records={};models={};materials={}
pending.extend(['tripo-cast-v1/woodcutter-chop-v2/woodchip.mdl','tripo-cast-v1/woodcutter-chop-v2/woodchip.xml'])
for row in crops['effects'].values():pending.append(row['model'])
kinds=set();thread=False
for bank in catalog['production'].values():
 for row in bank.get('effects',[]):
  if row['kind']in('wood_chip','stone_chip','chaff','flour','dust','spark','splash'):kinds.add(row['kind'])
 thread|=any(row.get('kind')=='thread_pull'for row in bank.get('processContacts',[]))
for kind in sorted(kinds):pending.append('production-feedback-v3/'+kind+'.mdl')
if thread:pending.extend(['production-feedback-v3/Linen.mdl','production-feedback-v3/Linen.xml'])
def geometry_count(raw):
 assert raw[:4]==b'UMD2';at=4
 def take(fmt):
  nonlocal at
  out=struct.unpack_from('<'+fmt,raw,at);at+=struct.calcsize('<'+fmt);return out[0]if len(out)==1 else out
 for _ in range(take('I')):
  count,n=take('2I');stride=sum((4,4,8,12,16,4,4)[take('I')&255]for _ in range(n));take('2I');at+=count*stride
 for _ in range(take('I')):
  count,width=take('2I');at+=count*width
 return take('I')
while pending:
 name=pending.pop()
 if name in records:continue
 path=source/name;expected=freeze['LegacyPublish/assets/'+name];assert sha(path)==expected['sha256'],name
 records[name]=dict(expected)
 if path.suffix=='.mdl':models[name]={'numGeometries':geometry_count(path.read_bytes())}
 elif path.suffix=='.xml':
  xml=ET.parse(path).getroot();records[name]['xmlTag']=xml.tag
  if xml.tag=='material':materials[name]=True
  for node in xml.iter('texture'):
   if node.get('name'):pending.append(node.attrib['name'])
 elif path.suffix.lower()in('.png','.tga','.jpg')and path.with_suffix('.xml').is_file():pending.append(path.with_suffix('.xml').relative_to(source).as_posix())
fixture=ROOT/'.local-fixtures';fixture.mkdir(exist_ok=True)
(fixture/'source-effects-data.json').write_text(json.dumps({'models':models,'materials':materials,'prefabs':{}},separators=(',',':'))+'\n')
(fixture/'source-effects-assets.json').write_text(json.dumps({'schema':'merchant-knights-source-effects-1','files':records,'kinds':sorted(kinds),'thread':thread},indent=2)+'\n')
if a.stage:
 for name,row in records.items():
  dest=ROOT/'UnityProject/Assets/Game/Imported/Legacy'/name;dest.parent.mkdir(parents=True,exist_ok=True)
  if dest.exists():assert sha(dest)==row['sha256'],name
  else:shutil.copyfile(source/name,dest)
 shutil.copyfile(fixture/'source-effects-assets.json',ROOT/'UnityProject/Assets/Game/Imported/source-effects-assets.json')
 resources=ROOT/'UnityProject/Assets/Game/Resources'
 shutil.copyfile(fixture/'source-effects-data.json',resources/'LegacySourceEffectsData.json');shutil.copyfile(ROOT/'Tools/source_effect_recording.lua',resources/'LegacySourceEffects.lua.txt')
print('Original source effects:',len(models),'models,',len(materials),'materials,',len(records),'frozen dependencies; kinds',sorted(kinds),'thread',thread,'staged',a.stage)
