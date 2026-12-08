#!/usr/bin/env python3
"""Private native f32 build, scalar bits and complete source projection proofs."""
import ctypes,gzip,hashlib,json,os,subprocess,threading
from pathlib import Path
from delivery_float32_prepare import MODULES,transformed
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'.local-evidence/float32-staging';SNAP=OUT/'snapshot';(SNAP/'Tools').mkdir(parents=True,exist_ok=True)
PLUGIN=ROOT/'UnityProject/Assets/Game/Plugins/WebGL'
for p in (ROOT/'Tools').glob('*.lua'):(SNAP/'Tools'/p.name).write_bytes(p.read_bytes())
for n in MODULES:(SNAP/'Tools'/(n[:-4]+'.native.lua')).write_text(transformed(n,(ROOT/'Tools'/n).read_text()))
(SNAP/'authority.lua').write_bytes((ROOT/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt').read_bytes())
(OUT/'mk_float32.h').write_bytes((ROOT/'Tools/delivery_float32_native.h').read_bytes())
wrapper=(PLUGIN/'mk_lua54.c').read_text()
if '#include "mk_float32.h"'not in wrapper:wrapper=wrapper.replace('#include "mk_presentation_binary.h"','#include "mk_presentation_binary.h"\n#include "mk_float32.h"')
if 'mk_install_float32(state);'not in wrapper:wrapper=wrapper.replace('mk_install_presentation_binary(state);','mk_install_presentation_binary(state); mk_install_float32(state);')
assert 'mk_install_float32(state);'in wrapper;(OUT/'wrapper.c').write_text(wrapper)
subprocess.run(['clang','-O2','-Wall','-Wextra','-Werror','-dynamiclib','-fPIC','-fvisibility=hidden','-DLUA_USE_MACOSX','-Dluai_makeseed(L)=0x12345678u','-I'+str(PLUGIN),'-I'+str(PLUGIN/'Lua54'),'-I'+str(OUT),str(OUT/'wrapper.c'),*[str(p)for p in sorted((PLUGIN/'Lua54').glob('*.c'))],'-lm','-o',str(OUT/'libmk_lua54.dylib')],check=True)
lib=ctypes.CDLL(str(OUT/'libmk_lua54.dylib'));lib.mk_lua_create.restype=ctypes.c_void_p;lib.mk_lua_close.argtypes=[ctypes.c_void_p];lib.mk_lua_eval.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.POINTER(ctypes.c_void_p),ctypes.POINTER(ctypes.c_size_t)]
def q(s):return '[========['+str(s)+']========]'
def execute(vm,source):
 b=source.encode();p=ctypes.c_void_p();n=ctypes.c_size_t();status=lib.mk_lua_eval(vm,b,len(b),ctypes.byref(p),ctypes.byref(n));raw=ctypes.string_at(p,n.value);assert status==0,raw.decode(errors='replace');return raw
vm=lib.mk_lua_create()
try:
 scalar=json.loads(execute(vm,r"""local function old(x)return(string.unpack('<f',string.pack('<f',x)))end
 local function same(x)assert(string.pack('<d',old(x))==string.pack('<d',__mk_float32(x)),'Float32 bits changed')end
 local bits={0,0x8000000000000000,0x7ff0000000000000,0xfff0000000000000,0x7ff8000000000001,0x7ff0000000000001,0xfff0000000000001,1,-1,0x36a0000000000000,0x3810000000000000,0x47efffffe0000000,0x47f0000000000000}
 for _,v in ipairs(bits)do same((string.unpack('<d',string.pack('<i8',v))))end
 for _,x in ipairs({math.mininteger,math.maxinteger,'1.25','-0.0',2^-149,2^-150,3*2^-150,2^-126,2^-126-2^-150,(2-2^-23)*2^127,2^128})do same(x)end
 local state=0x123456789abcdef;for i=1,250000 do state=state~(state<<13);state=state~(state>>7);state=state~(state<<17);same((string.unpack('<d',string.pack('<i8',state))))end
 for _,x in ipairs({false,{},function()end})do local a=pcall(old,x);local b=pcall(__mk_float32,x);assert(a==b and not a)end;assert(not pcall(__mk_float32,nil))
 local n=500000;local t=os.clock();for i=1,n do old(i*.000123)end;local a=(os.clock()-t)*1000;t=os.clock();for i=1,n do __mk_float32(i*.000123)end;local b=(os.clock()-t)*1000
 return '{"randomDoublePatterns":250000,"edgePatterns":24,"old500kMilliseconds":'..a..',"native500kMilliseconds":'..b..',"allDoubleResultBitsEqual":true}' """))
finally:lib.mk_lua_close(vm)
results=[]
for case in ['math','transition','deposit','complete']:
 for variant in ['baseline','native']:
  vm=lib.mk_lua_create();pipe=OUT/(case+'-'+variant+'.fifo');pipe.unlink(missing_ok=True);os.mkfifo(pipe);stats={'frames':0,'bytes':0,'allBytesEqual':True};errors=[];archive=OUT/(case+'-baseline.gz')
  def consume():
   try:
    with pipe.open('rb',buffering=0)as stream,gzip.open(archive,'wb'if variant=='baseline'else'rb')as reference:
     def exact(n):
      parts=[]
      while n:
       p=stream.read(n)
       if not p:raise EOFError('Truncated projection stream')
       parts.append(p);n-=len(p)
      return b''.join(parts)
     while True:
      header=stream.read(4)
      if not header:break
      if len(header)<4:header+=exact(4-len(header))
      length=int.from_bytes(header,'little');assert length<=64*1024*1024;data=exact(length);record=header+data;stats['frames']+=1;stats['bytes']+=length
      if variant=='baseline':reference.write(record)
      elif reference.read(len(record))!=record:
       stats['allBytesEqual']=False
       if not errors:errors.append('Complete '+case+' wire differs at '+str(stats['frames']))
     if variant!='baseline'and reference.read(1):errors.append('Missing output frames')
   except Exception as e:errors.append(str(e))
  reader=threading.Thread(target=consume,daemon=True);reader.start()
  try:
   execute(vm,"__fp_pipe=assert(io.open("+q(pipe)+",'wb'));__fp_variant="+q(variant)+";__fp_case="+q(case)+";return ''")
   execute(vm,"""local original=loadfile;local open=io.open;local bundle=false
    local targets={"""+','.join('[ '+q('Tools/'+n)+' ]=true'for n in MODULES)+"""}
    function __fp_record(bytes)__fp_pipe:write(string.pack('<I4',#bytes),bytes);__fp_pipe:flush()end
    loadfile=function(path,...)
     local mapped=path
     if path=='UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'then if bundle then return function()end end;bundle=true;mapped="""+q(SNAP/'authority.lua')+""" end
     if path:sub(1,6)=='Tools/'then mapped="""+q(SNAP)+"""..'/'..path;if targets[path]and __fp_variant=='native'then mapped=mapped:gsub('%.lua$','.native.lua')end end
     local f,why=original(mapped,...);if not f then return f,why end
     if path=='Tools/deposit_recording.lua'then return function(...)local m=f(...);local frame=m.Frame;m.Frame=function(...)local value=frame(...);__fp_record(string.pack('<I4',#value)..value..m.Geometry());return value end;return m end end
     if path=='Tools/original_pose_transition.lua'and __fp_case=='transition'then return function(...)local m=f(...);local layers=m.Layers;m.Layers=function(...)local v=layers(...);__fp_record(__mk_binary_encode(v));return v end;return m end end
     return f
    end
    io.open=function(path,mode,...)
     if mode and mode:find('w',1,true)then
      if path:sub(1,16)=='Docs/validation/'or path:sub(1,37)=='.local-evidence/presentation-profile/'then path="""+q(OUT)+"""..'/'..__fp_case..'-'..__fp_variant..'-'..path:match('[^/]+$')end
      if __fp_case=='deposit'and path:sub(1,16)=='.local-fixtures/'then path="""+q(OUT)+"""..'/'..__fp_case..'-'..__fp_variant..'-'..path:match('[^/]+$')end
     end
     return open(path,mode,...)
    end
    return ''""")
   if case=='math':source=r"""assert(loadfile('Tools/check_mounted_math.lua'))();local rows={};local state=12345
    local function nextN()state=(state*1664525+1013904223)&0xffffffff;return(state/0x100000000-.5)*100 end
    local function xyz(v)return{v.x,v.y,v.z}end
    for i=1,2000 do local a,b=Vector3(nextN(),nextN(),nextN()),Vector3(nextN(),nextN(),nextN());local q=Quaternion(nextN(),nextN(),nextN());local turn=Quaternion(a,b);rows[i]={a=xyz(a),normalized=xyz(a.normalized),cross=xyz(a:CrossProduct(b)),dot=a:DotProduct(b),rotation={q.x,q.y,q.z,q.w},rotated=xyz(q*a),fromTo=xyz(turn*a.normalized)}end
    __fp_record(__mk_binary_encode(rows))"""
   elif case=='transition':source="assert(loadfile('Tools/check_original_pose_transition.lua'))()"
   elif case=='deposit':source="assert(loadfile('Tools/check_deposit_recording.lua'))()"
   else:source=r"""__mk_profile_probe=function(ctx)for i=1,30 do __fp_record(ctx.frame())end;assert(ctx.before==ctx.saved())end;assert(loadfile('Tools/delivery_presentation_profile.lua'))()"""
   execute(vm,source+";__fp_pipe:close();__fp_pipe=nil;return ''")
  finally:
   execute(vm,"if __fp_pipe and io.type(__fp_pipe)=='file'then __fp_pipe:close()end;__fp_pipe=nil;return ''");lib.mk_lua_close(vm);reader.join(60);pipe.unlink(missing_ok=True)
  assert not reader.is_alive();assert not errors,errors
  results.append(dict(case=case,variant=variant,**stats));print(case,variant,stats,flush=True)
report=dict(schema='native-float32-source-proof-1',passed=True,scalar=scalar,streams=results,headerSHA256=hashlib.sha256((ROOT/'Tools/delivery_float32_native.h').read_bytes()).hexdigest(),librarySHA256=hashlib.sha256((OUT/'libmk_lua54.dylib').read_bytes()).hexdigest(),fixedLuaHashSeedOnlyForIndependentTestVmComparability=True,originalExportedABIUnchanged=True,AssetsModified=False,productionToolsModified=False,frozenRulesModified=False,UnityLaunched=False,GPU=False)
(ROOT/'Docs/validation/delivery-native-float32.json').write_text(json.dumps(report,indent=2)+'\n');print('NATIVE_FLOAT32_ALL_BITS_AND_STREAMS_PASS')
