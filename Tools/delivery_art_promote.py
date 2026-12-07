#!/usr/bin/env python3
"""Promote the bounded verified source archive; never overwrite existing Editable.
No engine, author script, credential, remote, commit or push operation is run.
"""
import argparse,json,re,shutil,hashlib,subprocess
from pathlib import Path,PurePosixPath
from delivery_audit import ROOT,sha
p=argparse.ArgumentParser();p.add_argument('--apply',action='store_true');p.add_argument('--refresh-tools',action='store_true',help='Update only new project-owned maintenance adapters; originals stay immutable');a=p.parse_args()
staging=ROOT/'.local-evidence/delivery-art-maintenance';target=ROOT/'ArtSource/Maintained'
original=json.loads((staging/'MAINTENANCE_MANIFEST.json').read_text());selection_path=ROOT/'Docs/validation/delivery-art-selection.json';selection=json.loads(selection_path.read_text())
assert original['selectionSHA256']==sha(selection_path),'Selection changed; regenerate bounded archive'
rows={r['target']:dict(r)for r in original['files']};inventory=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files'];assets=ROOT.parent/'LegacyPrivate/LegacyPublish/assets'
for name in ('dining-food-v2/Textures/ServedFood.png','scheme1-v4-tools/Textures/WorkshopColor.png','scheme1-v4-tools/Textures/WorkshopNormal.png'):
 source=assets/name;record=inventory['LegacyPublish/assets/'+name];assert sha(source)==record['sha256']
 rows['LegacySource/assets/'+name]={'source':'LegacyPublish/assets/'+name,'target':'LegacySource/assets/'+name,'sha256':record['sha256'],'bytes':source.stat().st_size,'kind':'exact internal Blender image dependency; not an editable-model substitute'}
native=ROOT.parent/'Handoff/reference/authoring-support/docs/recovery/early-playtest-v1/actor-motion/native_rig.py'
assert sha(native)=='ea4ae585ca43f66ab5fc7a35af977c24083691680b2d05a293ee4f48c63e3e8b','Original numeric helper hash differs'
for original_path,destination in [(native,'LegacySource/docs/recovery/early-playtest-v1/actor-motion/native_rig.py'),(ROOT/'Tools/delivery_art_open_scene.py','maintenance-tools/open_scene.py'),(ROOT/'Tools/delivery_art_convert_native.py','maintenance-tools/convert_native.py'),(ROOT/'Tools/delivery_art_maintain.py','maintenance-tools/maintain.py')]:
 source='Game/'+original_path.relative_to(ROOT).as_posix()if original_path.is_relative_to(ROOT)else'Handoff/'+original_path.relative_to(ROOT.parent/'Handoff').as_posix()
 rows[destination]={'source':source,'target':destination,'sha256':sha(original_path),'bytes':original_path.stat().st_size,'kind':'verified original numeric helper'if original_path==native else'project-owned relative maintenance adapter'}
allowed={'.blend','.png','.jpg','.py','.json','.mdl','.ani','.xml'}
patterns={'private-key':re.compile(rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),'credential-token':re.compile(rb'(?:gh[pousr]_[A-Za-z0-9]{30,}|sk-(?:proj-)?[A-Za-z0-9_-]{30,})'),'literal-secret':re.compile(rb'''(?i)(?:api[_-]?key|access[_-]?token|client[_-]?secret)\s*[=:]\s*["'][A-Za-z0-9_\-]{24,}["']'''),'signed-or-authenticated-url':re.compile(rb'https?://[^\s"<>]+[?&](?:token|signature|api_key|X-Amz-Signature)=',re.I)}
restricted=[]
def source_for(row):
 if row['source'].startswith('Game/'):return ROOT/row['source'].removeprefix('Game/')
 if row['source'].startswith('Handoff/'):return ROOT.parent/row['source']
 existing=staging/row['target']
 if existing.is_file():return existing
 assert row['source'].startswith('LegacyPublish/assets/');return assets/row['source'].removeprefix('LegacyPublish/assets/')
