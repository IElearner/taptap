#!/usr/bin/env python3
"""Reopen/export an existing isolated Serf maintenance bundle, without LegacyPrivate.

No scene save or runtime replacement. Requires Blender5.1.2 and numeric Python.
"""
import argparse
import sys
if sys.flags.optimize:raise RuntimeError("Do not disable integrity assertions with Python optimization.")
import hashlib
import json
from pathlib import Path
import subprocess

def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('bundle',type=Path);p.add_argument('--blender',type=Path,required=True);p.add_argument('--numeric-python',type=Path,required=True);args=p.parse_args()
 root=args.bundle.resolve();manifest=json.loads((root/'MAINTENANCE_MANIFEST.json').read_text())
 for r in manifest['files']:
  target=(root/r['target']).resolve()
  assert target.is_relative_to(root) and target.is_file() and digest(target)==r['sha256'],r['target']
 version=subprocess.check_output([str(args.blender),'--version'],text=True).splitlines()[0];assert version=='Blender 5.1.2'
 blend=root/manifest['blend'];before=digest(blend)
 for script,arguments in [('delivery_blend_inspect.py',[root/'offline-open.json',root]),('delivery_serf_pose.py',[root])]:
  with (root/(script+'.offline.log')).open('w') as log:
   subprocess.run([str(args.blender),'--background','--factory-startup','--disable-autoexec','--python-exit-code','9',str(blend),'--python',str(root/'maintenance-tools'/script),'--',*map(str,arguments)],cwd=root,check=True,stdout=log,stderr=subprocess.STDOUT)
 opened=json.loads((root/'offline-open.json').read_text());assert not opened['unresolvedImages'] and not opened['libraries']
 with (root/'offline-roundtrip.log').open('w') as log:
  subprocess.run([str(args.numeric_python),str(root/'maintenance-tools/delivery_serf_compare.py'),str(root)],cwd=root,check=True,stdout=log,stderr=subprocess.STDOUT)
 assert digest(blend)==before
 result=json.loads((root/'roundtrip-result.json').read_text());result['offlineBundleOnly']=True;result['sourceUnchanged']=True
 (root/'offline-result.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result))
if __name__=='__main__':main()
