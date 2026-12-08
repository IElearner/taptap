#!/usr/bin/env python3
"""Fast non-Unity contract failure tests in a disposable prepared-input view.
All real Assets are read-only inputs. Only the temporary view is mutated.
"""
import contextlib,io,json,shutil,tempfile
from pathlib import Path
import delivery_verify_prepared as verifier
import delivery_engine_builtin as builtin
from delivery_audit import ROOT,sha
from delivery_inputs import RESOURCE_NAMES
actual=ROOT;checks=[]
with tempfile.TemporaryDirectory(prefix='delivery-contract-smoke-',dir=actual/'.local-evidence')as temp:
 parent=Path(temp);root=parent/'Game';root.mkdir();(parent/'Toolchain').symlink_to(actual.parent/'Toolchain',target_is_directory=True)
 # Read-only source view follows the same sibling layout as clean prepare.
 (parent/'LegacyPrivate').symlink_to(actual.parent/'LegacyPrivate',target_is_directory=True)
 (root/'Tools').symlink_to(actual/'Tools',target_is_directory=True);(root/'ArtSource').symlink_to(actual/'ArtSource',target_is_directory=True);(root/'Docs/validation').mkdir(parents=True)
 for name in json.loads((actual/'Tools/swine_navigation_manifest.json').read_text()).get('rebuildInputSHA256',{}):
  if name.startswith('Docs/'):
   destination=root/name;destination.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(actual/name,destination)
 fixture=root/'.local-fixtures';fixture.mkdir()
 for child in(actual/'.local-fixtures').iterdir():
  dest=fixture/child.name
  if child.name=='runtime-catalog.json':shutil.copyfile(child,dest)
  elif child.name!='engine-builtins':dest.symlink_to(child,target_is_directory=child.is_dir())
 game=root/'UnityProject/Assets/Game';game.mkdir(parents=True)
 for name in('Tests','Calibration','Plugins','Core'):
  (game/name).symlink_to(actual/'UnityProject/Assets/Game'/name,target_is_directory=True)
 shutil.copytree(actual/'UnityProject/Assets/Game/Runtime',game/'Runtime')
 for source,target in [('delivery_visual_ibl_hook.cginc','LegacyVisualIbl.cginc'),('native_pbr_direct_lighting.cginc','LegacyNativePbrDirect.cginc')]:shutil.copyfile(actual/'Tools'/source,game/'Runtime'/target)
 resources=game/'Resources';resources.mkdir()
 for child in(actual/'UnityProject/Assets/Game/Resources').iterdir():(resources/child.name).symlink_to(child,target_is_directory=child.is_dir())
 # Simulate the next authorized generator stage without touching the frozen
 # current Assets. This deliberately makes source-bundle parity part of baseline.
 adapters={'LegacyStablesLeadContact':'stables_lead_contact','LegacyStablesLeadPaths':'stables_lead_paths','LegacyStablesContactContext':'stables_contact_context','LegacyPresentationBinary':'delivery_presentation_binary','LegacyProductionObjects':'production_object_recording','LegacyDistantActors':'distant_actor_recording','LegacyActorReadiness':'actor_readiness_recording','LegacyRooms':'room_recording','LegacyMounted':'mounted_recording','LegacyActorLines':'actor_line_recording','LegacySourceEffects':'source_effect_recording','LegacyPoseTransitions':'original_pose_transition','LegacyNightModels':'night_model_recording','LegacyNightQuality':'night_quality_recording','LegacyNight':'night_recording','LegacyMoneyHouse':'money_house_recording','LegacyMeadow':'meadow_recording','LegacyGraphics':'graphics_recording','LegacyPresentation':'presentation_adapter'}
 for resource,source in adapters.items():
  dest=resources/(resource+'.lua.txt')
  if dest.is_symlink():dest.unlink()
  if source=='room_recording':
   from swine_room_bundle import compose
   dest.write_text(compose(root))
  else:shutil.copyfile(actual/'Tools'/(source+'.lua'),dest)
 imported=game/'Imported';imported.mkdir()
 for child in(actual/'UnityProject/Assets/Game/Imported').iterdir():
  dest=imported/child.name
  if child.name=='distant-actor-assets.json':shutil.copyfile(actual/'.local-fixtures/distant-actor-assets.json',dest)
  elif child.name in('town-assets.json','source-effects-assets.json','night-assets.json','meadow-assets.json'):shutil.copyfile(child,dest)
  else:dest.symlink_to(child,target_is_directory=child.is_dir())
 verifier.ROOT=root;builtin.ROOT=root;builtin.BASE=root/'ArtSource/EngineBuiltins/Urho3D-1.7.1'
 def run(label,expected_type=None):
  with contextlib.redirect_stdout(io.StringIO()):status=verifier.main()
  result=json.loads((root/'Docs/validation/delivery-ready-inputs.json').read_text())
  passed=(status==0)if expected_type is None else(status!=0 and any(r['type']==expected_type for r in result['failures']))
  assert passed,(label,result['failures']);checks.append({'case':label,'passed':True,'failureTypes':sorted({r['type']for r in result['failures']})})
 run('baseline-with-next-generated-adapters')
 direct=game/'Runtime/LegacyNativePbrDirect.cginc';raw=direct.read_bytes();direct.unlink();run('missing-native-pbr-direct-include','missing-native-pbr-direct-shader');direct.write_bytes(raw)
 direct.write_bytes(raw+b'\n//tampered\n');run('different-native-pbr-direct-include','stale-native-pbr-direct-shader');direct.write_bytes(raw)
 hook=game/'Runtime/LegacyVisualIbl.cginc';raw=hook.read_bytes();hook.write_text('old standard direct BRDF\n');run('stale-native-pbr-hook','stale-native-pbr-direct-shader');hook.write_bytes(raw)
 pose=resources/'LegacyPoseTransitions.lua.txt';raw=pose.read_bytes();pose.unlink();run('missing-original-pose-transition-resource','missing-or-empty');pose.write_bytes(raw)
 effect=imported/'source-effects-assets.json';raw=effect.read_text();data=json.loads(raw);next(iter(data['files'].values()))['sha256']='0'*64;effect.write_text(json.dumps(data));run('tampered-source-effect-manifest','different-staged-original');effect.write_text(raw)
 catalog=fixture/'runtime-catalog.json';raw=catalog.read_text();data=json.loads(raw);next(iter(data['environmentLOD'].values()))['model']='missing-source-model.mdl';catalog.write_text(json.dumps(data));run('different-original-environment-far-profile','missing-or-different-original-environment-far-prop');catalog.write_text(raw)
 night=resources/'LegacyNightQuality.lua.txt';raw=night.read_bytes();night.unlink();run('missing-night-quality-resource','missing-or-empty');night.write_bytes(raw)
 money=resources/'LegacyMoneyHouse.lua.txt';raw=money.read_bytes();money.write_bytes(raw+b'\n-- tampered\n');run('tampered-money-house-adapter','stale-render-recording-adapter');money.write_bytes(raw)
 manifest=imported/'night-assets.json';raw=manifest.read_text();data=json.loads(raw);row=next(v for k,v in data['files'].items()if k.endswith('.shader'));row['stagedPath']='unexpected.shader.source.txt';manifest.write_text(json.dumps(data));run('invalid-original-shader-safe-path','invalid-explicit-staged-source-path');manifest.write_text(raw)
 data=json.loads(raw);row=next(v for k,v in data['files'].items()if k.endswith('.shader'));row.pop('stagedPath');manifest.write_text(json.dumps(data));run('missing-original-shader-safe-path','missing-safe-original-shader-mapping');manifest.write_text(raw)
 lod=imported/'distant-actor-assets.json';raw=lod.read_text();data=json.loads(raw);data.pop('meshLodBounds');lod.write_text(json.dumps(data));run('missing-original-mesh-lod-bounds','missing-complete-original-mesh-lod-bounds');lod.write_text(raw)
 data=json.loads(raw);next(iter(data['meshLodBounds'].values()))[0]+=1;lod.write_text(json.dumps(data));run('tampered-original-mesh-lod-bounds','different-original-mesh-lod-bounds');lod.write_text(raw)
 run('restored-baseline')
report={'schema':'delivery-current-contract-smoke-1','checks':checks,'realAssetsModified':False,'unityLaunched':False,'gpuLaunched':False,'baselineScope':'disposable prepared-input view; latest Lua adapters and regenerated distant LOD manifest copied only into view; current frozen Assets were not staged','passed':True}
(actual/'Docs/validation/delivery-current-contract-smoke.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
