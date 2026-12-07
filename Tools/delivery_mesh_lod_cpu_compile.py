#!/usr/bin/env python3
"""CPU-only API compilation of staged mesh LOD adapter; no Editor/GPU launch."""
from pathlib import Path
import hashlib,json,subprocess
ROOT=Path(__file__).resolve().parents[1]
def main():
 base=Path.home()/'Applications/Unity/Hub/Editor/2022.3.62f1c1/Unity.app/Contents'
 refs=[p for p in(base/'Managed/UnityEngine').glob('*.dll')if p.name not in('UnityEngine.dll','UnityEditor.dll')]+[base/'MonoBleedingEdge/lib/mono/4.5/Facades/netstandard.dll']
 refs += [ROOT/'UnityProject/Library/ScriptAssemblies'/name for name in('MerchantKnights.Core.dll','MerchantKnights.Runtime.dll','MerchantKnights.Editor.dll','UnityEngine.TestRunner.dll')]
 refs += [ROOT/'UnityProject/Library/PackageCache/com.unity.nuget.newtonsoft-json@3.2.1/Runtime/Newtonsoft.Json.dll',ROOT/'UnityProject/Library/PackageCache/com.unity.ext.nunit@1.0.6/net35/unity-custom/nunit.framework.dll']
 assert all(p.is_file()for p in refs),'Pinned editor and previous project compilation references required'
 evidence=ROOT/'.local-evidence/mesh-lod-staging';evidence.mkdir(parents=True,exist_ok=True)
 source=(ROOT/'UnityProject/Assets/Game/Editor/UrhoAssetImporters.cs').read_text();digest=source[:source.index('    [ScriptedImporter(1, "ani")]')]+'}\n';dependency=evidence/'AssetDigest.cs';dependency.write_text(digest)
 files=[ROOT/'Tools'/('delivery_mesh_lod_'+n+'.cs')for n in('math','catalog','view','editor','tests')]
 cmd=[str(base/'MonoBleedingEdge/bin/mono'),str(base/'MonoBleedingEdge/lib/mono/msbuild/Current/bin/Roslyn/csc.exe'),'-nologo','-target:library','-out:'+str(evidence/'OriginalMeshLodCpuCompile.dll')]+['-r:'+str(p)for p in refs]+[str(p)for p in files]+[str(dependency)]
 r=subprocess.run(cmd,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 (evidence/'compile.log').write_text(r.stdout)
 report=dict(schema='delivery-original-mesh-lod-cpu-compile-1',passed=r.returncode==0,files={p.name:hashlib.sha256(p.read_bytes()).hexdigest()for p in files},dependency='Existing AssetDigest method extracted verbatim; other dependencies reference actual installed editor and previous project assemblies',expectedDuplicateTypeWarnings='New source types intentionally supersede current assembly versions during isolated CPU compile',UnityEditorLaunched=False,GPU=False,EditorTestsExecuted=False)
 (ROOT/'Docs/validation/delivery-mesh-lod-cpu-compile.json').write_text(json.dumps(report,indent=2)+'\n');print(r.stdout);print(json.dumps(dict(passed=report['passed'],files=len(files),GPU=False)));return r.returncode
if __name__=='__main__':raise SystemExit(main())
