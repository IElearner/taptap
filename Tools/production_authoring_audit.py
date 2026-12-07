#!/usr/bin/env python3
"""Trace adopted production sources by content hashes, never sibling versions.

The optional archive is independent of the existing 94-source dining package.
Original author scripts are evidence, not an assertion that their old workspace
can be rebuilt. Numeric conversion uses the original native_rig implementation.
"""
import argparse
import hashlib
import json
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BACKUP = ROOT.parent / 'LegacyPrivate/BackupBundle'
SOURCE = BACKUP / 'LegacySource'
ASSETS = ROOT.parent / 'LegacyPrivate/LegacyPublish/assets'
PREFIX = 'docs/recovery/production-motion-v3/'

# These partitions come from the frozen writers, not filenames alone. The
# selected bank's hash fields must additionally resolve to the exact blend.
RULES = {
 'wood-actions-v4/htSawmill/work.blend': ('htSawmill', ['work'], 'wood-actions-v4/author.py'),
 'wood-actions-v5/htWeaponWorkshop/work.blend': ('htWeaponWorkshop', ['plane_haft','plane_shaft','plane_stave'], 'wood-actions-v5/author.py'),
 'wood-actions-v5/htArmorWorkshop/work.blend': ('htArmorWorkshop', ['stitch_leather','bind_shield'], 'wood-actions-v5/author.py'),
 'wood-actions-v5/htWeaponWorkshop/stages/work.blend': ('htWeaponWorkshop', ['plane_haft_roughHaft','plane_shaft_roughHaft','plane_stave_greenStave'], 'wood-actions-v5/variants.py'),
 'wood-actions-v5/htArmorWorkshop/stages/work.blend': ('htArmorWorkshop', ['stitch_leather_stitchedFront','stitch_leather_leatherArmor','bind_shield_sawnBlank','bind_shield_woodenShield'], 'wood-actions-v5/variants.py'),
 'stone-station-v4/cargo.blend': ('htStoneWorks', ['stone_input_1','stone_input_2','stone_output_1','stone_output_2','stone_output_3','stone_output_4','stone_place_raw','stone_collect_finished','stone_carry_rawStone','stone_carry_stone'], 'stone-station-v4/author.py'),
}

def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()
def read(path): return json.loads(path.read_text())
def walk(value, pointer=''):
 yield pointer, value
 if isinstance(value, dict):
  for k,v in value.items(): yield from walk(v,pointer+'/'+str(k).replace('~','~0').replace('/','~1'))
 elif isinstance(value,list):
  for k,v in enumerate(value): yield from walk(v,pointer+'/'+str(k))

