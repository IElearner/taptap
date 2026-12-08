#!/usr/bin/env python3
"""Small stables resource/binding failure checks; no path search or renderer."""
import json,shutil,tempfile
from pathlib import Path
from delivery_audit import ROOT,sha
from delivery_inputs import RESOURCE_NAMES,ADAPTERS,required_scripts
from delivery_verify_prepared import stables_contact_contract
from stables_contact_bundle import validate,stage_resources,RESOURCES

def main():
 baseline=validate(ROOT);checks=[]
 assert {'Tools/'+n+'.lua'for n,_ in RESOURCES}<=set(ADAPTERS)
 assert {r+'.lua.txt'for _,r in RESOURCES}<=set(RESOURCE_NAMES)
 declared={'Tools/stables_contact_bundle.py','Tools/stables_contact_manifest.json','Tools/prepare_stables_lead_paths.py','Tools/delivery_stables_contract_smoke.py'}|set(baseline['producerCodeSHA256'])|set(baseline['moduleSHA256'])
 assert declared<=set(required_scripts()),'Stables reconstruction input missing from contract'
 with tempfile.TemporaryDirectory(prefix='stables-contract-',dir=ROOT/'.local-evidence')as temp:
  parent=Path(temp);root=parent/'Game';(root/'Tools').mkdir(parents=True)
  for name in baseline['moduleSHA256']|{'Tools/stables_contact_manifest.json':None}:shutil.copyfile(ROOT/name,root/name)
  for name in baseline['producerCodeSHA256']:
   dest=root/name;dest.parent.mkdir(parents=True,exist_ok=True);dest.symlink_to(ROOT/name)
  assets=parent/'LegacyPrivate/LegacyPublish/assets';actual=ROOT.parent/'LegacyPrivate/LegacyPublish/assets'
  for name in baseline['sourceSHA256']:
   dest=assets/name;dest.parent.mkdir(parents=True,exist_ok=True);dest.symlink_to(actual/name)
  resources=root/'UnityProject/Assets/Game/Resources';resources.mkdir(parents=True);stage_resources(root,resources)
  original={p.name:p.read_bytes()for p in resources.iterdir()}
  def check(label,wanted=None):
   failures,_=stables_contact_contract(root);assert(not failures if wanted is None else any(x['type']==wanted for x in failures)),(label,failures)
   checks.append({'case':label,'passed':True,'failureTypes':sorted({x['type']for x in failures})})
  check('three-resource-baseline')
  contact=resources/'LegacyStablesLeadContact.lua.txt';raw=contact.read_bytes();contact.write_bytes(raw+b'\n-- stale resource\n');check('reject-stale-contact-resource','stale-render-recording-adapter');contact.write_bytes(raw)
  data=root/'Tools/stables_lead_paths.lua';raw=data.read_bytes();data.write_bytes(raw+b'\n-- altered path data\n');check('reject-navigation-data-sha','invalid-stables-contact-input')
  try:stage_resources(root,resources);raise AssertionError('Staged invalid path data')
  except ValueError:pass
  assert original=={p.name:p.read_bytes()for p in resources.iterdir()},'Invalid input modified resource outputs';data.write_bytes(raw)
  active=json.loads((actual/'tripo-animals-v1/active.json').read_text())['led']['horse']
  for key,label in [('model','near-model'),('gait','gait-animation'),('lodModel','far-model')]:
   p=assets/active[key];raw=p.read_bytes();p.unlink();p.write_bytes(raw[:-1]+bytes([raw[-1]^1]));check('reject-'+label+'-geometry','invalid-stables-contact-input');p.unlink();p.symlink_to(actual/active[key])
  manifest=root/'Tools/stables_contact_manifest.json';raw=manifest.read_bytes();bad=json.loads(raw);bad['sourceSHA256'].pop(active['lodModel']);manifest.write_text(json.dumps(bad));check('reject-unpinned-far-model','invalid-stables-contact-input');manifest.write_bytes(raw)
  bad=json.loads(raw);bad['sourceSHA256']={'../outside.mdl':'0'*64};manifest.write_text(json.dumps(bad));check('reject-source-path-traversal','invalid-stables-contact-input');manifest.write_bytes(raw)
  dest=resources/'LegacyStablesContactContext.lua.txt';raw=dest.read_bytes();dest.unlink();check('reject-missing-context-resource','missing-stables-contact-resource');dest.write_bytes(raw)
  check('restored-three-resource-baseline')
 report={'schema':'stables-contact-delivery-contract-smoke-1','passed':True,'checks':checks,'resourceNames':[r+'.lua.txt'for _,r in RESOURCES],'sourceGeometryAndAnimationFiles':len(baseline['sourceSHA256']),'moduleSHA256':baseline['moduleSHA256'],'manifestSHA256':sha(ROOT/'Tools/stables_contact_manifest.json'),'pathProducerPresentAndHashChecked':True,'pathSearchOrGeometryReplayRerun':False,'formalClassification':baseline['classification'],'AssetsModified':False,'OriginalInputsModified':False,'UnityLaunched':False,'GPUUsed':False,'scope':'Packaging/hash failure checks in disposable filename-whitelisted source view, not validation of portal navigation or GPU contact.'}
 (ROOT/'Docs/validation/delivery-stables-contract-smoke.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
if __name__=='__main__':main()
