#!/usr/bin/env python3
"""CPU-only relocation, exact raw roundtrip and isolated vertex edit proof."""
import argparse
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def main():
 p=argparse.ArgumentParser();p.add_argument('--archive',type=Path,required=True);p.add_argument('--blender',type=Path,default=Path.home()/'Applications/Blender 5.1.app/Contents/MacOS/Blender');p.add_argument('--numeric-python',type=Path,default=ROOT.parent/'Toolchain/numeric-oracle/bin/python');a=p.parse_args();base=Path(tempfile.mkdtemp(prefix='mk-urho-derived-independent-'));pack=base/'InitialPackage';shutil.copytree(a.archive,pack);env=dict(os.environ,OPENBLAS_NUM_THREADS='1',OMP_NUM_THREADS='1');records=[]
 def run(command):
  r=subprocess.run(command,cwd=base,env=env,capture_output=True,text=True);assert r.returncode==0,r.stdout+r.stderr
 for name in json.loads((pack/'SPECS.json').read_text()):
  run([sys.executable,str(pack/'maintenance-tools/native_editable_maintain.py'),'create','--id',name,'--blender',str(a.blender)]);print('created',name,flush=True)
 moved=base/'RelocatedPackage';pack.rename(moved);pack=moved
 module=importlib.util.spec_from_file_location('native_editable_binary',ROOT/'Tools/native_editable_binary.py');binary=importlib.util.module_from_spec(module);module.loader.exec_module(binary);specs=json.loads((pack/'SPECS.json').read_text())
 for name in specs:
  record={'id':name,'creation':json.loads((pack/'Editable'/(name+'.json')).read_text())}
  for mode in ['roundtrip','edit-proof']:
   out=base/'results'/name/mode;run([sys.executable,str(pack/'maintenance-tools/native_editable_maintain.py'),mode,'--id',name,'--blender',str(a.blender),'--numeric-python',str(a.numeric_python),'--output',str(out)]);r=json.loads((out/'roundtrip.json').read_text());record[mode]=r
   if mode=='roundtrip':assert r['unchangedModelByteExact']and all(v['byteExact']for v in r['materials'])
   else:
    assert r['positionEdits']==1 and not r['unchangedModelByteExact']and r['topologyPreserved'];original=binary.model(pack/'Original/assets'/specs[name]['model']);changed=(out/Path(specs[name]['model']).name).read_bytes();allowed=set(range(original['boundsAt'],original['boundsAt']+24))
    for v in original['buffers']:
     for i in range(v['count']):allowed.update(range(v['start']+i*v['stride']+v['attrs'][(0,0)]['offset'],v['start']+i*v['stride']+v['attrs'][(0,0)]['offset']+12))
    differences={i for i,(x,y)in enumerate(zip(original['raw'],changed))if x!=y};assert differences and differences<=allowed;record['isolatedEditOnlyPositionAndBoundsBytes']=True
   if(out/'animation-validation.json').exists():record[mode+'Animation']=json.loads((out/'animation-validation.json').read_text())
   print(mode,name,'byteExact',r['unchangedModelByteExact'],'positionEdits',r['positionEdits'],flush=True)
  records.append(record)
 report={'schema':'original-urho-derived-editable-validation-1','origin':'DERIVED_FROM_ORIGINAL_URHO_NOT_RECOVERED_SOURCE','originalAuthoringSourceRecovered':False,'copiedAndRelocatedOutsideProject':True,'requiresLegacyPrivate':False,'representatives':records,'workspaceRoot':str(base),'rendered':False,'gpuLaunched':False,'runtimeAssetsChanged':False};(ROOT/'Docs/validation/derived-editable-validation.json').write_text(json.dumps(report,indent=2)+'\n');print('DERIVED_EDITABLE_NUMERIC_PASS',base,flush=True)
if __name__=='__main__':main()
