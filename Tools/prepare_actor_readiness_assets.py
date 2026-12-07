#!/usr/bin/env python3
"""Verified high-model, animation and material metadata for original ReadyPose.
Default private fixtures only; --stage writes metadata/recorders, never Unity.
"""
import argparse,json,struct,shutil
from pathlib import Path
import xml.etree.ElementTree as ET
from delivery_audit import ROOT,sha
p=argparse.ArgumentParser();p.add_argument('--stage',action='store_true');p.add_argument('--town-manifest',type=Path,default=ROOT/'UnityProject/Assets/Game/Imported/town-assets.json');a=p.parse_args()
source=ROOT.parent/'LegacyPrivate/LegacyPublish/assets';town=json.loads(a.town_manifest.read_text())
freeze=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files'];models={};materials={};animations={};verified={}
def geometry_count(raw):
 assert raw[:4]==b'UMD2';at=4
 def take(fmt):
  nonlocal at
  x=struct.unpack_from('<'+fmt,raw,at);at+=struct.calcsize('<'+fmt);return x[0]if len(x)==1 else x
 for _ in range(take('I')):
  count,n=take('2I');stride=sum((4,4,8,12,16,4,4)[take('I')&255]for _ in range(n));take('2I');at+=count*stride
 for _ in range(take('I')):
  count,width=take('2I');at+=count*width
 return take('I')
for row in town['files']:
 name=row['legacyPath'];path=source/name;ext=path.suffix
 if ext not in('.mdl','.ani','.xml'):continue
 expected=freeze['LegacyPublish/assets/'+name]['sha256'];assert sha(path)==expected==row['sha256'],'Frozen ReadyPose input mismatch '+name
 if ext=='.mdl':models[name]={'numGeometries':geometry_count(path.read_bytes())}
 elif ext=='.ani':
  raw=path.read_bytes();assert raw[:4]==b'UANI';at=raw.index(b'\0',4)+1;animations[name]={'duration':struct.unpack_from('<f',raw,at)[0],'sha256':expected}
 elif ET.parse(path).getroot().tag=='material':materials[name]=True
 else:continue
 verified[name]=expected
fixture=ROOT/'.local-fixtures';fixture.mkdir(exist_ok=True)
data={'models':models,'materials':materials,'animations':animations,'prefabs':{}}
(fixture/'actor-readiness-data.json').write_text(json.dumps(data,separators=(',',':'))+'\n')
(fixture/'actor-readiness-assets.json').write_text(json.dumps({'schema':'merchant-knights-actor-readiness-inputs-1','files':verified},indent=2)+'\n')
if a.stage:
 resources=ROOT/'UnityProject/Assets/Game/Resources'
 shutil.copyfile(fixture/'actor-readiness-data.json',resources/'LegacyActorReadinessData.json')
 for source_name,resource in [('actor_readiness_recording.lua','LegacyActorReadiness.lua.txt'),('distant_actor_recording.lua','LegacyDistantActors.lua.txt'),('production_object_recording.lua','LegacyProductionObjects.lua.txt')]:shutil.copyfile(ROOT/'Tools'/source_name,resources/resource)
print(json.dumps({'models':len(models),'materials':len(materials),'animations':len(animations),'frozenFiles':len(verified),'staged':a.stage}))
