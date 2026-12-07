#!/usr/bin/env python3
"""Compile matrix capture C# without launching Unity/GPU."""
from pathlib import Path
import hashlib,json,subprocess
ROOT=Path(__file__).resolve().parents[1]
base=Path.home()/'Applications/Unity/Hub/Editor/2022.3.62f1c1/Unity.app/Contents'
refs=[p for p in(base/'Managed/UnityEngine').glob('*.dll')if p.name not in('UnityEngine.dll','UnityEditor.dll')]+[base/'MonoBleedingEdge/lib/mono/4.5/Facades/netstandard.dll']
refs += [ROOT/'UnityProject/Library/ScriptAssemblies'/name for name in('MerchantKnights.Core.dll','MerchantKnights.Runtime.dll','MerchantKnights.Editor.dll')]
refs += [ROOT/'UnityProject/Library/PackageCache/com.unity.nuget.newtonsoft-json@3.2.1/Runtime/Newtonsoft.Json.dll']
source=ROOT/'Tools/delivery_animation_matrix_capture.cs';out=ROOT/'.local-evidence/animation-matrix-staging';out.mkdir(parents=True,exist_ok=True)
r=subprocess.run([str(base/'MonoBleedingEdge/bin/mono'),str(base/'MonoBleedingEdge/lib/mono/msbuild/Current/bin/Roslyn/csc.exe'),'-nologo','-target:library','-out:'+str(out/'AnimationMatrixCpuCompile.dll')]+['-r:'+str(p)for p in refs]+[str(source)],text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
(out/'compile.log').write_text(r.stdout);report=dict(schema='original-animation-matrix-cpu-compile-1',passed=r.returncode==0,sourceSHA256=hashlib.sha256(source.read_bytes()).hexdigest(),UnityLaunched=False,GPU=False,EditorCaptureExecuted=False)
(ROOT/'Docs/validation/delivery-animation-matrix-cpu-compile.json').write_text(json.dumps(report,indent=2)+'\n');print(r.stdout);print(json.dumps(report));raise SystemExit(r.returncode)
