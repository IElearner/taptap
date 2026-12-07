#!/usr/bin/env python3
"""Verify the frozen oracle and prepare local-only save fixtures. No engine or remote mutation."""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

game = Path(__file__).resolve().parents[1]
project = game.parent
parser = argparse.ArgumentParser()
parser.add_argument('--legacy-root', type=Path, default=project / 'LegacyPrivate/LegacyPublish')
parser.add_argument('--source-root', type=Path, default=project / 'LegacyPrivate/BackupBundle/LegacySource')
parser.add_argument('--lua', type=Path, default=project / 'Toolchain/bin/lua')
parser.add_argument('--verify-csharp', action='store_true')
args = parser.parse_args()
freeze = json.loads((game / 'Docs/runtime-freeze.json').read_text())
assert len(freeze) == 388
for relative, row in freeze.items():
    expected = row if isinstance(row, str) else row['sha256']
    actual = hashlib.sha256((args.legacy_root / relative).read_bytes()).hexdigest()
    if actual != expected:
        raise SystemExit('Frozen baseline differs: ' + relative)
fixtures = game / '.local-fixtures'
fixtures.mkdir(exist_ok=True)
command = [str(args.lua), str(game / 'Tools/save_oracle.lua'), str(args.legacy_root), str(args.source_root), str(fixtures)]
if args.verify_csharp:
    command.append('verify-csharp')
subprocess.run(command, check=True)
(fixtures / 'provenance.json').write_text(json.dumps({
    'legacyCommit': '54d5c70fcdb3df40ffdeb9ce256f3c482f2c58f2',
    'frozenFilesVerified': 388, 'oracle': 'unmodified platform.Codec and sim.Game',
    'runtimeVersion': subprocess.check_output([str(args.lua), '-v'], text=True).strip(),
    'unityMigrationVerified': False,
}, indent=2) + '\n')
