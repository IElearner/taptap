#!/usr/bin/env python3
"""Standalone clearly-derived Blender scene creation and faithful Urho export."""
import argparse
import hashlib
import json
import subprocess
import sys
import shutil
from pathlib import Path
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 p=argparse.ArgumentParser();p.add_argument('command',choices=['verify','create','roundtrip','export','edit-proof','workspace']);p.add_argument('--archive',type=Path,default=Path(__file__).resolve().parents[1]);p.add_argument('--id');p.add_argument('--blender',type=Path);p.add_argument('--numeric-python',type=Path);p.add_argument('--output',type=Path);a=p.parse_args();root=a.archive.resolve();m=json.loads((root/'MAINTENANCE_MANIFEST.json').read_text())
 for r in m['files']:
  path=root/r['target'];assert path.resolve().is_relative_to(root)and sha(path)==r['sha256'],r['target']
 if a.command=='verify':print(json.dumps({'passed':True,'origin':m['origin'],'originalAuthoringSourcesRecovered':False,'requiresLegacyPrivate':False,'files':len(m['files'])}));return
 if a.command=='workspace':
  assert a.output and not a.output.exists()and not a.output.resolve().is_relative_to(root),'Choose a fresh workspace outside the immutable archive';shutil.copytree(root,a.output);print(json.dumps({'workspace':str(a.output.resolve()),'edit':'Editable/*.blend and Editable/Materials original XML copies','origin':'derived-editable-original-Urho','requiresLegacyPrivate':False}));return
 specs=json.loads((root/'SPECS.json').read_text());assert a.id in specs and a.blender and a.blender.is_file();spec=specs[a.id]
 if a.command=='create':out=root/'Editable'/(a.id+'.blend');out.parent.mkdir(parents=True,exist_ok=True);mode='create';log=out.with_suffix('.log')
 else:
  assert a.output;out=a.output.resolve();assert not out.is_relative_to(root)and not out.exists(),'Fresh external output required';out.parent.mkdir(parents=True,exist_ok=True);mode='edit-proof'if a.command=='edit-proof'else'export';log=out.with_suffix('.log')
 command=[str(a.blender.resolve()),'--background','--factory-startup','--disable-autoexec','--threads','1','--python-exit-code','9','--python',str(root/'maintenance-tools/native_editable_blender.py'),'--',mode,str(root),a.id,str(out)]
 with log.open('w')as stream:subprocess.run(command,stdout=stream,stderr=subprocess.STDOUT,check=True)
 if a.command!='create'and spec.get('animations'):
  assert a.numeric_python and a.numeric_python.is_file();subprocess.run([str(a.numeric_python.absolute()),str(root/'maintenance-tools/native_editable_numeric.py'),str(root),a.id,str(out)],check=a.command=='roundtrip')
 print(json.dumps({'output':str(out),'origin':'derived-editable-original-Urho','currentRuntimeChanged':False,'requiresLegacyPrivate':False,'rendered':False}))
if __name__=='__main__':main()
