#!/usr/bin/env python3
"""Standalone maintenance of actual adopted ORIGINAL Urho-derived editable data."""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
from pathlib import Path
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 p=argparse.ArgumentParser();p.add_argument('command',choices=['verify','workspace','locate','create-models','create-buildings','roundtrip-models','roundtrip-buildings','export-models','export-buildings','edit-proof-building','edit-proof-models','numeric']);p.add_argument('--archive',type=Path,default=Path(__file__).resolve().parents[1]);p.add_argument('--output',type=Path);p.add_argument('--blender',type=Path);p.add_argument('--numeric-python',type=Path);p.add_argument('--id',action='append',default=[]);a=p.parse_args();root=a.archive.resolve();manifest=json.loads((root/'MAINTENANCE_MANIFEST.json').read_text())
 for row in manifest['files']:
  path=root/row['target'];assert path.resolve().is_relative_to(root)and sha(path)==row['sha256'],row['target']
 if a.command=='verify':print(json.dumps({'passed':True,'files':len(manifest['files']),'summary':manifest['summary'],'origin':manifest['origin'],'requiresLegacyPrivate':False}));return
 if a.command=='workspace':
  assert a.output and not a.output.exists()and not a.output.resolve().is_relative_to(root);shutil.copytree(root,a.output);print(a.output.resolve());return
 if a.command=='locate':print((root/'BINDINGS.json').read_text());return
 assert a.output;out=a.output.resolve();assert not out.is_relative_to(root),'Use external output for validation/export';out.mkdir(parents=True,exist_ok=True)
 if a.command=='numeric':
  assert a.numeric_python;specs=json.loads((root/'SPECS.json').read_text());rows=[]
  for identity,spec in sorted(specs.items()):
   if not spec.get('animations')or(a.id and identity not in a.id):continue
   target=out/identity;assert target.is_dir();result=subprocess.run([str(a.numeric_python.absolute()),str(root/'maintenance-tools/native_editable_numeric.py'),str(root),identity,str(target)],env={**os.environ,'OPENBLAS_NUM_THREADS':'1','OMP_NUM_THREADS':'1'},capture_output=True,text=True);report=target/'animation-validation.json';row=json.loads(report.read_text())if report.is_file()else{'id':identity,'passed':False,'error':result.stderr};rows.append(row);print('DERIVED_NUMERIC',identity,row['passed'],flush=True)
  (out/'NUMERIC.json').write_text(json.dumps({'passed':all(r['passed']for r in rows),'models':len(rows),'rows':rows},indent=2)+'\n');assert all(r['passed']for r in rows);return
 assert a.blender and a.blender.is_file();command=['nice','-n','10',str(a.blender),'--background','--factory-startup','--disable-autoexec','--threads','1','--python-exit-code','9','--python',str(root/'maintenance-tools/native_editable_bulk_worker.py'),'--',a.command,str(root),str(out),*a.id]
 with(out/(a.command+'.log')).open('w')as log:subprocess.run(command,stdout=log,stderr=subprocess.STDOUT,check=True)
 print(json.dumps({'passed':True,'batch':str(out/'BATCH.json'),'rendered':False,'requiresLegacyPrivate':False}))
if __name__=='__main__':main()
