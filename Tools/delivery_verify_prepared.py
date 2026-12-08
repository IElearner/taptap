#!/usr/bin/env python3
"""Verify generated non-Unity inputs; no engine, credential or network access."""
import json
from pathlib import Path
import re
import subprocess
import sys
from delivery_audit import ROOT,sha,verify_hashes
from delivery_inputs import RESOURCE_NAMES,FORMAL_CASES,UNITY_GENERATORS,EDITOR_TEST_SOURCE_INPUTS,editor_tool_inputs,required_scripts

def editor_fixture_contract(root):
 failures=[];hashes={};refs=editor_tool_inputs(root);declared=set(required_scripts())
 for name in sorted(set(refs)|set(EDITOR_TEST_SOURCE_INPUTS)):
  if name not in declared:failures.append({'file':name,'type':'undeclared-editor-tool-input'})
  path=root/name
  if not path.is_file()or not path.stat().st_size:failures.append({'file':name,'type':'missing-editor-tool-input'})
  else:hashes[name]=sha(path)
 return failures,hashes,refs

def presentation_native_contract(root):
 """Small source-only check; never loads a DLL or evaluates private test code."""
 failures=[];hashes={}
 pairs=[('Tools/delivery_float32_native.h','UnityProject/Assets/Game/Plugins/WebGL/mk_float32.h'),
        ('Tools/delivery_presentation_binary_fast.cs','UnityProject/Assets/Game/Core/PresentationBinaryCodec.cs'),
        ('Tools/delivery_presentation_binary_table.cs','UnityProject/Assets/Game/Core/LuaTable.cs'),
        ('Tools/delivery_presentation_binary_pool.cs','UnityProject/Assets/Game/Core/PresentationBinaryStringPool.cs')]
 for source,target in pairs:
  a,b=root/source,root/target
  if not a.is_file()or not b.is_file():failures.append({'file':target,'type':'missing-canonical-presentation-source'});continue
  hashes[source]=sha(a);hashes[target]=sha(b)
  if hashes[source]!=hashes[target]:failures.append({'file':target,'type':'stale-canonical-presentation-source'})
 wrapper='UnityProject/Assets/Game/Plugins/WebGL/mk_lua54.c'
 for name in (wrapper,'Tools/prepare_native_authority.py','Tools/delivery_float32_native.h','UnityProject/Assets/Game/Plugins/WebGL/mk_float32.h'):
  path=root/name
  if not path.is_file():failures.append({'file':name,'type':'missing-native-float32-source'});continue
  text=path.read_text();hashes[name]=sha(path)
  # Vendor Lua and isolated oracle tools intentionally remain outside this
  # production-only test: Lua itself defines its ordinary randomized seed.
  if re.search(r'luai_makeseed|LUA_HASHSEED',text):failures.append({'file':name,'type':'private-test-hashseed-in-production-source'})
  if name==wrapper and(len(re.findall(r'^\s*#include\s+"mk_float32\.h"',text,re.M))!=1 or len(re.findall(r'\bmk_install_float32\s*\(\s*state\s*\)\s*;',text))!=1):
   failures.append({'file':name,'type':'missing-or-duplicate-native-float32-registration'})
 return failures,hashes

def native_pbr_contract(root):
 failures=[];hashes={}
 for source,target in [('Tools/delivery_visual_ibl_hook.cginc','UnityProject/Assets/Game/Runtime/LegacyVisualIbl.cginc'),('Tools/native_pbr_direct_lighting.cginc','UnityProject/Assets/Game/Runtime/LegacyNativePbrDirect.cginc')]:
  a,b=root/source,root/target
  if not a.is_file()or not b.is_file():failures.append({'file':target,'type':'missing-native-pbr-direct-shader'});continue
  hashes[target]=sha(b)
  if sha(a)!=sha(b):failures.append({'file':target,'type':'stale-native-pbr-direct-shader'})
 hook=root/'Tools/delivery_visual_ibl_hook.cginc'
 if hook.is_file()and('#include "LegacyNativePbrDirect.cginc"'not in hook.read_text()or'LegacyNativeDirectBRDF('not in hook.read_text()):failures.append({'file':str(hook.relative_to(root)),'type':'missing-native-pbr-direct-canonical-hook'})
 return failures,hashes