for name,row in rows.items():
 path=PurePosixPath(name);assert not path.is_absolute()and '..'not in path.parts and Path(name).suffix in allowed
 source=source_for(row);assert source.is_file()and sha(source)==row['sha256']
 if source.suffix in('.py','.json','.xml'):
  raw=source.read_bytes()
  for kind,pattern in patterns.items():
   if pattern.search(raw):restricted.append({'file':name,'type':kind})
 if (target/name).exists():assert (target/name).is_file()and(sha(target/name)==row['sha256']or(a.refresh_tools and row['kind']=='project-owned relative maintenance adapter')),'Refusing overwrite '+name
opened=json.loads((ROOT/'.local-evidence/art-formal-preflight/open-originals.json').read_text());assert opened['complete']and len(opened['files'])==94
for row in opened['files']:
 assert row['sourceUnchanged']and not row['libraries']and not row['restrictedEvidence']and not row['autoexec'],'Unreviewed embedded source dependency'
# Every image mapping uses the exact stored original assets suffix, not a
# basename, guessed visual similarity or an earlier authored version.
image_map={};image_gaps=[]
for row in opened['files']:
 mappings={}
 for image in row['images']:
  if image['packed']:continue
  declared=image['declaredPath'].replace('\\','/');mapped=None
  if '/assets/'in declared:
   candidate='LegacySource/assets/'+declared.split('/assets/',1)[1]
   if candidate in rows:mapped=candidate
  if not mapped and image.get('exactArchiveMapping')in rows:mapped=image['exactArchiveMapping']
  if mapped:mappings[image['name']]=mapped
  elif image['insideArchive']and image['exists']:pass
  else:image_gaps.append({'source':row['source'],'image':image['name'],'type':'unresolved-actual-image-dependency'})
 image_map[row['source']]=mappings
assert not restricted,json.dumps(restricted);assert not image_gaps,json.dumps(image_gaps)
sources=[]
for s in selection['sources']:
 if not s['archiveEligible']:continue
 category='roof-authoring'if'roof-redesign'in s['path']else'dining-seat-transition'if'/spoon-seat/'in s['path']else'serf-dining-final'if'serf-dining-grip'in s['path']else'dining-spoon-cycle'
 sources.append({'source':'LegacySource/'+s['path'],'sha256':s['sha256'],'category':category,'adoptionEvidence':s['associations'],'exportScriptCandidates':s['exportScriptCandidates'],'exportStatus':'historical candidate scripts retained; do not execute automatically','publicationBasis':'current user-directed inclusion of existing adopted project source; original rights preserved; no blanket third-party relicensing','specificRestrictionEvidence':s['rightsAssessment']['specificRestrictionEvidence']})
assert len(sources)==94
catalog=json.loads((ROOT/'.local-fixtures/runtime-catalog.json').read_text());profiles={}
for source in sources:
 if source['category']=='roof-authoring':continue
 for evidence in source['adoptionEvidence']:
  parts=evidence['pointer'].strip('/').split('/');node=catalog
  try:
   for key in parts[:-1]:node=node[key]
   definition=catalog['actors'][parts[1]][parts[2]];model=node.get('model')or definition['model'];animation=node['file'];duration=node['duration']
  except(KeyError,TypeError):continue
  if 'LegacySource/assets/'+model not in rows or 'LegacySource/assets/'+animation not in rows:continue
  profiles[source['source']]={'model':'LegacySource/assets/'+model,'animation':'LegacySource/assets/'+animation,'animationSHA256':rows['LegacySource/assets/'+animation]['sha256'],'duration':duration,'sourceBasis':'original native_rig + verify_release basis; serialized Blender scene; no author.py reconstruction'};break

