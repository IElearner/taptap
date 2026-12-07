#!/usr/bin/env python3
"""Verify a maintenance candidate archive using only its own manifest.

Does not require BackupBundle, LegacyPrivate, Blender, or the original source.
Content completeness/openability are intentionally separate from file integrity.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import sys


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive',type=Path)
    args=p.parse_args();base=args.archive.resolve()
    data=json.loads((base/'MAINTENANCE_MANIFEST.json').read_text())
    failures=[]
    for row in data['files']:
        name=row['target'];path=PurePosixPath(name);target=base/name
        if path.is_absolute() or '..' in path.parts or '\\' in name or not target.resolve().is_relative_to(base):
            failures.append(dict(file=name,type='unsafe-path'));continue
        if not target.is_file():failures.append(dict(file=name,type='missing-file'));continue
        h=hashlib.sha256()
        with target.open('rb') as stream:
            for part in iter(lambda:stream.read(1024*1024),b''):h.update(part)
        if h.hexdigest()!=row['sha256'] or target.stat().st_size!=row['bytes']:
            failures.append(dict(file=name,type='content-mismatch'))
    print(json.dumps(dict(schema='merchant-knights-art-archive-verification-1',files=len(data['files']),
                          passed=not failures,failures=failures,requiresOriginalBackup=False,
                          independentOpenVerified=bool(data.get('independentOpenVerified') and (base/data.get('independentOpenEvidence','OPEN_VALIDATION.json')).is_file()),wholeGameComplete=bool(data.get('wholeGameComplete'))),ensure_ascii=False))
    return 1 if failures else 0

if __name__=='__main__':sys.exit(main())
