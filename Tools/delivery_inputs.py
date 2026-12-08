#!/usr/bin/env python3
"""The non-Unity preparation contract for every current Editor test input."""
from pathlib import Path
import re

ROOT=Path(__file__).resolve().parents[1]
NATIVE_PBR_INPUTS=('Tools/native_pbr_direct_lighting.cginc','Tools/check_native_pbr_direct.py','Tools/prepare_native_pbr_direct.py','Tools/check_native_pbr_contract.py')
EDITOR_TEST_SOURCE_INPUTS=('Tools/held_tool_visibility_fixture.lua',)

def editor_tool_inputs(root):
 # Literal project-relative Tool reads only; generated fixtures use the existing
 # preparation manifest. This deliberately does not guess dynamic filenames.
 refs={}
 for source in (root/'UnityProject/Assets/Game/Tests/Editor').glob('*.cs'):
  for name in re.findall(r'"(?:\.\./)*(Tools/[A-Za-z0-9_./-]+)"',source.read_text()):
   refs.setdefault(name,[]).append(source.relative_to(root).as_posix())
 return {name:sorted(set(paths))for name,paths in sorted(refs.items())}

FORMAL_CASES=('peace-normal','conquest-novice','conquest-normal','conquest-master','tutorial-novice','invasion-normal','invasion-master')
RESOURCE_NAMES=('LegacyAuthority.lua.txt','LegacyPresentation.lua.txt','LegacyGraphics.lua.txt',
 'LegacyFrontend.lua.txt','LegacyInterface.lua.txt','LegacyAttachments.lua.txt','LegacyProduction.lua.txt',
 'LegacySpatial.lua.txt','LegacyBuildingMotion.lua.txt','LegacyDeposits.lua.txt','LegacyDepositsData.json',
 'AuthorityProbeExpected.json','LegacyAuthorityDataHashes.json',
 'LegacyProductionObjects.lua.txt','LegacyProductionObjectsData.json','LegacyRooms.lua.txt','LegacyStablesLeadContact.lua.txt','LegacyStablesLeadPaths.lua.txt','LegacyStablesContactContext.lua.txt',
 'LegacyMounted.lua.txt','LegacyActorLines.lua.txt','LegacyDistantActors.lua.txt','LegacyDistantActorsData.json','LegacyActorReadiness.lua.txt','LegacyActorReadinessData.json','LegacySourceEffects.lua.txt','LegacySourceEffectsData.json','LegacyPoseTransitions.lua.txt','LegacyNightData.json','LegacyNightModels.lua.txt','LegacyNightQuality.lua.txt','LegacyNight.lua.txt','LegacyMoneyHouseData.json','LegacyMoneyHouse.lua.txt','LegacyMeadow.lua.txt','LegacyMeadowData.json','LegacyPresentationBinary.lua.txt')
ADAPTERS=('Tools/swine_worker_contact.lua','Tools/swine_worker_contact_factory.lua','Tools/swine_navigation_base.lua','Tools/swine_navigation_factory.lua','Tools/swine_cooperative_data.lua','Tools/stables_lead_contact.lua','Tools/stables_lead_paths.lua','Tools/stables_contact_context.lua','Tools/swine_navigation_data.lua','Tools/swine_navigation.lua','Tools/swine_contact.lua','Tools/delivery_presentation_binary.lua','Tools/attachment_recording_prefix.lua','Tools/presentation_adapter.lua','Tools/production_adapter.lua','Tools/quarry_collection_clearance.lua',
 'Tools/spatial_math.lua','Tools/interface_adapter.lua','Tools/frontend_adapter.lua','Tools/graphics_recording.lua','Tools/deposit_recording.lua','Tools/production_object_recording.lua','Tools/room_recording.lua',
 'Tools/mounted_recording.lua','Tools/actor_line_recording.lua','Tools/distant_actor_recording.lua','Tools/actor_readiness_recording.lua','Tools/source_effect_recording.lua','Tools/original_pose_transition.lua','Tools/night_model_recording.lua','Tools/night_quality_recording.lua','Tools/night_recording.lua','Tools/money_house_recording.lua','Tools/meadow_recording.lua','Tools/gameplay_probe.lua','Tools/gameplay_mobile_road_deferral.lua','Tools/check_mobile_road_deferral.lua','Tools/save_oracle.lua')
