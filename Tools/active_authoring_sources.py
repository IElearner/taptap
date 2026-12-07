#!/usr/bin/env python3
"""Adopted catalog source map and bounded original-scene numeric probes.

Never promotes filename candidates. A new scene requires original writer-path
evidence plus independent sampled native-key comparison before it is eligible.
"""
import argparse
import hashlib
import json
import shutil
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT.parent/'LegacyPrivate/BackupBundle/LegacySource'
ASSETS=ROOT.parent/'LegacyPrivate/LegacyPublish/assets'
H=ROOT.parent/'Handoff'
PREFIX='docs/recovery/production-motion-v3/'
PLANS=[
 ('food/vine-live-shear-v3/actor.blend','htVineyard','snip_grapes_v3',30,'food/vine-live-shear-v3/actor.py'),
 ('food/brew-fish-v2/htBrewery/htBrewery.blend','htBrewery','turn_marc_at_press_v2',30,'food/brew-fish-v2/author.py'),
 ('food/brew-fish-v2/htFishermans/prepare.blend','htFishermans','set_rod_at_bank_v2',30,'food/brew-fish-v2/author.py'),
 ('food/brew-fish-v2/htFishermans/outside.blend','htFishermans','watch_float_v2',30,'food/brew-fish-v2/author.py'),
 ('food/brew-fish-v2/htFishermans/post.blend','htFishermans','retrieve_line_v2',30,'food/brew-fish-v2/author.py'),
 ('animals-arms/husbandry-meat-v2/htSwine.blend','htSwine','feed_trough',48,'animals-arms/husbandry-meat-v2/author.py'),
 ('animals-arms/husbandry-meat-v2/htButchers.blend','htButchers','portion_meat',48,'animals-arms/husbandry-meat-v2/author.py'),
]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):return json.loads(p.read_text())
def walk(x,path=''):
 yield path,x
 if isinstance(x,dict):
  for k,v in x.items():yield from walk(v,path+'/'+str(k))
 elif isinstance(x,list):
  for k,v in enumerate(x):yield from walk(v,path+'/'+str(k))
def support(name):
 p=H/'reference/authoring-support'/name;expected=read(H/'manifests/handoff-files.json')['files']['reference/authoring-support/'+name];assert sha(p)==expected
 return p