def audit():
 inventory=read(BACKUP/'TRANSFER_MANIFEST.json')['files']
 blends={name:r for name,r in inventory.items() if name.startswith('LegacySource/') and name.endswith('.blend')}
 hashes={}
 for name,row in blends.items(): hashes.setdefault(row['sha256'],[]).append(name)
 index=read(ASSETS/'production-motion-v3/index.json');catalog=read(ROOT/'.local-fixtures/runtime-catalog.json')
 banks={};matches={};sources=[]
 for kind,entry in index['buildings'].items():
  p=ASSETS/entry['manifest'];assert sha(p)==entry['manifestSHA256']
  bank=read(p);banks[kind]=bank
  for ptr,value in walk(bank):
   if isinstance(value,str) and value in hashes:
    for source in hashes[value]:matches.setdefault(source,[]).append({'building':kind,'manifest':entry['manifest'],'manifestSHA256':entry['manifestSHA256'],'pointer':ptr,'sha256':value})
 for suffix,(kind,clips,writer) in RULES.items():
  source='LegacySource/'+PREFIX+suffix;proof=matches.get(source,[])
  assert proof and all(p['building']==kind for p in proof),source
  p=BACKUP/source;assert sha(p)==inventory[source]['sha256']
  bank=banks[kind];out=[]
  for name in clips:
   c=bank['clips'][name];file=ASSETS/c['file'];assert file.is_file()
   out.append({'name':name,'file':c['file'],'sha256':sha(file),'duration':c['duration']})
  script=SOURCE/PREFIX/writer;assert script.is_file()
  sources.append({'source':source,'sha256':sha(p),'category':'production-body-animation','building':kind,
   'adoptionEvidence':proof,'clips':out,'model':bank['model'],'modelSHA256':sha(ASSETS/bank['model']),
   'writer':{'path':'LegacySource/'+PREFIX+writer,'sha256':sha(script)},
   'conversion':'Original native_rig basis and UANI writer; select original named action at 24 fps; independent numeric comparison required',
   'sourceRebuilt':False,'independentOpen':'not yet verified','numericReexport':'not yet verified'})
 known={s['source'] for s in sources};assert set(matches)==known,'Unclassified adopted hash source requires explicit writer partition'
 coverage=[]
 for kind,entry in index['buildings'].items():
  linked={c['file'] for s in sources if s['building']==kind for c in s['clips']}
  coverage.append({'building':kind,'manifest':entry['manifest'],'manifestSHA256':entry['manifestSHA256'],
   'clips':[{ 'name':name,'file':c['file'],'sha256':sha(ASSETS/c['file']),
    'editableSourceHashLinked':c['file'] in linked} for name,c in banks[kind]['clips'].items()],
   'wholeBankSourceComplete':len(linked)==len(banks[kind]['clips'])})
 existing=read(ROOT/'Docs/validation/delivery-art-selection.json')['sources']
 def current_rows(group):
  rows=[]
  for name,value in group.items():
   files=sorted({v for _,v in walk(value) if isinstance(v,str) and v.endswith(('.mdl','.xml')) and (ASSETS/v).is_file()})
   explicit=[{'source':r['path'],'available':r['available'],'associations':[a for a in r['associations'] if any(x in files for x in a['runtime'])]} for r in existing if any(any(x in files for x in a['runtime']) for a in r['associations'])]
   rows.append({'id':name,'adoptedResources':[{'file':f,'sha256':sha(ASSETS/f)} for f in files],
    'existingExplicitRelations':explicit,'newBaseGeometrySourceProven':False,
    'note':'Production motion source proof does not prove base mesh or building authoring inputs.'})
  return rows
 return {'schema':'merchant-knights-production-authoring-1','selection':'Frozen active catalog and hash-verified native-accepted production index; no historical sibling selection',
  'indexSHA256':sha(ASSETS/'production-motion-v3/index.json'),'catalogSHA256':sha(ROOT/'.local-fixtures/runtime-catalog.json'),
  'transferSHA256':sha(BACKUP/'TRANSFER_MANIFEST.json'),'sources':sources,'productionBanks':coverage,
  'baseActors':current_rows(catalog['actors']['mobile']),'baseBuildings':current_rows(catalog['resolvedBuildings']),
  'summary':{'inventoriedBlends':len(blends),'newHashLinkedSources':len(sources),'linkedProductionClips':sum(len(s['clips']) for s in sources),'productionBanks':len(banks),'baseActors':len(catalog['actors']['mobile']),'baseBuildings':len(catalog['resolvedBuildings'])},
  'wholeGameSourceComplete':False,'runtimeChanged':False,'unityReimportVerified':False}

