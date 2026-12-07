#!/usr/bin/env python3
"""Read-only adopted-art provenance audit. No Blender, asset conversion or uploads."""
import ast
import collections
import json
from pathlib import Path, PurePosixPath
import re
from datetime import datetime, timezone
from delivery_audit import ROOT, sha

SOURCE = ROOT.parent/'LegacyPrivate/BackupBundle/LegacySource'
ASSETS = ROOT.parent/'LegacyPrivate/LegacyPublish/assets'
TRANSFER = ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json'
OUT = ROOT/'Docs/validation/delivery-art-selection.json'


def walk(value, pointer=''):
    yield pointer, value
    if isinstance(value, dict):
        for key, child in value.items():
            yield from walk(child, pointer+'/'+str(key).replace('~','~0').replace('/','~1'))
    elif isinstance(value, list):
        for index, child in enumerate(value):
            yield from walk(child,pointer+'/'+str(index))


def safe(value):
    p=PurePosixPath(value)
    return not p.is_absolute() and '..' not in p.parts and '\\' not in value


def source_status(name, inventory):
    p=SOURCE/name; record=inventory.get('LegacySource/'+name)
    return {'path':name,'available':p.is_file(),'inventoried':bool(record),
            'sha256':sha(p) if p.is_file() else None,
            'hashMatches':bool(record and p.is_file() and sha(p)==record['sha256'])}


def script_info(path, py_paths):
    relative=path.relative_to(SOURCE).as_posix(); text=path.read_text(errors='replace')
    imports, unresolved, environment, operations=[], [], [], []
    try: tree=ast.parse(text)
    except SyntaxError:
        return dict(path=relative,sha256=sha(path),parseError=True)
    for node in ast.walk(tree):
        if isinstance(node,(ast.Import,ast.ImportFrom)):
            modules=[x.name for x in node.names] if isinstance(node,ast.Import) else [node.module or '']
            for module in modules:
                local=[p for p in py_paths if p.name==module.split('.')[0]+'.py']
                adjacent=path.parent/(module.replace('.','/')+'.py')
                if adjacent.is_file(): imports.append(adjacent.relative_to(SOURCE).as_posix())
                elif len(local)==1: imports.append(local[0].relative_to(SOURCE).as_posix())
                else: unresolved.append(module)
        if isinstance(node,ast.Call):
            label=ast.unparse(node.func)
            if any(x in label for x in ('save_as_mainfile','open_mainfile','export','bake','libraries.load','exec','subprocess','run_path')):
                operations.append({'line':node.lineno,'operation':label})
            if label in ('os.getenv','os.environ.get') and node.args and isinstance(node.args[0],ast.Constant):
                environment.append(str(node.args[0].value))
    literals=sorted(set(x.value for x in ast.walk(tree) if isinstance(x,ast.Constant) and isinstance(x.value,str) and re.search(r'\.(?:blend|png|jpg|json|mdl|ani|py)$',x.value)))
    return dict(path=relative,sha256=sha(path),localImports=sorted(set(imports)),
                externalOrAmbiguousImports=sorted(set(unresolved)),environmentVariables=sorted(set(environment)),
                operations=operations,resourcePathLiterals=literals,
                executionStatus='not executed; original script may rebuild scenes/overwrite runtime files; relocate and review before use')