def candidates():
 catalog=read(ROOT/'.local-fixtures/runtime-catalog.json');index=read(ASSETS/'production-motion-v3/index.json');transfer=read(ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json')['files'];rows=[]
 for suffix,kind,clip,fps,writer in PLANS:
  name='LegacySource/'+PREFIX+suffix;p=SOURCE/PREFIX/suffix;assert sha(p)==transfer[name]['sha256']
  manifest=index['buildings'][kind];assert sha(ASSETS/manifest['manifest'])==manifest['manifestSHA256'];bank=read(ASSETS/manifest['manifest']);c=bank['clips'][clip]
  rows.append({'source':name,'sha256':sha(p),'category':'production-body-animation','building':kind,'model':bank['model'],'modelSHA256':sha(ASSETS/bank['model']),
   'clips':[{'name':clip,'file':c['file'],'sha256':sha(ASSETS/c['file']),'duration':c['duration']}],
   'writer':{'path':'LegacySource/'+PREFIX+writer,'sha256':sha(support(PREFIX+writer))},'fps':fps,
   'adoptionEvidence':[{'manifest':manifest['manifest'],'manifestSHA256':manifest['manifestSHA256'],'clipPointer':'/clips/'+clip,'writerScene':PREFIX+suffix,'kind':'original writer scene path; frozen binary exact; numeric native-key proof REQUIRED, not a declared source-hash field'}],
   'status':'unverified numeric candidate; not promoted'})
 return rows
def probe(rows,dest):
 assert not dest.exists(),'Fresh output required';dest.mkdir(parents=True);files={};profiles={}
 def add(p,name,kind):
  if name in files:assert files[name]['sha256']==sha(p);return
  out=dest/name;out.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(p,out);files[name]={'target':name,'sha256':sha(p),'bytes':p.stat().st_size,'kind':kind}
 for r in rows:
  add(ROOT.parent/'LegacyPrivate/BackupBundle'/r['source'],r['source'],'frozen original source; numeric candidate only')
  add(support(r['writer']['path'][len('LegacySource/'):]),r['writer']['path'],'verified frozen original writer')
  for f in [r['model'],r['clips'][0]['file'],r['adoptionEvidence'][0]['manifest']]:add(ASSETS/f,'LegacySource/assets/'+f,'adopted native input/reference')
  c=r['clips'][0];profiles[r['source']]={'model':'LegacySource/assets/'+r['model'],'animation':'LegacySource/assets/'+c['file'],'animationSHA256':c['sha256'],'duration':c['duration'],'clip':c['name'],'fps':r['fps']}
 for f in ['early-playtest-v1/actor-motion/native_rig.py','early-playtest-v1/actor-motion/bake.py']:add(support('docs/recovery/'+f),'LegacySource/docs/recovery/'+f,'verified original conversion helper')
 for a,b in [('Tools/production_authoring_open.py','production_open.py'),('Tools/production_authoring_maintain.py','maintain.py'),('Tools/delivery_art_convert_native.py','convert_native.py')]:add(ROOT/a,'maintenance-tools/'+b,'bounded CPU-only maintenance tool')
 for name,data in [('export-profiles.json',profiles),('relative-image-map.json',{})]:
  p=dest/name;p.write_text(json.dumps(data,indent=2)+'\n');files[name]={'target':name,'sha256':sha(p),'bytes':p.stat().st_size,'kind':'bounded relative probe metadata'}
 (dest/'MAINTENANCE_MANIFEST.json').write_text(json.dumps({'schema':'active-authoring-numeric-candidates-1','sources':rows,'files':list(files.values()),'promoted':False},indent=2)+'\n')
def complete_probe(probe_root,conversions,dest):
 assert not dest.exists();original=read(probe_root/'MAINTENANCE_MANIFEST.json');numbers=read(ROOT/'Docs/validation/active-authoring-numeric.json')['profiles'];proof={r['source']:r for r in numbers};assert all(proof[r['source']]['passed']for r in original['sources'])
 shutil.copytree(probe_root,dest);manifest=read(dest/'MAINTENANCE_MANIFEST.json');files={r['target']:r for r in manifest['files']};mapping={};transfer=read(ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json')['files']
 def add(p,name,kind):
  if name in files:assert files[name]['sha256']==sha(p);return
  out=dest/name;out.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(p,out);files[name]={'target':name,'sha256':sha(p),'bytes':p.stat().st_size,'kind':kind}
 for row in manifest['sources']:
  opened=next(read(p)['files'][0] for p in conversions.glob('*/open.json')if read(p)['files'][0]['source']==row['source']);assert not opened['linkedLibraries'];assert opened['sceneFPS']==row['fps']
  images={}
  for image in opened['images']:
   name=image['exactAssetMapping'];assert name and name.startswith('LegacySource/assets/')
   asset=name[len('LegacySource/assets/'):];path=ASSETS/asset;assert sha(path)==transfer['LegacyPublish/assets/'+asset]['sha256'];add(path,name,'exact original scene image dependency');images[image['name']]=name
  mapping[row['source']]=images;row['status']='original writer-named source numerically matches actual selected native clip at every native key time';row['numericVerification']=proof[row['source']]
 for name in ['food/author.py','food/mill-vineyard-v2/author.py','animals-arms/husbandry-meat/author.py','animals-arms/author.py','animals-arms/stable-sample/author.py','animals-arms/stable-bank/transfers.py']:
  add(support(PREFIX+name),'LegacySource/'+PREFIX+name,'verified inherited original writer; full former generation workspace not claimed')
 for name in ['woodcutter-blender-v1/author.py']:
  add(support('docs/recovery/'+name),'LegacySource/docs/recovery/'+name,'verified inherited original scene author')
 add(ROOT/'ArtSource/Maintained/LICENSE.original-project','LICENSE.original-project','original project license')
 p=dest/'relative-image-map.json';p.write_text(json.dumps(mapping,indent=2)+'\n');files['relative-image-map.json'].update(sha256=sha(p),bytes=p.stat().st_size)
 manifest.update(schema='active-authoring-verified-source-1',files=list(files.values()),promoted=False,originalScenesNumericVerified=7,wholeGameComplete=False,fullLegacyAuthorWorkspaceRebuilt=False)
 (dest/'MAINTENANCE_MANIFEST.json').write_text(json.dumps(manifest,indent=2)+'\n');print('Verified source package prepared',len(files),'files; independent relocation still required')
def main():
 p=argparse.ArgumentParser();p.add_argument('--probe',type=Path);p.add_argument('--complete-probe',type=Path);p.add_argument('--destination',type=Path);p.add_argument('--conversions',type=Path,default=ROOT/'.local-evidence/active-authoring-conversions');a=p.parse_args();rows=candidates();out=ROOT/'Docs/validation/active-authoring-candidates.json';out.write_text(json.dumps({'schema':'active-authoring-candidates-1','sources':rows,'promoted':False},indent=2)+'\n')
 if a.probe:probe(rows,a.probe.resolve())
 if a.complete_probe:assert a.destination;complete_probe(a.complete_probe,a.conversions,a.destination)
 print(json.dumps({'boundedOriginalScenes':len(rows),'numericCandidatesOnly':True}))
if __name__=='__main__':main()
