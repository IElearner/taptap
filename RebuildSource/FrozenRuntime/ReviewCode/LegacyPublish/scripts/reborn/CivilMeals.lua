local C=require('reborn.Catalog')
local Book=require('reborn.StockBook')
local Space=require('reborn.Space')
local H={}
local rules=C.definitions.constants
local max,min,pace=rules.UNIT_MAX_CONDITION,rules.UNIT_MIN_CONDITION,rules.UNIT_CONDITION_PACE
local food=C.definitions.chinese
local function freeSeat(b)
 b.eaters=b.eaters or{}
 for i=1,6 do if not b.eaters[i]then return i end end
end
local function stocked(w,b)
 for _,ware in ipairs(food.foodWares)do if Book.Available(w.book,'b:'..b.id,ware)>0 then return true end end
end
local function canLeave(w,u)
 if u.job or u.carry or u.commute or u.squadId or u.recoveryJob then return false end
 local b=w.buildings[u.workplaceId]
 if b then
  local a=b.workflowActor
  -- A paused batch keeps its paid inputs and work clock on the bench.
  -- Its resident can leave after parking the tools and reaching the rest bay.
  local parked=not b.enabled and u.inBuildingId==b.id and (not a or a.mode=='rest'or a.mode=='offDuty')
  if not parked and (b.task or b.workflowInputsConsumed or b.workflowInputAccount or b.workerJob and b.workerJob.phase~='idle')then return false end
  if a then
   for _,held in pairs(a.toolsHeld or{})do
    if held then
     if w.scheme1 and u.inBuildingId==b.id then require('scheme1.Workflows').ParkDuty(w,b)end
     return false
    end
   end
   if a.carryClaim or a.inputClaims or a.outClaim or a.holdsNurseryCan or a.machineOn or a.shelfAccess and a.shelfAccess.held then return false end
  end
 end
 return true
end
local function stopBuilder(w,u)
 local b=w.buildings[u.constructionId]
 if b and b.site then
  if b.site.crew then b.site.crew[u.id]=nil end
  if b.builderId==u.id then b.builderId=nil end
  b.site.goal=nil;u.constructionId=nil
 end
 local r=w.roads[u.roadTaskKey]
 if r then r.builderId=nil;u.roadTaskKey=nil end
end
local function insideRoute(w,b,from,to)
 if not w.scheme1 then return {}end
 return require('scheme1.Navigation').Route(require('scheme1.Library').navigation[b.type],from,to)
end
local function room(m,b,points)
 m.room=b.id;m.path=points;m.position=points[1];m.index=2
end
local function walkRoom(m,u)
 local p=m.path and m.path[m.index];if not p then m.position=nil;m.room=nil;return true end
 local a=m.position;local dx,dy,dz=p[1]-a[1],p[2]-a[2],p[3]-a[3]
 local length=math.sqrt(dx*dx+dy*dy+dz*dz);u.action='walk'
 if math.abs(dx)+math.abs(dz)>.001 then u.direction=math.abs(dx)>math.abs(dz)and(dx>0 and'E'or'W')or(dz>0 and'S'or'N')end
 if length<=.145 then m.position=p;m.index=m.index+1
 else m.position={a[1]+dx*.145/length,a[2]+dy*.145/length,a[3]+dz*.145/length}end
 return false
end
local function finish(w,u,b)
 local m=u.meal;if b and b.eaters and b.eaters[m.seat]==u.id then b.eaters[m.seat]=nil end
 u.meal=nil;u.inBuildingId=nil;u.inside=nil;u.hidden=nil;u.route=nil;u.state='idle';u.action='idle'
 u.nextMealSearch=w.tick+21
end
local function enterDoor(w,b,u)
 u.route={Space.Door(w.spatial.buildings[b.id])};u.routeIndex=1