UNITY_GENERATORS=('MerchantKnights.Editor.PrepareTownCatalog.Run','MerchantKnights.Editor.PrepareOriginalUi.Run',
 'MerchantKnights.Editor.PrepareDepositCatalog.Run','MerchantKnights.Editor.PrepareProductionObjectCatalog.Run',
 'MerchantKnights.Editor.PrepareMountedCatalog.Run','MerchantKnights.Editor.PrepareDistantActorCatalog.Run',
 'MerchantKnights.Editor.UrhoXmlAssets.PrepareCalibration','MerchantKnights.Editor.PrepareLegacyVisualPostProcess.Run','MerchantKnights.Editor.PrepareMeadowCatalog.Run')

def commands(python,lua,legacy,adapter):
 return [
 [python,'Tools/prepare_baseline.py'],[python,'Tools/prepare_native_authority.py'],
 [python,'Tools/prepare_asset_probes.py'],[python,'Tools/prepare_calibration.py'],
 [python,'Tools/prepare_visual_calibration.py'],
 [str(lua),'Tools/export_legacy_catalog.lua',str(legacy),str(adapter),'.local-fixtures/runtime-catalog.json'],
 [python,'Tools/audit_runtime_catalog.py'],[python,'Tools/prepare_town_assets.py'],
 [python,'Tools/prepare_ui_assets.py'],[python,'Tools/prepare_review_save.py'],
 [python,'Tools/convert_road_shader.py'],[str(lua),'Tools/prepare_geometry_oracle.lua'],
 [str(lua),'Tools/prepare_restore_oracle.lua'],[str(lua),'Tools/prepare_walk_probes.lua'],
 [python,'Tools/prepare_deposit_recording.py','--stage'],[str(lua),'Tools/check_deposit_recording.lua'],
 [python,'Tools/prepare_production_object_assets.py','--stage'],[python,'Tools/prepare_mounted_assets.py','--stage'],
 [python,'Tools/prepare_distant_actor_assets.py','--stage'],[python,'Tools/prepare_actor_readiness_assets.py','--stage'],
 [python,'Tools/prepare_source_effect_assets.py','--stage'],[python,'Tools/prepare_pose_transition_assets.py','--stage'],[python,'Tools/prepare_night_assets.py','--stage'],[python,'Tools/prepare_money_house_assets.py','--stage'],[python,'Tools/prepare_meadow_assets.py','--stage'],
 [python,'Tools/delivery_prepare_visual_pipeline.py'],[python,'Tools/delivery_prepare_visual_ibl.py','--download','--stage-shaders'],[python,'Tools/check_native_pbr_direct.py'],[python,'Tools/check_native_pbr_contract.py'],
 [str(lua),'Tools/check_production_object_recording.lua'],[str(lua),'Tools/check_room_recording.lua'],[str(lua),'Tools/check_swine_contact.lua'],
 [str(lua),'Tools/check_mounted_recording.lua'],[str(lua),'Tools/check_actor_line_recording.lua'],
 [str(lua),'Tools/check_distant_actor_recording.lua'],[str(lua),'Tools/check_actor_readiness_recording.lua'],
 [str(lua),'Tools/check_actor_readiness_live.lua'],[str(lua),'Tools/check_source_effect_recording.lua'],
 [str(lua),'Tools/check_original_pose_transition.lua'],[str(lua),'Tools/check_night_recording.lua'],[str(lua),'Tools/check_money_house_recording.lua'],[str(lua),'Tools/check_meadow_recording.lua'],[str(lua),'Tools/check_meadow_shore_night.lua'],
 [python,'Tools/gameplay_regression.py','--cases',*FORMAL_CASES,'--report','delivery-gameplay-preparation.json'],
 ]

