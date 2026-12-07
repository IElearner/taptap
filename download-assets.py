#!/usr/bin/env python3
"""Download the unchanged 3.25 GB migration archive from GitHub and reassemble it.

Python 3.9+ and curl are required. No login, Maker build, model or animation changes.
"""
import argparse
import concurrent.futures
import hashlib
import json
import subprocess
from pathlib import Path
from urllib.parse import urlparse

MANIFEST_URL = 'https://raw.githubusercontent.com/IElearner/taptap/handoff-assets/asset-download-manifest.json'
EXPECTED_SHA256 = '91cd2469a546aa1e6f4ae65bce102f20ad6c7b8ef1f15db342e360fc316b17e9'


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for b in iter(lambda: f.read(1024 * 1024), b''):
            h.update(b)
    return h.hexdigest()


def valid(path, row):
    return path.is_file() and path.stat().st_size == row['bytes'] and digest(path) == row['sha256']


def safe_name(name):
    if not name or Path(name).name != name or name in {'.', '..'} or '\\' in name:
        raise ValueError('Unsafe download filename')
    return name


def fetch(row, folder):
    name = safe_name(row['name'])
    url = urlparse(row['url'])
    if url.scheme != 'https' or url.netloc != 'raw.githubusercontent.com' or not url.path.startswith('/IElearner/taptap/'):
        raise ValueError('Unexpected download host or repository')
    final = folder / name
    if valid(final, row):
        print('Already verified:', name, flush=True)
        return final
    if final.exists():
        raise RuntimeError('Existing file differs; preserve it and investigate: ' + str(final))
    partial = final.with_name(final.name + '.partial')
    if valid(partial, row):
        partial.rename(final)
        return final
    if partial.exists() and partial.stat().st_size >= row['bytes']:
        raise RuntimeError('Invalid partial file: ' + str(partial))
    print('Downloading:', name, flush=True)
    args = ['curl', '--fail', '--location', '--silent', '--show-error', '--proto', '=https',
            '--retry', '3', '--retry-delay', '3', '--max-time', '600', '--continue-at', '-',
            '--output', str(partial), row['url']]
    r = subprocess.run(args)
    if r.returncode == 33 and partial.exists():
        # Some raw CDN edges do not support resume. Restart only this generated partial.
        partial.unlink()
        r = subprocess.run(args)
    if r.returncode:
        raise RuntimeError('Download failed: ' + name + '; rerun to resume completed pieces')
    if not valid(partial, row):
        raise RuntimeError('Part size/SHA256 mismatch: ' + name)
    partial.rename(final)
    print('Verified:', name, flush=True)
    return final


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--destination', type=Path, default=Path.cwd() / 'merchant-knights-assets-download')
    ap.add_argument('--workers', type=int, choices=range(1, 5), default=3)
    ap.add_argument('--keep-parts', action='store_true')
    args = ap.parse_args()
    dest = args.destination.expanduser().resolve()
    dest.mkdir(parents=True, exist_ok=True)
    raw = subprocess.check_output(['curl', '--fail', '--location', '--silent', '--show-error',
                                   '--proto', '=https', '--retry', '3', '--max-time', '60', MANIFEST_URL])
    manifest = json.loads(raw)
    archive = manifest['archive']
    if archive['sha256'] != EXPECTED_SHA256 or sum(p['bytes'] for p in manifest['parts']) != archive['bytes']:
        raise RuntimeError('Unexpected original archive or incomplete manifest')
    target = dest / safe_name(archive['name'])
    if valid(target, archive):
        print('Complete archive already verified:', target)
        return
    if target.exists():
        raise RuntimeError('Existing archive differs; do not overwrite: ' + str(target))
    parts_dir = dest / 'parts'
    parts_dir.mkdir(exist_ok=True)
    pool = concurrent.futures.ThreadPoolExecutor(max_workers=args.workers)
    futures = [pool.submit(fetch, row, parts_dir) for row in manifest['parts']]
    try:
        for f in concurrent.futures.as_completed(futures):
            f.result()
    except BaseException:
        pool.shutdown(wait=True, cancel_futures=True)
        raise
    else:
        pool.shutdown()
    print('Joining and verifying the original archive...', flush=True)
    h = hashlib.sha256()
    size = 0
    partial = target.with_name(target.name + '.partial')
    with partial.open('wb') as out:
        for row in manifest['parts']:
            with (parts_dir / row['name']).open('rb') as f:
                for b in iter(lambda: f.read(1024 * 1024), b''):
                    out.write(b)
                    h.update(b)
                    size += len(b)
    if size != archive['bytes'] or h.hexdigest() != EXPECTED_SHA256:
        raise RuntimeError('Reassembled archive failed SHA256 verification')
    partial.rename(target)
    (dest / 'asset-download-manifest.json').write_bytes(raw)
    if not args.keep_parts:
        for row in manifest['parts']:
            (parts_dir / row['name']).unlink()
        try:
            parts_dir.rmdir()
        except OSError:
            pass
    print('Complete archive verified:', target)
    print('SHA256:', EXPECTED_SHA256)
    print('Extract and validate using the existing handoff instructions. No game or Blender work was performed.')


if __name__ == '__main__':
    main()
