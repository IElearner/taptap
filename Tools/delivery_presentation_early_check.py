#!/usr/bin/env python3
"""Before/after complete frame streams for far/mount early paths, no GPU."""
import ctypes,gzip,hashlib,json,os,threading
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'.local-evidence/presentation-early-staging';OUT.mkdir(exist_ok=True)
SNAP=OUT/'snapshot';(SNAP/'Tools').mkdir(parents=True,exist_ok=True)
# Freeze shared pure tool text once so concurrent Root UI work cannot change
# the compared program between variants. The adopted inputs remain read-only.
for p in (ROOT/'Tools').glob('*.lua'):(SNAP/'Tools'/p.name).write_bytes(p.read_bytes())
bundle=ROOT/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt';(SNAP/'authority.lua').write_bytes(bundle.read_bytes())
for name in ['distant_actor_recording','mounted_recording']:
 (SNAP/'Tools'/(name+'.before.lua')).write_bytes((OUT/'Tools'/(name+'.before.lua')).read_bytes())
lib=ctypes.CDLL(str(ROOT/'UnityProject/Assets/Game/Plugins/macOS/libmk_lua54.dylib'));lib.mk_lua_create.restype=ctypes.c_void_p;lib.mk_lua_close.argtypes=[ctypes.c_void_p];lib.mk_lua_eval.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.POINTER(ctypes.c_void_p),ctypes.POINTER(ctypes.c_size_t)]
def quote(s):return '[========['+str(s)+']========]'
vm=lib.mk_lua_create()
def run(script):
 b=script.encode();p=ctypes.c_void_p();n=ctypes.c_size_t();code=lib.mk_lua_eval(vm,b,len(b),ctypes.byref(p),ctypes.byref(n));raw=ctypes.string_at(p,n.value);assert code==0,raw.decode(errors='replace');return raw
