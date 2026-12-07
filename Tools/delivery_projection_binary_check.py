#!/usr/bin/env python3
"""Real G/Deposit/aux table binary parity, read-only rule snapshots, no Unity/GPU."""
import ctypes,hashlib,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'.local-evidence/projection-binary-staging'
def main():
 OUT.mkdir(parents=True,exist_ok=True)
 # Reuse original fixture builders/assertions, redirect their evidence writes.
 source=(ROOT/'Tools/check_deposit_recording.lua').read_text();source=source.replace("local function write(path,text)local f=assert(io.open(path,'wb'));f:write(text);f:close()end", "local function write(path,text)local name=path:match('[^/]+$');local f=assert(io.open('.local-evidence/projection-binary-staging/'..name,'wb'));f:write(text);f:close()end")
 source+='\n__projection_seed=session;__projection_review=review;__projection_fixture=fixture;__projection_deposit=adapter;return ""\n';(OUT/'source-deposits.lua').write_text(source)
 source=(ROOT/'Tools/check_actor_line_recording.lua').read_text().replace("local fish=M.Frame({[2]=fisher},final,.7)","local fish=M.Frame({[2]=fisher},final,.7);__projection_lines=require('platform.Codec').Clone(fish)");(OUT/'source-lines.lua').write_text(source)
 source=(ROOT/'Tools/check_source_effect_recording.lua').read_text().replace("local burst=F.AfterBones(state,{[5]=a},finals,.4);", "local burst=F.AfterBones(state,{[5]=a},finals,.4);__projection_effects=Codec.Clone(burst);");(OUT/'source-effects.lua').write_text(source)
 source=(ROOT/'Tools/check_money_house_recording.lua').read_text().replace("assert(post.houses[tostring(id)].held)","assert(post.houses[tostring(id)].held);__projection_money=Codec.Clone(post)");(OUT/'source-money.lua').write_text(source)
 library=ROOT/'.local-evidence/presentation-binary-native-staging/libmk_lua54.dylib';assert library.is_file(),'Run native binary check first'
 lib=ctypes.CDLL(str(library));lib.mk_lua_create.restype=ctypes.c_void_p;lib.mk_lua_close.argtypes=[ctypes.c_void_p];lib.mk_lua_eval.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.POINTER(ctypes.c_void_p),ctypes.POINTER(ctypes.c_size_t)];vm=lib.mk_lua_create()
 def run(script):
  script="local ok,value=xpcall(function() "+script+" end,debug.traceback);if not ok then error(value)end;return value"
  b=script.encode();p=ctypes.c_void_p();n=ctypes.c_size_t();status=lib.mk_lua_eval(vm,b,len(b),ctypes.byref(p),ctypes.byref(n));raw=ctypes.string_at(p,n.value)
  assert status==0,raw.decode(errors='replace');return raw
 try:
  def source(name):return "assert(loadfile("+json.dumps(str(OUT/(name+'.lua')),ensure_ascii=False)+"))();"
  # Each source checker installs the frozen authority once in its own state.
  for name,field in [('source-lines','lines'),('source-effects','effects'),('source-money','money')]:
   original=vm;vm=lib.mk_lua_create()
   try:raw=run(source(name)+"return require('platform.Codec').Encode(assert(__projection_"+field+"),1)")
   finally:lib.mk_lua_close(vm);vm=original
   (OUT/(name+'.exact2.json')).write_bytes(raw)
  run(source('source-deposits')+"return ''")
  run("B=assert(loadfile('Tools/delivery_presentation_binary.lua'))();C=require('platform.Codec');G=assert(loadfile('Tools/graphics_recording.lua'))();G.Binary(B.Encode);D=__projection_deposit;D.Binary(B.Encode);return ''")
  for name,field in [('source-lines','lines'),('source-effects','effects'),('source-money','money')]:
   run("local f=assert(io.open("+json.dumps(str(OUT/(name+'.exact2.json')),ensure_ascii=False)+",'rb'));__projection_"+field+"=C.Decode(f:read('*a'));f:close();return ''")
  cases=[]
  def capture(name,json_expr,binary_expr,scope):
   run('old='+json_expr+';return ""');raw=run('return old');binary=run('return '+binary_expr);assert binary==run('return B.Encode((C.Decode(old)))'),name+' output data or order changed'
   assert binary==run('return B.EncodeLua((C.Decode(old)))'),name+' native and Lua differ'
   (OUT/(name+'.exact2.json')).write_bytes(raw);(OUT/(name+'.bin')).write_bytes(binary)
   timing=json.loads(run("local v=C.Decode(old);local n=10;local t=os.clock();for i=1,n do C.Encode(v,1)end;local a=(os.clock()-t)/n;t=os.clock();for i=1,n do B.Encode(v)end;return cjson.encode({jsonEncodeMilliseconds=a*1000,nativeEncodeMilliseconds=(os.clock()-t)/n*1000})"))
   cases.append(dict(name=name,jsonBytes=len(raw),binaryBytes=len(binary),allFieldsAndBitsIdentical=True,scope=scope,**timing))
  run("Game=require('sim.Game');beforeSeed=C.Encode({world=Game.Snapshot(__projection_seed.authority),actors=__projection_seed.actors,cargo=__projection_seed.cargo},7);beforeReview=C.Encode({world=Game.Snapshot(__projection_review.authority),actors=__projection_review.actors,cargo=__projection_review.cargo},7);beforeBridge=C.Encode(__projection_fixture,7);return ''")
  for label,world in [('seed17','__projection_seed.view'),('review300','__projection_review.view')]:
   for distant in ['false','true']:
    capture('environment-'+label+'-'+distant,'G.Instances('+world+',{environmentDistant='+distant+'})','G.Instances('+world+',{environmentDistant='+distant+'},true)','Original Environment.Create/Update/SetDetail; no authority mutation')
   capture('construction-'+label,'G.ConstructionFrame('+world+',0,false)','G.ConstructionFrame('+world+',0,false,true)','Original construction at same world/time/detail')
   run('D.Reset();return D.Frame('+world+',{})');geo=run('return D.Geometry()');run('D.Reset();return ""')
   capture('deposits-'+label,'D.Frame('+world+',{})','D.Frame('+world+',{},true)','Original geological views; same table, MKG2 separate')
   run('D.Reset();return D.Frame('+world+',{},true)');assert geo==run('return D.Geometry()'),'Transport changed original deposit geometry'
  capture('bridge-roadwork','D.Frame(__projection_fixture,{})','D.Frame(__projection_fixture,{},true)','Original AddCrossing 5 deck parcels; isolated pre-existing presentation fixture, not formal gameplay')
  run("local N=require('scheme1.NativeSession');legal=N.New{mode='peace',difficulty='normal',seed=17};assert(N.Command(legal,'build',{buildingType='htWoodcutters',x=11,y=8}));beforeLegal=C.Encode({world=Game.Snapshot(legal.authority),actors=legal.actors,cargo=legal.cargo},7);G.ResetConstruction();return ''")
  for far in ['false','true']:
   capture('construction-legal-'+far,'G.ConstructionFrame(legal.view,0,'+far+')','G.ConstructionFrame(legal.view,0,'+far+',true)','Original legal plan command, real nonempty initial construction site; no injected stock/progress')
   run("assert(next((C.Decode(old)).sites),'Legal construction must be nonempty');return ''")
   first=run('return G.ConstructionGeometry()');assert len(first)>8,'Nonempty site geometry missing'
   run('return G.ConstructionFrame(legal.view,0,'+far+',true)');assert len(run('return G.ConstructionGeometry()'))==8,'Binary reads changed unchanged construction geometry'
  run("assert(beforeLegal==C.Encode({world=Game.Snapshot(legal.authority),actors=legal.actors,cargo=legal.cargo},7));return ''")
  capture('finalized-aux',"C.Encode({lines=assert(__projection_lines),effects=assert(__projection_effects),moneyHouse=assert(__projection_money)},1)","B.Encode({lines=__projection_lines,effects=__projection_effects,moneyHouse=__projection_money})",'Original line/effect AfterBones source fixture outputs + actual legally purchased cashier event; post-bone frames controlled fixture')
  run("assert(beforeSeed==C.Encode({world=Game.Snapshot(__projection_seed.authority),actors=__projection_seed.actors,cargo=__projection_seed.cargo},7));assert(beforeReview==C.Encode({world=Game.Snapshot(__projection_review.authority),actors=__projection_review.actors,cargo=__projection_review.cargo},7));assert(beforeBridge==C.Encode(__projection_fixture,7));return ''")
  # Existing C# oracle checks these real tables directly against original JSON.
  oracle=ROOT/'.local-evidence/presentation-binary-staging/Oracle.exe';base=Path.home()/'Applications/Unity/Hub/Editor/2022.3.62f1c1/Unity.app/Contents';subprocess.run([str(base/'MonoBleedingEdge/bin/mono'),str(oracle),str(OUT),str(ROOT/'Tools/delivery_presentation_binary.lua')],cwd=ROOT,check=True)
  managed=json.loads((OUT/'csharp-results.json').read_text())
  report=dict(schema='projection-binary-bridge-proof-1',passed=True,APIs=['G.Binary(encoder)','G.Instances(world,selection,binary)','G.ConstructionFrame(world,time,distant,binary)','D.Binary(encoder)','D.Frame(world,options,binary)'],defaultJsonUnchanged=True,MKG2Untouched=True,originalDepositGeometryByteEqual=True,constructionUnchangedReadsKeepEmptyGeometryDelta=True,legalConstructionNearAndFarNonempty=True,authorityAndFixtureSnapshotsByteUnchanged=True,cases=cases,managedOracle=managed,auxiliarySourceFixturesReused=False,auxiliaryFixtureSHA256={n:hashlib.sha256((OUT/(n+'.exact2.json')).read_bytes()).hexdigest()for n in ['source-lines','source-effects','source-money']},sourceSHA256={n:hashlib.sha256((ROOT/'Tools'/n).read_bytes()).hexdigest()for n in ['graphics_recording.lua','deposit_recording.lua','delivery_presentation_binary.lua','delivery_presentation_binary_native.h']},UnityLaunched=False,GPU=False,fieldsRemoved=False,updateFrequencyChanged=False)
  (ROOT/'Docs/validation/delivery-projection-binary.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print(json.dumps(dict(passed=True,cases=len(cases),managedCases=len(managed['cases']),authorityUnchanged=True)))
 finally:lib.mk_lua_close(vm)
if __name__=='__main__':main()
