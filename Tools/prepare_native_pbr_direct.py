#!/usr/bin/env python3
"""Stage the minimal native direct-BRDF replacement without writing Assets."""
from pathlib import Path
import hashlib,json,shutil
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 source=ROOT/'Tools/delivery_visual_ibl_hook.cginc';text=source.read_text();old=''' gi.indirect.diffuse=0;gi.indirect.specular=0;
 half4 c=LightingStandardSpecular(s,viewDir,gi);''';new=''' s.Normal=normalize(s.Normal);
 half oneMinusReflectivity=1-SpecularStrength(s.Specular);
 half3 diffuse=s.Albedo*oneMinusReflectivity;
 half outputAlpha;
 diffuse=PreMultiplyAlpha(diffuse,s.Alpha,oneMinusReflectivity,outputAlpha);
 half4 c=half4(LegacyNativeDirectBRDF(diffuse,s.Specular,1-s.Smoothness,s.Normal,viewDir,gi.light.dir)*gi.light.color,outputAlpha);''';needle='#include "UnityPBSLighting.cginc"'
 if old in text:
  assert text.count(old)==1;text=text.replace(old,new);assert text.count(needle)==1;text=text.replace(needle,needle+'\n#include "LegacyNativePbrDirect.cginc"')
 else:assert new in text and text.count('#include "LegacyNativePbrDirect.cginc"')==1,'Current canonical source hook changed; review it'
 out=ROOT/'.local-evidence/native-pbr-direct-staging/Runtime';out.mkdir(parents=True,exist_ok=True);(out/'LegacyVisualIbl.cginc').write_text(text);shutil.copyfile(ROOT/'Tools/native_pbr_direct_lighting.cginc',out/'LegacyNativePbrDirect.cginc');report={'schema':'native-pbr-direct-staging-1','canonicalToolHookSHA256':sha(source),'stagedUnityHookSHA256':sha(out/'LegacyVisualIbl.cginc'),'stagedDirectSHA256':sha(out/'LegacyNativePbrDirect.cginc'),'sourceActiveBranch':'native macOS PBRLitSolid PERPIXEL AMBIENT RENDER_QUALITY=2, Lambert diffuse + GGX specular','integration':'Copy both staged includes into Assets/Game/Runtime; root owns deployment/GPU. Existing IBL/ambient formula unchanged. Source hook-disabled fallback remains unchanged.','lightColorIntensityAndMaterialParametersChanged':False,'actualAssetsWritten':False,'GPUExecuted':False,'shaderCompilationVerified':False,'nativePixelClosureVerified':False};(ROOT/'Docs/validation/native-pbr-direct-staging.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
if __name__=='__main__':main()
