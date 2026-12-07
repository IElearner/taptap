local Arrival=require('sim.Arrival')
-- KaM original work plans, DAT quantities/counts, and persistent worker ownership.
local R=require('sim.economy.Runtime');local D=R.D;local N=require('sim.Navigation')
local P=require('sim.economy.Production');local G=require('sim.economy.Gather');local People=require('sim.economy.People')
local T=require('sim.Retraining')
local Pens=require('sim.economy.Pens')
local E={}
local function ours(t)return t and(t.kind=='production'or t.kind=='gather'or t.kind=='economyReturn'or t.kind=='economyExit')end
local function adopt(b,u)
 local task=b.economyOrphan;if not task then return end
 task.unitId=u.id;u.task=task;b.economyOrphan=nil
 if b.economyOrphans then b.economyOrphan=table.remove(b.economyOrphans,1)end
 if b.economyReservations and b.economyReservations[task.id]then b.economyReservations[task.id].unitId=u.id;b.economyReservations[task.id].ownerId=nil end
end
function E.Assign(w)
 for _,u in pairs(w.units)do if not u.alive then E.OnDeath(w,u)end end
 -- Reconcile legacy reverse bindings with one census, rather than a full
 -- population scan for every house. Assignment still uses the same ID order.
 local assigned={};local unitIds
 for uid,u in pairs(w.units)do if u.alive and u.workplaceId then
  local row=assigned[u.workplaceId]or{};assigned[u.workplaceId]=row;row[uid]=true
 end end
 for _,id in ipairs(R.Keys(w.buildings))do local b=w.buildings[id];local h=D.houses[b.type]
  b.workerIds=b.workerIds or{};if b.workerId then b.workerIds[b.workerId]=true end
  for uid in pairs(b.workerIds)do local u=w.units[uid];if not u or not u.alive or u.workplaceId~=b.id or b.state=='destroyed'then b.workerIds[uid]=nil end end
  -- Rebuild both directions, including jobs saved before worker maps existed.
  for uid in pairs(assigned[b.id]or{})do local u=w.units[uid];if u and u.alive and u.workplaceId==b.id then b.workerIds[uid]=true end end
  E.TrimWorkers(w,b)
  local count=0;for _ in pairs(b.workerIds)do count=count+1 end
  if b.state=='complete'and b.enabled~=false and h.worker and h.worker~='utNone'and b.type~='htBarracks'then
   for slot=count+1,1 do
    local chosen,score;local entrance=N.Entrance(w,b)
    unitIds=unitIds or R.Keys(w.units)
    for _,uid in ipairs(unitIds)do local u=w.units[uid]
     if u.alive and not u.annexedLegacy and u.type==h.worker and not u.retraining and not u.workplaceId and not u.barracksId and not u.hungerTask and not u.task and not u.carry then
      local d=(u.x-entrance.x)^2+(u.y-entrance.y)^2;if(not score or d<score)and N.FindShared(w,u,entrance,false)then chosen,score=u,d end
     end
    end
    if chosen then b.workerIds[chosen.id]=true;chosen.workplaceId=b.id
     if b.economyOrphan then adopt(b,chosen)else chosen.task=R.Task(chosen,'economyReturn',b)end
    end
   end
  end
  b.workerId=R.Keys(b.workerIds)[1]
 end
