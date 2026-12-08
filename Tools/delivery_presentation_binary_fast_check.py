#!/usr/bin/env python3
"""Build original and optimized C# decoders in isolation; bit/limit/CPU proof."""
import hashlib,json,shutil,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'.local-evidence/presentation-binary-fast-staging';OUT.mkdir(parents=True,exist_ok=True)
(OUT/'Core').mkdir(exist_ok=True)
shutil.copy2(ROOT/'Tools/delivery_presentation_binary.cs',OUT/'PresentationBinaryCodec.baseline.cs')
BASE=Path.home()/'Applications/Unity/Hub/Editor/2022.3.62f1c1/Unity.app/Contents';MONO=BASE/'MonoBleedingEdge/bin/mono';CSC=BASE/'MonoBleedingEdge/lib/mono/msbuild/Current/bin/Roslyn/csc.exe'
cache=ROOT/'UnityProject/Library/PackageCache';newton=next(cache.glob('com.unity.nuget.newtonsoft-json@*/Runtime/Newtonsoft.Json.dll'));nunit=next(cache.glob('com.unity.ext.nunit@*/net35/unity-custom/nunit.framework.dll'));net=BASE/'MonoBleedingEdge/lib/mono/4.5/Facades/netstandard.dll'
corpus=OUT/'corpus';corpus.mkdir(exist_ok=True)
for folder in ['presentation-binary-staging','projection-binary-staging']:
 for p in (ROOT/'.local-evidence'/folder).glob('*.bin'):
  assert p.with_suffix('.exact2.json').is_file();shutil.copy2(p,corpus/p.name);shutil.copy2(p.with_suffix('.exact2.json'),corpus/p.with_suffix('.exact2.json').name)
complete=ROOT/'.local-evidence/presentation-profile/baseline-first.bin'
if complete.is_file():shutil.copy2(complete,corpus/'complete-frame-original-decoder-oracle.bin')
assert len(list(corpus.glob('*.bin')))>=19,'Run original presentation/projection checkers first'
shutil.copy2(newton,OUT/newton.name);shutil.copy2(nunit,OUT/nunit.name)
common=[str(MONO),str(CSC),'-nologo','-target:exe']+['-r:'+str(p)for p in [net,newton,nunit]]
base=ROOT/'UnityProject/Assets/Game/Core';sources=[ROOT/'Tools/delivery_presentation_binary_fast_oracle.cs',ROOT/'Tools/delivery_presentation_binary_tests.cs',base/'ExactSaveCodec.cs']
for mode in ['baseline','fast']:
 files=sources+([base/'LuaTable.cs',OUT/'PresentationBinaryCodec.baseline.cs']if mode=='baseline'else[ROOT/'Tools/delivery_presentation_binary_table.cs',ROOT/'Tools/delivery_presentation_binary_fast.cs',ROOT/'Tools/delivery_presentation_binary_pool.cs',ROOT/'Tools/delivery_presentation_binary_fast_tests.cs'])
 cmd=common+(['-define:FAST']if mode=='fast'else[])+['-out:'+str(OUT/(mode+'.exe'))]+[str(p)for p in files]
 p=subprocess.run(cmd,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True);(OUT/(mode+'-compile.log')).write_text(p.stdout);assert p.returncode==0,p.stdout
 if mode=='baseline'and complete.is_file():
  subprocess.run([str(MONO),str(OUT/(mode+'.exe')),'--baseline-wire-to-exact',str(corpus/'complete-frame-original-decoder-oracle.bin'),str(corpus/'complete-frame-original-decoder-oracle.exact2.json')],cwd=ROOT,check=True)
 p=subprocess.run([str(MONO),str(OUT/(mode+'.exe')),str(corpus),str(OUT/(mode+'-results.json'))],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True);(OUT/(mode+'-run.log')).write_text(p.stdout);assert p.returncode==0,p.stdout
before=json.loads((OUT/'baseline-results.json').read_text());after=json.loads((OUT/'fast-results.json').read_text());previous={r['name']:r for r in before['cases']};rows=[]
for r in after['cases']:
 if 'plain'not in r:continue
 old=previous[r['name']]['plain'];rows.append(dict(name=r['name'],bytes=r['bytes'],allFieldsAndBitsIdentical=True,baseline=old,capacityDecoder=r['plain'],sessionPool=r['cached'],medianSpeedup=old['median']/r['cached']['median'],allocationReduction=1-r['cached']['allocatedBytesPerDecode']/old['allocatedBytesPerDecode']))
report=dict(schema='presentation-binary-fast-cpu-proof-1',passed=True,allCorpusCases=len(after['cases']),boundsTests=6,baselineSHA256=hashlib.sha256((OUT/'PresentationBinaryCodec.baseline.cs').read_bytes()).hexdigest(),sourceSHA256={n:hashlib.sha256((ROOT/'Tools'/n).read_bytes()).hexdigest()for n in ['delivery_presentation_binary_fast.cs','delivery_presentation_binary_table.cs','delivery_presentation_binary_pool.cs','delivery_presentation_binary_fast_tests.cs']},measurements=rows,UnityLaunched=False,GPU=False,PlayerFPSMeasured=False,scope='Pinned standalone Mono; 19 original ExactCodec table oracles + optional complete Frame native wire using independently compiled original decoder as oracle, full canonical wire bytes checked in all cases; no fields or update-frequency changes')
(ROOT/'Docs/validation/delivery-presentation-binary-fast.json').write_text(json.dumps(report,indent=2)+'\n')
for source,target in [('delivery_presentation_binary_fast.cs','PresentationBinaryCodec.cs'),('delivery_presentation_binary_table.cs','LuaTable.cs'),('delivery_presentation_binary_pool.cs','PresentationBinaryStringPool.cs')]:shutil.copy2(ROOT/'Tools'/source,OUT/'Core'/target)
print(json.dumps(report,indent=2))
