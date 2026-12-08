#!/usr/bin/env python3
"""Stage adopted architecture, rigs and animation clips; never select directory versions."""
import argparse
import hashlib
import json
import shutil
import struct
import xml.etree.ElementTree as ET
from pathlib import Path, PurePosixPath

parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--plan-only',action='store_true',help='Resolve all current source references into .local-fixtures only; never write Assets');args=parser.parse_args()
game = Path(__file__).resolve().parents[1]
assets = game.parent / 'LegacyPrivate/LegacyPublish/assets'
catalog = json.loads((game / '.local-fixtures/runtime-catalog.json').read_text())
assert catalog.get('actorInteractions',{}).get('schema')=='original-dynamic-actor-contexts-1','Regenerate source actor interaction contexts with export_legacy_catalog.lua first'
transfer=json.loads((game.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
audited = json.loads((game / '.local-fixtures/runtime-asset-map.json').read_text())['files']
destination = game / 'UnityProject/Assets/Game/Imported/Legacy'
pending, records = [], {}

def resource(path):
    if path:
        pending.append(path)
    return path

def model_record(key, definition):
    model = resource(definition['model'])
    materials = definition.get('materials') or [definition['material']]
    for material in materials:
        resource(material)
    return dict(key=key, model=model, materials=materials)

buildings = []
node_transforms = {}
def prefab_transforms(relative):
    if relative in node_transforms:
        return
    values = {}
    for node in ET.parse(assets / relative).getroot().iter('node'):
        attributes = {a.get('name'): a.get('value') for a in node.findall('attribute')}
        name = attributes.get('Name')
        if name and name not in values:
            rotation = [float(x) for x in attributes.get('Rotation', '1 0 0 0').split()]
            values[name] = dict(position=[float(x) for x in attributes.get('Position', '0 0 0').split()],
                                rotationXYZW=rotation[1:] + rotation[:1],
                                scale=[float(x) for x in attributes.get('Scale', '1 1 1').split()])
    node_transforms[relative] = values

for kind, definition in catalog['buildings'].items():
    exterior = catalog['exteriors'][kind]
    record = model_record(kind, exterior)
    resolved = catalog['resolvedBuildings'][kind]
    record.update(prefab=resource(resolved[0]['prefab']), roofNodes=resolved[0].get('roofNodes', []))
    record['interiors'] = [dict(recipeIndex=row['recipeIndex'], prefab=resource(row['prefab']), roofNodes=row.get('roofNodes', [])) for row in resolved]
    for row in resolved:
        prefab_transforms(row['prefab'])
    geology = catalog['deposits'].get(kind)
    if geology:
        shell = resource(geology['buildingPrefab'])
        prefab_transforms(shell)
        record['boundInterior'] = shell
        record['boundExterior'] = model_record(kind + 'Bound', catalog['exteriors'][kind + 'Bound'])
    record['interiorReplacements'] = catalog['production'].get(kind, {}).get('interiorReplacements', {})
    for path in record['interiorReplacements'].values():
        resource(path)
    buildings.append(record)
actors = []
alternates = {}
for kind, group in [('mobile', catalog['actors']['mobile']), ('byBuilding', catalog['actors']['byBuilding'])]:
    for key, definition in group.items():
        record = model_record(key if kind == 'mobile' else '@' + key, definition)
        record['role'] = definition['role']
        record['simulationRole'] = definition.get('simulationRole',definition['role'])
        record['clips'] = []
        for name, clip in definition['clips'].items():
            path = clip.get('file') or definition.get('animationRoot', definition['model'].rsplit('/', 1)[0] + '/') + name + '.ani'
            if (assets / path).is_file():
                resource(path)
                record['clips'].append(dict(name=name, path=path))
        bank = definition.get('rackBank', {})
        for key in ('animation', 'carryAnimation'):
            resource(bank.get(key))
        motion = 'sawmill' if 'SawSocket' in definition.get('sockets', {}) else definition['role']
        for suffix in ('-arms.ani', '-gait.ani'):
            path = 'tripo-cast-v1/body-motion/' + motion + suffix
            if (assets / path).is_file():
                resource(path)
                record['clips'].append(dict(name=motion + suffix, path=path))
        seated = definition.get('seatedModel')
        if seated:
            alternate = dict(definition, model=seated['model'])
            alternates[seated['model']] = model_record(seated['model'], alternate)
        actors.append(record)
# Definitions returned by the original runtime InteractionDefinition are live
# selections (e.g. Sawmill handoffs use a different actor/bank than saw work).
interaction_records=[]
for context in catalog.get('actorInteractions',{}).get('definitions',[]):
    definition=context['definition']
    record=model_record(context['key'],definition)
    record['role']=definition['role'];record['simulationRole']=context['role'];record['clips']=[]
    for name,clip in definition['clips'].items():
        path=clip.get('file') or definition.get('animationRoot',definition['model'].rsplit('/',1)[0]+'/')+name+'.ani'
        if (assets/path).is_file():resource(path);record['clips'].append(dict(name=name,path=path))
        elif clip.get('file'):raise FileNotFoundError('Selected original interaction clip missing: '+path)
    for field in ('animation','carryAnimation'):resource(definition.get('rackBank',{}).get(field))
    motion='sawmill' if 'SawSocket' in definition.get('sockets',{}) else definition['role']
    for suffix in ('-arms.ani','-gait.ani'):
        path='tripo-cast-v1/body-motion/'+motion+suffix
        if (assets/path).is_file():resource(path)
    if not any(a['model']==record['model'] for a in actors):alternates[record['model']]=model_record(record['model'],definition)
    seated=definition.get('seatedModel')
    if seated:alternates[seated['model']]=model_record(seated['model'],dict(definition,model=seated['model']))
    interaction_records.append(record)
props = []
prop_definitions = dict(catalog['stations'].get('props',{}))
prop_definitions.update(catalog['props'])
prop_definitions.update(catalog['equipment'].get('environmentProps',{}))
crops = json.loads((assets / 'crop-care-v1/catalog.json').read_text())
for key, stage in crops['stages'].items():
    prop_definitions['wheat_' + key] = stage['near']
for key, definition in list(prop_definitions.items()):
    prop_definitions['@far:' + key] = catalog['environmentLOD'].get(key, definition)
for key, definition in catalog['environmentLOD'].items():
    prop_definitions['@far:' + key] = definition
for key, definition in prop_definitions.items():
    if definition.get('model'):
        record = model_record(key, definition)
        if definition.get('prefab'):
            record['prefab'] = resource(definition['prefab'])
        props.append(record)
    for field in ('prefab', 'scene'):
        resource(definition.get(field))
construction = {}
for profile in catalog['construction'].values():
    # ConstructionView.AssemblyVariant deliberately retains real near masonry
    # for every unfinished site; serialized far candidates are inactive/missing.
    for label in ('near', 'boundNear'):
        variant = profile.get('variants', {}).get(label)
        if not variant:
            continue
        path = resource(variant['prefab'])
        if path in construction and construction[path] != variant:
            raise ValueError(f'Conflicting original construction variant: {path}')
        construction[path] = variant
    for key in ('prefab', 'boundPrefab'):
        resource(profile.get(key))

terrain = ['scheme1/environment/ContactShadow.xml', 'scheme1/environment/alluvium-v1/Soil.xml', 'scheme1/environment/cliff-v1/Bedrock.xml',
           'scheme1/environment/kam-road/StoneSurface.xml',
           'scheme1/environment/MeadowTurfMaterial.xml', 'scheme1-v5/shared/Materials/scheme1-v4-TimberAndStone.xml',
           'environment-atmosphere-v1/ValleyTurf.xml', 'environment-atmosphere-v1/ValleyTufts.xml',
           'environment-atmosphere-v1/ValleyWater.xml', 'river-meadow-v2/MeadowTurf.xml',
           'river-meadow-v2/RiverWater.xml', 'river-meadow-v2/WetBankSurface.xml']
for path in terrain:
    resource(path)
while pending:
    relative = pending.pop()
    if relative in records:
        continue
    path = PurePosixPath(relative)
    if path.is_absolute() or '..' in path.parts or '\\' in relative:
        raise ValueError(f'Unsafe resource path: {relative}')
    raw = (assets / relative).read_bytes()
    digest = hashlib.sha256(raw).hexdigest()
    frozen=transfer.get('LegacyPublish/assets/'+relative)
    assert frozen and digest==frozen['sha256'],'Selected original differs from frozen inventory: '+relative
    if relative in audited:
        assert digest == audited[relative]['sha256'], relative
    dependencies = []
    if path.suffix == '.xml':
        root = ET.fromstring(raw)
        for element in root.iter():
            if element.tag == 'texture' and element.get('name'):
                ref = element.get('name')
                if not ref.startswith('Textures/Default'):
                    dependencies.append(ref)
            if element.tag == 'surfacetexture' and element.get('texture'):
                dependencies.append(element.get('texture'))
            if element.tag == 'attribute' and element.get('name') in ('Model', 'Material'):
                dependencies += [x for x in element.get('value', '').split(';')[1:] if x]
    elif path.suffix.lower() in ('.png', '.jpg', '.jpeg', '.tga'):
        sidecar = str(path.with_suffix('.xml'))
        if (assets / sidecar).is_file():
            dependencies.append(sidecar)
    records[relative] = dict(legacyPath=relative, sha256=digest, bytes=len(raw), dependencies=sorted(set(dependencies)))
    if not args.plan_only:
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.exists() and hashlib.sha256(target.read_bytes()).hexdigest() != digest:
            raise RuntimeError(f'Staged asset changed; refusing overwrite: {relative}')
        if not target.exists():shutil.copyfile(assets / relative, target)
    pending.extend(dependencies)

# Preserve original skeleton names for the source animation-layer masks.
def bones(path):
    raw = (assets / path).read_bytes()
    assert raw[:4] == b'UMD2', path
    offset = 4
    def take(fmt):
        nonlocal offset
        result = struct.unpack_from('<' + fmt, raw, offset)
        offset += struct.calcsize('<' + fmt)
        return result[0] if len(result) == 1 else result
    for _ in range(take('I')):
        count, elements = take('2I')
        stride = sum((4, 4, 8, 12, 16, 4, 4)[take('I') & 255] for _ in range(elements))
        take('2I'); offset += count * stride
    for _ in range(take('I')):
        count, width = take('2I'); offset += count * width
    for _ in range(take('I')):
        mapping = take('I'); offset += mapping * 4
        lods = take('I'); offset += lods * 24
    assert take('I') == 0, 'Morph conversion requires explicit support: ' + path
    names = []
    for _ in range(take('I')):
        end = raw.index(0, offset); names.append(raw[offset:end].decode()); offset = end + 1
        take('I'); take('22f'); mask = take('B')
        offset += (4 if mask & 1 else 0) + (24 if mask & 2 else 0)
    return names

models = sorted({row['model'] for row in actors+interaction_records} | set(alternates))
data = dict(schema='merchant-knights-town-assets-1', buildings=buildings, actors=actors, alternateActors=list(alternates.values()), props=props,
            nodeTransforms=node_transforms, construction=construction, interactionActors=interaction_records,interactionContexts=catalog.get('actorInteractions',{}).get('contexts',[]),
            terrainMaterials=terrain, files=[records[key] for key in sorted(records)],
            skeletons=[dict(model=path, bones=bones(path)) for path in models],
            fullGameAcceptance=False, frameMeshesDeferred='Distant baked-frame meshes remain in the audited archive; no deletion or full LOD acceptance asserted.')
((game/'.local-fixtures/town-assets.interaction-preview.json') if args.plan_only else (destination.parent/'town-assets.json')).write_text(json.dumps(data, indent=2) + '\n')
print(f'{"Planned" if args.plan_only else "Staged"} {len(records)} adopted source files, {sum(x["bytes"] for x in records.values())} bytes; {len(buildings)} buildings and {len(actors)} rig selections.')
