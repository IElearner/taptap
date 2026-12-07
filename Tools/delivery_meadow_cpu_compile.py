#!/usr/bin/env python3
"""CPU-only C# API check against existing Unity/compiled project references.
Requires a previously compiled project; never launches Unity or runs its code.
"""
from pathlib import Path
import subprocess,json,hashlib
ROOT=Path(__file__).resolve().parents[1]
def main():
 base=Path.home()/'Applications/Unity/Hub/Editor/2022.3.62f1c1/Unity.app/Contents';refs=[p for p in(base/'Managed/UnityEngine').glob('*.dll')if p.name not in('UnityEngine.dll','UnityEditor.dll')]+[base/'MonoBleedingEdge/lib/mono/4.5/Facades/netstandard.dll'];refs += [ROOT/'UnityProject/Library/ScriptAssemblies'/name for name in('MerchantKnights.Core.dll','MerchantKnights.Runtime.dll','MerchantKnights.Editor.dll','UnityEngine.TestRunner.dll')];refs += [ROOT/'UnityProject/Library/PackageCache/com.unity.nuget.newtonsoft-json@3.2.1/Runtime/Newtonsoft.Json.dll',ROOT/'UnityProject/Library/PackageCache/com.unity.ext.nunit@1.0.6/net35/unity-custom/nunit.framework.dll'];assert all(p.is_file()for p in refs),'Requires original Unity install and already compiled project references'
 files=['delivery_meadow_catalog.cs','delivery_meadow_view.cs','delivery_meadow_editor.cs','delivery_meadow_tests.cs'];output=ROOT/'.local-evidence/meadow-staging/MeadowCpuCompile.dll';output.parent.mkdir(parents=True,exist_ok=True)
 command=[str(base/'MonoBleedingEdge/bin/mono'),str(base/'MonoBleedingEdge/lib/mono/msbuild/Current/bin/Roslyn/csc.exe'),'-nologo','-target:library','-out:'+str(output)]+['-r:'+str(p)for p in refs]+[str(ROOT/'Tools'/n)for n in files]
 result=subprocess.run(command,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT);report={'schema':'original-meadow-cpu-compile-1','passed':result.returncode==0,'UnityEditorLaunched':False,'GPU':False,'UnityShaderCompile':False,'requiresPreviouslyCompiledProjectReferences':True,'files':{n:hashlib.sha256((ROOT/'Tools'/n).read_bytes()).hexdigest()for n in files}};(ROOT/'Docs/validation/delivery-meadow-cpu-compile.json').write_text(json.dumps(report,indent=2)+'\n');print(result.stdout,end='');print(json.dumps({'passed':report['passed'],'CSharpFiles':len(files)}));return result.returncode
if __name__=='__main__':raise SystemExit(main())
