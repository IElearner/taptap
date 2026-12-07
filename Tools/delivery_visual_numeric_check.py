#!/usr/bin/env python3
"""CPU scalar equation check against the exact extracted native shader body.
Does not substitute for native hfloat precision, shader compile or GPU comparison.
"""
import hashlib,json,re,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def body(text,signature):
 at=text.index('{',text.index(signature));depth=1;end=at+1
 while depth:
  depth+=(text[end]=='{')-(text[end]=='}');end+=1
 return text[at+1:end-1]
def main():
 native=ROOT/'.local-evidence/legacy-render-source/Res/Shaders/BLGL/Common/shaderlib.sh';shader=ROOT/'Tools/delivery_visual_postprocess.shader'
 a=body(native.read_text(),'vec3 toAcesFilmic(vec3 _rgb)');b=body(shader.read_text(),'float3 SourceAces(float3 x)');b=re.sub(r'(?<![\w.])((?:\d+\.\d*|\.\d+))(?![\w.])',r'\1f',b)
 code='#include <cmath>\n#include <algorithm>\n#include <cstring>\n#include <cstdint>\n#include <cstdio>\nfloat saturate(float v){return std::min(1.f,std::max(0.f,v));}\nfloat original(float _rgb){'+a+'}\nfloat adapted(float x){'+b+'}\n'+r'''
int main(){int count=0;float maxError=0;for(int i=0;i<=16384;i++){float x=float(i)/16384.f*100.f;float a=original(x),b=adapted(x);uint32_t aa,bb;std::memcpy(&aa,&a,4);std::memcpy(&bb,&b,4);if(aa!=bb){std::fprintf(stderr,"source curve differs at sample %d\n",i);return 1;}maxError=std::max(maxError,std::abs(a-b));count++;}std::printf("{\"samples\":%d,\"maxError\":%.9g,\"floatBitsEqual\":true}\n",count,maxError);}
'''
 with tempfile.TemporaryDirectory(prefix='visual-numeric-',dir=ROOT/'.local-evidence')as d:
  d=Path(d);(d/'oracle.cpp').write_text(code);subprocess.run(['clang++','-std=c++17','-O0','-ffp-contract=off',str(d/'oracle.cpp'),'-o',str(d/'oracle')],check=True);result=json.loads(subprocess.check_output([str(d/'oracle')],text=True))
 report={'schema':'legacy-visual-numeric-check-1','sourceShaderSHA256':hashlib.sha256(native.read_bytes()).hexdigest(),'adaptedShaderSHA256':hashlib.sha256(shader.read_bytes()).hexdigest(),'acesScalarCurve':result,'nativeFunction':'toAcesFilmic; same scalar coefficients/operations as toAcesFilmic_HalfSafe when hfloat=float','nativeInjectedHfloatPrecisionConfirmed':False,'GPUOrShaderCompilerTest':False,'passed':True}
 (ROOT/'Docs/validation/delivery-visual-numeric.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
if __name__=='__main__':main()
