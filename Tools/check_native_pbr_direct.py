#!/usr/bin/env python3
"""Compile extracted original native BRDF bodies and compare staged HLSL math.

CPU scalar float32 adapter only. This does not compile a Unity GPU shader or
replace the required controlled PNG recapture.
"""
import hashlib,json,re,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def function(text,name):
 at=re.search(r'\b'+re.escape(name)+r'\s*\(',text).start();start=text.rfind('\n',0,at)+1;bracket=text.index('{',at);depth=1;end=bracket+1
 while depth:
  if text[end]=='{':depth+=1
  elif text[end]=='}':depth-=1
  end+=1
 return text[start:end]
def floats(text):return re.sub(r'(?<![\w.])(?:\d+\.\d*|\.\d+|\d+(?:\.\d*)?[eE][+-]?\d+)(?![\w.])',lambda m:m[0]+'f',text)
def main():
 src=ROOT/'.local-evidence/legacy-render-source/Res/Shaders/BLGL';common=(src/'PBR/PBRCommon.glsl').read_text();disney=(src/'PBR/DisneyBRDF.glsl').read_text();header=ROOT/'Tools/native_pbr_direct_lighting.cginc';out=ROOT/'.local-evidence/native-pbr-direct-staging/numeric';out.mkdir(parents=True,exist_ok=True)
 original='\n'.join(function(common,k)for k in ['GGXTerm','SmithJointGGXVisibilityTerm','FresnelTerm'])+'\n'+function(disney,'GetLightingColor')
 adapter=r'''
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <iostream>
#include <random>
struct V3{float x,y,z;V3(float v):x(v),y(v),z(v){} V3(float a,float b,float c):x(a),y(b),z(c){}};
V3 operator+(V3 a,V3 b){return{a.x+b.x,a.y+b.y,a.z+b.z};}
V3 operator-(V3 a,V3 b){return{a.x-b.x,a.y-b.y,a.z-b.z};}
V3 operator-(float a,V3 b){return V3(a)-b;}
V3 operator*(V3 a,V3 b){return{a.x*b.x,a.y*b.y,a.z*b.z};}
V3 operator*(V3 a,float b){return{a.x*b,a.y*b,a.z*b};}
V3 operator*(float a,V3 b){return b*a;}
float dot(V3 a,V3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
V3 normalize(V3 v){return v*(1.f/std::sqrt(dot(v,v)));}
float clamp(float x,float a,float b){return std::min(std::max(x,a),b);}
float max(float a,float b){return std::max(a,b);}
float Pow5(float x){return x*x*x*x*x;}
using vec3=V3;using float3=V3;
#define vec3_splat(x) V3(x)
#define M_INV_PI 0.31830988618f
#define M_EPSILON 0.0001f
#define USE_DIFFUSE_LAMBERT_BRDF 1
#define UNITY_BRDF_GGX 1
#define RENDER_QUALITY 2
#define RENDER_QUALITY_LOW 0
#define GetMaterialDirectDiffuse(color,rawNL,NL,NV,LH,r) ((color)*M_INV_PI)
'''
 test=r'''
int main(){std::mt19937 rng(80317);std::uniform_real_distribution<float> r(-1,1),s(0,1);float maximum=0;int errors=0;double oldNewDirectRatio=0;
 for(int i=0;i<100000;i++){V3 n=normalize(V3(r(rng),r(rng),r(rng))),v=normalize(V3(r(rng),r(rng),r(rng))),l=normalize(V3(r(rng),r(rng),r(rng)));float rough=i%8==0?0:i%8==1?1:s(rng);V3 diff(s(rng),s(rng),s(rng)),spec(s(rng),s(rng),s(rng));
  V3 original=GetLightingColor(diff,spec,rough*rough,rough,n,v,l,std::abs(dot(n,v)));V3 staged=LegacyNativeDirectBRDF(diff,spec,rough,n,v,l);float e=std::max({std::abs(original.x-staged.x),std::abs(original.y-staged.y),std::abs(original.z-staged.z)});maximum=std::max(maximum,e);if(!std::isfinite(e)||e>1e-6f)errors++;
 }
 std::cout<<"{\"cases\":100000,\"failed\":"<<errors<<",\"maximumAbsoluteFloat32Error\":"<<maximum<<"}\n";return errors?1:0;}
'''
 path=out/'native-direct.cpp';path.write_text(adapter+floats(original)+'\n'+floats(header.read_text())+test);binary=out/'native-direct';subprocess.run(['clang++','-std=c++17','-O2','-ffp-contract=off',str(path),'-o',str(binary)],check=True);result=subprocess.run([str(binary)],capture_output=True,text=True);details=json.loads(result.stdout);report={'schema':'native-pbr-direct-numeric-1','passed':result.returncode==0,'test':details,'originalFunctionsExtracted':['GGXTerm','SmithJointGGXVisibilityTerm','FresnelTerm','GetLightingColor'],'sourceHashes':{str(p.relative_to(ROOT)):sha(p)for p in [src/'PBR/PBRCommon.glsl',src/'PBR/DisneyBRDF.glsl',src/'PBR/MaterialDiffuseResponse.sh',src/'constants.sh',header]},'floatContract':'Original GLSL and staged HLSL literals interpreted as float32; identical CPU vector adapter; no FMA contraction','lightIntensityChanged':False,'AssetsWritten':False,'GPUExecuted':False,'GPUShaderCompilationVerified':False,'nativePixelClosureVerified':False};(ROOT/'Docs/validation/native-pbr-direct-numeric.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report));raise SystemExit(result.returncode)
if __name__=='__main__':main()