end
-- Retire an old expansion's extra employee without deleting the resident,
-- their paid work, or harvested cargo. The remaining worker resumes committed
-- jobs from the existing orphan queue; the spare exits through the real door.
function E.TrimWorkers(w,b)
 local h=D.houses[b.type]
 if not h.worker or h.worker=='utNone' or b.type=='htBarracks' then return end
 local ids=R.Keys(b.workerIds)
 if #ids<=1 then return end
 local keep=b.workerId and b.workerIds[b.workerId]and b.workerId or ids[1]
 for _,id in ipairs(ids)do if id~=keep then
  local u=w.units[id]
  if u then
   local inside,door,doorway=u.inBuildingId,u.doorHouseId,u.inDoorway
   local production=b.production
   local ownProduction=production and u.task and production.taskId==u.task.id
   if ours(u.task)then E.CancelUnit(w,u,'single workplace employee')end
   -- Cancelling a secondary job must not erase the current primary workpiece.
   if not ownProduction then b.production=production end
   b.workerIds[id]=nil;u.workplaceId=nil;u.restUntil=nil;u.workAnimation=nil
   if u.hungerTask or u.deliveryId then
    -- Independent meals/deliveries retain their actual room and threshold.
    u.inBuildingId,u.doorHouseId,u.inDoorway=inside,door,doorway
   else
    local home=(inside or door)and w.buildings[inside or door]
    if home and home.state=='complete' then
     u.inBuildingId,u.doorHouseId,u.inDoorway=inside,door,doorway
     u.task=R.Task(u,'economyExit',home)
    else u.task=nil;u.inBuildingId=nil;u.inDoorway=nil;u.doorHouseId=nil end
    u.state='idle';u.action='idle';u.path=nil
   end
  else b.workerIds[id]=nil end
 end end
 b.workerId=keep
