#!/usr/bin/env python3
"""Standalone selected-source maintenance; only manifest-relative local inputs."""
import argparse,json,hashlib,subprocess,tempfile,sys,shutil
from pathlib import Path,PurePosixPath
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 parser=argparse.ArgumentParser();parser.add_argument('command',choices=('verify','open','convert','workspace'));parser.add_argument('--archive',type=Path,default=Path(__file__).resolve().parents[1]);parser.add_argument('--source');parser.add_argument('--blender',type=Path);parser.add_argument('--numeric-python',type=Path);parser.add_argument('--output',type=Path);a=parser.parse_args();root=a.archive.resolve();m=json.loads((root/'MAINTENANCE_MANIFEST.json').read_text())
 for row in m['files']:
  n=PurePosixPath(row['target']);assert not n.is_absolute()and '..'not in n.parts
  path=root/n;assert path.resolve().is_relative_to(root)and path.is_file()and digest(path)==row['sha256'],str(n)
 if a.command=='verify':print(json.dumps({'files':len(m['files']),'sources':len(m['sources']),'passed':True,'requiresLegacyPrivate':False}));return 0
 assert a.blender and a.blender.is_file(),'Pass explicit Blender executable'
 a.blender=a.blender.resolve()
 if a.numeric_python:a.numeric_python=a.numeric_python.absolute()
 if a.source:assert a.source in {s['source']for s in m['sources']},'Only adopted source paths are accepted'
 if a.command=='convert':assert a.source and a.numeric_python,'Conversion requires --source and pinned numeric Python'
 output=a.output.resolve()if a.output else Path(tempfile.mkdtemp(prefix='maintained-art-'));assert not output.is_relative_to(root),'No outputs inside immutable archive';output.mkdir(parents=True,exist_ok=True);report=output/'open.json';assert not report.exists(),'Use a fresh workspace; refusing overwrite'
 if a.command=='workspace':
  assert a.source,'Workspace requires an adopted source'
  bundle=output/'Archive';assert not bundle.exists(),'Use a fresh workspace';shutil.copytree(root,bundle);root=bundle
 tools=root/'maintenance-tools';arguments=[str(a.blender),'--background','--factory-startup','--disable-autoexec','--threads','1','--python-exit-code','9','--python',str(tools/'open_scene.py'),'--',str(root),str(report)]
 if a.source:arguments.append(a.source)
 if a.command=='convert':arguments.append('sample')
 if a.command=='workspace':arguments.extend(['save',str(output/'Editable'/(Path(a.source).stem+'-'+hashlib.sha256(a.source.encode()).hexdigest()[:10]+'.blend'))])
 with(output/'blender.log').open('w')as log:subprocess.run(arguments,cwd=output,check=True,stdout=log,stderr=subprocess.STDOUT)
 if a.command=='convert':subprocess.run([str(a.numeric_python),str(tools/'convert_native.py'),str(root),a.source,str(output)],cwd=output,check=True)
 print(json.dumps({'output':str(output),'originalFilesUnchanged':True,'requiresLegacyPrivate':False,'rendered':False}));return 0
if __name__=='__main__':raise SystemExit(main())
