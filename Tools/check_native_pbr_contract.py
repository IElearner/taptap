#!/usr/bin/env python3
"""Exercise canonical source PBR generation/failure checks in a temporary Game.
No real Assets mutation, Unity/GPU, downloads or runtime/color adjustments.
"""
import hashlib,json,shutil,subprocess,sys,tempfile
from pathlib import Path
import delivery_inputs
from delivery_verify_prepared import native_pbr_contract
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()if p.is_file()else None
def main():
 real=[ROOT/'UnityProject/Assets/Game/Runtime'/n for n in ['LegacyVisualIbl.cginc','LegacyNativePbrDirect.cginc']];before={str(p):sha(p)for p in real};cases=[]
 with tempfile.TemporaryDirectory(prefix='native-pbr-contract-',dir=ROOT/'.local-evidence')as directory:
  root=Path(directory)/'Game';(root/'Tools').mkdir(parents=True);(root/'Docs/validation').mkdir(parents=True);stage=root/'.local-evidence/ibl';stage.mkdir(parents=True)
  for name in ['delivery_prepare_visual_ibl.py','delivery_visual_ibl_importer.cs','delivery_visual_ibl_hook.cginc','native_pbr_direct_lighting.cginc','delivery_visual_ibl_binding.cs']:shutil.copyfile(ROOT/'Tools'/name,root/'Tools'/name)
  for name in ['OriginalDaySpecular.default.ktx.bytes','OriginalDaySpecular.windows.ktx.bytes','DaySpecularHDR_QualityLow.xml']:shutil.copyfile(ROOT/'.local-evidence/visual-ibl-staging'/name,stage/name)
  result=subprocess.run([sys.executable,str(root/'Tools/delivery_prepare_visual_ibl.py'),'--staging',str(stage),'--stage-shaders'],cwd=root,capture_output=True,text=True);assert result.returncode==0,result.stdout+result.stderr;errors,hashes=native_pbr_contract(root);assert not errors;cases.append({'case':'fresh-generation-copies-both-canonical-shader-includes','passed':True})
  path=root/'UnityProject/Assets/Game/Runtime/LegacyNativePbrDirect.cginc';original=path.read_bytes();path.unlink();errors,_=native_pbr_contract(root);assert any(r['type']=='missing-native-pbr-direct-shader'for r in errors);cases.append({'case':'missing-direct-include-rejected','passed':True});path.write_bytes(original)
  path.write_bytes(original+b'\n//tamper\n');errors,_=native_pbr_contract(root);assert any(r['type']=='stale-native-pbr-direct-shader'for r in errors);cases.append({'case':'different-direct-include-rejected','passed':True});path.write_bytes(original)
  path=root/'UnityProject/Assets/Game/Runtime/LegacyVisualIbl.cginc';original=path.read_bytes();path.write_text('half4 LightingLegacySource(){return LightingStandardSpecular();}\n');errors,_=native_pbr_contract(root);assert any(r['type']=='stale-native-pbr-direct-shader'for r in errors);cases.append({'case':'old-standard-direct-hook-rejected','passed':True});path.write_bytes(original)
  errors,_=native_pbr_contract(root);assert not errors
  required=delivery_inputs.required_scripts();assert all(name in required for name in delivery_inputs.NATIVE_PBR_INPUTS);assert all((ROOT/name).is_file()for name in delivery_inputs.NATIVE_PBR_INPUTS);commands=delivery_inputs.commands('python','lua','legacy','adapter');ibl=next(c for c in commands if c[1]=='Tools/delivery_prepare_visual_ibl.py');assert '--stage-shaders'in ibl;assert any(c[1]=='Tools/check_native_pbr_direct.py'for c in commands);cases.append({'case':'required-inputs-and-preparation-use-canonical-generator-and-math-check','passed':True})
 assert all(sha(Path(p))==value for p,value in before.items()),'Real project shader files changed during isolated CPU contract check'
 report={'schema':'native-pbr-canonical-contract-1','passed':True,'checks':cases,'actualAssetsWritten':False,'realRuntimeShaderHashes':before,'GPUExecuted':False,'ShaderCompilationVerified':False,'nativePixelClosureVerified':False};(ROOT/'Docs/validation/native-pbr-canonical-contract.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
if __name__=='__main__':main()
