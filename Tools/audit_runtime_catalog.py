#!/usr/bin/env python3
"""Trace the actual frozen selections and XML dependencies without importing history."""
import collections
import hashlib
import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path, PurePosixPath

game = Path(__file__).resolve().parents[1]
assets = game.parent / 'LegacyPrivate/LegacyPublish/assets'
catalog_file = game / '.local-fixtures/runtime-catalog.json'
catalog = json.loads(catalog_file.read_text())
references = collections.defaultdict(set)
excluded = []
extension = re.compile(r'\.(?:mdl|ani|xml|png|jpe?g|tga|dds|ogg|wav|json)$', re.I)

def excluded_reason(path):
    if '/rackBank/legacy/' in path:
        return 'Historical rack-bank metadata; SkinnedActors.rackLibrary reads bank.manifest/animation directly.'
    if path.endswith(('/sourceAnimation', '/bridgeSource', '/conceptImage')):
        return 'Authoring/provenance field, not a resource request in the frozen presentation modules.'
    if path.endswith('/placement') and ('/clips/' in path or '/blenderActions/' in path):
        return 'Historical dining placement provenance; Library uses data.DiningSpoonV3 and DiningRepairs uses its reviewed bank.'
    if '/stationGeometry/meshDeltas/' in path and path.endswith('/candidate'):
        return 'Bare authoring filename; runtime uses the full paths in interiorReplacements.'
    if path.startswith('catalog/stations/buildings/') and path.endswith('/prefab'):
        return 'Workstation measurement provenance; live building loads Library.buildings[kind].prefab.'
    match = re.fullmatch(r'catalog/buildings/([^/]+)/lodModel', path)
    if match and match[1] in catalog['exteriors']:
        return 'Buildings.Create selects the BuildingExteriorsV3 profile before this fallback branch.'

def walk(value, path):
    if isinstance(value, dict):
        for key, child in value.items():
            walk(child, path + '/' + str(key))
    elif isinstance(value, list):
        for index, child in enumerate(value):
            walk(child, path + '/' + str(index))
    elif isinstance(value, str) and extension.search(value):
        reason = excluded_reason(path)
        if reason:
            excluded.append(dict(path=value, reference=path, reason=reason))
        else:
            references[value].add(path)

walk(catalog, 'catalog')
pending = list(references)
files, missing, external = {}, {}, {}
while pending:
    relative = pending.pop()
    if relative in files or relative in missing or relative in external:
        continue
    path = PurePosixPath(relative)
    if path.is_absolute() or '..' in path.parts or '\\' in relative:
        raise ValueError(f'Unsafe runtime resource path: {relative}')
    original = assets / relative
    if not original.is_file():
        if relative.startswith(('Techniques/', 'Textures/Default', 'Models/')):
            external[relative] = sorted(references[relative])
        else:
            missing[relative] = sorted(references[relative])
        continue
    raw = original.read_bytes()
    dependencies = []
    kind = path.suffix.lower()
    if kind == '.xml':
        root = ET.fromstring(raw)
        kind = 'xml:' + root.tag
        for element in root.iter():
            if element.tag in ('texture', 'technique') and element.get('name'):
                dependencies.append(element.get('name'))
            if element.tag == 'attribute' and element.get('name') in ('Model', 'Material'):
                dependencies += [p for p in element.get('value', '').split(';')[1:] if p]
    elif kind in ('.png', '.jpg', '.jpeg', '.tga'):
        sidecar = str(path.with_suffix('.xml'))
        if (assets / sidecar).is_file():
            dependencies.append(sidecar)
    elif kind == '.mdl':
        kind += ':' + raw[:4].decode('ascii', errors='replace')
    files[relative] = dict(sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw), kind=kind,
                           dependencies=sorted(set(dependencies)))
    for dependency in dependencies:
        references[dependency].add('xml:' + relative)
        pending.append(dependency)

report = dict(schema='merchant-knights-runtime-asset-closure-1', status='unresolved' if missing else 'catalog-closure-resolved',
    scope='Evaluated architectural/actor/workstation/production/roof/exterior/deposit catalogs and transitive XML. UI, terrain, weather and additional dynamic presentation roots still pending.',
    catalogSha256=hashlib.sha256(catalog_file.read_bytes()).hexdigest(),
    counts=dict(buildings=len(catalog['buildings']), mobileActors=len(catalog['actors']['mobile']),
                buildingActors=len(catalog['actors']['byBuilding']), productionBanks=len(catalog['production']),
                files=len(files), bytes=sum(row['bytes'] for row in files.values()), kinds=dict(collections.Counter(row['kind'] for row in files.values()))),
    files=files, missing=missing, externalEngineResources=external, excludedMetadata=excluded,
    visualAcceptance='pending', fullGameDependencyClosure='pending')
destination = game / '.local-fixtures/runtime-asset-map.json'
destination.write_text(json.dumps(report, indent=2) + '\n')
print(json.dumps(dict(status=report['status'], counts=report['counts'], missing=len(missing), external=len(external)), indent=2))
if missing:
    print(json.dumps(dict(list(missing.items())[:10]), indent=2)[:2400])