missing=[{'source':s['path'],'adoptionEvidence':s['associations'],'status':'exact original absent in verified transfer; runtime mesh is not a substitute','relatedDifferentBlendCandidates':[r['path']for r in selection['otherBlendInventory']if (Path(s['path']).stem if'/architecture/'in s['path']else Path(s['path']).parts[-3])in r['path']][:20]}for s in selection['sources']if not s['available']]
manifest={'schema':'merchant-knights-maintained-art-2','sourceSelectionSHA256':sha(selection_path),'files':[rows[k]for k in sorted(rows)],'sources':sources,'missingSources':missing,'wholeGameComplete':False,'existingEditableModified':False,'independentOpenVerified':False,'publicRepositoryScope':'94 explicitly adopted user-project blends plus verified bounded dependencies and original code; no Markdown/private chapters/account configuration/credentials/SDK','publicationAuthorization':'User-directed formal inclusion in current delivery task; no commit or push authorized here','specificRestrictedFiles':restricted,'authoringRebuildScriptsExecuted':False}
plan={'schema':'delivery-art-formal-promotion-1','sources':94,'files':len(rows),'bytes':sum(r['bytes']for r in rows.values()),'missingSources':len(missing),'restrictedFiles':restricted,'unresolvedImages':image_gaps,'applied':a.apply,'wholeGameComplete':False}
if a.apply:
 target.mkdir(parents=True,exist_ok=True)
 for name,row in rows.items():
  dest=target/name
  if not dest.exists():
   dest.parent.mkdir(parents=True,exist_ok=True)
   with source_for(row).open('rb')as src,dest.open('xb')as out:shutil.copyfileobj(src,out)
  if sha(dest)!=row['sha256']and a.refresh_tools and row['kind']=='project-owned relative maintenance adapter':shutil.copyfile(source_for(row),dest)
  assert sha(dest)==row['sha256']
 proof_path=target/'OPEN_VALIDATION.json'
 if proof_path.is_file():
  proof=json.loads(proof_path.read_text());fingerprint=hashlib.sha256(json.dumps({s['source']:s['sha256']for s in sources},sort_keys=True).encode()).hexdigest()
  if proof.get('sourceInventorySHA256')==fingerprint and proof.get('complete'):
   manifest['independentOpenVerified']=True;manifest['independentOpenEvidence']='OPEN_VALIDATION.json';manifest['independentOpenEvidenceSHA256']=sha(proof_path)
 previous=json.loads((target/'MAINTENANCE_MANIFEST.json').read_text())if(target/'MAINTENANCE_MANIFEST.json').is_file()else{}
 for key in ('originalsUnchanged','authoringRebuildScriptsExecuted','numericReferenceHelperExecutedForFourProfiles','validatedAnimationConversions','remainingAnimationProfilesUnverified','roofRuntimeReexportVerified','editableWorkspaceVerified'):
  if key in previous:manifest[key]=previous[key]
 (target/'MAINTENANCE_MANIFEST.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n');(target/'relative-image-map.json').write_text(json.dumps(image_map,ensure_ascii=False,indent=2)+'\n')
 (target/'export-profiles.json').write_text(json.dumps(profiles,indent=2)+'\n')
 (target/'.gitattributes').write_text('* -text\n*.mdl filter=lfs diff=lfs merge=lfs -text\n*.ani filter=lfs diff=lfs merge=lfs -text\n')
 # No source-specific rights are rewritten by this package metadata.
 shutil.copyfile(ROOT/'LICENSE',target/'LICENSE.original-project')
 binaries=['ArtSource/Maintained/'+r['target']for r in rows.values()if Path(r['target']).suffix in('.blend','.png','.jpg','.mdl','.ani')]
 checked=subprocess.check_output(['git','check-attr','filter','--stdin'],input='\n'.join(binaries)+'\n',cwd=ROOT,text=True)
 assert all(line.endswith(': lfs')for line in checked.splitlines()),'Binary LFS attribute missing'
 plan['animationConversionProfiles']=len(profiles);plan['lfsBinaryFiles']=len(binaries);plan['hashVerifiedFiles']=len(rows)
(ROOT/'Docs/validation/delivery-art-formal-promotion.json').write_text(json.dumps(plan,ensure_ascii=False,indent=2)+'\n');print(json.dumps(plan))