def swine_room_contract(root):
 """Fast composed-room/source geometry contract; no imports of generators."""
 from swine_room_bundle import compose,MODULES
 failures=[];hashes={}
 names=['Tools/swine_navigation_manifest.json','Tools/swine_room_bundle.py','Tools/room_recording.lua']+['Tools/'+name+'.lua'for name in MODULES]
 for name in names:
  path=root/name
  if not path.is_file():failures.append({'file':name,'type':'missing-swine-room-input'})
  else:hashes[name]=sha(path)
 if failures:return failures,hashes
 try:expected=compose(root)
 except (ValueError,AssertionError,OSError,KeyError,TypeError)as error:
  failures.append({'file':'Tools/swine_navigation_manifest.json','type':'invalid-swine-navigation-input','detail':str(error)});return failures,hashes
 target='UnityProject/Assets/Game/Resources/LegacyRooms.lua.txt';path=root/target
 if not path.is_file():failures.append({'file':target,'type':'missing-swine-room-resource'})
 elif path.read_text()!=expected:failures.append({'file':target,'type':'stale-render-recording-adapter'})
 else:hashes[target]=sha(path)
 return failures,hashes

def stables_contact_contract(root):
 from stables_contact_bundle import validate,RESOURCES
 failures=[];hashes={}
 try:
  manifest=validate(root)
  for group in ('producerCodeSHA256','moduleSHA256'):hashes.update(manifest[group])
  hashes['Tools/stables_contact_manifest.json']=sha(root/'Tools/stables_contact_manifest.json')
 except (ValueError,AssertionError,OSError,KeyError,TypeError)as error:
  failures.append({'file':'Tools/stables_contact_manifest.json','type':'invalid-stables-contact-input','detail':str(error)});return failures,hashes
 for source,target in RESOURCES:
  name='UnityProject/Assets/Game/Resources/'+target+'.lua.txt';path=root/name
  if not path.is_file():failures.append({'file':name,'type':'missing-stables-contact-resource'})
  elif sha(path)!=manifest['moduleSHA256']['Tools/'+source+'.lua']:failures.append({'file':name,'type':'stale-render-recording-adapter'})
  else:hashes[name]=sha(path)
 return failures,hashes