end
local function seek(w,u,api)
 if not canLeave(w,u)then return end
 -- A builder inside a prepared lot must first leave over the prepared ground.
 if u.constructionId then
  local site=w.buildings[u.constructionId]
  if site and site.site.stage=='prepare' then return end
 end
 u.nextMealSearch=w.tick+11
 local home=w.buildings[u.inBuildingId];local from=home and home.entrance or u
 local inn,path
 for _,id in ipairs(C.Keys(w.buildings))do local b=w.buildings[id]
  if b.type=='htInn'and b.state=='complete'and b.enabled and freeSeat(b)and stocked(w,b)then
   local p=api.route(w,from,b.entrance,false);if p and(not path or #p<#path)then inn,path=b,p end
  end
 end
 if not inn then return end
 local m={innId=inn.id,homeId=u.workplaceId,phase='travel',foodIndex=1,count=0}
 if home then
  local a=home.workflowActor
  local exit={}
  if w.scheme1 and a then
   local model=require('scheme1.World').Definition(home)
   local cell=require('scheme1.Library').cellSize
   exit=insideRoute(w,home,{a.x*cell/40,a.floorY or 0,a.y*cell/40},model.anchors.door)
   if not exit then return end
  end
  m.exitId=home.id;m.phase='leaveRoom';room(m,home,exit)
 else u.route=Space.AlignRoute(u,path);u.routeIndex=1 end
 stopBuilder(w,u);u.meal=m;u.state='seekingFood'
end
-- A porter can finish a delivery and receive another bid on the same tick.
-- KaM checks condition at this idle boundary before accepting the next task.
function H.BeforeDelivery(w,u,route)
 if w.normalVersion and u.alive and u.condition<min and not(u.job or u.meal or u.commute or u.recoveryJob)then
  seek(w,u,{route=route})
 end
end
local function step(w,u,api)
 local m=u.meal;local b=w.buildings[m.innId]
 if not b then finish(w,u);return end
 if m.phase=='leaveRoom'then
  if walkRoom(m,u)then
   local home=w.buildings[m.exitId]
   u.inBuildingId=nil;u.hidden=nil;u.inside=nil;u.route={home.entrance};u.routeIndex=1;m.phase='leaveHome'
  end
 elseif m.phase=='leaveHome'then
  if api.move(u)then m.phase='travel';u.route=nil end
 elseif m.phase=='travel'then
  if not u.route and not api.setRoute(w,u,b.entrance,false)then finish(w,u,b);return end
  if api.move(u)then m.phase='enter';enterDoor(w,b,u)end
 elseif m.phase=='enter'then
  if api.move(u)then
   local seat=freeSeat(b)
   if not seat or not stocked(w,b)then u.route={b.entrance};u.routeIndex=1;m.phase='leave';return end
   local path={}
   if w.scheme1 then
    local model=require('scheme1.World').Definition(b);local approach=model.seatApproaches or model.anchors.seatApproaches
    path=assert(insideRoute(w,b,model.anchors.door,approach[seat]))
   end
   room(m,b,path);m.seat=seat;b.eaters[seat]=u.id;u.inBuildingId=b.id;m.phase='approachSeat'
  end
 elseif m.phase=='approachSeat'then
  if walkRoom(m,u)then m.phase='choose' end
 elseif m.phase=='eat'then
  u.action='eat';u.state='eating';m.remaining=m.remaining-1
  if m.remaining<=0 then m.phase='choose' end
 elseif m.phase=='choose'then
  while m.count<2 and u.condition<max*rules.UNIT_CONDITION_FULL_THRESHOLD and m.foodIndex<=#food.foodWares do
   local ware=food.foodWares[m.foodIndex];m.foodIndex=m.foodIndex+1
   if Book.Consume(w.book,'b:'..b.id,ware,1,'平民就餐 '..u.id)then
    m.count=m.count+1;m.remaining=116;m.phase='eat';u.action='eat';u.state='eating'
    u.condition=math.min(max,u.condition+max*food.foodRestore[ware]);m.ware=ware
    b.diningServed=b.diningServed or{};b.diningServed[m.seat]={tick=w.tick,ware=ware,unitId=u.id}
    w.metrics.meals=w.metrics.meals+1;u.mealsEaten=(u.mealsEaten or 0)+1;return
   end
  end
  local backwards={};for i=#m.path,1,-1 do backwards[#backwards+1]=m.path[i]end
  room(m,b,backwards);b.eaters[m.seat]=nil
  if b.diningServed then b.diningServed[m.seat]=nil end;m.phase='exitRoom'
 elseif m.phase=='exitRoom'then
  if walkRoom(m,u)then u.inBuildingId=nil;u.route={b.entrance};u.routeIndex=1;m.phase='leave'end
 elseif m.phase=='leave'then
  if api.move(u)then
   local home=w.buildings[m.homeId];finish(w,u,b)
   if home then u.commute={phase='returnHome',buildingId=home.id}end
  end
 end
end
function H.Update(w,api)
 for _,id in ipairs(C.Keys(w.units))do local u=w.units[id]
  if u.alive then
   if w.tick%pace==0 and not(u.meal and u.meal.phase=='eat')then u.condition=(u.condition or max)-1 end
   if u.condition<=0 then
    local inn=u.meal and w.buildings[u.meal.innId]
    if u.meal then finish(w,u,inn)end
    stopBuilder(w,u);u.alive=false;u.deathTick=w.tick;u.action='die';u.state='dead'
    require('reborn.FreightRecovery').OnDeath(w,u)
    w.metrics.deaths=(w.metrics.deaths or 0)+1
   elseif u.meal then step(w,u,api)
   elseif not u.squadId and u.condition<min and w.tick>=(u.nextMealSearch or 0)then
    seek(w,u,api)
   end
  end
 end
end
return H
