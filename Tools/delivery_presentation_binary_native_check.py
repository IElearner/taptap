#!/usr/bin/env python3
"""Build a staging-only Lua plugin with native MKP1; compare real corpus and leaks.
Never edits Plugins/Assets or launches Unity/GPU. Original ABI is unchanged.
"""
import ctypes,hashlib,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'.local-evidence/presentation-binary-native-staging';PLUGIN=ROOT/'UnityProject/Assets/Game/Plugins/WebGL'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 OUT.mkdir(parents=True,exist_ok=True);(OUT/'Plugin').mkdir(exist_ok=True)
 header=ROOT/'Tools/delivery_presentation_binary_native.h';(OUT/'Plugin/mk_presentation_binary.h').write_bytes(header.read_bytes())
 wrapper=(PLUGIN/'mk_lua54.c').read_text().replace('#include "Lua54/lualib.h"','#include "Lua54/lualib.h"\n#include "mk_presentation_binary.h"').replace('if (state) luaL_openlibs(state);','if (state) { luaL_openlibs(state); mk_install_presentation_binary(state); }')
 (OUT/'wrapper.c').write_text(wrapper);library=OUT/'libmk_lua54.dylib'
 subprocess.run(['clang','-O2','-Wall','-Wextra','-Werror','-dynamiclib','-fPIC','-fvisibility=hidden','-DLUA_USE_MACOSX','-DMKPB_TEST_STATS','-I'+str(PLUGIN),'-I'+str(PLUGIN/'Lua54'),'-I'+str(OUT/'Plugin'),str(OUT/'wrapper.c'),*[str(p)for p in sorted((PLUGIN/'Lua54').glob('*.c'))],'-lm','-o',str(library)],check=True)
 lib=ctypes.CDLL(str(library));lib.mk_lua_create.restype=ctypes.c_void_p;lib.mk_lua_eval.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.POINTER(ctypes.c_void_p),ctypes.POINTER(ctypes.c_size_t)];lib.mk_lua_close.argtypes=[ctypes.c_void_p];state=lib.mk_lua_create();assert state
 def execute(source,okay=True):
  raw=source.encode();data=ctypes.c_void_p();length=ctypes.c_size_t();status=lib.mk_lua_eval(state,raw,len(raw),ctypes.byref(data),ctypes.byref(length));result=ctypes.string_at(data,length.value)
  if okay and status:raise AssertionError(result.decode(errors='replace'))
  if not okay:assert status,'Expected rejection'
  return result
 try:
  execute('(function()\n'+(ROOT/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt').read_text()+"\nend)();return ''")
  execute("B=(function()\n"+(ROOT/'Tools/delivery_presentation_binary.lua').read_text()+"\nend)(); C=require('platform.Codec');return ''")
  corpus=ROOT/'.local-evidence/presentation-binary-staging';files=sorted(corpus.glob('*.bin'));assert len(files)>=7,'Run delivery_presentation_binary_check.py first'
  rows=[]
  for file in files:
   exact=corpus/(file.stem+'.exact2.json');path=json.dumps(str(exact),ensure_ascii=False)
   execute("local f=assert(io.open("+path+",'rb'));data=C.Decode(f:read('a'));f:close();return ''")
   native=execute('return B.Encode(data)');pure=execute('return B.EncodeLua(data)');assert native==pure==file.read_bytes(),'Native wire differs '+file.name
   assert execute('return tostring(__mk_binary_stats())')==b'0','Normal encode leaked temporary allocations'
   timing=json.loads(execute("local n=10;local t=os.clock();for i=1,n do B.EncodeLua(data)end;local old=(os.clock()-t)/n;t=os.clock();for i=1,n do B.Encode(data)end;return cjson.encode({luaMilliseconds=old*1000,nativeMilliseconds=(os.clock()-t)/n*1000})"))
   rows.append(dict(name=file.stem,bytes=len(native),allWiresIdentical=True,**timing))
  tests=["0/0","math.huge","-math.huge","function()end","{[true]=1}","{[.5]=1}","string.char(192,175)"]
  for expr in tests:execute('return B.Encode('+expr+')',okay=False);assert execute('return tostring(__mk_binary_stats())')==b'0'
  for expr in ["local a={};a.self=a;return B.Encode(a)","local a={};local p=a;for i=1,101 do p.x={};p=p.x end;return B.Encode(a)","return B.Encode({x=1},{maxBytes=9})","return B.Encode({x={y=1}},{maxDepth=2})","return B.Encode({x=1},{maxNodes=1})","return B.Encode({x=1,y=2},{maxPairs=1})","return B.Encode('abcdef',{maxStringBytes=2})","local t=setmetatable({}, {__pairs=function()error('source pair failure')end});return B.Encode(t)","local t=setmetatable({}, {__pairs=function()return next,{x=1},nil end,__index=function()error('source index failure')end});return B.Encode(t)"]:
   execute(expr,okay=False);assert execute('return tostring(__mk_binary_stats())')==b'0'
  # Generic pairs path: retain transient keys and honor original lookup behavior.
  execute("meta=setmetatable({}, {__pairs=function()return next,{a=1,['😀']=2},nil end,__index={a=1,['😀']=2}});return ''")
  assert execute('return B.Encode(meta)')==execute('return B.EncodeLua(meta)');assert execute('return tostring(__mk_binary_stats())')==b'0'
  allocation_errors=0
  for fail_after in [0,1,2,3,4,8,16,64]:
   execute('data={a=1,b={c=2},text=string.rep("x",20000)};__mk_binary_fail_after('+str(fail_after)+');return ""')
   # Some later injection points may exceed this input's allocation count.
   execute('local ok,value=pcall(B.Encode,data);failureObserved=not ok;__mk_binary_fail_after(-1);return tostring(ok)')
   if execute('return tostring(failureObserved)')==b'true':allocation_errors+=1
   assert execute('return tostring(__mk_binary_stats())')==b'0','Allocation failure/normal path leaked'
  execute("collectgarbage('collect');return ''");assert execute('return tostring(__mk_binary_stats())')==b'0','Double cleanup changed accounting'
  report=dict(schema='presentation-native-binary-proof-1',passed=True,sourceHeaderSHA256=sha(header),sourceLuaSHA256=sha(ROOT/'Tools/delivery_presentation_binary.lua'),librarySHA256=sha(library),stagingOnly=True,existingPluginModified=False,originalAbiUnchanged=True,frames=rows,validationErrorsChecked=len(tests)+9,allocationFaultPoints=8,allocationFailuresObserved=allocation_errors,temporaryLiveAllocationsAfterEveryCase=0,customPairsSupported=True,normalAndErrorCleanup='Lua5.4 to-be-closed userdata plus idempotent GC finalizer',CSharpWireEqualityInherited='Identical to pure Lua corpus already checked byte-for-byte against C# encoder/decoder',UnityLaunched=False,GPU=False,PlayerFpsMeasured=False)
  (ROOT/'Docs/validation/delivery-presentation-binary-native.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print(json.dumps(dict(passed=True,frames=len(rows),allocationFailuresObserved=allocation_errors,leakedAllocations=0)));print(json.dumps(next(r for r in rows if r['name']=='frame-1')))
 finally:lib.mk_lua_close(state)
if __name__=='__main__':main()
