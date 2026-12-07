#!/usr/bin/env python3
"""Negative rendering-source tests; only disposable ignored files are changed."""
import json,subprocess,sys,tempfile,shutil
from pathlib import Path
from delivery_prepare_visual_pipeline import ROOT,PINNED
cases=[]
with tempfile.TemporaryDirectory(prefix='visual-contract-',dir=ROOT/'.local-evidence')as d:
 d=Path(d);source=d/'sources'
 for name in PINNED:
  dest=source/name;dest.parent.mkdir(parents=True,exist_ok=True);original=ROOT/'.local-evidence/legacy-render-source/Res'/name
  if name=='Shaders/BLGL/BloomHDR.glsl':dest.write_bytes(original.read_bytes()+b'\n// tampered\n')
  else:dest.symlink_to(original)
 tests=[('different-native-bloom-source',[sys.executable,'Tools/delivery_prepare_visual_pipeline.py','--sources',str(source),'--staging',str(d/'pipeline')])]
 ibl=d/'ibl';ibl.mkdir();shutil.copyfile(ROOT/'.local-evidence/visual-ibl-staging/OriginalDaySpecular.default.ktx.bytes',ibl/'OriginalDaySpecular.default.ktx.bytes');path=ibl/'OriginalDaySpecular.default.ktx.bytes';raw=bytearray(path.read_bytes());raw[-1]^=1;path.write_bytes(raw)
 tests.append(('different-original-ibl-byte',[sys.executable,'Tools/delivery_prepare_visual_ibl.py','--staging',str(ibl)]))
 bad=d/'different-native';bad.write_bytes(b'No SDK code');tests.append(('different-native-runtime',[sys.executable,'Tools/delivery_visual_native_audit.py','--runtime',str(bad)]))
 for name,command in tests:
  result=subprocess.run(command,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True);assert result.returncode!=0,name;cases.append({'case':name,'rejected':True})
report={'schema':'legacy-visual-negative-contract-1','cases':cases,'passed':True,'realAssetsModified':False,'sourcePackagesModified':False,'GPU':False,'Unity':False};(ROOT/'Docs/validation/delivery-visual-failure-smoke.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