def archive(report,destination,image_evidence=None):
 destination=destination.resolve();assert not destination.exists(),'Fresh destination required'
 assert not destination.is_relative_to(BACKUP) and not destination.is_relative_to(ROOT/'ArtSource/Maintained')
 files={};profiles={};missing=[];image_map={}
 def add(path,target,kind):
  assert path.is_file(),path
  row={'target':target,'sha256':sha(path),'bytes':path.stat().st_size,'kind':kind}
  if target in files:assert files[target]['sha256']==row['sha256'];return
  files[target]=row;out=destination/target;out.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(path,out)
 def asset(name):
  expected=read(BACKUP/'TRANSFER_MANIFEST.json')['files']['LegacyPublish/assets/'+name]
  assert sha(ASSETS/name)==expected['sha256'],name
  add(ASSETS/name,'LegacySource/assets/'+name,'runtime-reference; not editable-source replacement')
 for source in report['sources']:
  add(BACKUP/source['source'],source['source'],'exact adopted editable source')
  asset(source['model'])
  for clip in source['clips']:asset(clip['file'])
  # Conversion profile uses a known writer-owned clip; action selection is
  # performed by the independent worker and never alters the source scene.
  c=source['clips'][0];profiles[source['source']]={'model':'LegacySource/assets/'+source['model'],
   'animation':'LegacySource/assets/'+c['file'],'animationSHA256':c['sha256'],'duration':c['duration'],'clip':c['name'],'fps':24}
  writer=source['writer']['path'];add(BACKUP/writer,writer,'original author provenance; old rebuild dependencies not asserted complete')
  for proof in source['adoptionEvidence']:asset(proof['manifest'])
 if image_evidence:
  opened=read(image_evidence);assert opened['complete']
  inspected={r['source']:r for r in opened['files']}
  for source in report['sources']:
   row=inspected[source['source']];assert row['sourceSHA256']==source['sha256'] and not row['linkedLibraries']
   mapping={}
   for image in row['images']:
    name=image['exactAssetMapping'];assert name and name.startswith('LegacySource/assets/'),image
    asset(name[len('LegacySource/assets/'):]);mapping[image['name']]=name
   image_map[source['source']]=mapping
 # Include exact original helper and parent writers read/exec-ed by the six
 # selected entries. These are not executed by the maintenance conversion.
 for name in ['early-playtest-v1/actor-motion/native_rig.py','early-playtest-v1/actor-motion/bake.py','production-motion-v3/wood-actions-v5/author.py','production-motion-v3/wood-actions-v5/package.py','production-motion-v3/wood-actions-v4/package.py','production-motion-v3/wood-close-v10/identity.py','production-motion-v3/stone-station-v4/package.py','production-motion-v3/woodcraft/author.py','woodcutter-blender-v1/author.py']:
  original=SOURCE/'docs/recovery'/name
  if not original.is_file():original=ROOT.parent/'LegacyPrivate/LegacyPublish/docs/recovery'/name
  if not original.is_file():
   reference='reference/authoring-support/docs/recovery/'+name;candidate=ROOT.parent/'Handoff'/reference
   expected=read(ROOT.parent/'Handoff/manifests/handoff-files.json')['files'].get(reference)
   if expected and candidate.is_file():assert sha(candidate)==expected;original=candidate
  if not original.is_file():
   original=ROOT/'ArtSource/Maintained/LegacySource/docs/recovery'/name
   row=next((r for r in read(ROOT/'ArtSource/Maintained/MAINTENANCE_MANIFEST.json')['files'] if r['target']=='LegacySource/docs/recovery/'+name),None)
   if row is None:
    missing.append({'path':'docs/recovery/'+name,'status':'original author dependency absent at expected source/publish/maintained path; full author rebuild not available'});continue
   expected=row['sha256']
   assert sha(original)==expected
  add(original,'LegacySource/docs/recovery/'+name,'original converter/author provenance')
 for tool,target in [('Tools/production_authoring_maintain.py','maintenance-tools/maintain.py'),('Tools/delivery_art_convert_native.py','maintenance-tools/convert_native.py'),('Tools/production_authoring_open.py','maintenance-tools/production_open.py')]:add(ROOT/tool,target,'maintenance tool')
 add(ROOT/'ArtSource/Maintained/LICENSE.original-project','LICENSE.original-project','original project license')
 destination.mkdir(parents=True,exist_ok=True)
 (destination/'export-profiles.json').write_text(json.dumps(profiles,indent=2)+'\n')
 (destination/'relative-image-map.json').write_text(json.dumps(image_map,indent=2)+'\n')
 for name in ['export-profiles.json','relative-image-map.json']:
  path=destination/name;files[name]={'target':name,'sha256':sha(path),'bytes':path.stat().st_size,'kind':'deterministic relative maintenance metadata'}
 manifest={'schema':'merchant-knights-production-maintained-1','files':list(files.values()),'sources':report['sources'],
  'wholeGameComplete':False,'oldAuthorWorkspaceRebuilt':False,'runtimeReplaced':False,'independentOpenVerified':False,'missingAuthorDependencies':missing,'imageEvidenceSHA256':sha(image_evidence)if image_evidence else None}
 (destination/'MAINTENANCE_MANIFEST.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
 (destination/'SOURCE_MAP.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps({'archive':str(destination),'files':len(files),'sources':len(report['sources'])}))

def main():
 p=argparse.ArgumentParser();p.add_argument('--output',type=Path,default=ROOT/'Docs/validation/production-authoring.json');p.add_argument('--archive',type=Path);p.add_argument('--image-evidence',type=Path);a=p.parse_args()
 report=audit();a.output.parent.mkdir(parents=True,exist_ok=True);a.output.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
 if a.archive:archive(report,a.archive,a.image_evidence)
 print(json.dumps(report['summary']))
if __name__=='__main__':main()