try:
 run("assert(loadfile("+quote(SNAP/'authority.lua')+"))();__early_B=assert(loadfile('Tools/delivery_presentation_binary.lua'))();return ''")
 run("""local original=loadfile;local open=io.open
 loadfile=function(path,...)
  if path=='UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'then return function()end end
  local critical=path=='Tools/distant_actor_recording.lua'or path=='Tools/mounted_recording.lua'
  local mapped=path
  if path:sub(1,6)=='Tools/'then mapped="""+quote(SNAP)+"""..'/'..path;if critical and __early_variant=='baseline'then mapped=mapped:gsub('%.lua$','.before.lua')end end
  local f,why=original(mapped,...);if not f then return f,why end
  if critical then return function(...)local m=f(...);local frame=m.Frame;m.Frame=function(...)local value=frame(...);local bytes=__early_B.Encode(value);__early_pipe:write(string.pack('<I4',#bytes),bytes);__early_pipe:flush();return value end;return m end end
  return f
 end
 io.open=function(path,mode,...)
  if mode and mode:find('w',1,true)and path:sub(1,16)=='Docs/validation/'then path="""+quote(OUT)+"""..'/source-'..__early_case..'-'..__early_variant..'.json'end
  return open(path,mode,...)
 end
 return ''""")
 results=[]
 for case in ['mounted','distant']:
  source=(SNAP/'Tools'/('check_'+('mounted'if case=='mounted'else'distant_actor')+'_recording.lua')).read_text()
  if case=='mounted':
   source=source.split('-- Actual 300 review')[0]+"\nM.Reset();local normal=Skin.Definition('utSerf');update(99,normal,pose(0,0),true,false);update(99,Skin.Definition('utKnight'),pose(0,0));update(99,normal,pose(0,0));assert(M.Views()[99]==nil);M.BeginFrame();M.UpdateActor(100,normal,pose(0,0),true,true);assert(next(M.Frame().mounts)==nil);print('MOUNTED_EARLY_SOURCE_CASES_PASS')\n"
  else:
   source+="""
-- Existing far bodies/props/real dining seats must release on near and offscreen.
D.Begin(s);for id,unit in pairs(s.world.units)do if unit.alive then D.Actor(unit,s.poses[id],Skin.Definition(unit.type,s.poses[id].buildingKind),false)end end
D.Frame();Rooms.AfterActors(s,{})
for _,parts in pairs(D.State().distantProps)do assert(not(parts.dining and parts.dining.setting),'Near switch retained dining owner')end
for round=1,4 do D.Begin(s);for id,unit in pairs(s.world.units)do if unit.alive then D.Actor(unit,s.poses[id],Skin.Definition(unit.type,s.poses[id].buildingKind),true)end end;D.Frame()end
D.Begin(s);for id,unit in pairs(s.world.units)do if unit.alive then local p={};for k,v in pairs(s.poses[id])do p[k]=v end;p.inView=false;D.Actor(unit,p,Skin.Definition(unit.type,p.buildingKind),true)end end
D.Frame();Rooms.AfterActors(s,{})
for _,parts in pairs(D.State().distantProps)do assert(not(parts.dining and parts.dining.setting),'Offscreen retained dining owner')end
assert(before==Codec.Encode({world=Game.Snapshot(session.authority),actors=session.actors,cargo=session.cargo},7));require('scheme1.NativeSession').Close(session)
print('FAR_EARLY_RELEASE_SOURCE_CASES_PASS')
"""
  for variant in ['baseline','optimized']:
   pipe=OUT/(case+'-'+variant+'.fifo');pipe.unlink(missing_ok=True);os.mkfifo(pipe);stats={'frames':0,'bytes':0,'allBytesEqual':True};errors=[];archive=OUT/(case+'-baseline.gz')
   def read_stream():
    try:
     with pipe.open('rb',buffering=0)as f,gzip.open(archive,'wb'if variant=='baseline'else'rb')as archive_file:
      def exact(n):
       parts=[]
       while n:
        p=f.read(n)
        if not p:raise EOFError('Truncated stream')
        parts.append(p);n-=len(p)
       return b''.join(parts)
      while True:
       header=f.read(4)
       if not header:break
       if len(header)<4:header+=exact(4-len(header))
       length=int.from_bytes(header,'little');assert length<=64*1024*1024;data=exact(length);record=header+data
       stats['frames']+=1;stats['bytes']+=length
       if variant=='baseline':archive_file.write(record)
       else:
        expected=archive_file.read(len(record))
        if expected!=record:
         stats['allBytesEqual']=False
         if not errors:errors.append('Frame '+str(stats['frames'])+' complete wire differs')
      if variant!='baseline'and archive_file.read(1):errors.append('Optimized frame stream is shorter')
    except Exception as e:errors.append(str(e))
   reader=threading.Thread(target=read_stream,daemon=True);reader.start()
   try:run("__early_variant="+quote(variant)+";__early_case="+quote(case)+";__early_pipe=assert(io.open("+quote(pipe)+",'wb'));(function()\n"+source+"\nend)();__early_pipe:close();return ''")
   finally:
    run("if __early_pipe and io.type(__early_pipe)=='file'then __early_pipe:close()end;__early_pipe=nil;return ''");reader.join(60);pipe.unlink(missing_ok=True)
   assert not reader.is_alive(),'Stream reader did not finish';assert not errors,errors
   results.append(dict(case=case,variant=variant,**stats));print(case,variant,stats,flush=True)
 report=dict(schema='presentation-early-source-proof-1',passed=True,results=results,comparison='Same frozen tool snapshots and same native Lua state/hash seed; every original Frame wire byte streamed and compared, not only counts',coverage=['3 original mounted roles, gait/teleport/idle/patrol/near/far/hide/remove','2 original led animals, trail/near/far/hide/remove','existing mount replaced by normal role and empty normal-role calls','real 300-person source far cold carry/readiness transitions','real source room/dining ownership near/offscreen release and far return'],snapshotSHA256={p.name:hashlib.sha256(p.read_bytes()).hexdigest()for p in [SNAP/'authority.lua',SNAP/'Tools/distant_actor_recording.before.lua',SNAP/'Tools/distant_actor_recording.lua',SNAP/'Tools/mounted_recording.before.lua',SNAP/'Tools/mounted_recording.lua']},UnityLaunched=False,GPU=False,sourceRulesChanged=False)
 (ROOT/'Docs/validation/delivery-presentation-early.json').write_text(json.dumps(report,indent=2)+'\n');print('PRESENTATION_EARLY_ALL_STREAMS_PASS')
finally:lib.mk_lua_close(vm)
