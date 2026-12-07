#!/usr/bin/env python3
"""Scan all locally reachable Git blobs; emit filenames/types only, no values.

No remote fetch or mutation. Deletions from the tip do not erase old history.
Term matches require human review and are not evidence of a leaked chapter.
"""
import json
import os
from pathlib import Path
import re
import subprocess
from datetime import datetime, timezone
from delivery_audit import ROOT

patterns = {
    'private-key': re.compile(rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),
    'github-token': re.compile(rb'\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})\b'),
    'aws-access-id': re.compile(rb'\bAKIA[0-9A-Z]{16}\b'),
    'credential-url': re.compile(rb'https?://[^\s/:]{2,}:[^\s/@]{4,}@'),
    'literal-api-secret': re.compile(rb'''(?i)(?:api[_-]?key|access[_-]?token|client[_-]?secret)\s*[=:]\s*["'][A-Za-z0-9_\-]{24,}["']'''),
}
env = {**os.environ, 'GIT_NO_LAZY_FETCH':'1'}
objects = subprocess.check_output(['git','-c','core.quotePath=false','rev-list','--objects','--all','--missing=print'],cwd=ROOT,text=True,env=env).splitlines()
missing_objects = [row for row in objects if row.startswith('?')]
local_objects = subprocess.check_output(['git','cat-file','--batch-all-objects','--batch-check=%(objectname)'],cwd=ROOT,text=True,env=env).splitlines()
local_objects = set(local_objects)
names = {}
for row in objects:
    oid, _, name = row.partition(' ')
    if oid in local_objects:
        names[oid] = name
proc = subprocess.Popen(['git','cat-file','--batch'],cwd=ROOT,stdin=subprocess.PIPE,stdout=subprocess.PIPE,env=env)
findings, skipped, terms = [], [], []
blobs = 0
for oid, name in names.items():
    proc.stdin.write((oid+'\n').encode()); proc.stdin.flush()
    header = proc.stdout.readline().decode().strip().split()
    if len(header) != 3:
        raise RuntimeError('Unexpected git object response')
    kind, size = header[1], int(header[2])
    raw = proc.stdout.read(size); proc.stdout.read(1)
    if kind != 'blob':
        continue
    blobs += 1
    if size > 8_000_000 or b'\0' in raw[:8192]:
        skipped.append({'file':name, 'type':'binary-or-over-size-limit'})
        continue
    for label, pattern in patterns.items():
        if pattern.search(raw):
            findings.append({'file':name,'type':label})
    if name.lower().endswith(('.md','.txt','.json','.yaml','.yml')) and any(term in raw for term in ('私密章节'.encode(),'私密附录'.encode(),'API_KEY'.encode())):
        terms.append({'file':name,'type':'private-content-or-credential-variable-term-review'})
proc.stdin.close(); proc.wait()
report = dict(schema='merchant-knights-delivery-history-1',createdAt=datetime.now(timezone.utc).isoformat(),
              scope='present blobs reachable from local refs; missing promisor objects counted; no fetch or remote clearance',
              scannedBlobs=blobs,unavailablePromisorObjectCount=len(missing_objects),highConfidenceFindings=list({(x['file'],x['type']):x for x in findings}.values()),
              termReview=list({(x['file'],x['type']):x for x in terms}.values()),
              skipped=list({(x['file'],x['type']):x for x in skipped}.values()),
              completePrivateChapterClearance=False,
              limits='Heuristics cannot establish provenance, detect every credential, or determine whether private prose was approved. Binary/LFS objects are excluded from content scan.')
(ROOT/'Docs/validation/delivery-history.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({'scannedBlobs':blobs,'highConfidenceFindings':report['highConfidenceFindings'], 'termReviewFiles':[x['file'] for x in report['termReview']]}, ensure_ascii=False))
raise SystemExit(1 if findings else (2 if missing_objects else 0))
