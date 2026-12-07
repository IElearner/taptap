#!/usr/bin/env python3
"""Stage verified, unchanged binary probes for the Unity import calibration suite."""
import hashlib
import json
import shutil
from pathlib import Path

game = Path(__file__).resolve().parents[1]
source = game / '.local-fixtures/assets'
destination = game / 'UnityProject/Assets/Game/Calibration'
expected = json.loads((source / 'expectations.json').read_text())
destination.mkdir(exist_ok=True)
rows = expected['models'] + [expected['animation']]
for row in rows:
    raw = (source / row['file']).read_bytes()
    assert hashlib.sha256(raw).hexdigest() == row['sha256'], row['file']
    shutil.copyfile(source / row['file'], destination / row['file'])
(destination / 'provenance.json').write_text(json.dumps({
    'files': [{key: row[key] for key in ['file', 'legacyPath', 'sha256']} for row in rows],
    'originalFilesChanged': False, 'visualAcceptance': 'pending',
}, indent=2) + '\n')
print('Staged four unchanged original assets for Unity import checks.')