def required_scripts():
 return sorted(set(ADAPTERS)|set(NATIVE_PBR_INPUTS)|set(EDITOR_TEST_SOURCE_INPUTS)|{'Tools/delivery_swine_contract_smoke.py','Tools/stables_contact_bundle.py','Tools/stables_contact_manifest.json','Tools/prepare_stables_lead_paths.py','Tools/delivery_stables_contract_smoke.py','ArtSource/Maintained/DerivedEditable/maintenance-tools/original/native_rig.py','Tools/prepare_swine_cooperative.py','Tools/gameplay_swine_worker_hull.py','Tools/gameplay_swine_worker_patch_hull.py','Tools/gameplay_swine_worker_graph.py','Tools/gameplay_swine_worker_contact_plan.py','ArtSource/Maintained/DerivedEditable/maintenance-tools/native_editable_binary.py','Tools/swine_navigation_original_data.lua','Tools/gameplay_swine_navigation_factory.lua','Tools/gameplay_swine_curved_edges.py','Tools/gameplay_swine_convex.py','Tools/gameplay_swine_static_convex.py','Tools/gameplay_swine_local_refine.py','Tools/gameplay_swine_local_plan.py','Tools/gameplay_swine_gjk.cpp','Docs/validation/gameplay-swine-floor-classification.json','Tools/prepare_swine_navigation.py','Tools/delivery_swine_geometry.py','Tools/swine_navigation_manifest.json','Tools/swine_room_bundle.py','Tools/check_swine_contact.lua','Tools/delivery_float32_native.h','Tools/delivery_actor_contexts.lua','Tools/extract_actor_attachments.py','Tools/delivery_frozen_inputs.py','Tools/gameplay_combat_camp_compatibility.lua','Tools/delivery_prepare.py','Tools/delivery_audit.py','Tools/delivery_inputs.py','Tools/delivery_snapshot.py','Tools/delivery_verify_prepared.py','Tools/delivery_mesh_lod_audit.py','Tools/delivery_mesh_lod_math.cs','Tools/delivery_mesh_lod_catalog.cs','Tools/delivery_mesh_lod_view.cs','Tools/delivery_mesh_lod_editor.cs','Tools/delivery_mesh_lod_tests.cs','Tools/delivery_mesh_lod_stage.py','Tools/delivery_mesh_lod_cpu_compile.py','Tools/delivery_engine_builtin.py','Tools/delivery_render_pak_extract.mjs','Tools/delivery_visual_postprocess.cs','Tools/delivery_visual_postprocess.shader','Tools/delivery_visual_postprocess_editor.cs','Tools/delivery_visual_ibl_importer.cs','Tools/delivery_visual_ibl_hook.cginc','Tools/delivery_visual_ibl_binding.cs','Tools/night_engine_preset.mjs','Tools/export_night_variant.lua','Tools/delivery_meadow_catalog.cs','Tools/delivery_meadow_view.cs','Tools/delivery_meadow_editor.cs','Tools/delivery_meadow_tufts.shader','Tools/delivery_meadow_plants.shader','Tools/delivery_meadow_tests.cs'}|{c[1] for c in commands('python','lua','legacy','adapter')})

def editor_tool_input_status(root,tracked):
 refs=editor_tool_inputs(root);names=set(EDITOR_TEST_SOURCE_INPUTS)|set(refs)
 return {'references':refs,'missing':[n for n in sorted(names)if not (root/n).is_file()],
         'notTracked':[n for n in sorted(names)if n not in tracked],
         'undeclared':[n for n in sorted(names)if n not in required_scripts()]}

def ignored_probes():
 return ['LegacyPrivate/probe','.env','Captures/probe','.local-fixtures/probe','.local-evidence/probe',
         'UnityProject/Assets/Game/Imported/probe','UnityProject/Assets/Game/Calibration/probe']+[
          'UnityProject/Assets/Game/Resources/'+name for name in RESOURCE_NAMES]
