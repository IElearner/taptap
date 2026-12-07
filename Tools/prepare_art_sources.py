#!/usr/bin/env python3
"""Build project-owned editable source copies from the verified private handoff."""
import hashlib
import json
import shutil
import subprocess
from pathlib import Path, PurePosixPath

game = Path(__file__).resolve().parents[1]
root = game.parent
backup = root / 'LegacyPrivate/BackupBundle'
manifest = json.loads((backup / 'TRANSFER_MANIFEST.json').read_text())['files']
selection = json.loads((game / 'Docs/art-source-selection.json').read_text())
destination = game / 'ArtSource'
original = destination / 'Original'
working = destination / 'Editable'
local = game / '.local-evidence'
local.mkdir(exist_ok=True)
integrity_file = destination / 'source-integrity.json'
prior = json.loads(integrity_file.read_text()) if integrity_file.exists() else {'files': {}, 'editable': []}
copied = dict(prior['files'])
previous = {row['id']: row for row in prior['editable']}
for row in previous.values():
    path = destination / row['packedPath']
    if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != row['sha256']:
        raise RuntimeError(f'Editable source changed; preserve and review it before source restoration: {path}')
new_sources = [row for row in selection['sources'] if row['id'] not in previous]
for row in new_sources:
    if (working / (row['id'] + '.blend')).exists():
        raise RuntimeError(f'Existing editable source has no integrity record; refusing overwrite: {row["id"]}')

def copy_verified(prefix, path, target_path):
    relative = PurePosixPath(path)
    assert not relative.is_absolute() and '..' not in relative.parts and '\\' not in path
    key = prefix + '/' + path
    expected = manifest[key]
    raw = (backup / key).read_bytes()
    actual = hashlib.sha256(raw).hexdigest()
    assert len(raw) == expected['bytes'] and actual == expected['sha256'], key
    target = original / target_path
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.exists() and hashlib.sha256(target.read_bytes()).hexdigest() != actual:
        raise RuntimeError(f'Refusing to overwrite modified source: {target}')
    shutil.copyfile(backup / key, target)
    copied[str(target.relative_to(destination))] = dict(legacyPath=key, sha256=actual, bytes=len(raw))

for row in selection['sources']:
    copy_verified('LegacySource', row['path'], row['path'])
    copy_verified('LegacyPublish', 'assets/' + row['runtime'], 'assets/' + row['runtime'])
report = local / 'art-source-pack.json'
configuration = local / 'art-source-pack-input.json'
configuration.write_text(json.dumps(dict(originalRoot=str(original), sourceRoot=str(original), outputRoot=str(working),
                                        sources=new_sources, report=str(report)), indent=2))
blender = Path('/Users/juandanluo/Applications/Blender 5.1.app/Contents/MacOS/Blender')

def inspect():
    subprocess.run([str(blender), '--background', '--disable-autoexec', '--python', str(game / 'Tools/inspect_and_pack_blend.py'), '--', str(configuration)],
                   check=True, stdout=(local / 'art-source-pack.log').open('w'), stderr=subprocess.STDOUT)
    return json.loads(report.read_text())

records = inspect() if new_sources else []
dependencies = {p for row in records for p in row.get('dependencies', [])}
for dependency in sorted(dependencies):
    copy_verified('LegacyPublish', dependency, dependency)
if dependencies:
    completed = [row for row in records if row['status'] == 'packed-and-reopened']
    needs = {row['id'] for row in records if row['status'] == 'needs-dependencies'}
    config = json.loads(configuration.read_text())
    config['sources'] = [row for row in new_sources if row['id'] in needs]
    configuration.write_text(json.dumps(config, indent=2))
    records = completed + inspect()
assert all(row['status'] == 'packed-and-reopened' for row in records)
for row in records:
    row['packedPath'] = str(Path(row['packedPath']).relative_to(destination))
records = list(previous.values()) + records
integrity_file.write_text(json.dumps(dict(
    schema='merchant-knights-art-source-integrity-1', coverage=selection['coverage'],
    files=copied, editable=records, sourceFilesUnmodified=True,
    packingChanges='External image paths and embedded texture storage only; mesh and bind matrices checked after reopen.',
    exportReimportParity='pending', wholeGameSourceCoverage='pending',
), indent=2) + '\n')
print(f'{len(records)} selected editable scenes packed and reopened; {len(copied)} original files verified. Full art coverage/export checks remain.')