end
function E.CancelUnit(w,u,reason)
 local t=u.task;if not ours(t)then return end
 local b=w.buildings[t.buildingId]
 if b then
  require('sim.economy.Nursery').Cancel(w,b,u,t)
  local previousOrphan=b.economyOrphan
  if u.carry and u.carry.raw then
   w.economyDrops=w.economyDrops or{};local id=t.id..':drop';w.economyDrops[id]={id=id,x=u.x,y=u.y,carry=R.Copy(u.carry),state='ground'}
   R.Event(w,'transfer',u.carry.ware,u.carry.quantity or 1,u.id,id,u,reason);u.carry=nil;t.kind='gather';t.stage='recoverCargo';t.dropId=id;b.economyOrphan=t
  elseif t.inputCommitted then b.economyOrphan=t
  else
   R.Release(b,t)
   if t.plantPoint and w.economyPlantSites then w.economyPlantSites[t.plantPoint.x..','..t.plantPoint.y]=nil end
   local resource=t.resourceId and(w.resources[t.resourceId]or w.fields[t.resourceId]);if resource and resource.economyReservedBy==t.id then resource.economyReservedBy=nil end
   b.production=nil
  end
  if b.economyOrphan==t then
   t.unitId=nil;local record=b.economyReservations and b.economyReservations[t.id];if record then record.unitId=nil;record.ownerId=b.id end
   if b.production then b.production.paused=true;b.production.unitId=nil end
  end
  if previousOrphan and b.economyOrphan==t and previousOrphan~=t then b.economyOrphans=b.economyOrphans or{};b.economyOrphans[#b.economyOrphans+1]=t;b.economyOrphan=previousOrphan end
  if b.workerIds then b.workerIds[u.id]=nil end
  if b.workerId==u.id then b.workerId=R.Keys(b.workerIds or{})[1]end
 end
 u.task=nil;u.workplaceId=nil;u.inBuildingId=nil;u.path=nil
end
function E.CancelBuilding(w,b)
 People.CancelSchool(w,b)
 People.CancelAllQueued(w,b)
 for _,u in pairs(w.units)do if u.workplaceId==b.id then E.CancelUnit(w,u,'workplace closed')end end
 -- Demolition settles acquired cargo and world resource claims before cancelling jobs.
 b.workerId=nil;b.workerIds={}
end
function E.OnDeath(w,u)
 if u.annexedLegacy then require('sim.EnemyBases').OnUnitDeath(w,u)end
 T.OnDeath(w,u)
 if ours(u.task)then E.CancelUnit(w,u,'worker died; actual work retained')end
 local home=u.workplaceId and w.buildings[u.workplaceId];if home then if home.workerIds then home.workerIds[u.id]=nil end;if home.workerId==u.id then home.workerId=R.Keys(home.workerIds or{})[1]end end
 local barracks=u.barracksId and w.buildings[u.barracksId];if barracks and barracks.recruits then barracks.recruits[u.id]=nil end
 u.workplaceId=nil;u.inBuildingId=nil;u.barracksId=nil
end
function E.MiningArea(w,b)return G.MiningArea(w,b)end
function E.Update(w,profile)
 if w.paused then return end
 local detail=profile and{};local started=profile and profile.now()
 local function timed(name,fn,...)
  if not profile then return fn(...)end
  local begin=profile.now();local a,b=fn(...);detail[name]=(detail[name]or 0)+math.max(0,(profile.now()-begin)%4294967296)
  if profile.count then profile.count(name,1)end;return a,b
 end
 local growthStarted=profile and profile.now()
 G.Grow(w)
 for _,b in pairs(w.buildings)do
  if b.type=='htSwine' and b.state=='complete' then Pens.Tick(b) end
 end
 if profile then detail.economyGrowth=math.max(0,(profile.now()-growthStarted)%4294967296)end
 for _,id in ipairs(R.Keys(w.units))do local u=w.units[id]
  if not u.hungerTask and u.visualAnimation and u.visualAnimation.owner=='economy'then u.visualAnimation=nil end
  if not u.alive then E.OnDeath(w,u)end
  local b=u.workplaceId and w.buildings[u.workplaceId]
  if u.alive and not u.hungerTask and u.task and u.task.kind=='economyExit'then
   local exitBuilding=w.buildings[u.task.buildingId]
   if exitBuilding and exitBuilding.state=='complete'then
    if timed('economyHome',R.DoorVisual,w,u,u.task,exitBuilding,false,'uaWalk')then u.task=nil;u.state='idle'end
   else u.task=nil;u.inBuildingId=nil end
  elseif u.alive and not u.annexedLegacy and b and b.state=='complete'then
   local t=u.task
   if b.economyOrphan and(not t or t.kind=='economyReturn'or t.kind=='economyExit')then adopt(b,u);t=u.task end
   if u.hungerTask then if t and ours(t)then R.Publish(b,u,t,true)end
    -- Hunger owns visualAnimation while its independent task is active.
   elseif t and t.kind=='economyReturn'then
    if timed('economyHome',R.EnterHouse,w,u,t,b,'uaWalk')then u.task=nil;u.state='idle';u.action='idle'end
   elseif t and t.kind=='gather'then timed('economyGatherWork',G.Update,w,b,u,t)
   elseif t and t.kind=='production'then timed('economyProduction',P.Update,w,b,u,t)
   elseif not t and not u.retraining and not u.carry and u.inBuildingId~=b.id then u.task=R.Task(u,'economyReturn',b)
   elseif not t and not u.retraining and not u.carry and b.enabled~=false and w.tick>=(u.restUntil or 0)and Arrival.Ready(w,'restComplete',u,b,nil)then
    local h=D.houses[b.type]
    if h.gather then local recipe=h.recipes[1];if recipe then timed('economyGatherSearch',G.Start,w,b,u,1,recipe)else b.waitReason='missing original gathering plan'end
    elseif #(h.recipes or{})>0 then local index,recipe=timed('economyProduction',P.Choose,b);if index then timed('economyProduction',P.Start,w,b,u,index,recipe)else b.waitReason=recipe end
    end
   end
  end
 end
 local peopleStarted=profile and profile.now()
 T.Update(w)
 People.Recruits(w)
 for _,id in ipairs(R.Keys(w.buildings))do local b=w.buildings[id]
  if b.state=='complete'then if b.type=='htSchool'then People.School(w,b)elseif b.type=='htBarracks'then People.Barracks(w,b)elseif b.type=='htTownHall'then People.TownHall(w,b)end end
 end
 if profile then
  detail.economyPeople=math.max(0,(profile.now()-peopleStarted)%4294967296)
  local accounted=0;for _,ms in pairs(detail)do accounted=accounted+ms end
  detail.economyOther=math.max(0,(profile.now()-started)%4294967296-accounted)
  for _,name in ipairs({'economyGrowth','economyGatherSearch','economyGatherWork','economyProduction','economyHome','economyPeople','economyOther'})do profile.record(name,detail[name]or 0)end
 end
end
function E.Capabilities(w,b)
 local h=D.houses[b.type]
 return{school=b.type=='htSchool',barracks=b.type=='htBarracks',townHall=b.type=='htTownHall',production=h.recipes and #h.recipes>0 or false}
end
return E
