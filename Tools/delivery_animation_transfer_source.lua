-- SPDX-License-Identifier: AGPL-3.0-only
-- Original NativeInterior queue and Ready ownership in an isolated display host.
-- Navigation, ledger progression and gameplay authority are not exercised here.
local M={};local I=require('scheme1.NativeInterior')
local function original(fn,key)
 local seen={};local function find(f,depth)
  if depth>4 or seen[f]then return end;seen[f]=true
  for i=1,100 do local n,v=debug.getupvalue(f,i);if not n then break end;if n==key then return v end end
  for i=1,100 do local n,v=debug.getupvalue(f,i);if not n then break end;if type(v)=='function'then local result=find(v,depth+1);if result then return result end end end
 end
 return assert(find(fn,0),'Frozen callback missing '..key)
end
local queue=original(I.Ready,'queue')
function M.At(state,b,u,recipe,mode,row,fraction)
 local event=mode=='collectOutput'and'finish'or'prepare'
 local task={id='presentation-qa-transfer',kind='production',recipeIndex=b.recipeIndex,inputs=recipe.inputs,outputs=recipe.outputs,acquired=true}
 u.task=task
 local rawField=b.type=='htFarm'and mode=='placeMaterial'
 if rawField then
  u.carry={ware=row.ware,raw=true,fieldHarvestBundle=true,destId=b.id}
  assert(require('scheme1.FarmerMotion').Raw(u,b),'Original raw field packet contract rejected')
 end
 local actor={house=b.id,point={table.unpack(row.feet)},distance=0,toolsHeld={},equipmentVersion=2,mode='idle',timer=0,frontLayoutVersion=1,
  materialPlaced=event=='finish',takenInputs={},outputsPlaced={},key=event..':'..task.id..':'}
 if rawField then actor.rawItem=task.id;actor.carryWare=u.carry.ware end
 -- Original queue selects the next feeding animal from completedBatches.
 -- Select an authored context only; no production batch or animal is advanced.
 if row.animalIndex then b.completedBatches=row.animalIndex-1 end
 actor.queue=queue(event,u,b,task,actor,require('scheme1.World').Definition(b))
 local selected
 for i,step in ipairs(actor.queue)do
  local d=step.data or{};local slot=d.slot
  if step.mode==mode and d.ware==row.ware and slot and slot.clip==row.clip and slot.index==(row.ordinal or 1)then selected=i;break end
 end
 assert(selected,'Original queue cannot reach selected transfer '..b.type..'/'..row.clip)
 local context={view=state.world,actors={[u.id]=actor},cargo={},authority={tick=0,units={[u.id]=u},buildings={[b.id]=b}}}
 local function originalAt(index,timer)
  actor.step=index;actor.atStep=true;actor.finished=false;actor.timer=timer-1;actor.updated=nil
  context.authority.tick=context.authority.tick+1
  I.Ready(context,event,u,b,task)
 end
 -- Execute the source's timer-six handoff and completion for each preceding
 -- native queue item. Their route is deliberately skipped by atStep=true.
 for i=1,selected-1 do
  originalAt(i,6)
  local duration=actor.queue[i].duration
  if duration>6 then originalAt(i,duration)end
 end
 local step=actor.queue[selected];local timer=step.duration*fraction
 actor.point={table.unpack(step.at)}
 for i=1,3 do assert(math.abs(actor.point[i]-row.feet[i])<.000001,'Source queue feet differ from original selected bank')end
 if timer>=6 then originalAt(selected,6);actor.timer=timer else originalAt(selected,timer)end
 b.workflowActor=actor
 return actor,{source='Original NativeInterior.Ready upvalue queue + unmodified Ready timer-six/completion callbacks',event=event,queueIndex=selected,queueSize=#actor.queue,duration=step.duration,timer=timer,key=actor.key,materialPlaced=actor.materialPlaced,carryWare=actor.carryWare,outputsPlaced=actor.outputsPlaced,takenInputs=actor.takenInputs,navigationSkipped=true,authorityWorldCreated=false,legalGameplayClaim=false}
end
return M
