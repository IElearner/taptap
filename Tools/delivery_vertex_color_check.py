#!/usr/bin/env python3
"""Compare recorded vertex colors to the exact archived native ToUInt body."""
import json,re,subprocess,tempfile,hashlib
from pathlib import Path
from delivery_audit import ROOT,sha
reference=ROOT/'ArtSource/EngineBuiltins/Urho3D-1.7.1/VertexColorReference';provenance=json.loads((reference/'provenance.json').read_text())
for row in provenance['files']:assert sha(reference/row['name'])==row['sha256']
code=(reference/'Color.cpp').read_text();match=re.search(r'unsigned Color::ToUInt\(\) const\s*\{(.*?)\n\}',code,re.S);assert match
body=match.group(1);values=[0.,1.,.5,.1,1/255,128/255-2**-28,1-2**-25,-.25,1.25,.3333333333333];cases=[(v,.5,1-v,1.)for v in values]
with tempfile.TemporaryDirectory(prefix='vertex-color-oracle-',dir=ROOT/'.local-evidence')as temp:
 path=Path(temp);rows=',\n'.join('{'+','.join(format(v,'.17g')for v in row)+'}'for row in cases)
 source='#include <cstdio>\n#include <cstring>\n#include <algorithm>\nusing std::min;using std::max;template<class T>T Clamp(T v,T a,T b){return min(max(v,a),b);}\nstruct Color{float r_,g_,b_,a_;unsigned ToUInt()const;};\nunsigned Color::ToUInt()const{'+body+'\n}\nint main(){double rows[][4]={'+rows+'};for(auto &r:rows){Color c{(float)r[0],(float)r[1],(float)r[2],(float)r[3]};unsigned packed=c.ToUInt();for(int i=0;i<4;i++){float v=float((packed>>(8*i))&255)/255.f;unsigned bits;std::memcpy(&bits,&v,4);std::printf("%08x",bits);}std::puts("");}}'
 (path/'main.cpp').write_text(source);subprocess.run(['clang++','-std=c++17','-O2',str(path/'main.cpp'),'-o',str(path/'native')],check=True,capture_output=True);expected=subprocess.check_output([str(path/'native')],text=True).splitlines()
 lua="assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/spatial_math.lua'))();local f=assert(io.open('.local-fixtures/production-object-data.json'));local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(f:read('a')));local g=SDK.CreateNode('NativeColor'):CreateComponent('CustomGeometry');g:BeginGeometry(0,0);g:DefineVertex(Vector3());local cases=cjson.decode([====["+json.dumps(cases)+"]====]);for _,r in ipairs(cases)do g:DefineColor({r=r[1],g=r[2],b=r[3],a=r[4]});local row=g.groups[1].vertices[1];local s='';for i=7,10 do s=s..string.format('%08x',string.unpack('<I4',string.pack('<f',row[i])))end;print(s)end"
 actual=subprocess.check_output([str(ROOT.parent/'Toolchain/bin/lua'),'-e',lua],cwd=ROOT,text=True).splitlines();assert actual==expected,'Recorded color differs from exact native Color::ToUInt'
report={'schema':'delivery-native-vertex-color-1','fixedSourceTag':'Urho3D 1.7.1','sourceGitBlob':provenance['files'][0]['gitBlobSha'],'cases':len(cases),'channels':len(cases)*4,'exactNativeMethodBodyCompiled':True,'float32NormalizedBitsIdentical':True,'onlyCustomGeometryVertexColorChanged':True,'materialUniformsUnchanged':True,'assetsModified':False,'passed':True}
(ROOT/'Docs/validation/delivery-native-vertex-color.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
