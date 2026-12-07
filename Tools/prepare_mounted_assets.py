#!/usr/bin/env python3
"""Verify the three active original animal gaits; opt-in Unity staging only."""
import argparse,json,shutil,struct
from pathlib import Path
from delivery_audit import ROOT,sha
p=argparse.ArgumentParser();p.add_argument('--stage',action='store_true');a=p.parse_args()
source=ROOT.parent/'LegacyPrivate/LegacyPublish/assets'
active=json.loads((source/'tripo-animals-v1/active.json').read_text())
manifest=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
rows={}
for d in [active['mounted'],*active['led'].values()]:
 name=d['gait'];path=source/name;digest=sha(path)
 assert digest==d['gaitSHA256']==manifest['LegacyPublish/assets/'+name]['sha256'],name
 raw=path.read_bytes();assert raw[:4]==b'UANI';at=raw.index(b'\0',4)+1
 duration=struct.unpack_from('<f',raw,at)[0]
 rows[name]={'sha256':digest,'duration':duration,'gaitDistanceM':d['gaitDistanceM']}
output=ROOT/'.local-fixtures/mounted-animations.json';output.write_text(json.dumps({'schema':'merchant-knights-mounted-animations-1','animations':rows},indent=2)+'\n')
if a.stage:
 for name in rows:
  dest=ROOT/'UnityProject/Assets/Game/Imported/Legacy'/name;dest.parent.mkdir(parents=True,exist_ok=True)
  if dest.exists():assert sha(dest)==rows[name]['sha256'],name
  else:shutil.copyfile(source/name,dest)
 shutil.copyfile(output,ROOT/'UnityProject/Assets/Game/Imported/mounted-animations.json')
 shutil.copyfile(ROOT/'Tools/mounted_recording.lua',ROOT/'UnityProject/Assets/Game/Resources/LegacyMounted.lua.txt')
 shutil.copyfile(ROOT/'Tools/actor_line_recording.lua',ROOT/'UnityProject/Assets/Game/Resources/LegacyActorLines.lua.txt')
print('Verified original animal gaits:',len(rows),'staged:',a.stage)
