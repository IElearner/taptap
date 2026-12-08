#!/usr/bin/env python3
"""Negative archive checks in a temporary view; never mutate real pack/originals."""
import contextlib,io,json,tempfile
from pathlib import Path
import delivery_frozen_inputs as package
ROOT=package.ROOT;actual=package.PACKAGE;checks=[]
with tempfile.TemporaryDirectory(prefix='frozen-input-negative-',dir=ROOT/'.local-evidence')as directory:
 base=Path(directory);view=base/'package';view.mkdir();manifest=json.loads((actual/'manifest.json').read_text());raw=json.dumps(manifest)
 (view/'manifest.json').write_text(raw);(view/'ReviewCode').symlink_to(actual/'ReviewCode',target_is_directory=True)
 for row in manifest['chunks']:(view/row['file']).symlink_to(actual/row['file'])
 def rejects(label,fn):
  try:
   with contextlib.redirect_stdout(io.StringIO()):fn()
  except(AssertionError,ValueError,OSError):checks.append(dict(case=label,passed=True));return
  raise AssertionError('Unsafe input accepted '+label)
 first=view/manifest['chunks'][0]['file'];first.unlink();rejects('missing-LFS-part',lambda:package.verify(view))
 first.write_text('version https://git-lfs.github.com/spec/v1\noid sha256:'+'0'*64+'\nsize 67108864\n');rejects('unrestored-LFS-pointer',lambda:package.verify(view));first.unlink();first.symlink_to(actual/first.name)
 damaged=json.loads(raw);damaged['entries'][0]['path']='../escape';(view/'manifest.json').write_text(json.dumps(damaged));rejects('entry-path-traversal',lambda:package.restore(view,base/'unsafe-destination'));assert not(base/'escape').exists();(view/'manifest.json').write_text(raw)
 destination=base/'occupied';destination.mkdir();(destination/'sentinel').write_text('keep');rejects('existing-input-root-not-overwritten',lambda:package.restore(view,destination));assert(destination/'sentinel').read_text()=='keep'and len(list(destination.iterdir()))==1
report=dict(schema='frozen-reconstruction-input-negative-1',passed=True,checks=checks,realPackageModified=False,existingOriginalsModified=False,UnityLaunched=False,GPU=False)
(ROOT/'Docs/validation/delivery-frozen-input-negative.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
