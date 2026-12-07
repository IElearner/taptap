local Arrival=require('sim.Arrival')
local R=require('sim.economy.Runtime');local D=R.D;local N=require('sim.Navigation')
local Pens=require('sim.economy.Pens')
local P={}
function P.Choose(b)
 local h=D.houses[b.type]
 local recipes=h.recipes or{}
 for offset=1,#recipes do
  local index=((b.economyRecipeCursor or 0)+offset-1)%#recipes+1;local recipe=recipes[index]
  local ordered=not h.needsPlayerOrder
  for ware in pairs(recipe.outputs or{})do if(b.orders[ware]or 0)>0 then ordered=true end end
  if ordered then
   local possible=true
   for ware,n in pairs(recipe.inputs or{})do if(b.inventory[ware]or 0)-(b.reservedOut[ware]or 0)<n then possible=false end end
   for ware,n in pairs(recipe.outputs or{})do if(b.inventory[ware]or 0)+(b.reservedIn[ware]or 0)+n>R.Capacity(b,ware,'outputs')then possible=false end end
   if possible then return index,recipe end
  end
 end
 return nil,'waiting for input, order or output space'
end
function P.Start(w,b,u,index,recipe,existing)
 local stages,total=R.Stages(D.houses[b.type],recipe);if not stages then b.waitReason=total;return false end
 if existing and(existing.fieldTripCount or 1)>1 then for _,step in ipairs(stages)do step.ticks=step.ticks*existing.fieldTripCount end end
 stages=R.SpeedStages(b,stages);total=0;for _,step in ipairs(stages)do total=total+step.ticks end
 local outputs,why=R.Outputs(recipe);if not outputs then b.waitReason=why;return false end
 local t=existing or R.Task(u,'production',b)
 if not existing then local okay,reason=R.Reserve(b,u,t,recipe.inputs or{},outputs);if not okay then b.waitReason=reason;return false end end
 b.economyRecipeCursor=index
 t.recipeIndex=index;t.stages=stages;t.totalDuration=total;t.totalTicks=t.totalTicks or 0;t.stageIndex=1;t.stageTicks=0;t.conditionalBeastGrowth=recipe.conditionalBeastGrowth
 u.task=t;b.waitReason=nil;return true
end
function P.Finish(w,b,u,t)
 if not Arrival.Ready(w,'finish',u,b,t)then return end
 if t.nurseryCare then require('sim.economy.Nursery').Finish(w,b,u,t)end
 if t.mineResourceId then
  local r=w.resources[t.mineResourceId]
  if not r or r.economyReservedBy~=t.id or(r.quantity or 0)<1 or b.boundDepositId and r.boundBuildingId~=b.id then b.waitReason='reserved mineral deposit unavailable';return end
  require('sim.Minerals').Initialize(r)
  r.quantity=r.quantity-1;r.economyReservedBy=nil
  if b.boundDepositId and r.quantity==0 then r.depleted=true end
  w.resourceRevision=(w.resourceRevision or 0)+1
  R.Event(w,'gather',next(t.outputs),1,r.id,t.id,u,'real finite mineral deposit')
 end
 local make=true
 if t.conditionalBeastGrowth then
  b.beasts=b.beasts or{};for i=1,5 do b.beasts[i]=b.beasts[i]or{age=0}end
  local slot=R.Random(w,5);b.beasts[slot].age=b.beasts[slot].age+1;local ready
  for i=1,5 do if b.beasts[i].age>3 then ready=i end end
  make=ready~=nil;if ready then b.beasts[ready].age=0;b.lastBeastSlot=ready end
 end
 if make then
  for _,ware in ipairs(R.Keys(t.outputs))do local n=t.outputs[ware];b.inventory[ware]=(b.inventory[ware]or 0)+n;R.Event(w,'produce',ware,n,t.id,b.id,u,'original recipe yield');w.stats.produced=w.stats.produced or{};w.stats.produced[ware]=(w.stats.produced[ware]or 0)+n
   if D.houses[b.type].needsPlayerOrder then b.orders[ware]=math.max(0,(b.orders[ware]or 0)-n)end
  end
 end
 R.Release(b,t);b.production=nil;b.progress=0;b.completedBatches=(b.completedBatches or 0)+1;b.lastEconomyTask=R.Copy(t)
 u.task=nil;u.action='idle';u.state='idle';u.workAnimation=nil;u.restUntil=w.tick+((b.type=='htFarm'or b.type=='htVineyard')and 0 or(D.houses[b.type].workerRestTicks or 0))
end
function P.Update(w,b,u,t)
 local home=N.Entrance(w,b)
 if u.inBuildingId~=b.id then
  u.state='returning';if not R.EnterHouse(w,u,t,b,'uaWalk')then return end
  u.action='idle';return
 end
 if t.stage~='processing'then
  if not Arrival.Ready(w,'prepare',u,b,t)then return end
  local alreadyPaid=t.inputCommitted
  if not R.Consume(w,b,u,t)then b.waitReason='reserved production input missing';return end
  if b.type=='htSwine' and not alreadyPaid then Pens.CommitCorn(b,t.inputs.wtCorn) end
  if u.carry and u.carry.raw then R.Event(w,'consume',u.carry.ware,u.carry.quantity or 1,u.id,t.id,u,'raw gathered portions enter original house processing');u.carry=nil end
  t.stage='processing';t.stageTicks=0;t.stageIndex=1
 end
 u.state='working';u.action='work'
 local step=t.stages[t.stageIndex]
 if not step then P.Finish(w,b,u,t);return end
 u.workAnimation=step.action;t.stageTicks=t.stageTicks+1;t.totalTicks=t.totalTicks+1
 if t.nurseryCare then require('sim.economy.Nursery').Tick(b,t)end
 local shownTicks,shownIndex=t.stageTicks,t.stageIndex
 R.Visual(u,t,'processing','uaWalk',shownTicks,step.ticks)
 if t.stageTicks>=step.ticks then t.stageIndex=t.stageIndex+1;t.stageTicks=0 end
 R.Publish(b,u,t)
 R.HouseVisual(b,step,shownTicks,shownIndex)
 if t.stageIndex>#t.stages then P.Finish(w,b,u,t)end
end
return P
