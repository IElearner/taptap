#!/usr/bin/env python3
"""Read-only local delivery audit; reports names/types, never credential values.

No Unity/Blender launch, downloads, Git writes, LFS repair, or publication.
"""
import argparse
import collections
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
GENERATED = ('UnityProject/Assets/Game/Imported/', 'UnityProject/Assets/Game/Calibration/')
RESOURCE_NAMES = ('LegacyAuthority.lua.txt', 'LegacyPresentation.lua.txt', 'LegacyGraphics.lua.txt',
                  'LegacyFrontend.lua.txt', 'LegacyInterface.lua.txt', 'LegacyAttachments.lua.txt',
                  'LegacyProduction.lua.txt', 'LegacySpatial.lua.txt', 'AuthorityProbeExpected.json',
                  'LegacyAuthorityDataHashes.json')


def sha(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for part in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(part)
    return h.hexdigest()


def git(*args, binary=False):
    return subprocess.check_output(['git', '-C', str(ROOT), *args], text=not binary)


def file_names(*args):
    return git(*args, binary=True).decode('utf-8', errors='replace').split('\0')[:-1]


def verify_hashes(base, records):
    missing, differs = [], []
    for name, row in records.items():
        p = base / name
        expected = row if isinstance(row, str) else row['sha256']
        if not p.is_file():
            missing.append(name)
        elif sha(p) != expected:
            differs.append(name)
    return dict(expected=len(records), missing=missing, different=differs,
                passed=not missing and not differs)


def audit():
    tracked = set(file_names('ls-files', '-z'))
    public = sorted(tracked | set(file_names('ls-files', '--others', '--exclude-standard', '-z')))
    freeze = json.loads((ROOT / 'Docs/runtime-freeze.json').read_text())
    legacy = ROOT.parent / 'LegacyPrivate/LegacyPublish'
    backup = ROOT.parent / 'LegacyPrivate/BackupBundle'
    result = dict(schema='merchant-knights-delivery-audit-1',
                  createdAt=datetime.now(timezone.utc).isoformat(),
                  scope='worktree and current index; no remote or historical secret clearance',
                  head=git('rev-parse', 'HEAD').strip(), blockers=[])
    result['frozenBaseline'] = verify_hashes(legacy, freeze)
    transfer_path = backup / 'TRANSFER_MANIFEST.json'
    if transfer_path.is_file():
        transfer = json.loads(transfer_path.read_text())['files']
        # Validate everything consumed by prepare_native_authority, including JSON
        # files outside the 388-file freeze and the original oracle adapter.
        needed = {'LegacySource/tests/campaign-v1/json.lua'}
        if (legacy / 'assets').exists():
            needed |= {'LegacyPublish/' + p.relative_to(legacy).as_posix()
                       for p in (legacy / 'assets').rglob('*.json')
                       if p.relative_to(legacy / 'assets').parts[0] not in ('saves', 'scenarios')}
        missing_records = sorted(needed - transfer.keys())
        records = {k: transfer[k] for k in needed if k in transfer}
        result['extraOriginalInputs'] = verify_hashes(backup, {k: v for k,v in records.items() if k.startswith('LegacySource/')})
        runtime_records = {k.removeprefix('LegacyPublish/'): v for k,v in records.items() if k.startswith('LegacyPublish/')}
        result['runtimeJsonInputs'] = verify_hashes(legacy, runtime_records)
        result['unmanifestedInputs'] = missing_records
        result['transferManifest'] = {'path': '../LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json', 'sha256': sha(transfer_path),
                                      'trust': 'Local verified handoff required; hash inventory is integrity evidence, not distribution authorization.'}
    else:
        result['extraOriginalInputs'] = {'passed': False, 'missing': ['TRANSFER_MANIFEST.json']}
        result['runtimeJsonInputs'] = {'passed': False}
        result['unmanifestedInputs'] = []
    lua_source = json.loads((ROOT / 'Docs/lua54-source.json').read_text())
    result['lua54Source'] = verify_hashes(ROOT / 'UnityProject/Assets/Game/Plugins/WebGL/Lua54', lua_source['files'])
    project_version = (ROOT / 'UnityProject/ProjectSettings/ProjectVersion.txt').read_text()
    editor = re.search(r'm_EditorVersion: (.+)', project_version)[1]
    manifest = json.loads((ROOT / 'UnityProject/Packages/manifest.json').read_text())['dependencies']
    lock = json.loads((ROOT / 'UnityProject/Packages/packages-lock.json').read_text())['dependencies']
    unmatched = [k for k,v in manifest.items() if lock.get(k, {}).get('version') != v]
    result['unity'] = {'editor': editor, 'revisionPinned': 'm_EditorVersionWithRevision:' in project_version,
                       'directPackages': len(manifest), 'lockEntries': len(lock), 'unmatchedLock': unmatched,
                       'packageRegistryNetworkOrCacheRequired': True, 'editorLaunched': False}
    tools = {}
    for name in ('lua', 'git-lfs', 'clang', 'unity-editor'):
        local = ROOT.parent / 'Toolchain/bin' / name
        found = str(local) if local.exists() else shutil.which(name)
        tools[name] = dict(available=bool(found), source='sibling Toolchain/bin' if local.exists() else 'PATH')
    result['tools'] = tools
    lfs = ROOT.parent / 'Toolchain/bin/git-lfs'
    executable = str(lfs) if lfs.exists() else shutil.which('git-lfs')
    if executable:
        proc = subprocess.run([executable, 'ls-files', '--json'], cwd=ROOT, capture_output=True, text=True)
        if proc.returncode == 0:
            entries = json.loads(proc.stdout)['files']
            bad = []
            for row in entries:
                p = ROOT / row['name']
                if not p.is_file() or sha(p) != row['oid']:
                    bad.append(row['name'])
            result['lfs'] = dict(indexEntries=len(entries), missingOrDifferent=bad, passed=not bad,
                                 verification='SHA256 of materialized worktree files versus index LFS OID; no fsck repair')
        else:
            result['lfs'] = dict(passed=False, errorType='git-lfs-ls-files-failed')
    else:
        result['lfs'] = dict(passed=False, errorType='git-lfs-unavailable')
    assets = [n for n in public if n.startswith('UnityProject/Assets/') and not n.endswith('.meta') and (ROOT/n).is_file()]
    expected_meta = set()
    for name in assets:
        path = Path(name)
        expected_meta.add(name + '.meta')
        for parent in path.parents:
            if parent.as_posix() == 'UnityProject/Assets':
                break
            expected_meta.add(parent.as_posix() + '.meta')
    missing_meta = sorted(n for n in expected_meta if not (ROOT/n).is_file())
    untracked_meta = sorted(n for n in expected_meta if (ROOT/n).is_file() and n not in tracked)
    orphan_meta = []
    # Generated-resource .meta deliberately survives an absent generated payload.
    for n in tracked:
        if n.endswith('.meta') and n.startswith('UnityProject/Assets/'):
            payload = ROOT/n[:-5]
            if not payload.exists() and payload.name not in RESOURCE_NAMES and not any(n.startswith(g) for g in GENERATED):
                orphan_meta.append(n)
    result['unityMeta'] = dict(missing=missing_meta, notYetTracked=untracked_meta, unexplainedOrphan=sorted(orphan_meta),
                               generatedTreeMetas='Ignored with generated trees; Unity import required after preparation. Imported assets GUID stability is not proven by this static check.')
    sensitive = []
    name_pattern = re.compile(r'(^|/)(?:\.env(?:\..+)?|[^/]*private[^/]*|[^/]*credential[^/]*|[^/]*secret[^/]*|id_rsa|id_ed25519)(?:$|/)|\.(?:keystore|jks|p12|mobileprovision|ulf|alf)$', re.I)
    patterns = {
        'private-key': re.compile(rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),
        'github-token': re.compile(rb'\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})\b'),
        'aws-access-id': re.compile(rb'\bAKIA[0-9A-Z]{16}\b'),
        'credential-url': re.compile(rb'https?://[^\s/:]{2,}:[^\s/@]{4,}@'),
        'literal-api-secret': re.compile(rb'''(?i)(?:api[_-]?key|access[_-]?token|client[_-]?secret)\s*[=:]\s*["'][A-Za-z0-9_\-]{24,}["']'''),
    }
    for n in public:
        p = ROOT/n
        if name_pattern.search(n) and not n.endswith('.env.example'):
            sensitive.append(dict(file=n, type='sensitive-filename-review'))
        if p.is_file() and p.stat().st_size <= 8_000_000 and p.suffix.lower() not in ('.blend','.png','.ttf','.jpg','.dll','.dylib'):
            raw = p.read_bytes()
            for label, pattern in patterns.items():
                if pattern.search(raw):
                    sensitive.append(dict(file=n, type=label))
    excluded = ['LegacyPrivate/probe', '.env', 'Captures/probe', '.local-fixtures/probe', '.local-evidence/probe',
                'UnityProject/Assets/Game/Imported/probe', 'UnityProject/Assets/Game/Calibration/probe']
    excluded += ['UnityProject/Assets/Game/Resources/' + n for n in RESOURCE_NAMES]
    ignored = subprocess.run(['git', 'check-ignore', '--stdin'], input='\n'.join(excluded)+'\n', cwd=ROOT, capture_output=True, text=True).stdout.splitlines()
    result['publicSurface'] = dict(candidateFiles=len(public), findings=sensitive,
                                  unexpectedlyVisibleIgnoredInputs=sorted(set(excluded)-set(ignored)),
                                  legacyPrivateTracked=sorted(n for n in tracked if n.startswith('LegacyPrivate/')),
                                  limits='Heuristic worktree scan only. Does not prove every secret/private chapter absent; historic Git objects and ownership require separate review.')
    integrity = json.loads((ROOT/'ArtSource/source-integrity.json').read_text())
    art_records = dict(integrity['files'])
    art_records.update({row['packedPath']: row['sha256'] for row in integrity['editable']})
    result['artSource'] = dict(integrity=verify_hashes(ROOT/'ArtSource', art_records),
                              editableScenes=len(integrity['editable']), completeGameCoverage=False,
                              independentOpen={'status':'previously recorded only; not rerun', 'tool':'Blender 5.1.2',
                                               'evidence':'ArtSource/source-integrity.json',
                                               'dependencies':'Editable scenes record embedded images; original scenes retain shared external texture paths. Preserve Original/assets and relative directories.',
                                               'exportReimport':'pending'},
                              uncoveredTypes=['retained building bases/interiors', 'actors/rigs/animation', 'props/tools/production machinery', 'terrain/environment', 'UI/font/audio'],
                              rights='Per-asset public redistribution evidence is not recorded in a complete reviewed manifest. AGPL code and integrity hashes do not license all binary assets.')
    for key in ('frozenBaseline', 'extraOriginalInputs', 'runtimeJsonInputs', 'lua54Source', 'lfs'):
        if not result[key]['passed']:
            result['blockers'].append(key)
    if result['unmanifestedInputs']:
        result['blockers'].append('unmanifested-original-inputs')
    if unmatched or missing_meta:
        result['blockers'].append('package-lock-or-meta')
    if sensitive or result['publicSurface']['unexpectedlyVisibleIgnoredInputs']:
        result['blockers'].append('public-surface-review')
    for name in ('lua', 'clang'):
        if not tools[name]['available']:
            result['blockers'].append('missing-tool-' + name)
    if not result['artSource']['integrity']['passed']:
        result['blockers'].append('art-source-integrity')
    snapshot = ROOT/'Docs/validation/delivery-snapshot.json'
    if snapshot.is_file():
        previous = json.loads(snapshot.read_text())
        drift = [row['script'] for row in previous.get('steps', [])
                 if not (ROOT/row['script']).is_file() or sha(ROOT/row['script']) != row['scriptSHA256']]
        result['previousPreparation'] = dict(scriptDrift=drift,
                                            scope='Script hashes only; dependent adapter/runtime changes still require fresh preparation and Unity validation.')
    result['releaseBlockers'] = ['whole-game-art-source-coverage', 'per-asset-redistribution-rights-review',
                                 'clean-checkout-full-preparation-and-Unity-build', 'complete-game-acceptance',
                                 'historical-git-private-content-review']
    if untracked_meta:
        result['releaseBlockers'].append('new-meta-not-yet-committed')
    result['preflightPassed'] = not result['blockers']
    result['releaseReady'] = False
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=ROOT/'Docs/validation/delivery-audit.json')
    parser.add_argument('--release', action='store_true', help='fail while any release blocker remains')
    args = parser.parse_args()
    report = audit()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n')
    print(json.dumps(dict(preflightPassed=report['preflightPassed'], releaseReady=False, blockers=report['blockers'],
                          releaseBlockers=report['releaseBlockers']), ensure_ascii=False))
    return 0 if report['preflightPassed'] and not args.release else 1

if __name__ == '__main__':
    sys.exit(main())
