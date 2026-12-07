#!/usr/bin/env python3
"""Stage the adopted, anonymous bundled 300-person review without changing it."""
import hashlib
import shutil
from pathlib import Path
root = Path(__file__).resolve().parents[2]
source = root / 'LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json'
expected = '5f33d2d1dd89fbfe9a9847f56509ba93f5a2a310a929c7ae6ccf746b7fd99706'
assert hashlib.sha256(source.read_bytes()).hexdigest() == expected
output = root / 'Game/UnityProject/Assets/Game/Imported/Resources/Reviews/peace300.json'
output.parent.mkdir(parents=True, exist_ok=True)
if output.exists():
    assert hashlib.sha256(output.read_bytes()).hexdigest() == expected
else:
    shutil.copyfile(source, output)
print('Bundled review staged unchanged:', source.stat().st_size, 'bytes; no zero-death honor granted')
