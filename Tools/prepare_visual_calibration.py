#!/usr/bin/env python3
"""Stage unchanged adopted assets and their transitive XML dependencies, locally only."""
import hashlib
import json
import shutil
import xml.etree.ElementTree as ET
from pathlib import Path, PurePosixPath

game = Path(__file__).resolve().parents[1]
source = game.parent / 'LegacyPrivate/LegacyPublish/assets'
destination = game / 'UnityProject/Assets/Game/Calibration/LegacyAssets'
roots = [
    'building-roofs-v1/finished/htMill/Prefab.xml',
    'tripo-cast-v1/utBaker/utBaker.mdl',
    'tripo-cast-v1/utBaker/material.xml',
    'production-motion-v3/htBakery/fold_dough.ani',
]
pending, records = list(roots), {}
while pending:
    relative = pending.pop()
    path = PurePosixPath(relative)
    if path.is_absolute() or '..' in path.parts or '\\' in relative:
        raise ValueError(f'Unsafe resource path: {relative}')
    if relative in records:
        continue
    original = source / relative
    if not original.is_file():
        raise FileNotFoundError(f'Missing adopted dependency: {relative}')
    raw = original.read_bytes()
    dependencies = []
    if path.suffix == '.xml':
        root = ET.fromstring(raw)
        for node in root.iter():
            if node.tag == 'texture' and node.get('name'):
                dependencies.append(node.get('name'))
            if node.tag == 'attribute' and node.get('name') in ('Model', 'Material'):
                dependencies += [x for x in node.get('value', '').split(';')[1:] if x]
    elif path.suffix.lower() in ('.png', '.jpg', '.jpeg', '.tga'):
        config = str(path.with_suffix('.xml'))
        if (source / config).is_file():
            dependencies.append(config)
    records[relative] = dict(legacyPath=relative, sha256=hashlib.sha256(raw).hexdigest(),
                             bytes=len(raw), dependencies=sorted(set(dependencies)))
    target = destination / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.exists() and target.read_bytes() != raw:
        raise ValueError(f'Refusing to overwrite changed staged asset: {target}')
    shutil.copyfile(original, target)
    pending.extend(dependencies)
manifest = dict(schema='merchant-knights-visual-calibration-1', roots=roots,
                files=[records[key] for key in sorted(records)], originalFilesChanged=False,
                visualAcceptance='pending', publication='local calibration; no asset rights assumption')
destination.parent.joinpath('visual-provenance.json').write_text(json.dumps(manifest, indent=2) + '\n')
print(f'Staged {len(records)} verified source files, {sum(x["bytes"] for x in records.values())} bytes.')
