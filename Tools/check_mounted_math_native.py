#!/usr/bin/env python3
"""Compare the new Lua overloads with compiled Urho float equations, not Unity math.
References: Urho3D Math/Vector3.h Normalized/Length/Cross/Dot and
Math/Quaternion.cpp FromRotationTo/FromAngleAxis (MIT, Urho3D contributors).
"""
import math,random,shutil,struct,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
cpp=r'''
#include <cmath>
#include <cstdio>
struct V{float x,y,z;float dot(V v){return x*v.x+y*v.y+z*v.z;} V cross(V v){return {y*v.z-z*v.y,z*v.x-x*v.z,x*v.y-y*v.x};}float length(){return sqrtf(dot(*this));} V norm(){float n=dot(*this);if(fabsf(n-1)<0.000001f||n<=0)return *this;float f=1.f/sqrtf(n);return{x*f,y*f,z*f};}};
int main(){V a,b;while(scanf("%f %f %f %f %f %f",&a.x,&a.y,&a.z,&b.x,&b.y,&b.z)==6){V n=a.norm(),m=b.norm();float d=n.dot(m),x,y,z,w;if(d>-1.f+0.000001f){V c=n.cross(m);float s=sqrtf((1.f+d)*2.f),invS=1.f/s;x=c.x*invS;y=c.y*invS;z=c.z*invS;w=.5f*s;}else{V axis=V{1,0,0}.cross(n);if(axis.length()<0.000001f)axis=V{0,1,0}.cross(n);axis=axis.norm();float angle=180.f*(float(M_PI)/360.f),s=sinf(angle);x=axis.x*s;y=axis.y*s;z=axis.z*s;w=cosf(angle);}float out[]={a.length(),n.x,n.y,n.z,x,y,z,w};fwrite(out,4,8,stdout);}}
'''
r=random.Random(47);rows=[[0,0,1,1,0,0],[1,0,0,-1,0,0],[0,0,1,0,0,-1],[3,4,0,0,1,0]]
rows += [[r.uniform(-10,10)for _ in range(6)]for _ in range(256)]
inputs=''.join(' '.join(format(x,'.17g')for x in row)+'\n'for row in rows)
lua="assert(loadfile('Tools/spatial_math.lua'))();for line in io.lines()do local t={};for n in line:gmatch('[^ ]+')do t[#t+1]=tonumber(n)end;local a,b=Vector3(t[1],t[2],t[3]),Vector3(t[4],t[5],t[6]);local n=a.normalized;local q=Quaternion(a,b);io.write(string.pack('<ffffffff',a.length,n.x,n.y,n.z,q.x,q.y,q.z,q.w))end"
with tempfile.TemporaryDirectory(prefix='mk-mounted-math-')as folder:
 source=Path(folder)/'oracle.cpp';source.write_text(cpp);binary=Path(folder)/'oracle'
 subprocess.run([shutil.which('clang++')or'c++','-std=c++17','-ffp-contract=off',str(source),'-o',str(binary)],check=True)
 native=subprocess.check_output([str(binary)],input=inputs.encode())
 recorded=subprocess.check_output([str(ROOT.parent/'Toolchain/bin/lua'),'-e',lua],input=inputs.encode(),cwd=ROOT)
 assert len(native)==len(recorded)==len(rows)*8*4
 left=struct.unpack('<'+'f'*(len(native)//4),native);right=struct.unpack('<'+'f'*(len(recorded)//4),recorded)
 maximum=max(abs(a-b)for a,b in zip(left,right));assert maximum<.000001,maximum
 print('Urho float-equation native comparison PASS:',len(rows),'vector pairs, maximum component error',maximum)
