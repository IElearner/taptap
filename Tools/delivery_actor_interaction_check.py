#!/usr/bin/env python3
"""Validate original dynamic actor contexts against a no-Assets plan and freeze."""
import hashlib,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 catalog=json.loads((ROOT/'.local-fixtures/runtime-catalog.json').read_text());info=catalog['actorInteractions']
 preview=json.loads((ROOT/'.local-fixtures/town-assets.interaction-preview.json').read_text());old=json.loads((ROOT/'UnityProject/Assets/Game/Imported/town-assets.json').read_text())
 files={r['legacyPath']:r for r in preview['files']};oldfiles={r['legacyPath']:r for r in old['files']};extra=sorted(set(files)-set(oldfiles))
 freeze=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files'];refs={}
 for context in info['contexts']:
  path=context.get('file')
  if path:
   assert path in files,'Selected original context missing '+path
   refs.setdefault(path,[]).append({k:context[k]for k in ['building','context','mode','recipe','ware','group','index']if k in context})
 for path in extra:assert files[path]['sha256']==freeze['LegacyPublish/assets/'+path]['sha256']==sha(ROOT.parent/'LegacyPrivate/LegacyPublish/assets'/path)
 target='production-motion-amplitude-v1/htSawmill/full-v6/bench_wtTimber_placeMaterial_1.ani';assert target in files and len(refs[target])>=2
 distant=json.loads((ROOT/'.local-fixtures/distant-actor-assets.json').read_text());oldfar=json.loads((ROOT/'UnityProject/Assets/Game/Imported/distant-actor-assets.json').read_text());newfar=sorted(set(distant['files'])-set(oldfar['files']))
 near=json.loads((ROOT/'.local-fixtures/actor-readiness-data.json').read_text());assert all(p in near['animations']for p in extra),'Near ReadyPose metadata must include all new dynamic ANI'
 report=dict(schema='original-dynamic-actor-adoption-2',passed=True,sourceCallChain=['NativeInterior.queue -> addBench -> ProductionMotion.Bench using InteractionBank','Scene.pose transferSlot and collectOutput->take','Skinned.InteractionDefinition switches Sawmill bank/rig for source handoff/carry','Original returned active definitions; no historical file glob'],buildingsEvaluated=len({r['building']for r in info['contexts']}),contexts=len(info['contexts']),dynamicDefinitions=[dict(key=r['key'],building=r['buildingKind'],model=r['definition']['model'],clips=len(r['definition']['clips']),selectionPose=r['selectionPose'])for r in info['definitions']],newAnimations=[dict(path=p,sha256=files[p]['sha256'],bytes=files[p]['bytes'],exactSelectionContexts=refs.get(p,[]),selectionProof='Original active returned definition'if p not in refs else'Original selector on current binding')for p in extra],newFileCount=len(extra),newBytes=sum(files[p]['bytes']for p in extra),allNewFilesAreAni=all(p.endswith('.ani')for p in extra),oldAdoptedFiles=len(oldfiles),newAdoptedFiles=len(files),newDistantFiles=len(newfar),newDistantBytes=sum(distant['files'][p]['bytes']for p in newfar),nearReadyIncludesAllDynamicAnimations=True,sourceSHA256={p:sha(ROOT/p)for p in ['Tools/export_legacy_catalog.lua','Tools/delivery_actor_contexts.lua','Tools/prepare_town_assets.py','Tools/prepare_distant_actor_assets.py','Tools/distant_actor_recording.lua','Tools/prepare_production_object_assets.py','Tools/prepare_actor_readiness_assets.py']},manifestPreview='.local-fixtures/town-assets.interaction-preview.json',AssetsWritten=False,UnityLaunched=False,GPU=False,scope='Current selected dynamic definitions and bindings only; root must stage/import/render, original snapshot reachability and rendered acceptance distinct')
 (ROOT/'Docs/validation/delivery-actor-interaction-adoption.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print(json.dumps({k:report[k]for k in ['contexts','newFileCount','newBytes','newDistantFiles','newDistantBytes','nearReadyIncludesAllDynamicAnimations']}))
if __name__=='__main__':main()
