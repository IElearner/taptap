#!/usr/bin/env python3
"""Standalone production-source maintenance; no original backup or Unity needed."""
import argparse
import hashlib
import json
import shutil
import subprocess
import tempfile
from pathlib import Path, PurePosixPath

def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('command',choices=['verify','open','convert','workspace']);p.add_argument('--archive',type=Path,default=Path(__file__).resolve().parents[1]);p.add_argument('--source');p.add_argument('--blender',type=Path);p.add_argument('--numeric-python',type=Path);p.add_argument('--output',type=Path);a=p.parse_args()
 root=a.archive.resolve();manifest=json.loads((root/'MAINTENANCE_MANIFEST.json').read_text())
 for row in manifest['files']:
  name=PurePosixPath(row['target']);assert not name.is_absolute() and '..' not in name.parts
  file=root/name;assert file.resolve().is_relative_to(root) and file.is_file() and sha(file)==row['sha256'],str(name)
 if a.command=='verify':print(json.dumps({'passed':True,'files':len(manifest['files']),'sources':len(manifest['sources']),'requiresLegacyPrivate':False}));return
 assert a.blender and a.blender.is_file(),'Pass an explicit Blender executable'
 selected={s['source'] for s in manifest['sources']}
 if a.source:assert a.source in selected,'Only hash-adopted sources may be selected'
 if a.command in ('workspace','convert'):assert a.source,'Select one adopted source'
 if a.command=='convert':assert a.numeric_python and a.numeric_python.is_file(),'Pass the numeric Python containing pinned numpy/scipy; preserve the venv path'
 out=a.output.resolve() if a.output else Path(tempfile.mkdtemp(prefix='production-source-'));assert not out.is_relative_to(root),'Output must be outside the immutable archive'
 out.mkdir(parents=True,exist_ok=True);report=out/'open.json';assert not report.exists(),'Fresh output workspace required'
 if a.command=='workspace':
  copied=out/'Archive';assert not copied.exists();shutil.copytree(root,copied);root=copied
 args=[str(a.blender.resolve()),'--background','--factory-startup','--disable-autoexec','--threads','1','--python-exit-code','9','--python',str(root/'maintenance-tools/production_open.py'),'--',str(root),str(report)]
 if a.source:args.append(a.source)
 if a.command=='convert':args.append('sample')
 if a.command=='workspace':args.extend(['save',str(out/'Editable'/(Path(a.source).stem+'-'+hashlib.sha256(a.source.encode()).hexdigest()[:10]+'.blend'))])
 with (out/'blender.log').open('w') as log:subprocess.run(args,cwd=out,stdout=log,stderr=subprocess.STDOUT,check=True)
 if a.command=='convert':subprocess.run([str(a.numeric_python.absolute()),str(root/'maintenance-tools/convert_native.py'),str(root),a.source,str(out)],cwd=out,check=True)
 print(json.dumps({'output':str(out),'sourceUnchanged':True,'requiresLegacyPrivate':False,'rendered':False}))
if __name__=='__main__':main()
