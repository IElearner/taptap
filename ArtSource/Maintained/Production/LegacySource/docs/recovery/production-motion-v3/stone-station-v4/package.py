"""Overlay the measured effective stone materials and newly baked loaded transfers on the approved v2 strike."""
from pathlib import Path
import json,hashlib
P=Path(__file__).resolve().parent;root=P.parents[3];A=root/'assets';read=lambda p:json.loads(p.read_bytes());sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
base=A/'production-motion-v3/candidates/htStoneWorks/v3/manifest.json';bank=read(base);mats=read(P/'materials.json');rows=read(P/'rows.json');bank['clips'].update(read(P/'new-clips.json'));bank['benchBindings']['wtStone']=rows['benchBindings']
materials={m['prop']:m for m in mats}
def anchor(x):
 if isinstance(x,list):
  for i in x:anchor(i)
 elif isinstance(x,dict):
  if x.get('prop') in materials and 'origin' in x:x['origin']=materials[x['prop']]['origin']
  for i in x.values():anchor(i)
repair=bank['stationRepairs']['wtStone'];anchor(repair['workpiece']);anchor(repair['phaseStates'])
event=read(P/'contact-event.json');bank['effects']=[event];repair['contact']=event['stationLocalPosition'];repair['tools']['chisel'].update(tip=event['tip'],workTarget=event['stationLocalPosition'])
bank['stationGeometry']['workingMaterials']=mats
bank['effectivePropSourceSHA256']=sha(P.parent/'naturalness-review/effective-runtime-props.json')
bank['cargoSourceSHA256']=sha(P/'cargo.blend')
out=A/'production-motion-v3/candidates/htStoneWorks/v4/manifest.json';out.parent.mkdir(parents=True,exist_ok=True);out.write_text(json.dumps(bank,separators=(',',':'))+'\n')
files=[out,P/'cargo.blend',P/'materials.py',P/'contact-event.json',P/'tool-faces.json',P/'author.py',P/'audit.py',P/'static_model.py',P/'materials.json',P/'native-mesh-audit.json']
for c in bank['clips'].values():files.extend([A/c['file'],*[A/f['model'] for f in c['frames']]])
files.extend(A/p for p in bank['interiorReplacements'].values())
(P/'resource-sha256.json').write_text(json.dumps({str(f.relative_to(root)):sha(f)for f in files},indent=2));print('v4',sha(out))