def main():
    inventory=json.loads(TRANSFER.read_text())['files']
    catalog_path=ROOT/'.local-fixtures/runtime-catalog.json'; catalog=json.loads(catalog_path.read_text())
    town_path=ROOT/'UnityProject/Assets/Game/Imported/town-assets.json'; town=json.loads(town_path.read_text())
    runtime={row['legacyPath']:row for row in town['files']}
    ui=ROOT/'UnityProject/Assets/Game/Imported/Resources/OriginalUI/catalog.json'
    if ui.is_file():
        runtime.update({row['legacyPath']:row for row in json.loads(ui.read_text())['files']})
    source_rows={}; associations=[]; evidence=[]
    # Catalog was evaluated by frozen runtime selection code, not filename version.
    def inspect(document, document_name, accepted):
        for pointer, value in walk(document):
            if not isinstance(value,dict):continue
            blend_fields=[(k,v) for k,v in value.items() if isinstance(v,str) and v.endswith('.blend') and safe(v)]
            if not blend_fields:continue
            direct=[v for k,v in value.items() if isinstance(v,str) and v in runtime]
            files=sorted({v for _,v in walk(value) if isinstance(v,str) and v in runtime})
            if not direct and not files:continue
            hash_proof=[]
            for k,v in value.items():
                if k=='animationSHA256' and value.get('file') in runtime:
                    hash_proof.append(runtime[value['file']]['sha256']==v)
                if k in ('modelSHA256','baseModelSHA256'):
                    key='baseModel' if k=='baseModelSHA256' else 'model'
                    if value.get(key) in runtime:hash_proof.append(runtime[value[key]]['sha256']==v)
            if hash_proof and not all(hash_proof):continue
            for field, blend in blend_fields:
                row=source_rows.setdefault(blend,source_status(blend,inventory))
                associations.append(dict(source=blend,document=document_name,pointer=pointer+'/'+field,
                                         runtime=direct or files,relation='explicit active-index authoring field' if accepted else 'selected-manifest explicit authoring field',
                                         outputHashChecked=bool(hash_proof)))
    inspect(catalog,'.local-fixtures/runtime-catalog.json',True)
    # Follow only JSON paths named by the selected catalog, plus the accepted
    # production index. Historical sibling manifests are never auto-selected.
    json_paths={v for _,v in walk(catalog) if isinstance(v,str) and v.endswith('.json') and safe(v) and (ASSETS/v).is_file()}
    json_paths.add('production-motion-v3/index.json')
    index=json.loads((ASSETS/'production-motion-v3/index.json').read_text())
    for kind, row in index['buildings'].items():
        name=row['manifest'];p=ASSETS/name
        if p.is_file() and sha(p)==row['manifestSHA256']:
            json_paths.add(name)
    for name in sorted(json_paths):
        try:d=json.loads((ASSETS/name).read_text())
        except (ValueError,OSError):continue
        inspect(d,'LegacyPublish/assets/'+name,False)
        evidence.append(dict(path=name,sha256=sha(ASSETS/name)))
    # Existing four selected roofs have independently recorded selection evidence.
    selected=json.loads((ROOT/'Docs/art-source-selection.json').read_text())
    for row in selected['sources']:
        source_rows.setdefault(row['path'],source_status(row['path'],inventory))
        associations.append(dict(source=row['path'],document='Docs/art-source-selection.json',pointer='/sources/'+row['id'],runtime=[row['runtime']],relation='existing adopted roof selection',outputHashChecked=False))
    py_paths=list(SOURCE.rglob('*.py')); script_rows={}
    textures={}; candidates=[]
    for name,row in source_rows.items():
        refs=[x for x in associations if x['source']==name]
        row['associations']=refs; row['archiveEligible']=row['hashMatches']
        row['independentOpen']='not verified in this audit';row['exportReimport']='not verified'
        # Static path search supports a dependency plan, not executable proof.
        folder=(SOURCE/name).parent; family=PurePosixPath(name).parts[:3]
        scripts=[]
        for path in py_paths:
            if tuple(path.relative_to(SOURCE).parts[:3]) != tuple(family):continue
            if path.parent==folder or (path.name in ('author.py','import_rig.py','compile_bank.py','export.py','bake.py') and path.parent in folder.parents):
                scripts.append(path)
        row['exportScriptCandidates']=[p.relative_to(SOURCE).as_posix() for p in scripts]
        for path in scripts:
            key=path.relative_to(SOURCE).as_posix()
            if key not in script_rows:script_rows[key]=script_info(path,py_paths)
        row['rightsAssessment']={'localMaintenance':'user-authorized existing adopted source',
                                 'publicRedistribution':'not independently reviewed here; no automatic blanket block inferred',
                                 'specificRestrictionEvidence':[]}
    # Resolve static helper imports transitively. This is a bounded source-copy
    # plan; no helper is executed and dynamic path dependencies stay explicit.
    pending=list(script_rows)
    while pending:
        current=pending.pop()
        helpers=list(script_rows[current].get('localImports',[]))
        for literal in script_rows[current].get('resourcePathLiterals',[]):
            if not literal.endswith('.py') or not safe(literal):continue
            for parent in (SOURCE/current).parents:
                if not parent.is_relative_to(SOURCE):break
                candidate=parent/literal
                if candidate.is_file():helpers.append(candidate.relative_to(SOURCE).as_posix())
        for name in helpers:
            if name not in script_rows:
                script_rows[name]=script_info(SOURCE/name,py_paths);pending.append(name)
    material_by_model=collections.defaultdict(set)
    for _, definition in walk(catalog):
        if isinstance(definition,dict) and definition.get('model') in runtime:
            material_by_model[definition['model']].update(v for _,v in walk(definition.get('materials',definition.get('material',[]))) if isinstance(v,str) and v.endswith('.xml') and v in runtime)
    for row in source_rows.values():
        pending={p for link in row['associations'] for p in link['runtime']}
        pending.update(m for p in list(pending) for m in material_by_model.get(p,[]))
        seen=set()
        while pending:
            path=pending.pop()
            if path in seen:continue
            seen.add(path)
            pending.update(d for d in runtime.get(path,{}).get('dependencies',[]) if d in runtime)
        row['runtimeTextureContext']=sorted(p for p in seen if p.lower().endswith(('.png','.jpg','.jpeg','.dds','.tga')))
        row['textureContextProof']='Explicit selected material XML dependency; unopened blend internal image references remain unverified.'
    production_candidates=[]
    for building, selection in index['buildings'].items():
        manifest=selection['manifest']; tokens=set(PurePosixPath(manifest).parts[2:-1])-{building}
        matches=[]
        for path in py_paths:
            relative=path.relative_to(SOURCE).as_posix()
            if '/production-motion-v3/' not in relative:continue
            text=path.read_text(errors='replace')
            if not any(token in text for token in tokens):continue
            if 'save_as_mainfile' not in text:continue
            # Nearby scenes are leads, never approval based on a shared name.
            blends=[p.relative_to(SOURCE).as_posix() for p in path.parent.rglob('*.blend')
                    if building in p.parts or p.stem.startswith(building)]
            if not blends:continue
            key=path.relative_to(SOURCE).as_posix()
            info=script_info(path,py_paths)
            matches.append(dict(script=key,sha256=sha(path),candidateSources=blends,
                                saveOperations=[o for o in info.get('operations',[]) if 'save_as_mainfile' in o['operation']],
                                confidence='static path/token association only; final exported content hash lineage not proven',archiveEligible=False))
        production_candidates.append(dict(building=building,selectedManifest=manifest,
                                          selectedManifestSHA256=selection['manifestSHA256'],exportCandidates=matches,
                                          status='candidate leads' if matches else 'export/source chain not resolved'))
    dependency_plan=[]
    for script in script_rows.values():
        for literal in script.get('resourcePathLiterals',[]):
            if not safe(literal):continue
            options=[('LegacySource',(SOURCE/script['path']).parent/literal),
                     ('LegacySource',SOURCE/literal),('LegacyPublish',ASSETS/literal)]
            for parent in (SOURCE/script['path']).parents:
                if not parent.is_relative_to(SOURCE):break
                options.append(('LegacySource',parent/literal))
            resolved=[]
            seen_paths=set()
            for prefix, target in options:
                base=SOURCE if prefix=='LegacySource' else ASSETS.parent
                if target.is_file():
                    name=prefix+'/'+target.relative_to(base).as_posix()
                    if name in seen_paths:continue
                    seen_paths.add(name)
                    entry=inventory.get(name)
                    resolved.append(dict(path=name,sha256=sha(target),manifestHashMatches=bool(entry and sha(target)==entry['sha256'])))
            dependency_plan.append(dict(script=script['path'],literal=literal,resolved=resolved,
                                        status='static resolution' if resolved else 'unresolved / may be generated, relative to a dynamic root, or absent'))
    mapped={p for a in associations for p in a['runtime']}
    all_blends=[p.relative_to(SOURCE).as_posix() for p in SOURCE.rglob('*.blend')]
    for name in all_blends:
        if name in source_rows:continue
        # Other scenes are inventory only; similarity is not adoption proof.
        candidates.append(dict(path=name,selection='unresolved-or-historical; not auto-archived'))
    # Runtime material textures are explicit dependencies; they are not asserted
    # to exhaust textures embedded/referenced inside an unopened .blend.
    runtime_textures=[p for p in runtime if p.lower().endswith(('.png','.jpg','.jpeg','.tga','.dds'))]
    report=dict(schema='merchant-knights-delivery-art-selection-1',createdAt=datetime.now(timezone.utc).isoformat(),
                catalogSHA256=sha(catalog_path),townAssetsSHA256=sha(town_path),transferSHA256=sha(TRANSFER),
                selectionPolicy='Only explicit active catalog/selected manifest source links; no maximum-version or basename inference.',
                summary=dict(availableBlendInventory=len(all_blends),explicitSourcePaths=len(source_rows),
                             archiveEligible=sum(r['archiveEligible'] for r in source_rows.values()),
                             explicitMissingSources=[k for k,v in source_rows.items() if not v['available']],
                             adoptedRuntimeFiles=len(runtime),runtimeWithExplicitSourceLink=len(mapped & runtime.keys()),
                             wholeGameCoverageComplete=False),
                sources=[source_rows[k] for k in sorted(source_rows)],
                exportScripts=[script_rows[k] for k in sorted(script_rows)],
                productionSourceCandidates=production_candidates,
                staticResourceDependencyPlan=dependency_plan,
                selectedRuntimeManifests=evidence,
                runtimeTextureDependencies=[dict(path=p,sha256=runtime[p]['sha256']) for p in sorted(runtime_textures)],
                uncoveredRuntime=[dict(path=p,type=Path(p).suffix,reason='no proven editable source relation in selected indexes; runtime file is not a source replacement') for p in sorted(runtime.keys()-mapped)],
                otherBlendInventory=candidates,
                maintenanceGaps=['Blender embedded/external image paths and linked libraries require later independent-open verification.',
                                 'Static export scripts may depend on omitted intermediate JSON/configs and hard-coded original workspace roots.',
                                 'Production candidate ancestry and runtime hashes must be proven before accepting similar-named source scenes.',
                                 'No original Tripo GLB/FBX found in the supplied authoring inventory; keep explicit missing-source records.'],
                rightsPolicy='Record actual restriction evidence per source if found; unknown review status is not treated as proof of prohibited use.')
    OUT.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
    print(json.dumps(report['summary'],ensure_ascii=False))

if __name__=='__main__':main()
