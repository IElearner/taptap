#!/usr/bin/env python3
"""Prepare private XML SDK input and dependency closure; no Unity launch."""
import json
import argparse
import shutil
from pathlib import Path
import xml.etree.ElementTree as ET
from delivery_audit import ROOT,sha
parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--stage',action='store_true');args=parser.parse_args()
source=ROOT.parent/'LegacyPrivate/LegacyPublish/assets'
manifest=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
paths={p.relative_to(source).as_posix() for p in (source/'deposits-v1').rglob('*.xml')}
paths|={p.relative_to(source).as_posix() for p in (source/'deposit-outcrops-v1').rglob('*.xml')}
paths.add('scheme1-v3/shared/Materials/TimberAndStone.xml')
catalog=json.loads((ROOT/'.local-fixtures/runtime-catalog.json').read_text())
for kind in ('stone','plank'):
 for key in ('prefab','model','material'):
  if catalog['props'][kind].get(key):paths.add(catalog['props'][kind][key])
parsed={};records={}
def node(e):return dict(tag=e.tag,attributes=e.attrib,children=[node(c) for c in e])
pending=list(paths)
while pending:
 name=pending.pop()
 if name in records:continue
 path=source/name;record=manifest['LegacyPublish/assets/'+name];assert sha(path)==record['sha256'],name
 records[name]=record
 if path.suffix=='.xml':
  root=ET.parse(path).getroot();parsed[name]=node(root);record['xmlTag']=root.tag
  for e in root.iter():
   if e.tag=='texture' and e.get('name'):pending.append(e.get('name'))
   if e.tag=='attribute' and e.get('name')in('Model','Material'):pending.extend(x for x in e.get('value','').split(';')[1:]if x)
 elif path.suffix.lower() in ('.png','.jpg','.jpeg','.tga'):
  config=path.with_suffix('.xml')
  if config.is_file():pending.append(config.relative_to(source).as_posix())
output=ROOT/'.local-fixtures';output.mkdir(exist_ok=True)
(output/'deposit-recording-data.json').write_text(json.dumps(parsed,separators=(',',':'))+'\n')
(output/'deposit-assets.json').write_text(json.dumps(dict(schema='merchant-knights-deposit-assets-1',files=records),indent=2)+'\n')
print('Prepared original geological XML:',len(parsed),'verified dependency files:',len(records))

if args.stage:
 imported=ROOT/'UnityProject/Assets/Game/Imported/Legacy'
 for name,record in records.items():
  target=imported/name;target.parent.mkdir(parents=True,exist_ok=True)
  if target.exists() and sha(target)!=record['sha256']:raise SystemExit('Refusing different staged asset: '+name)
  if not target.exists():shutil.copyfile(source/name,target)
 resources=ROOT/'UnityProject/Assets/Game/Resources'
 resources.mkdir(exist_ok=True)
 shutil.copyfile(output/'deposit-assets.json',ROOT/'UnityProject/Assets/Game/Imported/deposit-assets.json')
 shutil.copyfile(output/'deposit-recording-data.json',resources/'LegacyDepositsData.json')
 shutil.copyfile(ROOT/'Tools/deposit_recording.lua',resources/'LegacyDeposits.lua.txt')
 print('Staged geological/roadwork dependency closure and independent Resources data; Unity not launched.')
