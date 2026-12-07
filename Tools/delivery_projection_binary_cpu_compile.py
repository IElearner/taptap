#!/usr/bin/env python3
"""Compile projection Editor regression against current Core without Unity/GPU."""
import hashlib,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
BASE=Path.home()/'Applications/Unity/Hub/Editor/2022.3.62f1c1/Unity.app/Contents'
OUT=ROOT/'.local-evidence/projection-binary-staging';OUT.mkdir(parents=True,exist_ok=True)
cache=ROOT/'UnityProject/Library/PackageCache'
net=BASE/'MonoBleedingEdge/lib/mono/4.5/Facades/netstandard.dll'
newton=next(cache.glob('com.unity.nuget.newtonsoft-json@*/Runtime/Newtonsoft.Json.dll'))
nunit=next(cache.glob('com.unity.ext.nunit@*/net35/unity-custom/nunit.framework.dll'))
compiler=[str(BASE/'MonoBleedingEdge/bin/mono'),str(BASE/'MonoBleedingEdge/lib/mono/msbuild/Current/bin/Roslyn/csc.exe'),'-nologo','-target:library']
def compile(target,refs,sources):
 p=subprocess.run(compiler+['-out:'+str(target)]+['-r:'+str(p)for p in refs]+[str(p)for p in sources],text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 (OUT/(target.stem+'-compile.log')).write_text(p.stdout)
 if p.returncode:raise RuntimeError(p.stdout)
core=OUT/'MerchantKnights.Core.dll'
compile(core,[net,newton],(ROOT/'UnityProject/Assets/Game/Core').glob('*.cs'))
refs=list((BASE/'Managed/UnityEngine').glob('*.dll'))+[net,core,newton,nunit,ROOT/'UnityProject/Library/ScriptAssemblies/MerchantKnights.Runtime.dll']
source=ROOT/'Tools/delivery_projection_binary_tests.cs'
compile(OUT/'ProjectionTestsCpuCompile.dll',refs,[source])
report=dict(passed=True,sourceSHA256=hashlib.sha256(source.read_bytes()).hexdigest(),UnityLaunched=False,GPU=False,EditorTestsExecuted=False)
(ROOT/'Docs/validation/delivery-projection-binary-test-compile.json').write_text(json.dumps(report,indent=2)+'\n')
print('PROJECTION_EDITOR_TEST_CPU_COMPILE_PASS')
