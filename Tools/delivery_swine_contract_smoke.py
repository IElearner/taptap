#!/usr/bin/env python3
"""Bounded swine composer negative tests; no full prepare, source or Assets writes."""
import hashlib,json,shutil,tempfile
from pathlib import Path
from delivery_audit import ROOT,sha
from delivery_inputs import required_scripts
from delivery_verify_prepared import swine_room_contract
from swine_room_bundle import compose,MODULES

def main():
 checks=[];resource=ROOT/'UnityProject/Assets/Game/Resources/LegacyRooms.lua.txt';before=sha(resource)
 manifest=json.loads((ROOT/'Tools/swine_navigation_manifest.json').read_text());assets=ROOT.parent/'LegacyPrivate/LegacyPublish/assets'
 required={'Tools/swine_room_bundle.py','Tools/swine_navigation_manifest.json','Tools/prepare_swine_navigation.py','Tools/delivery_swine_geometry.py','Tools/check_swine_contact.lua','Tools/delivery_swine_contract_smoke.py','Tools/room_recording.lua'}|{'Tools/'+n+'.lua'for n in MODULES}
 required|=set(manifest.get('producerCodeSHA256',{}))|set(manifest.get('rebuildInputSHA256',{}))
 assert required<=set(required_scripts()),'Missing swine reconstruction script declaration'
 assert all((ROOT/n).is_file()for n in required),'Missing declared swine reconstruction script'
 with tempfile.TemporaryDirectory(prefix='swine-contract-',dir=ROOT/'.local-evidence')as temp:
  parent=Path(temp);root=parent/'Game';tools=root/'Tools';tools.mkdir(parents=True)
  for n in ['swine_room_bundle.py','swine_navigation_manifest.json','room_recording.lua']+[n+'.lua'for n in MODULES]:shutil.copyfile(ROOT/'Tools'/n,tools/n)
  for name in set(manifest.get('producerCodeSHA256',{}))|set(manifest.get('rebuildInputSHA256',{})):
   dest=root/name
   if not dest.exists():dest.parent.mkdir(parents=True,exist_ok=True);dest.symlink_to(ROOT/name)
  # A filename-whitelisted, read-only source view. No full private directory or
  # credentials are exposed. A negative case materializes its one file first.
  source=parent/'LegacyPrivate/LegacyPublish/assets'
  for name in manifest['sourceSHA256']:
   dest=source/name;dest.parent.mkdir(parents=True,exist_ok=True);dest.symlink_to(assets/name)
  target=root/'UnityProject/Assets/Game/Resources/LegacyRooms.lua.txt';target.parent.mkdir(parents=True);target.write_text(compose(root))
  def check(label,wanted=None):
   failures,_=swine_room_contract(root);okay=not failures if wanted is None else any(f['type']==wanted for f in failures)
   assert okay,(label,failures);checks.append({'case':label,'passed':True,'failureTypes':sorted({f['type']for f in failures})})
  check('composed-baseline')
  original=target.read_bytes();target.write_bytes((tools/'room_recording.lua').read_bytes());check('reject-old-single-room-resource','stale-render-recording-adapter');target.write_bytes(original)
  nav=tools/'swine_navigation.lua';raw=nav.read_bytes();nav.write_bytes(raw+b'\n-- temporary contract alteration\n');check('reject-stale-embedded-module','invalid-swine-navigation-input'if manifest.get('moduleSHA256')else'stale-render-recording-adapter');nav.write_bytes(raw)
  data=tools/'swine_navigation_data.lua';raw=data.read_bytes();data.write_bytes(raw+b'\n-- tampered data\n');check('reject-navigation-data-bytes','invalid-swine-navigation-input');data.write_bytes(raw)
  name=next(n for n in manifest['sourceSHA256']if n.endswith('.mdl'));path=source/name;raw=path.read_bytes();path.unlink();path.write_bytes(raw[:-1]+bytes([raw[-1]^1]));check('reject-source-geometry-bytes','invalid-swine-navigation-input');path.unlink();path.symlink_to(assets/name)
  manifestPath=tools/'swine_navigation_manifest.json';raw=manifestPath.read_bytes();bad=json.loads(raw);bad['dataSHA256']='0'*64;manifestPath.write_text(json.dumps(bad));check('reject-wrong-data-sha','invalid-swine-navigation-input');manifestPath.write_bytes(raw)
  active=json.loads((assets/'tripo-animals-v1/active.json').read_text())['pens']['pig'];bad=json.loads(raw);bad['sourceSHA256'].pop(active['lodModel']);manifestPath.write_text(json.dumps(bad));check('reject-unpinned-far-model','invalid-swine-navigation-input');manifestPath.write_bytes(raw)
  path=source/active['lodModel'];far=path.read_bytes();path.unlink();path.write_bytes(far[:-1]+bytes([far[-1]^1]));check('reject-independent-far-geometry-bytes','invalid-swine-navigation-input');path.unlink();path.symlink_to(assets/active['lodModel'])
  bad=json.loads(raw);bad['sourceSHA256']={'../out-of-assets.mdl':'0'*64};manifestPath.write_text(json.dumps(bad));check('reject-source-path-traversal-before-read','invalid-swine-navigation-input');manifestPath.write_bytes(raw)
  if manifest.get('moduleSHA256'):
   for name in ['swine_cooperative_data.lua','swine_navigation_factory.lua','swine_worker_contact_factory.lua']:
    f=tools/name;raw=f.read_bytes();f.write_bytes(raw+b'\n-- altered candidate\n');check('reject-'+name,'invalid-swine-navigation-input');f.write_bytes(raw)
   f=root/manifest['supportSurface']['classificationFile'];raw=f.read_bytes();f.unlink();d=json.loads(raw);d['component']=321;f.write_text(json.dumps(d));check('reject-altered-support-322-classification','invalid-swine-navigation-input');f.unlink();f.symlink_to(ROOT/manifest['supportSurface']['classificationFile'])
  check('restored-composed-baseline')
 assert sha(resource)==before,'Actual room resource was changed'
 report={'schema':'swine-room-composer-contract-smoke-1','passed':True,'checks':checks,'requiredInputsDeclared':sorted(required),'sourceGeometryFilesPinned':len(manifest['sourceSHA256']),'farModelSHA256':active['farModelSHA256'],'navigationDataSHA256':manifest['dataSHA256'],'actualRoomResourceSHA256Unchanged':before,'sourceFilesModified':False,'AssetsModified':False,'UnityLaunched':False,'GPUUsed':False,'fullPreparationRun':False,'scope':'Only composer and its validator in a temporary whitelist source view; no graph regeneration, algorithm changes or full delivery validator.'}
 (ROOT/'Docs/validation/delivery-swine-contract-smoke.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
if __name__=='__main__':main()
