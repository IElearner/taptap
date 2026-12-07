#!/usr/bin/env python3
"""Compile independent visual C# helpers with installed Unity assemblies only.
Runs bundled Mono/Roslyn, not the Unity Editor or a GPU process.
"""
import argparse,hashlib,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--unity-contents',type=Path,default=Path.home()/'Applications/Unity/Hub/Editor/2022.3.62f1c1/Unity.app/Contents');a=p.parse_args();base=a.unity_contents
 refs=[p for p in(base/'Managed/UnityEngine').glob('*.dll')if p.name not in('UnityEngine.dll','UnityEditor.dll')]+[base/'MonoBleedingEdge/lib/mono/4.5/Facades/netstandard.dll'];assert refs and all(p.is_file()for p in refs),'Missing installed Unity reference assemblies'
 files=['delivery_visual_postprocess.cs','delivery_visual_postprocess_editor.cs','delivery_visual_ibl_importer.cs','delivery_visual_ibl_binding.cs'];out=ROOT/'.local-evidence/visual-pipeline-staging/LegacyVisualCpuCompile.dll';out.parent.mkdir(parents=True,exist_ok=True)
 command=[str(base/'MonoBleedingEdge/bin/mono'),str(base/'MonoBleedingEdge/lib/mono/msbuild/Current/bin/Roslyn/csc.exe'),'-nologo','-target:library','-define:UNITY_EDITOR','-out:'+str(out)]+['-r:'+str(p)for p in refs]+[str(ROOT/'Tools'/name)for name in files]
 result=subprocess.run(command,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 report={'schema':'legacy-visual-cpu-compile-1','editorVersion':'2022.3.62f1c1','compiler':'bundled Mono/Roslyn csc.exe against real editor managed assemblies; no Editor process','files':files,'sourceSHA256':{n:hashlib.sha256((ROOT/'Tools'/n).read_bytes()).hexdigest()for n in files},'passed':result.returncode==0,'shaderCompiled':False,'gpuLaunched':False};(ROOT/'Docs/validation/delivery-visual-cpu-compile.json').write_text(json.dumps(report,indent=2)+'\n');print(result.stdout,end='');print(json.dumps({'passed':report['passed'],'CSharpFiles':len(files),'gpu':False}));return result.returncode
if __name__=='__main__':raise SystemExit(main())
