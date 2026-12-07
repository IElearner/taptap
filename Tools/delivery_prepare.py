#!/usr/bin/env python3
"""One-command local preparation. Never launches Unity/Blender or touches remotes.

Default is read-only preflight. --prepare runs existing, fail-fast generators.
Requires the documented Game/ + sibling LegacyPrivate/ and Toolchain/ layout.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
from datetime import datetime, timezone

from delivery_audit import ROOT, audit, sha, verify_hashes
from delivery_inputs import commands,RESOURCE_NAMES


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prepare', action='store_true')
    parser.add_argument('--isolated',action='store_true',help='Copy current public working files to an isolated Game/, then prepare there; no Unity/Blender or Git metadata copy.')
    parser.add_argument('--output', type=Path, default=ROOT/'Docs/validation/delivery-preparation.json')
    parser.add_argument('--frozen-input-isolation',action='store_true',help='Prepare a sibling public worktree snapshot using bundled frozen inputs only; OS denies original Game/LegacyPrivate/Handoff reads.')
    args = parser.parse_args()
    if args.isolated or args.frozen_input_isolation:
        from delivery_snapshot import run_isolated
        return run_isolated(args.output,args.prepare,args.frozen_input_isolation)
    report = dict(schema='merchant-knights-delivery-preparation-1', createdAt=datetime.now(timezone.utc).isoformat(),
                  prepared=False, unityLaunched=False, blenderLaunched=False, remoteWritten=False, steps=[])
    args.output.parent.mkdir(parents=True, exist_ok=True)
    def save():
        args.output.write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n')
    # A Git/LFS checkout carries the exact frozen reconstruction source pack.
    # Only a missing sibling input root is restored; never merge/overwrite it.
    bundled=ROOT/'RebuildSource/FrozenRuntime/manifest.json'
    originals=ROOT.parent/'LegacyPrivate'
    if args.prepare and bundled.is_file() and not originals.exists():
        from delivery_frozen_inputs import restore
        report['bundledFrozenInputRestoration']=restore(bundled.parent,originals)
        save()
    preflight = audit()
    report['preflight'] = preflight
    save()
    if not preflight['preflightPassed']:
        print('Preparation blocked: ' + ', '.join(preflight['blockers']))
        return 1
    if not args.prepare:
        print('Preflight passed. Use --prepare to generate local runtime inputs; release remains blocked.')
        return 0
    if ROOT.name != 'Game' or platform.system() != 'Darwin' or platform.machine() != 'arm64':
        report['failure'] = 'Existing generators require Game/ on macOS arm64; no cross-platform fallback.'
        save()
        print(report['failure'])
        return 1
    if os.environ.get('PYTHONOPTIMIZE'):
        report['failure'] = 'PYTHONOPTIMIZE must be unset: existing generators use integrity assertions.'
        save()
        return 1
    lua = ROOT.parent/'Toolchain/bin/lua'
    adapter = ROOT.parent/'LegacyPrivate/BackupBundle/LegacySource/tests/campaign-v1/json.lua'
    legacy = ROOT.parent/'LegacyPrivate/LegacyPublish'
    if not lua.is_file():
        report['failure'] = 'Missing ../Toolchain/bin/lua (hardcoded by existing UI generator).'
        save()
        return 1
    version = subprocess.check_output([str(lua), '-v'], text=True).strip()
    report['luaVersion'] = version
    if not version.startswith('Lua 5.4.8 '):
        report['failure'] = 'Pinned Lua 5.4.8 required.'
        save()
        return 1
    # Freeze covers 388 code/key files, not the whole dependency closure. Validate
    # the full source asset inventory before any generator copies runtime data.
    transfer = json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
    asset_records = {k.removeprefix('LegacyPublish/'): v for k,v in transfer.items()
                     if k.startswith('LegacyPublish/assets/')}
    report['allSourceAssets'] = verify_hashes(legacy, asset_records)
    actual = {p.relative_to(legacy).as_posix() for p in (legacy/'assets').rglob('*') if p.is_file()}
    report['unmanifestedAssetNames'] = sorted(actual-set(asset_records))
    if not report['allSourceAssets']['passed'] or report['unmanifestedAssetNames']:
        report['failure'] = 'Source assets differ from complete local transfer inventory.'
        save()
        return 1
    (ROOT/'.local-evidence/delivery').mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env['PATH'] = str(ROOT.parent/'Toolchain/bin') + os.pathsep + env.get('PATH','')
    python = sys.executable
    steps=commands(python,lua,legacy,adapter)
    steps.append([python,'Tools/delivery_verify_prepared.py'])
    for index, command in enumerate(steps, 1):
        script = command[1]
        log = Path('.local-evidence/delivery') / f'{index:02d}-{Path(script).stem}.log'
        print(f'[{index}/{len(steps)}] {script}', flush=True)
        with (ROOT/log).open('w') as stream:
            status = subprocess.run(command, cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT).returncode
        report['steps'].append(dict(script=script,scriptSHA256=sha(ROOT/script),arguments=command[2:],returncode=status,log=log.as_posix()))
        save()
        if status:
            report['failure'] = 'Generator failed: ' + script + '; inspect local log. No fallback or skipped feature.'
            save()
            print(report['failure'])
            return status
    resources = ROOT/'UnityProject/Assets/Game/Resources'
    report['generatedResourceHashes']={name:sha(resources/name) for name in RESOURCE_NAMES}
    report['inputContract']=json.loads((ROOT/'Docs/validation/delivery-ready-inputs.json').read_text())
    report['prepared'] = True
    report['acceptance'] = 'Source preparation only. Unity import, complete Editor tests, Mac/WebGL build/runtime, game parity, art maintenance coverage and publication review remain separate gates.'
    save()
    print('Prepared local inputs. Unity and Blender were not launched; release remains blocked.')
    return 0

if __name__ == '__main__':
    sys.exit(main())