def main():
 failures=[];required={}
 fixture_failures,fixture_hashes,fixture_refs=editor_fixture_contract(ROOT);failures.extend(fixture_failures);required.update(fixture_hashes)
 native_failures,native_hashes=presentation_native_contract(ROOT);failures.extend(native_failures);required.update(native_hashes)
 direct_failures,direct_hashes=native_pbr_contract(ROOT);failures.extend(direct_failures);required.update(direct_hashes)
 stable_failures,stable_hashes=stables_contact_contract(ROOT);failures.extend(stable_failures);required.update(stable_hashes)
 def need(name):
  path=ROOT/name
  if not path.is_file() or path.stat().st_size==0:failures.append({'file':name,'type':'missing-or-empty'});return None
  required[name]=sha(path);return path
 for name in RESOURCE_NAMES:need('UnityProject/Assets/Game/Resources/'+name)
 fixed=['.local-fixtures/oracle-cases.json','.local-fixtures/assets/expectations.json',
 '.local-fixtures/formal-terrain-seed17.mkg','.local-fixtures/formal-native-peace-seed17-restored-tick200.exact2.json',
 '.local-fixtures/formal-deposits-seed17.exact2.json','.local-fixtures/formal-deposits-seed17.mkg',
 '.local-fixtures/review-deposits.exact2.json','.local-fixtures/review-deposits.mkg',
 '.local-fixtures/bridge-roadwork.exact2.json','.local-fixtures/bridge-roadwork.mkg',
 'UnityProject/Assets/Game/Imported/town-assets.json','UnityProject/Assets/Game/Imported/deposit-assets.json',
 'UnityProject/Assets/Game/Imported/Resources/OriginalUI/catalog.json','UnityProject/Assets/Game/Imported/Resources/Reviews/peace300.json',
 'UnityProject/Assets/Game/Plugins/macOS/libmk_lua54.dylib']
 for name in fixed:need(name)
 oracle=ROOT/'.local-fixtures/oracle-cases.json'
 if oracle.is_file():
  for row in json.loads(oracle.read_text())['cases']:
   for key in ('compactPath','legacyPath'):
    if row.get(key):need('.local-fixtures/'+row[key])
 probes=ROOT/'.local-fixtures/assets/expectations.json'
 if probes.is_file():
  data=json.loads(probes.read_text())
  for row in data['models']+[data['animation']]:
   need('.local-fixtures/assets/'+row['file']);need('UnityProject/Assets/Game/Calibration/'+row['file'])
 # Check every statically named TextAsset read by runtime and Editor tests.
 static_reads=set()
 for directory in ('Runtime','Tests/Editor'):
  for path in (ROOT/'UnityProject/Assets/Game'/directory).glob('*.cs'):
   static_reads.update(re.findall(r'Resources\.Load<TextAsset>\("([^"\n]+)"\)',path.read_text()))
 unresolved=[]
 for name in sorted(static_reads):
  candidates=[ROOT/'UnityProject/Assets/Game/Resources'/(name+ext) for ext in ('.txt','.json')]
  candidates += [ROOT/'UnityProject/Assets/Game/Imported/Resources'/(name+ext) for ext in ('.txt','.json')]
  found=next((p for p in candidates if p.is_file()),None)
  if found:need(found.relative_to(ROOT).as_posix())
  else:unresolved.append(name);failures.append({'file':name,'type':'missing-statically-referenced-textasset'})
 for case in FORMAL_CASES:
  for checkpoint in ('tick0','tick25','continued-exact1','continued-exact2'):
   names=[f'.local-fixtures/gameplay-regression/{case}/{backend}/{checkpoint}.json' for backend in ('source','bundle')]
   paths=[need(n) for n in names]
   if all(paths) and sha(paths[0])!=sha(paths[1]):failures.append({'file':names[0],'type':'source-bundle-checkpoint-differs'})
 def staged(manifest_path,rows):
  records={name:row for name,row in rows};mapped={};originals={}
  for name,row in records.items():
   target=row.get('stagedPath',name)
   if name.endswith('.shader')and target==name:failures.append({'file':name,'type':'missing-safe-original-shader-mapping'});continue
   if target!=name and(not name.endswith('.shader')or target!=name+'.source.txt'):
    failures.append({'file':name,'type':'invalid-explicit-staged-source-path'});continue
   if target!=name and(ROOT/'UnityProject/Assets/Game/Imported/Legacy'/name).exists():failures.append({'file':name,'type':'unsafe-original-shader-extension'})
   mapped[target]=row;originals[target]=name
  check=verify_hashes(ROOT/'UnityProject/Assets/Game/Imported/Legacy',mapped)
  for n in check['missing']:failures.append({'file':originals[n],'type':'missing-staged-original'})
  for n in check['different']:failures.append({'file':originals[n],'type':'different-staged-original'})
  return {'manifest':manifest_path,'manifestSHA256':sha(ROOT/manifest_path),'files':len(records),'passed':check['passed']}
 staged_checks=[];construction={}
 town_path=ROOT/'UnityProject/Assets/Game/Imported/town-assets.json'
 catalog_path=ROOT/'.local-fixtures/runtime-catalog.json'
 if town_path.is_file() and catalog_path.is_file():
  town=json.loads(town_path.read_text());catalog=json.loads(catalog_path.read_text())
  staged_checks.append(staged(town_path.relative_to(ROOT).as_posix(),((r['legacyPath'],r) for r in town['files'])))
  buildings={row['key']:row for row in town['buildings']}
  bound_count=0
  for kind,source in catalog['deposits'].items():
   if not isinstance(source,dict) or 'buildingPrefab' not in source:continue
   row=buildings.get(kind,{})
   exterior=catalog['exteriors'][kind+'Bound']
   if row.get('boundInterior')!=source['buildingPrefab'] or (row.get('boundExterior')or{}).get('model')!=exterior['model']:
    failures.append({'file':kind,'type':'missing-or-different-bound-deposit-building-shell'})
   else:bound_count+=1
  expected={}
  for profile in catalog['construction'].values():
   for label in ('near','boundNear'):
    variant=profile.get('variants',{}).get(label)
    if variant:expected[variant['prefab']]=variant
  actual=town.get('construction',{})
  mismatch=[name for name,row in expected.items() if actual.get(name)!=row]
  if mismatch:failures.extend({'file':n,'type':'missing-or-different-near-construction-profile'} for n in mismatch)
  interactions=catalog.get('actorInteractions')
  if not isinstance(interactions,dict)or interactions.get('schema')!='original-dynamic-actor-contexts-1':failures.append({'file':'.local-fixtures/runtime-catalog.json','type':'missing-original-actor-interaction-contexts'})
  else:
   adopted={r['legacyPath']for r in town['files']}
   for row in interactions.get('contexts',[]):
    if row.get('file')and row['file']not in adopted:failures.append({'file':row['file'],'type':'missing-selected-dynamic-actor-animation'})
  construction={'activeNearOrBoundNearProfiles':len(expected),'preparedProfiles':len(actual),'mismatch':mismatch,
                'inactiveFarVariantsNotRequired':True,'boundDepositBuildingShells':bound_count,'nodeTransformMetadataPresent':bool(town.get('nodeTransforms'))}
  if not construction['nodeTransformMetadataPresent']:failures.append({'file':str(town_path.relative_to(ROOT)),'type':'missing-building-node-transform-metadata'})
  environment=catalog.get('environmentLOD');props={row['key']:row for row in town.get('props',[])}
  if not isinstance(environment,dict)or not environment:failures.append({'file':'.local-fixtures/runtime-catalog.json','type':'missing-original-environment-lod-precedence'})
  else:
   for kind,definition in environment.items():
    key='@far:'+kind;row=props.get(key);expected_materials=definition.get('materials')or[definition.get('material')]
    if not row or row.get('model')!=definition.get('model')or row.get('materials')!=expected_materials:failures.append({'file':key,'type':'missing-or-different-original-environment-far-prop'})
   construction['environmentFarProfiles']=len(environment)

 dep_path=ROOT/'UnityProject/Assets/Game/Imported/deposit-assets.json'
 if dep_path.is_file():
  dep=json.loads(dep_path.read_text());staged_checks.append(staged(dep_path.relative_to(ROOT).as_posix(),dep['files'].items()))
  original_data=ROOT/'.local-fixtures/deposit-recording-data.json';staged_data=ROOT/'UnityProject/Assets/Game/Resources/LegacyDepositsData.json'
  if not original_data.is_file() or sha(original_data)!=sha(staged_data):failures.append({'file':str(staged_data.relative_to(ROOT)),'type':'deposit-xml-data-differs'})
 # Selected production/room/mount/line/distant sources must be exact staged inputs.
 for stem in ('production-object','distant-actor','source-effects','night','money-house','meadow'):
  path=need('UnityProject/Assets/Game/Imported/'+stem+'-assets.json')
  if path:
   value=json.loads(path.read_text());staged_checks.append(staged(path.relative_to(ROOT).as_posix(),value['files'].items()))
   for row in value.get('unresolvedEngineResources',[]):failures.append({'file':row['path'],'type':'unresolved-required-original-engine-resource'})
   if stem=='distant-actor':
    from delivery_mesh_lod_audit import model as read_static_mdl
    bounds=value.get('meshLodBounds')
    if not isinstance(bounds,dict)or len(bounds)!=83:failures.append({'file':path.relative_to(ROOT).as_posix(),'type':'missing-complete-original-mesh-lod-bounds'})
    else:
     for name,expected in bounds.items():
      original=ROOT/'UnityProject/Assets/Game/Imported/Legacy'/name
      try:
       actual=read_static_mdl(original)
       if expected!=actual['bounds']or not any(len(g)>1 for g in actual['geometries']):failures.append({'file':name,'type':'different-original-mesh-lod-bounds'})
      except (AssertionError,OSError,ValueError,IndexError):failures.append({'file':name,'type':'invalid-original-mesh-lod-input'})

  original=need('.local-fixtures/'+stem+'-data.json')
  generated=need('UnityProject/Assets/Game/Resources/'+({'production-object':'LegacyProductionObjectsData.json','distant-actor':'LegacyDistantActorsData.json','source-effects':'LegacySourceEffectsData.json','night':'LegacyNightData.json','money-house':'LegacyMoneyHouseData.json','meadow':'LegacyMeadowData.json'}[stem]))
  if original and generated and sha(original)!=sha(generated):failures.append({'file':generated.relative_to(ROOT).as_posix(),'type':'stale-selected-resource-metadata'})
 mounted=need('UnityProject/Assets/Game/Imported/mounted-animations.json')
 if mounted:
  value=json.loads(mounted.read_text());staged_checks.append(staged(mounted.relative_to(ROOT).as_posix(),value['animations'].items()))
 for source,target in (('stables_lead_contact','LegacyStablesLeadContact'),('stables_lead_paths','LegacyStablesLeadPaths'),('stables_contact_context','LegacyStablesContactContext'),('delivery_presentation_binary','LegacyPresentationBinary'),('production_object_recording','LegacyProductionObjects'),('room_recording','LegacyRooms'),('mounted_recording','LegacyMounted'),('actor_line_recording','LegacyActorLines'),('distant_actor_recording','LegacyDistantActors'),('actor_readiness_recording','LegacyActorReadiness'),('source_effect_recording','LegacySourceEffects'),('original_pose_transition','LegacyPoseTransitions'),('night_model_recording','LegacyNightModels'),('night_quality_recording','LegacyNightQuality'),('night_recording','LegacyNight'),('money_house_recording','LegacyMoneyHouse'),('meadow_recording','LegacyMeadow')):
  source_path=need('Tools/'+source+'.lua');target_path=need('UnityProject/Assets/Game/Resources/'+target+'.lua.txt')
  if source_path and target_path:
   if source=='room_recording':
    swine_failures,swine_hashes=swine_room_contract(ROOT);failures.extend(swine_failures);required.update(swine_hashes)
   elif sha(source_path)!=sha(target_path):failures.append({'file':target_path.relative_to(ROOT).as_posix(),'type':'stale-render-recording-adapter'})
 adapter=ROOT/'Tools/deposit_recording.lua';bundle=ROOT/'UnityProject/Assets/Game/Resources/LegacyDeposits.lua.txt'
 if bundle.is_file() and sha(adapter)!=sha(bundle):failures.append({'file':str(bundle.relative_to(ROOT)),'type':'stale-deposit-adapter'})
 high_source=need('.local-fixtures/actor-readiness-data.json');high_stage=need('UnityProject/Assets/Game/Resources/LegacyActorReadinessData.json')
 if high_source and high_stage and sha(high_source)!=sha(high_stage):failures.append({'file':'LegacyActorReadinessData.json','type':'stale-selected-actor-readiness-metadata'})
 # The SDK primitive is a separately proven original engine input, not a missing
 # transfer-manifest asset or a synthesized cube. Validate archive + converter.
 try:
  from delivery_engine_builtin import prepare_box
  engine_box,engine_record=prepare_box()
  need(engine_record['sourceArchive']);need('ArtSource/EngineBuiltins/Urho3D-1.7.1/LICENSE');need('ArtSource/EngineBuiltins/provenance.json')
  actual=ROOT/'UnityProject/Assets/Game/Imported/Legacy/Models/Box.mdl'
  if not actual.is_file()or sha(actual)!=engine_record['sha256']:failures.append({'file':'Models/Box.mdl','type':'missing-or-different-adopted-engine-builtin'})
 except (AssertionError,OSError,ValueError,KeyError):failures.append({'file':'ArtSource/EngineBuiltins','type':'invalid-original-engine-builtin-archive'})
 # Compile every generated Lua bundle without executing it, using pinned Lua.
 bundles=[ROOT/'UnityProject/Assets/Game/Resources'/n for n in RESOURCE_NAMES if n.endswith('.lua.txt') and (ROOT/'UnityProject/Assets/Game/Resources'/n).is_file()]
 syntax=subprocess.run([str(ROOT.parent/'Toolchain/bin/lua'),'-e',"for p in io.lines()do assert(loadfile(p))end"],input='\n'.join(map(str,bundles))+'\n',text=True,capture_output=True)
 if syntax.returncode:failures.append({'file':'generated-lua-bundles','type':'syntax-check-failed'})
 report={'schema':'merchant-knights-delivery-ready-inputs-2','passed':not failures,'failures':failures,
         'editorToolInputReads':fixture_refs,'construction':construction,'stagedOriginalChecks':staged_checks,'requiredInputHashes':required,
         'staticTextAssetReads':sorted(static_reads),'unresolvedTextAssets':unresolved,'syntaxCheckedLuaBundles':len(bundles),
         'formalEditorCases':list(FORMAL_CASES),'unityGeneratorsStillRequired':list(UNITY_GENERATORS),
         'unityLaunched':False,'blenderLaunched':False,'scope':'All current non-Unity Editor test inputs. Unity-generated catalogs/prefabs and the Editor suite must run separately.'}
 (ROOT/'Docs/validation/delivery-ready-inputs.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps({'passed':not failures,'failures':failures,'construction':construction,'syntaxCheckedLuaBundles':len(bundles)},ensure_ascii=False))
 return 0 if not failures else 1
if __name__=='__main__':sys.exit(main())
