#!/usr/bin/env python3
"""Complete current catalog mapping with per-file gaps, not invented art sources."""
import ast
import hashlib
import json
import shutil
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1];ASSETS=ROOT.parent/'LegacyPrivate/LegacyPublish/assets';BACKUP=ROOT.parent/'LegacyPrivate/BackupBundle';SOURCE=BACKUP/'LegacySource';H=ROOT.parent/'Handoff'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):return json.loads(p.read_text())
def walk(x,path=''):
 yield path,x
 if isinstance(x,dict):
  for k,v in x.items():
   if k not in ('frames','phases'):yield from walk(v,path+'/'+str(k))
 elif isinstance(x,list):
  for k,v in enumerate(x):yield from walk(v,path+'/'+str(k))
def main():
 catalog=read(ROOT/'.local-fixtures/runtime-catalog.json');transfer=read(BACKUP/'TRANSFER_MANIFEST.json')['files'];hashes=defaultdict(list)
 for name,row in transfer.items():hashes[row['sha256']].append(name)
 packages=[];links=defaultdict(list);roof_sources=[]
 derived_folder=ROOT/'ArtSource/Maintained/DerivedEditable';derived_manifest=read(derived_folder/'MAINTENANCE_MANIFEST.json');derived_specs=read(derived_folder/'SPECS.json');derived_by_model={s['model']:{'package':'ArtSource/Maintained/DerivedEditable','spec':s['id'],'origin':'derived-editable directly from original Urho; not recovered original authoring source','scope':s['kind'],'nativeRoundtripVerified':True}for s in derived_specs.values()}
 bulk_folder=ROOT/'ArtSource/Maintained/BulkDerived';bulk_manifest=read(bulk_folder/'MAINTENANCE_MANIFEST.json')if(bulk_folder/'MAINTENANCE_MANIFEST.json').is_file()else None;bulk_bindings=read(bulk_folder/'BINDINGS.json')if bulk_manifest else{};bulk_specs=read(bulk_folder/'SPECS.json')if bulk_manifest else{}
 if bulk_manifest:
  assert not bulk_manifest['validationPending']and all(sha(bulk_folder/r['target'])==r['sha256']for r in bulk_manifest['files'])
  derived_by_model.update({s['model']:{'package':'ArtSource/Maintained/BulkDerived','spec':s['id'],'origin':bulk_manifest['origin'],'scope':s['kind'],'nativeRoundtripVerified':True,'originalAuthoringSourceRecovered':False}for s in bulk_specs.values()if s['kind']!='complete-original-prefab-assembly'})
 for rel in ['ArtSource/Maintained','ArtSource/Maintained/Production','ArtSource/Maintained/ActiveProduction']:
  folder=ROOT/rel;m=read(folder/'MAINTENANCE_MANIFEST.json');assert all(sha(folder/r['target'])==r['sha256']for r in m['files'])
  packages.append({'path':rel,'manifestSHA256':sha(folder/'MAINTENANCE_MANIFEST.json'),'sourceCount':len(m['sources']),'wholeGameComplete':False})
  profiles=read(folder/'export-profiles.json')
  for source in m['sources']:
   name=source['source'];row={'package':rel,'source':name,'sourceSHA256':source['sha256'],'category':source['category']}
   if name in profiles:
    p=profiles[name];file=p['animation'][len('LegacySource/assets/'):];assert sha(ASSETS/file)==p['animationSHA256'];links[file].append(dict(row,relation='original adopted export profile',numericProofScope='See package conversion evidence; profile relation alone does not prove re-export'))
   for c in source.get('clips',[]):
    assert sha(ASSETS/c['file'])==c['sha256'];links[c['file']].append(dict(row,relation='original writer partition/native-key verified source; exact scope in package manifest'))
   if source['category']=='roof-authoring':roof_sources.append(row)
 def file(name):
  p=ASSETS/name;return {'file':name,'available':p.is_file(),'sha256':sha(p)if p.is_file()else None}
 def animations(value):
  found=defaultdict(list)
  for pointer,v in walk(value):
   if isinstance(v,str)and v.endswith('.ani')and(ASSETS/v).is_file():found[v].append(pointer)
  return [dict(file(name),catalogPointers=ptrs,maintainedSourceRelations=links.get(name,[]),editableSourceMapped=bool(links.get(name)))for name,ptrs in sorted(found.items())]
 def actor(role,d):
  source_hash=d.get('sourceSHA256');upstream=hashes.get(source_hash,[])
  return {'role':role,'model':file(d['model']),'catalogUpstreamSourceSHA256':source_hash,'upstreamHashMatchedOriginalFiles':upstream,
   'upstreamSourceComplete':bool(upstream),'upstreamGap':None if upstream else 'Original input identified by catalog sourceSHA256 is absent from supplied TRANSFER files; input file type/path not inferred from runtime MDL.',
   'animations':animations(d),'baseMeshEditableReexportVerified':bool(derived_by_model.get(d['model'])),'baseMeshReexportOrigin':'derived original Urho fallback'if d['model']in derived_by_model else None,'derivedEditableMaintenance':derived_by_model.get(d['model']),
   'originalPipeline':'Retained original author scripts explicitly read deployed MDL using native_rig.Model; editable downstream action scenes are classified separately. No Unity mesh is treated as original authoring input.'}
 actors=[actor(role,d)for role,d in sorted(catalog['actors']['mobile'].items())]
 bindings=[]
 for kind,d in sorted(catalog['actors']['byBuilding'].items()):
  bindings.append({'building':kind,**actor(d.get('role')or d.get('simulationRole'),d),'mobileDefinitionModelDiffers':d['model']!=catalog['actors']['mobile'].get(d.get('role'),{}).get('model')})
 buildings=[]
 for kind,variants in sorted(catalog['resolvedBuildings'].items()):
  prefabs=sorted({v['prefab']for v in variants});roofs=[r for r in roof_sources if '/'+kind+'.blend' in r['source']]
  parts=sorted({a.get('value').split(';',1)[1]for p in prefabs for a in ET.parse(ASSETS/p).getroot().iter('attribute')if a.get('name')=='Model'and a.get('value','').startswith('Model;')})
  precise_missing=[r for r in read(ROOT/'ArtSource/Maintained/MAINTENANCE_MANIFEST.json')['missingSources']if kind+'.blend'in r['source']]
  buildings.append({'building':kind,'actualResolvedPrefabs':[file(p)for p in prefabs],'variants':variants,'maintainedRoofSources':roofs,'roofIsNotBaseArchitecture':True,'derivedEditableParts':[derived_by_model[p]for p in parts if p in derived_by_model],'allBuildingPartsDerived':all(p in derived_by_model for p in parts),
   'completePrefabDerivedMaintenance':[{'package':'ArtSource/Maintained/BulkDerived',**row,'originalAuthoringSourceRecovered':False,'nodeHierarchyTransformsComponentsPreserved':True}for row in bulk_bindings.get('buildings',{}).get(kind,[])],
   'baseArchitectureEditableSourceComplete':False,'missingExplicitSourceFields':[r['source']for r in precise_missing],
   'recordInputNamedByOriginalExteriorWriter':'art-source/scheme1-3d-v5/architecture/records/'+kind+'.json',
   'recordInputAvailable':(SOURCE/'art-source/scheme1-3d-v5/architecture/records'/(kind+'.json')).is_file(),
   'gap':'Original base architecture editable scene/input not proven by supplied source list. Building exteriors writer batches existing MDL/XML and requires original architecture records; imported Unity mesh and roof-only source are not substituted.'})
 banks=[]
 for kind,b in sorted(catalog['production'].items()):
  rows=[]
  for name,c in sorted(b['clips'].items()):rows.append(dict(file(c['file']),clip=name,maintainedSources=links.get(c['file'],[]),editableSourceMapped=bool(links.get(c['file']))))
  banks.append({'building':kind,'clips':rows,'allSelectedClipsSourceMapped':all(r['editableSourceMapped']for r in rows),'unmappedClipCount':sum(not r['editableSourceMapped']for r in rows)})
 extra=[]
 for key in ['construction','deposits','environmentLOD','equipment','exteriors','props','roofs','stations']:
  refs=sorted({v for _,v in walk(catalog[key])if isinstance(v,str)and v.endswith(('.mdl','.xml','.ani','.png','.jpg','.dds','.blend'))})
  extra.append({'catalogGroup':key,'actualReferencedResources':refs,'sourceComplete':False,'status':'Adopted references enumerated; no blanket editable-source coverage inferred.'})
 script_paths=['scripts/pipeline/building_exterior_lod.py','scripts/pipeline/cast_body_motion.py','scripts/pipeline/cast_overview_motion.py','scripts/pipeline/cast_posed_lod.py'];scripts=[]
 dest=ROOT/'ArtSource/Maintained/AdoptionMap';dest.mkdir(parents=True,exist_ok=True);files=[]
 for name in script_paths:
  p=SOURCE/name;expected=transfer['LegacySource/'+name]['sha256'];assert sha(p)==expected;imports=[]
  for node in ast.walk(ast.parse(p.read_text())):
   if isinstance(node,ast.ImportFrom)and node.module:imports.append(node.module)
   if isinstance(node,ast.Import):imports.extend(n.name for n in node.names)
  unresolved=[]
  for module in imports:
   if module.startswith(('tripo_','scheme1_')):
    target=module.replace('.','/')+'.py';found=[x for x in (SOURCE/'scripts/pipeline'/target,H/'reference/authoring-support/scripts/pipeline'/target)if x.is_file()]
    if not found:unresolved.append(target)
  out=dest/'OriginalSupport'/name;out.parent.mkdir(parents=True,exist_ok=True)
  if out.exists():assert sha(out)==expected
  else:shutil.copyfile(p,out)
  scripts.append({'original':'LegacySource/'+name,'sha256':expected,'retainedAs':out.relative_to(ROOT).as_posix(),'unresolvedOriginalLocalImports':unresolved,'executed':False})
  files.append({'target':out.relative_to(dest).as_posix(),'sha256':expected,'bytes':out.stat().st_size,'kind':'verified original pipeline source; not generated substitute'})
 summary={'mobileActors':len(actors),'buildingActorBindings':len(bindings),'resolvedBuildingKinds':len(buildings),'productionBanks':len(banks),'productionClipEntries':sum(len(b['clips'])for b in banks),'productionClipEntriesSourceMapped':sum(sum(c['editableSourceMapped']for c in b['clips'])for b in banks),'productionBanksAllSelectedClipsMapped':[b['building']for b in banks if b['allSelectedClipsSourceMapped']],'mobileUpstreamHashOriginalAbsent':sum(not a['upstreamHashMatchedOriginalFiles']for a in actors),'baseArchitectureSourceUnproven':len(buildings),'maintainedIndependentSources':sum(p['sourceCount']for p in packages)}
 summary.update(derivedEditableRepresentativeModels=len(derived_specs),derivedEditableOriginalUrhoNotUnity=True)
 if bulk_manifest:summary.update(bulkDerived=bulk_manifest['summary'],mobileBaseMeshesDerivedVerified=sum(a['baseMeshEditableReexportVerified']for a in actors),buildingActorBaseMeshesDerivedVerified=sum(a['baseMeshEditableReexportVerified']for a in bindings),completeBuildingPrefabsDerivedVerified=sum(bool(b['completePrefabDerivedMaintenance'])for b in buildings))
 report={'schema':'merchant-knights-current-adopted-source-map-1','catalogSHA256':sha(ROOT/'.local-fixtures/runtime-catalog.json'),'sourcePolicy':'Every adopted catalog entry has an explicit mapped/unknown state. Original sources and explicitly derived-editable original-Urho conversions are separate. No Unity mesh, historical same-name draft or reconstructed art is counted as recovered original source.','packages':packages,'derivedEditable':{'package':'ArtSource/Maintained/DerivedEditable','manifestSHA256':sha(derived_folder/'MAINTENANCE_MANIFEST.json'),'origin':derived_manifest['origin'],'originalAuthoringSourcesRecovered':False,'representativeModels':derived_specs},'mobileActors':actors,'buildingActorBindings':bindings,'buildings':buildings,'productionBanks':banks,'otherAdoptedGroups':extra,'originalPipelineSupport':scripts,'summary':summary,'wholeGameAuthoringMaintenanceComplete':False,'runtimeChanged':False,'gpuLaunched':False}
 if bulk_manifest:report['bulkDerivedEditable']={'package':'ArtSource/Maintained/BulkDerived','manifestSHA256':sha(bulk_folder/'MAINTENANCE_MANIFEST.json'),'origin':bulk_manifest['origin'],'summary':bulk_manifest['summary'],'wholeGameAuthoringSourceRecovered':False}
 for p in [dest/'CURRENT_SOURCE_MAP.json',ROOT/'Docs/validation/current-adopted-source-map.json']:p.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
 p=dest/'CURRENT_SOURCE_MAP.json';files.append({'target':p.name,'sha256':sha(p),'bytes':p.stat().st_size,'kind':'current adopted-to-original-source mapping and explicit gaps'})
 (dest/'MAINTENANCE_MANIFEST.json').write_text(json.dumps({'schema':'merchant-knights-source-map-support-1','files':files,'sources':[],'wholeGameComplete':False,'note':'Mapping and four verified original pipeline scripts only; no new editable scenes claimed'},indent=2)+'\n');print(json.dumps(summary))
if __name__=='__main__':main()
