-- SPDX-License-Identifier: AGPL-3.0-only
-- Actual post-victory QA-only legal construction, paid worker and real animal production.
local bundle,input,plan,out,reference=assert(arg[1]),assert(arg[2]),assert(arg[3]),assert(arg[4]),assert(arg[5]);assert(loadfile(bundle))()
local C=require('platform.Codec');local E=dofile(reference..'/tests/mode-difficulty-v1/Evidence.lua');local d=C.Decode(E.read(input));local N=require('scheme1.NativeSession');local s=N.Attach(assert(require('sim.Game').Restore(d.world)),d.actors,d.cargo);local w=s.authority;local start=w.tick;assert(start==596070);d=nil;collectgarbage('collect')
local commands=assert(io.open(out..'/commands.jsonl','wb'));local events=assert(io.open(out..'/events.jsonl','wb'));local cursor=#w.events;local p=cjson.decode(E.read(plan));local issued=p.legalPublicCommands;local stableId
for i=1,#issued do local c=issued[i];local okay,result=N.SourceCommand(s,c);E.line(commands,{tick=w.tick,command=c,accepted=okay==true,result=result});assert(okay,'original public command rejected: '..tostring(result));if c.kind=='planBuilding'then stableId=result end end
assert(stableId);commands:flush();E.save(s,out..'/after-public-orders.json')
local hits={};local function safe(v)if type(v)~='table'then return v end;local t={};for k,x in pairs(v)do t[tostring(k)]=safe(x)end;return t end
local function hit(kind,u)
 if hits[kind]then return end;local b=w.buildings[stableId];local W=require('scheme1.World');local x,z=W.Center(b);local row={qaOnly=true,kind=kind,tick=w.tick,unitId=u.id,buildingId=stableId,buildingType=b.type,origin={x,W.BaseY(w,b),z},unit=u,task=u.task,actor=s.actors[u.id],cargo=s.cargo[u.id],building=b,nativeCheck=N.Check(s),snapshot=out..'/'..kind..'-native-state.json'}
 E.save(s,row.snapshot);E.writeJson(out..'/'..kind..'-details.json',safe(row));hits[kind]={tick=w.tick,unitId=u.id,buildingId=stableId,snapshot=row.snapshot};E.writeJson(out..'/hits.json',hits);print('ACTUAL_STABLES_'..kind..' '..w.tick..' unit '..u.id..' building '..stableId);io.stdout:flush()
end
local function sample()
 local b=w.buildings[stableId];local worker=b.workerId and w.units[b.workerId];local total=0;for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'then total=total+1 end end
 E.writeJson(out..'/progress.json',safe({qaOnly=true,tick=w.tick,stableId=stableId,state=b.state,inventory=b.inventory,workerId=b.workerId,workerState=worker and worker.state,workerTask=worker and worker.task,workerActor=worker and s.actors[worker.id],waitReason=b.waitReason,beasts=b.beasts,population=total,nativeCheck=N.Check(s),hits=hits}));print('STABLES_QA '..w.tick..' '..b.state);io.stdout:flush()
end
sample()
local okay,err=xpcall(function()
 while w.tick<start+40000 do
  assert(N.Step(s))
  for i=cursor+1,#w.events do E.line(events,w.events[i])end;cursor=#w.events
  local b=w.buildings[stableId]
  for _,u in pairs(w.units)do if u.alive then local a=s.actors[u.id]
   if u.workplaceId==stableId and a and a.mode=='work'and a.animalPlan and u.task and u.task.kind=='production'and u.task.stage=='processing'then hit('groom',u)end
   if u.carry and u.carry.ware=='wtHorse'then hit('horse-cargo',u);if a and a.house==stableId then hit('lead-at-stables',u)end end
  end end
  if hits.groom and hits['lead-at-stables']then break end
  if w.tick%500==0 then sample();events:flush()end
 end
 sample();E.save(s,out..'/last-native-state.json');E.writeJson(out..'/result.json',{qaOnly=true,fromActualTick=start,toActualTick=w.tick,stableId=stableId,hits=hits,originalPublicCommands=#issued,resourcesPeopleHorseOrTimeInjected=false,sourceRulesChanged=false,nativeCheck=N.Check(s)})
end,debug.traceback)
commands:close();events:close();if not okay then E.save(s,out..'/failure-native-state.json');E.writeJson(out..'/failure.json',{tick=w.tick,error=err});error(err)end
