local Arrival=require('sim.Arrival')
-- SPDX-License-Identifier: AGPL-3.0-only
-- Single-ware road deliveries. Reservations remain numeric totals; tasks own them.
local D=require('data.Definitions')
local N=require('sim.Navigation')
local Bids=require('sim.logistics.Bids')
local Matcher=require('sim.logistics.Matcher')
local Runtime=require('sim.economy.Runtime')
local L={}
local function quantity(t)return t.quantity or 1 end
local workspaces=setmetatable({}, {__mode='k'})
local function clear(t)for k in pairs(t)do t[k]=nil end end
local function sortedInto(out,t)clear(out);for _,v in pairs(t or{})do out[#out+1]=v end;table.sort(out,function(a,b)return a.id<b.id end);return out end
local function workspace(w)
 local work=workspaces[w]
 if not work then work={buildings={},sites={},roadKeys={},fieldKeys={},units={},idle={},ground={},live={},matcher={}};workspaces[w]=work end
 local root=rawget(w,'_navigationWorld')or w
 if work.tick~=w.tick or work.revision~=w.navigationRevision or work.ownership~=w.ownershipRevision or work.rootBuildings~=root.buildings or work.rootRoads~=root.roads or work.rootFields~=root.fields then
  work.tick=w.tick;work.revision=w.navigationRevision;work.ownership=w.ownershipRevision
  work.rootBuildings=root.buildings;work.rootRoads=root.roads;work.rootFields=root.fields
  work.haveBuildings=false;work.haveSites=false
 end
 return work
end
local function buildingRows(w)
 local work=workspace(w)
 if not work.haveBuildings then sortedInto(work.buildings,w.buildings);work.haveBuildings=true end
 return work.buildings,work
end
local BLOCKED_HOUSE_ROUTE_TICKS=24
local foods={};for _,ware in ipairs((D.chinese or{}).foodWares or (D.houses.htInn or{}).inputTypes or{})do foods[ware]=true end
local schoolWare=((D.chinese or{}).schoolFee or{}).ware or next((D.houses.htSchool or{}).inputs or{})
local function sorted(t) local a={} for _,v in pairs(t or {}) do a[#a+1]=v end table.sort(a,function(x,y)return x.id<y.id end) return a end
local function source(w,t) if t.sourceKind=='ground' then return (w.groundCargo or {})[t.sourceKey] end return w.buildings[t.sourceId] end
local function destination(w,t) if t.destKind=='unit' then return w.units[t.targetUnitId] elseif t.destKind=='road' then return w.roads[t.destKey] elseif t.destKind=='field' then return w.fields[t.destKey] end return w.buildings[t.destId] end
local function entrance(w,b) if b.logisticsKind then return {x=b.x,y=b.y} end return N.Entrance(w,b) end
-- Supplier access is an explicit empty-handed road-joining leg.
local function toSource(w,u,b)
 local p=N.Entrance(w,b);local from=u
 if u.inBuildingId and w.buildings[u.inBuildingId]then from=N.Entrance(w,w.buildings[u.inBuildingId])end
 return N.SourceRoute(w,from,p,not u.carry)
end
local function walkSource(w,u,b) return N.WalkSource(w,u,N.Entrance(w,b)) end
local function siteApproach(w,u,b)
 if not b.logisticsKind then return entrance(w,b) end
 if b.logisticsKind=='ground'and b.buildingId then local house=w.buildings[b.buildingId];if house and house.state~='destroyed'and toSource(w,u,house)then return N.Entrance(w,house)end end
 if b.logisticsKind=='road'or b.logisticsKind=='field'then
  if b.builderId and b.supplyRequested and N.Find(w,u,b,false)then return{x=b.x,y=b.y}end
  return nil
 end
 local bx,by=b.x,b.y
 if b.logisticsKind=='ground' then bx=math.floor(bx+.5);by=math.floor(by+.5) end
 for _,v in ipairs(b.logisticsKind=='ground' and {{0,0},{0,-1},{1,0},{0,1},{-1,0}} or {{0,-1},{1,0},{0,1},{-1,0}}) do
  local p={x=bx+v[1],y=by+v[2]}
  if N.Passable(w,p.x,p.y,true) and (b.logisticsKind=='ground' and N.SourceRoute(w,u,p) or N.Find(w,u,p,true)) then return p end
 end
end
local function walkDestination(w,u,b,t)
 if not b.logisticsKind then
  -- Ground recovery is an explicit exception and rejoins the completed network.
  if t.sourceKind=='ground'or t.roadRejoin then
   t.transportMode=t.sourceKind=='ground'and'groundRecovery'or'mobileRecovery'
   return N.WalkSource(w,u,entrance(w,b),t.roadRejoin==true)
  end
  return N.Walk(w,u,entrance(w,b),true)
 end
 if b.logisticsKind=='ground'and b.buildingId then
  local house=w.buildings[b.buildingId]
  if house and house.state~='destroyed'then
   if u.inBuildingId==house.id then return Bids.Distance(u,b)<=1.5 end
   local entry=N.Entrance(w,house)
   if u.inDoorway and u.doorHouseId==house.id or Bids.Distance(u,entry)<.00001 then return N.WalkDoor(w,u,house,true)end
   walkSource(w,u,house);return false
  end
 end
 if b.logisticsKind=='road'or b.logisticsKind=='field'then return N.WalkApproach(w,u,{x=b.x,y=b.y})end
 t.approach=t.approach or siteApproach(w,u,b)
 if not t.approach then u.waitReason='施工点没有相邻道路';return false end
 if not t.finalApproach then if (b.logisticsKind=='ground' and N.WalkSource(w,u,t.approach) or b.logisticsKind~='ground' and N.Walk(w,u,t.approach,true)) then t.finalApproach=true end;return false end
 return N.Walk(w,u,{x=b.x,y=b.y},false)
end
local function event(w,kind,t,u) w.events[#w.events+1]={tick=w.tick,kind=kind,ware=t.ware,quantity=quantity(t),sourceId=t.sourceId,destId=t.destId,unitId=u.id,deliveryId=t.id,destKind=t.destKind,destKey=t.destKey,targetUnitId=t.targetUnitId} end
local function add(b,field,ware,n) b[field]=b[field] or {}; b[field][ware]=(b[field][ware] or 0)+n; assert(b[field][ware]>=0,'negative '..field) end
local function allowed(b,ware)
 local spec=((D.houses[b.type] or {}).inventory or {})
 if not spec.acceptedWares then return true end
 for _,id in ipairs(spec.acceptedWares) do if id==ware then return true end end
 return false
end
local function capacity(b,ware)
 if not allowed(b,ware) then return 0 end
 return (((D.houses[b.type] or {}).inventory or {}).capacityPerWare) or math.huge
end
local function target(b,ware,w)
 if b.state=='destroyed' or b.enabled==false then return 0 end
 if b.construction and b.state~='complete' and b.construction.phase=='prepare' then return 0 end
 if b.logisticsKind=='road'or b.logisticsKind=='field'then
  if not(b.builderId and b.supplyRequested)or(b.state=='complete'and not b.upgrading)then return 0 end
  return math.max(0,((b.construction.required or{})[ware]or 0)-((b.construction.consumed or{})[ware]or 0))
 end
 if b.construction and b.state~='complete' then return math.max(0,((b.construction.required or {})[ware] or 0)-((b.construction.consumed or {})[ware] or 0)) end
 if b.state~='complete' then return 0 end
 -- A queued student requests physical coins; payment occurs at the school.
 if b.type=='htSchool'then
  local amount=0
  if #(b.queue or{})>0 then amount=(D.chinese.schoolFee or{}).amount or 10 end
  for _,u in pairs(w and w.units or{})do if u.retraining and u.retraining.schoolId==b.id and not u.retraining.feeReceipt then amount=math.max(amount,(D.chinese.retrainFee or{}).amount or 5)end end
  return ware=='wtCopper'and amount or 0
 end
 if b.type=='htMoneyHouse'then return require('sim.Exchange').Target(b,ware)end
 if not allowed(b,ware) then return 0 end
 if b.stockTargets and b.stockTargets[ware]~=nil then return math.min(b.stockTargets[ware],capacity(b,ware)) end
 if b.type=='htStore'then
  local limit=(D.chinese.defaultStoreTargets or{})[ware]
  return math.min(limit or capacity(b,ware),capacity(b,ware))
 end
 local n=Runtime.Capacity(b,ware,'inputs')
 if Bids.HasDistribution(ware,b.type)then n=math.min(n,Bids.Distribution(w or{},ware,b.type))end
 -- Keep the original per-ware distribution where it exists. Other workshops
 -- hold a short, bounded pipeline; inns keep a full emergency food supply.
 if ((D.houses[b.type]or{}).inputs or{})[ware] and not Bids.HasDistribution(ware,b.type)
    and b.type~='htInn'and b.type~='htTownHall'then n=math.min(n,3)end
 return n
end
local function free(b,ware) return math.max(0,(b.inventory[ware]or 0)-(b.reservedOut[ware]or 0)-(b.type=='htMoneyHouse'and require('sim.Exchange').Held(b,ware)or 0))end
local function room(b,ware) return target(b,ware)-(b.inventory[ware] or 0)-(b.reservedIn[ware] or 0) end
local function importance(b,ware)
 -- KM_HandLogistics.TKMDemandImportance is listed LOW to HIGH:
 -- diNorm, diHigh4(worker materials), diHigh3(inn), diHigh2(troops), diHigh1(school).
 if b.state=='complete'and b.type=='htSchool'and ware==schoolWare then return 4 end
 if b.state=='complete'and b.type=='htInn'and foods[ware]then return 2 end
 if b.construction and b.state~='complete'and b.state~='destroyed'and b.construction.phase~='prepare'then return 1 end
 return 0
end
local function workerTarget(w,p)
 local C=require('sim.Construction')
 if C.SupplyTarget then return C.SupplyTarget(w,p.logisticsKind,p.logisticsKey)end
 -- Legacy snapshots retain their existing road/field actor task unchanged.
 local u=p.builderId and w.units[p.builderId]
 if not u or not u.alive or not p.supplyRequested or not u.task or u.task.kind~=p.logisticsKind or u.task.key~=p.logisticsKey or p.state=='complete'then return nil end
 local dig=p.logisticsKind=='road'and 33 or p.kind=='wine'and 96 or math.huge
 return{unitId=u.id,taskKey=u.task.constructionTaskId or(p.logisticsKind..':'..p.logisticsKey..':'..u.id),ready=not u.hungerTask and math.abs(u.x-p.x)<.00001 and math.abs(u.y-p.y)<.00001 and(p.workTicks or 0)>=dig}
end
local function visual(w,u,t,action,elapsed,duration,still,visible)
 local direction=u.direction or'S';local counts=(D.units[u.type]or{}).animationCounts or{};local count=counts[action]and counts[action][direction]
 if not count then u.visualAnimation=nil;return end
 u.visualAnimation={version=1,owner='logistics',taskId=t.id,phase=t.phase,action=action,direction=direction,elapsedTicks=elapsed or 0,durationTicks=duration or 0,frameIndex0=still and 0 or math.floor(elapsed or 0)%count,frameCount=count,loop=not still,stillFrame=still or false,paused=(u.waitReason~=nil and not still),visibility=u.inDoorway and'door'or(u.inBuildingId and'inside'or'world'),carryWare=u.carry and u.carry.ware,toolSemantic=u.carry and'cargo'or'emptyHands',sourceRef='KM_UnitTaskDelivery; original unit.dat animation count'}
end
local function clearVisual(u,t)
 if u.visualAnimation and u.visualAnimation.owner=='logistics'and(not t or u.visualAnimation.taskId==t.id)then u.visualAnimation=nil end
end
local function context(w)
 local bs,work=buildingRows(w)
 if not work.haveSites then
  clear(work.sites)
  for _,kind in ipairs({'road','field'})do
   local collection=kind=='road'and w.roads or w.fields
   local keys=kind=='road'and work.roadKeys or work.fieldKeys;clear(keys)
   for k in pairs(collection or{})do keys[#keys+1]=k end;table.sort(keys)
   for _,k in ipairs(keys)do local site=collection[k]
    if type(site)=='table'and site.construction and(site.state~='complete'or site.upgrading)then
     site.inventory=site.inventory or{};site.reservedIn=site.reservedIn or{};site.reservedOut=site.reservedOut or{}
     site.logisticsKind=kind;site.logisticsKey=k;work.sites[#work.sites+1]=site
    end
   end
  end
  work.haveSites=true
 end
 return bs,work.sites,work
end
local api={target=target,capacity=capacity,free=free,importance=importance,workerTarget=workerTarget,sourcePath=toSource}
local function needs(w,existing,buffer)
 local bs,sites,work=context(w)
 local scoped=work.scoped
 if not scoped then scoped={target=function(b,ware)return target(b,ware,w)end,capacity=capacity,workerTarget=workerTarget,importance=importance};work.scoped=scoped end
 local demands=Matcher.Demands(w,bs,sites,scoped,existing,buffer)
 -- Age is per destination and ware. It only adjusts bid cost within the
 -- original urgency tier; a stocked warehouse must not outrank a new site.
 local since=w.logisticsDemandSince or{};w.logisticsDemandSince=since
 local live=work.live;clear(live)
 for _,d in ipairs(demands)do
  live[d.key]=true
  local first=since[d.key]or w.tick;since[d.key]=first
  -- The custom school fee is ten physical coins rather than KaM's one gold.
  -- Let an old counter request share the highest ordinary dispatch tier;
  -- otherwise a continuous school queue can starve a funded purchase forever.
  if d.d.type=='htMoneyHouse'then
   local requested=require('sim.Exchange').RequestedAt(d.d,d.ware,first)
   if w.tick-requested>=600 then
    d.importance=math.max(d.importance,4)
    d.waitCostCredit=math.min(512,math.floor((w.tick-requested)/5))
   end
  end
  if d.soldier then local soldier=w.units[d.targetUnitId]
   if soldier and soldier.condition<=400 then d.importance=5 end
  end
  if not d.soldier and not d.worker then
   if not d.storage and not d.warfare and d.d.type~='htInn'then
    d.waitCostCredit=math.max(d.waitCostCredit or 0,math.min(160,math.floor(math.max(0,w.tick-first)/350)*20))
   end
   if d.d.type=='htInn'and foods[d.ware]then
    local food=0;for ware in pairs(foods)do food=food+math.max(0,(d.d.inventory[ware]or 0)-(d.d.reservedOut[ware]or 0))end
    if food<=1 then
     for _,u in pairs(w.units)do
      if u.alive and not(D.units[u.type]or{}).isSoldier and u.condition and u.condition<=600 then d.importance=math.max(d.importance,5);d.emergencyFood=true;break end
     end
    end
   end
  end
 end
 -- Meal urgency also reaches the two real input legs of the bread chain.
 -- Bound inherited priority to one missing input and keep all stock/recipes.
 local hungry=false
 for _,u in pairs(w.units)do
  if u.alive and u.condition and ((D.units[u.type]or{}).isSoldier and u.condition<=400
      or not(D.units[u.type]or{}).isSoldier and u.condition<=600)then hungry=true;break end
 end
 if hungry then for _,d in ipairs(demands)do
  local b=d.d
  local input,output
  if b.type=='htBakery'then input,output='wtFlour','wtBread'
  elseif b.type=='htMill'then input,output='wtCorn','wtFlour'end
  if input and d.ware==input and b.state=='complete'and b.enabled~=false
      and(b.inventory[output]or 0)<=1 and(b.inventory[input]or 0)==0 then
   local u=b.workerId and w.units[b.workerId]
   local incoming=b.reservedIn[input]or 0
   if existing and existing.destReserved and existing.destId==b.id and existing.ware==input
       and not existing.destKind then incoming=math.max(0,incoming-1)end
   if u and u.alive and not u.hungerTask and incoming==0 then
    d.importance=math.max(d.importance,5);d.amount=math.min(d.amount,1)
   end
  end
 end end
 for k in pairs(since)do if not live[k]then since[k]=nil end end
 return bs,demands
end
local function sameDemand(t,d)return t.destKind==d.destKind and t.destKey==d.destKey and t.targetUnitId==d.targetUnitId and t.destId==(not d.destKind and d.d.id or nil)and(t.workerTaskKey==nil or t.workerTaskKey==d.workerTaskKey)end
local function release(w,t,u)
 local s,d=source(w,t),destination(w,t)
 if t.sourceReserved and s then add(s,'reservedOut',t.ware,-quantity(t)) end
 if t.destReserved and d then add(d,'reservedIn',t.ware,-quantity(t)) end
 if t.destKind=='unit' and d and d.foodDeliveryId==t.id then d.foodDeliveryId=nil end
 if t.sourceKind=='ground' and s and s.reservedBy==u.id then s.reservedBy=nil end
 t.sourceReserved=false;t.destReserved=false;t.state='cancelled';u.deliveryId=nil;clearVisual(u,t)
end
local function releaseDemand(w,t,u)
 local d=destination(w,t)
 if t.destReserved and d then add(d,'reservedIn',t.ware,-quantity(t))end
 if t.destKind=='unit'and d and d.foodDeliveryId==t.id then d.foodDeliveryId=nil end
 t.destReserved=false
end
local function retarget(w,u,t,c,reason)
 local d=c.demand
 if sameDemand(t,d)then return false end
 -- Candidate eligibility was checked without mutation. Commit the two reservation
 -- deltas together; the source offer and same held object are not recreated.
 local old={destId=t.destId,destKind=t.destKind,destKey=t.destKey,targetUnitId=t.targetUnitId,workerTaskKey=t.workerTaskKey}
 local mobile=t.roadRejoin or old.destKind=='unit'or old.destKind=='road'or old.destKind=='field'
 releaseDemand(w,t,u)
 t.destKind=d.destKind;t.destKey=d.destKey;t.targetUnitId=d.targetUnitId;t.workerTaskKey=d.workerTaskKey;t.destId=not d.destKind and d.d.id or nil
 if d.soldier then assert(not d.d.foodDeliveryId or d.d.foodDeliveryId==t.id,'soldier demand already reserved');d.d.foodDeliveryId=t.id
 else add(d.d,'reservedIn',t.ware,quantity(t));t.destReserved=true end
 if u.carry then u.carry.destId=t.destId;u.carry.destKind=t.destKind;u.carry.destKey=t.destKey;u.carry.targetUnitId=t.targetUnitId;t.phase='destination';t.progress=0
  if u.inBuildingId or u.inDoorway then t.exitHouseId=u.inBuildingId or u.doorHouseId;t.phase='exitInvalid'end
 end
 t.roadRejoin=mobile or nil
 t.allowOffroad=nil;t.transportMode=d.soldier and 'troopFood' or d.worker and 'builderHandover' or 'houseRoad';t.returning=nil;t.approach=nil;t.finalApproach=nil;t.blockedSince=nil;t.blockedRevision=nil;t.retargetCount=(t.retargetCount or 0)+1;u.path=nil
 w.events[#w.events+1]={tick=w.tick,kind='deliveryRetargeted',unitId=u.id,deliveryId=t.id,ware=t.ware,quantity=quantity(t),sourceId=t.sourceId,oldDestId=old.destId,oldDestKind=old.destKind,oldDestKey=old.destKey,oldTargetUnitId=old.targetUnitId,oldWorkerTaskKey=old.workerTaskKey,destId=t.destId,destKind=t.destKind,destKey=t.destKey,targetUnitId=t.targetUnitId,workerTaskKey=t.workerTaskKey,reason=reason}
 return true
end
local function rehome(w,u,t,reason)
 local bs,demands=needs(w,t);local options={}
 for _,d in ipairs(demands)do if d.ware==t.ware and not sameDemand(t,d)then options[#options+1]=d end end
 local mobile=t.roadRejoin or t.destKind=='unit'or t.destKind=='road'or t.destKind=='field'
 local held={sourceId=t.sourceId,ware=t.ware,quantity=quantity(t),position={x=u.x,y=u.y},transportMode=t.sourceKind=='ground' and 'groundRecovery' or mobile and'mobileRecovery'or t.transportMode}
 local bids=Matcher.Build(w,bs,options,api,held)
 -- Original invalid-delivery search tries real house/unit demands before Store.
 local regular={}for _,c in ipairs(bids)do if not c.storage then regular[#regular+1]=c end end
 local c=Matcher.Choose(w,#regular>0 and regular or bids,nil,api)
 if c then return retarget(w,u,t,c,reason)end
 return false
end
local function recoverDestination(w,u,t,reason)
 if rehome(w,u,t,reason)then return true end
 local supplier=source(w,t)
 releaseDemand(w,t,u)
 u.path=nil;t.blockedSince=nil;t.blockedRevision=nil;t.approach=nil;t.finalApproach=nil
 if supplier and supplier.state~='destroyed'then
  t.roadRejoin=t.roadRejoin or t.destKind=='unit'or t.destKind=='road'or t.destKind=='field'or nil
  t.phase='return';t.transportMode='returnToSource';u.waitReason=nil
  return true
 end
 t.phase='stranded';u.waitReason='同一携货暂无合法接收处'
 return false
end
local function pickupBetter(w,u,t)
 if quantity(t)>1 or t.destKind=='unit'or t.destKind=='road'or t.destKind=='field'or t.sourceKind=='ground'then return end
 local bs,demands=needs(w,t);local all=Matcher.Build(w,bs,demands,api,nil,t);local bids={}
 for _,c in ipairs(all)do if c.s.id==t.sourceId and c.ware==t.ware then bids[#bids+1]=c end end
 -- Its own reserved offer remains available to CheckForBetterDemand.
 if #bids==0 then return end
 local c=Matcher.Choose(w,bids,nil,api)
 -- Keep an aged productive appointment unless urgency rises. An automatic or
 -- explicit Store receiver remains a fallback when a real consumer opens.
 local old=destination(w,t);local storeReceiver=old and old.type=='htStore'
 if c and(c.importance>(t.bidImportance or 0)or c.importance==(t.bidImportance or 0)and storeReceiver and not c.storage)
    and not sameDemand(t,c.demand)then retarget(w,u,t,c,'pickup better demand')end
end
local function validDestination(w,u,t)
 local d=destination(w,t)
 if not d or d.state=='destroyed'then return false end
 if t.destKind=='unit'then return d.alive and d.foodDeliveryId==t.id end
 if t.destKind=='road'or t.destKind=='field'then
  local request=workerTarget(w,d)
  if not request then return false end
  if t.targetUnitId==nil and t.workerTaskKey==nil then
   -- Only optional metadata is initialized for a still-valid legacy reservation.
   t.targetUnitId=request.unitId;t.workerTaskKey=request.taskKey
   if u.carry then u.carry.targetUnitId=request.unitId end
  end
  return request.unitId==t.targetUnitId and request.taskKey==t.workerTaskKey and(d.state~='complete'or d.upgrading)and target(d,t.ware)-(d.inventory[t.ware]or 0)-(d.reservedIn[t.ware]or 0)+(t.destReserved and quantity(t)or 0)>=quantity(t)
 end
 local limit=target(d,t.ware,w)
 if d.state=='complete'and d.type=='htBarracks'and not(d.stockTargets and d.stockTargets[t.ware]~=nil)then limit=capacity(d,t.ware)end
 return d.enabled~=false and limit-(d.inventory[t.ware]or 0)-(d.reservedIn[t.ware]or 0)+(t.destReserved and quantity(t)or 0)>=quantity(t)
end
local function finishVisual(w,u,t)
 if u.carry then t.cargoHouseId=u.inBuildingId or u.doorHouseId;t.cargoX=u.x;t.cargoY=u.y else t.cargoHouseId=nil;t.cargoX=nil;t.cargoY=nil end
 if u.deliveryId~=t.id then clearVisual(u,t);return end
 if u.hungerTask then clearVisual(u,t);return end
 if t.phase=='pickup'or t.phase=='putdown'or t.phase=='handoverWait'then visual(w,u,t,'uaWalk',math.max(0,(t.progress or 0)-(t.markerVersion==2 and 0 or 1)),5,true,u.inBuildingId==nil)
 else visual(w,u,t,'uaWalk',math.max(0,(u.walkAnimationTicks or 0)-1),0,false,u.inBuildingId==nil)end
end
local function take(w,u,t,s)
 if t.pickupCommitted then return true end
 pickupBetter(w,u,t);local d=destination(w,t)
 if t.sourceKind=='ground'then
  if not s.carry or s.reservedBy~=u.id then return false end
  u.carry=s.carry;s.carry=nil;s.reservedBy=nil;s.state='recovered';if u.carry.deliveryId and u.carry.deliveryId~=t.id then u.carry.previousDeliveryId=u.carry.deliveryId end;u.carry.deliveryId=t.id;u.carry.recoveryTaskId=t.id;event(w,'groundPickup',t,u)
 else
  assert((s.inventory[t.ware]or 0)>=quantity(t),'reserved source missing')
  add(s,'inventory',t.ware,-quantity(t));add(s,'reservedOut',t.ware,-quantity(t));t.sourceReserved=false
  u.carry={ware=t.ware,quantity=quantity(t),schoolFeeBundle=t.schoolFeeBundle,sourceId=s.id,destId=d and d.id,destKind=t.destKind,destKey=t.destKey,deliveryId=t.id,targetUnitId=t.targetUnitId};event(w,'pickup',t,u)
 end
 t.pickupCommitted=true;t.pickupTick=w.tick
 return true
end
local function beginPickup(w,u,t,s)
 t.phase='pickup';t.progress=t.progress or 0
 if t.markerVersion==2 and not t.pickupCommitted then
  if t.sourceKind~='ground'and not Arrival.Ready(w,'pickup',u,s,t)then return true end
  return take(w,u,t,s)
 end
 return true
end
local function afterPickup(u,t)
 if t.sourceKind~='ground'then t.phase='exitSource'
 elseif u.inBuildingId or u.inDoorway then t.exitHouseId=u.inBuildingId or u.doorHouseId;t.phase='exitInvalid'
 else t.phase='destination'end
end
local function handover(w,u,t,s,d)
 assert(u.carry and u.carry.ware==t.ware,'handover missing same carried item')
 if t.destKind=='unit'then
  local max=D.constants.UNIT_MAX_CONDITION or 2700;local gain=math.max(0,max-d.condition);d.condition=math.max(d.condition,max)
  event(w,'foodConsumed',t,u);w.events[#w.events+1]={tick=w.tick,kind='conditionRestored',unitId=d.id,sourceId=s and s.id,ware=t.ware,quantity=gain,deliveryId=t.id}
  d.foodDeliveryId=nil
 else
  add(d,'inventory',t.ware,quantity(t));if t.destReserved then add(d,'reservedIn',t.ware,-quantity(t));t.destReserved=false end
  if d.construction then d.construction.delivered=d.construction.delivered or{};d.construction.delivered[t.ware]=(d.construction.delivered[t.ware]or 0)+quantity(t) end
  event(w,'delivery',t,u)
 end
 u.carry=nil;t.handoverCommitted=true;t.handoverTick=w.tick;t.phase='handoverWait';t.progress=0;u.waitReason=nil;finishVisual(w,u,t)
end
local function dropBuilding(w,u,t)
 local id=u.inBuildingId or u.doorHouseId
 if id then return id end
 -- Economy/Combat may clear generic inside metadata earlier in the death tick.
 -- The shipment retained the last actual cargo pose; never credit its inventory.
 if t.cargoHouseId and t.cargoX==u.x and t.cargoY==u.y then return t.cargoHouseId end
 for _,house in ipairs(sorted(w.buildings))do
  if(D.houses[house.type]or{}).doorTile then
   local door,entry=N.Door(w,house),N.Entrance(w,house)
   if math.abs(u.x-door.x)<1e-6 and u.y>=door.y-1e-6 and u.y<entry.y-1e-6 then return house.id end
  end
 end
end
local function advance(w,u,t)
 local s,d=source(w,t),destination(w,t)
 if t.phase=='demolitionExit' then
  local inside=u.inBuildingId or u.doorHouseId;local house=inside and w.buildings[inside]
  if u.alive and house and house.state~='destroyed'and not N.WalkDoor(w,u,house,false)then finishVisual(w,u,t);return end
  release(w,t,u);u.path=nil;u.waitReason=nil;u.action='idle';return
 end
 if not u.alive then
  L.OnUnitDeath(w,u);return
 end
 if u.hungerTask then clearVisual(u,t);return end
 local lockedPickup=t.markerVersion==2 and t.phase=='pickup'and t.pickupCommitted and(t.progress or 0)<5
 local lockedExit=t.phase=='exitSource'and(u.inBuildingId or u.inDoorway)
 -- A hungry empty-handed carrier may stop the supplier journey for a real
 -- available meal. Leave committed cargo and doorway transitions untouched.
 -- A failed meal search keeps the appointment, so food scarcity cannot cause
 -- a cancel/reassign loop that prevents the carrier collecting emergency food.
 if t.phase=='source'and not t.pickupCommitted and not u.carry
  and not u.inBuildingId and not u.inDoorway and u.condition
  and u.condition>0 and u.condition<(D.constants.UNIT_MIN_CONDITION or 360)then
  local deliveryId=u.deliveryId;u.deliveryId=nil
  local meal=require('sim.Hunger').TryBeginIdle(w,u)
  u.deliveryId=deliveryId
  if meal then
   event(w,'deliveryDeferredForMeal',t,u);release(w,t,u);return
  end
 end
 if not lockedPickup and not lockedExit and t.phase~='handoverWait'and t.phase~='return'and t.phase~='exitDest'and t.phase~='exitInvalid'and t.phase~='stranded'and not t.returning and not validDestination(w,u,t)then
  if not u.carry then
   local inside=u.inBuildingId or u.doorHouseId;local house=inside and w.buildings[inside]
   if house and house.state~='destroyed'and not N.WalkDoor(w,u,house,false)then finishVisual(w,u,t);return end
   release(w,t,u);return
  end
  if not recoverDestination(w,u,t,'destination invalid')then return end
  s,d=source(w,t),destination(w,t)
 end
 if t.phase=='return'and(not s or s.state=='destroyed')then
  if not rehome(w,u,t,'return receiver invalid')then t.phase='stranded';u.waitReason='原退货处也失效，保持同一实物';return end
  s,d=source(w,t),destination(w,t)
 end
 if t.phase=='stranded'then
  if not rehome(w,u,t,'stranded cargo retry')then u.waitReason='同一携货暂无合法接收处';return end
  s,d=source(w,t),destination(w,t)
 end
 local beforeX,beforeY=u.x,u.y
 if t.phase=='source'and(u.inBuildingId or u.inDoorway)and not(t.sourceKind=='ground'and s and s.buildingId==(u.inBuildingId or u.doorHouseId))then
  local house=w.buildings[u.inBuildingId or u.doorHouseId]
  if house then N.WalkDoor(w,u,house,false);finishVisual(w,u,t);return end
 end
 if t.phase=='exitInvalid'then
  local house=w.buildings[t.exitHouseId]
  if house and(u.inBuildingId==house.id or u.doorHouseId==house.id)then
   if N.WalkDoor(w,u,house,false)then t.phase='destination';t.exitHouseId=nil end
  else t.phase='destination';t.exitHouseId=nil end
 elseif t.phase=='source' then
  if not s or s.state=='destroyed' then release(w,t,u);return end
  local reached
  if t.sourceKind=='ground' then s.logisticsKind='ground';reached=walkDestination(w,u,s,t) else reached=walkSource(w,u,s)end
  -- WalkSource refreshes its route when the topology changes and reports an
  -- unreachable supplier. A second preflight route query duplicated this work
  -- every walking tick for every active carrier.
  if t.sourceKind~='ground'and not reached and u.waitReason=='取货处没有可达的完整道路'then
   event(w,'deliverySourceUnreachable',t,u);release(w,t,u);return
  end
  if reached then t.phase=t.sourceKind=='ground'and'pickup'or'enterSource';t.progress=t.resumePickupProgress or 0;t.resumePickupProgress=nil;u.waitReason=nil;if t.sourceKind=='ground'and not beginPickup(w,u,t,s)then release(w,t,u);return end end
 elseif t.phase=='enterSource'then
  local atEntry=N.Entrance(w,s)
  if u.inBuildingId==s.id then if not beginPickup(w,u,t,s)then release(w,t,u);return end
  elseif u.inDoorway and u.doorHouseId==s.id or Bids.Distance(u,atEntry)<.00001 then
   if N.WalkDoor(w,u,s,true)and not beginPickup(w,u,t,s)then release(w,t,u);return end
  else walkSource(w,u,s)end
 elseif t.phase=='exitSource'then
  if u.inBuildingId==s.id or u.inDoorway and u.doorHouseId==s.id then
   if N.WalkDoor(w,u,s,false)then t.phase='destination'end
  else t.phase='destination'end
 elseif t.phase=='pickup' then
  local committed=t.pickupCommitted or(t.sourceReserved==false and u.carry~=nil)
  if(not s or s.state=='destroyed')and not committed then release(w,t,u);return end
  if t.sourceKind~='ground'and not committed and u.inBuildingId~=s.id then t.resumePickupProgress=t.progress or 0;t.phase='source';return end
  if t.sourceKind~='ground'and not committed and not Arrival.Ready(w,'pickup',u,s,t)then return end
  u.action='pickup'
  if t.markerVersion==2 and not committed then
   if not take(w,u,t,s)then release(w,t,u);return end
  end
  t.progress=(t.progress or 0)+1
  if t.progress>=5 then
   if not t.pickupCommitted and not committed then if not take(w,u,t,s)then release(w,t,u);return end end
   afterPickup(u,t)
  end
 elseif t.phase=='destination' or t.phase=='return' then
  local dest=t.phase=='return' and s or d
  local reached
  if t.phase=='return'and t.sourceKind~='ground'then
   t.roadRejoin=t.roadRejoin or t.destKind=='unit'or t.destKind=='road'or t.destKind=='field'or nil
   t.transportMode='returnToSource';reached=N.WalkSource(w,u,N.Entrance(w,s),t.roadRejoin==true)
  elseif(t.destKind=='unit'or t.destKind=='road'or t.destKind=='field')and not t.returning then
   local actor=t.destKind=='unit'and dest or w.units[t.targetUnitId]
   if actor and not actor.hungerTask then
    if Bids.Distance(u,actor)<=1.5 then reached=true else N.WalkApproach(w,u,{x=actor.x,y=actor.y})end
   else u.waitReason='实际施工员暂离岗位，原携货等待' end
  else reached=walkDestination(w,u,dest,t) end
  if not reached and u.waitReason and t.phase=='destination' then
   if not t.blockedSince then t.blockedSince=w.tick;event(w,'deliveryBlocked',t,u)end
   t.blockedRevision=w.navigationRevision or 0
   -- A house road or a troop's final access can fail after real pickup.
   -- Keep the same cargo and reservation transaction when retargeting/returning.
   -- Traffic queues clear waitReason, and an absent construction worker keeps
   -- its task-bound appointment; neither is an unreachable troop delivery.
   local houseRoute=not t.destKind and not dest.logisticsKind
   local troopRoute=t.destKind=='unit'and u.waitReason~='实际施工员暂离岗位，原携货等待'
   if (houseRoute or troopRoute)and u.carry
    and w.tick-t.blockedSince>=BLOCKED_HOUSE_ROUTE_TICKS then
    event(w,'deliveryRouteRecovery',t,u)
    recoverDestination(w,u,t,troopRoute and'troop handover unreachable'or'destination road unreachable')
    finishVisual(w,u,t);return
   end
  elseif reached or not u.waitReason then t.blockedSince=nil;t.blockedRevision=nil end
  if reached then t.returning=t.phase=='return';local house=(t.returning and t.sourceKind~='ground')or(not t.returning and not(t.destKind=='unit'or t.destKind=='road'or t.destKind=='field'));t.phase=house and'enterDest'or'putdown';t.progress=t.resumePutdownProgress or 0;t.resumePutdownProgress=nil
   if t.markerVersion==2 and not t.returning and not house then
    local ready=t.destKind=='unit'
    if not ready then local request=workerTarget(w,d);ready=request and request.unitId==t.targetUnitId and request.taskKey==t.workerTaskKey and request.ready end
    if ready then handover(w,u,t,s,d);return end
   end
  end
 elseif t.phase=='enterDest'then
  local dest=t.returning and s or d;local atEntry=N.Entrance(w,dest)
  if u.inBuildingId==dest.id then t.phase='putdown'
  elseif u.inDoorway and u.doorHouseId==dest.id or Bids.Distance(u,atEntry)<.00001 then
   if N.WalkDoor(w,u,dest,true)then t.phase='putdown'end
  else
   if t.returning then t.transportMode='returnToSource';N.WalkSource(w,u,N.Entrance(w,dest))else walkDestination(w,u,dest,t)end
  end
 elseif t.phase=='exitDest'then
  local dest=t.returning and s or d
  if dest and(dest.state~='destroyed')and(u.inBuildingId==dest.id or u.inDoorway and u.doorHouseId==dest.id)then
   if N.WalkDoor(w,u,dest,false)then u.deliveryId=nil;t.state='complete';clearVisual(u,t)end
  else u.deliveryId=nil;t.state='complete';clearVisual(u,t)end
 elseif t.phase=='handoverWait'then
  u.action='putdown';t.progress=(t.progress or 0)+1
  if t.progress>=5 then u.deliveryId=nil;t.state='complete';clearVisual(u,t)end
 elseif t.phase=='putdown' then
  local dest=t.returning and s or d
  local house=(t.returning and t.sourceKind~='ground')or(not t.returning and not(t.destKind=='unit'or t.destKind=='road'or t.destKind=='field'))
  if house and u.inBuildingId==dest.id and not Arrival.Ready(w,'putdown',u,dest,t)then return end
  if house and u.inBuildingId~=dest.id then t.resumePutdownProgress=t.progress or 0;t.phase='enterDest';return end
  if(t.destKind=='road'or t.destKind=='field')and not t.returning then
   local request=workerTarget(w,d);local actor=w.units[t.targetUnitId]
   if not request or request.unitId~=t.targetUnitId or request.taskKey~=t.workerTaskKey then
    if not rehome(w,u,t,'worker task changed')then u.waitReason='原施工交接身份已失效，保持同货等待' end;return
   end
   if not actor or Bids.Distance(u,actor)>1.5 then t.phase='destination';return end
   if not request.ready then u.waitReason='等待实际施工员完成挖掘或就餐返岗';visual(w,u,t,'uaWalk',0,5,true,true);return end
  end
  if t.markerVersion==2 and not t.returning and(t.destKind=='unit'or t.destKind=='road'or t.destKind=='field')then
   if t.destKind=='unit'and Bids.Distance(u,d)>1.5 then t.phase='destination';return end
   handover(w,u,t,s,d);return
  end
  u.action='putdown';t.progress=t.progress+1
  if t.progress>=5 then
   if t.destKind=='unit' and not t.returning then
    local dx,dy=u.x-d.x,u.y-d.y
    if Bids.Distance(u,d)>1.5 then t.phase='destination';return end
    local max=D.constants.UNIT_MAX_CONDITION or 2700;local gain=math.max(0,max-d.condition);d.condition=math.max(d.condition,max)
    event(w,'foodConsumed',t,u);w.events[#w.events+1]={tick=w.tick,kind='conditionRestored',unitId=d.id,sourceId=s.id,ware=t.ware,quantity=gain,deliveryId=t.id}
    d.foodDeliveryId=nil;u.carry=nil;u.deliveryId=nil;u.action='idle';u.waitReason=nil;t.state='complete';clearVisual(u,t);return
   end
   local receiver=t.returning and s or d
   if t.returning and t.sourceKind=='ground' then receiver.carry=u.carry;receiver.state='ground' else add(receiver,'inventory',t.ware,quantity(t)) end
   if t.destReserved then add(d,'reservedIn',t.ware,-quantity(t));t.destReserved=false end
   if receiver.construction and receiver.state~='complete' then receiver.construction.delivered=receiver.construction.delivered or {};receiver.construction.delivered[t.ware]=(receiver.construction.delivered[t.ware] or 0)+quantity(t) end
   event(w,t.returning and 'deliveryReturned' or 'delivery',t,u)
   if t.destKind=='unit' and d and d.foodDeliveryId==t.id then d.foodDeliveryId=nil end
   u.carry=nil;u.action='idle';u.waitReason=nil
   if house then t.phase='exitDest'else u.deliveryId=nil;t.state='complete';clearVisual(u,t)end
  end
 end
 if u.x~=beforeX or u.y~=beforeY then t.walkTicks=(t.walkTicks or 0)+1 end
 finishVisual(w,u,t)
end
local function assign(w,u,c,cost)
 local d=c.demand or{};local id=w.nextId;w.nextId=id+1
 local t={id=id,unitId=u.id,sourceId=not c.ground and c.s.id or nil,sourceKind=c.ground and'ground'or nil,sourceKey=c.ground and c.s.id or nil,destId=not(d.soldier or d.worker)and c.d.id or nil,destKind=d.destKind,targetUnitId=d.targetUnitId,destKey=d.destKey,workerTaskKey=d.workerTaskKey,ware=c.ware,state='active',phase='source',markerVersion=2,sourceReserved=not c.ground,destReserved=not d.soldier,bidCost=cost,bidImportance=c.importance,assignedTick=w.tick}
 if c.ground then t.quantity=(c.s.carry or{}).quantity or 1;t.schoolFeeBundle=(c.s.carry or{}).schoolFeeBundle
 elseif c.d.type=='htSchool'and c.ware==schoolWare then
  t.quantity=math.max(1,math.min(c.availableCount or 1,d.amount or 1,target(c.d,c.ware,w)-(c.d.inventory[c.ware]or 0)-(c.d.reservedIn[c.ware]or 0)))
  t.schoolFeeBundle=true
 end
 if c.ground then c.s.reservedBy=u.id else add(c.s,'reservedOut',t.ware,quantity(t))end
 if d.soldier then c.d.foodDeliveryId=id else add(c.d,'reservedIn',t.ware,quantity(t))end
 if w.logisticsDemandSince and d.key then w.logisticsDemandSince[d.key]=w.tick end
 t.transportMode=c.ground and 'groundRecovery' or d.soldier and 'troopFood' or d.worker and 'builderHandover' or 'houseRoad';u._sourceJoin=nil;u._sourceRouteToken=nil;w.deliveries[id]=t;u.deliveryId=id;event(w,'deliveryReserved',t,u);finishVisual(w,u,t)
 return t
end
function L.Cancel(w,u,reason)
 local t=u.deliveryId and w.deliveries and w.deliveries[u.deliveryId]
 if not t then return false,'没有物流任务'end
 if u.inDoorway or u.inBuildingId or t.phase=='pickup'or t.phase=='putdown'or t.phase=='handoverWait'or t.phase=='enterSource'or t.phase=='exitSource'or t.phase=='enterDest'or t.phase=='exitDest'then return false,'原版进出门或交接动作不可取消'end
 if u.carry then
  if rehome(w,u,t,reason or'walking cancellation')then return true end
  return false,'同一携货暂无合法接收处，保留原任务'
 end
 release(w,t,u);return true
end
-- Settlement AI selects its policy; the actual shipment uses the same source
-- door, one-item reservation, approach, handover and loss handling as players.
function L.TryAssignTroopFood(w,u,s,d,ware)
 ware=ware or'wtBread'
 local team=u.team or'player'
 if not(u.alive and u.type=='utSerf'and not u.deliveryId and not u.enemyDelivery
  and not u.task and not u.hungerTask and not u.carry and s and d and d.alive
  and(D.units[d.type]or{}).isSoldier and foods[ware]and s.state=='complete'
  and s.enabled~=false and(s.team or'player')==team and(d.team or'player')==team
  and s.campId==u.campId and d.campId==u.campId and not d.foodDeliveryId and not d.hungerTask
  and d.condition<(D.constants.UNIT_MAX_CONDITION or 2700)*(D.constants.TROOPS_FEED_MAX or .55)
  and free(s,ware)>0)then return false end
 local from=N.Entrance(w,s);local to={x=d.x,y=d.y}
 local path=N.ApproachRoute(w,from,to)
 if not path or not toSource(w,u,s)then return false end
 local demand={d=d,ware=ware,amount=1,soldier=true,destKind='unit',targetUnitId=d.id,
  key='unit:'..d.id..':'..ware}
 local bid={s=s,d=d,ware=ware,from=from,to=to,path=path,roadOnly=false,
  importance=d.condition<=400 and 5 or 3,demand=demand,soldier=true}
 w.deliveries=w.deliveries or{}
 return true,assign(w,u,bid,Bids.Distance(from,to))
end
function L.AdvanceCarrier(w,u)
 local t=u.deliveryId and w.deliveries and w.deliveries[u.deliveryId]
 if not t then return false end
 advance(w,u,t);return true
end
function L.OnUnitDeath(w,u)
 local t=u.deliveryId and w.deliveries and w.deliveries[u.deliveryId]
 if not t then return false end
 if u.carry then
  w.groundCargo=w.groundCargo or{}
  w.groundCargo[t.id]={id=t.id,x=u.x,y=u.y,carry=u.carry,buildingId=dropBuilding(w,u,t),
   team=u.team,campId=u.campId,factionId=u.factionId}
  u.carry=nil;event(w,'cargoDropped',t,u)
 end
 release(w,t,u);return true
end
-- Nonrefundable road work writes off only material already physically committed.
-- An untouched source promise is released without removing source stock.
function L.RemoveSite(w,kind,key,nonrefundable)
 local site=(kind=='road'and w.roads or w.fields)[key]
 for _,u in ipairs(sorted(w.units))do local t=u.deliveryId and w.deliveries[u.deliveryId]
  if t and t.destKind==kind and t.destKey==key then
   if nonrefundable then
    if u.carry then
     event(w,'consume',t,u);w.events[#w.events].reason='road demolition carried material writeoff';u.carry=nil
    end
    release(w,t,u);u.path=nil;u.waitReason=nil;u.action='idle'
    if u.inBuildingId or u.inDoorway then t.state='active';t.phase='demolitionExit';u.deliveryId=t.id end
   else releaseDemand(w,t,u)end
  end
 end
 if nonrefundable and type(site)=='table' then
  for _,ware in ipairs(Runtime.Keys(site.inventory))do local n=site.inventory[ware]
   if n>0 then
    Runtime.Event(w,'consume',ware,n,nil,nil,nil,'road demolition delivered material writeoff')
    local e=w.events[#w.events];e.destKind=kind;e.destKey=key;site.inventory[ware]=0
   end
  end
 end
end
-- Building inventory remains with the caller until all endpoint promises are released.
-- Removed incoming cargo is returned instantly to the caller's storage endpoint.
function L.RemoveBuilding(w,b,returnTo)
 for _,u in ipairs(sorted(w.units))do local t=u.deliveryId and w.deliveries[u.deliveryId]
  if t and(t.sourceId==b.id or t.destId==b.id)then
   if not u.carry then release(w,t,u);u.path=nil;u.waitReason=nil
   else
    if t.sourceId==b.id and t.sourceReserved then add(b,'reservedOut',t.ware,-quantity(t));t.sourceReserved=false end
    if t.destId==b.id then
     if returnTo then
      add(returnTo,'inventory',t.ware,quantity(t))
      Runtime.Event(w,'transfer',t.ware,quantity(t),u.id,returnTo.id,u,'demolition incoming cargo returned instantly')
      w.events[#w.events].deliveryId=t.id;w.events[#w.events].instanceId=u.carry.instanceId
      u.carry=nil;release(w,t,u);u.path=nil;u.waitReason=nil;u.action='idle'
     else
      releaseDemand(w,t,u)
      if not rehome(w,u,t,'building demolished')then t.phase='stranded';u.waitReason='同一携货暂无合法接收处'end
     end
    end
   end
  end
 end
end
function L.Update(w)
 w.deliveries=w.deliveries or{}
 local work=workspace(w);local units=sortedInto(work.units,w.units)
 for _,u in ipairs(units)do if u.deliveryId and not u.annexedLegacy then advance(w,u,assert(w.deliveries[u.deliveryId]))end end
 local idle=work.idle;clear(idle)
 for _,u in ipairs(units)do if u.alive and not u.annexedLegacy and u.type=='utSerf'and not u.task and not u.deliveryId and not u.hungerTask and not u.carry and not u.retraining then
  local H=require('sim.Hunger');if H.TryBeginIdle then H.TryBeginIdle(w,u)end
  if not u.hungerTask then idle[#idle+1]=u end
 end end
 while #idle>0 do
  local bs,demands=needs(w,nil,work.matcher);local bids=Matcher.Build(w,bs,demands,api,nil,nil,work.matcher)
  if #bids==0 then if #demands>0 then for _,v in ipairs(idle)do v.waitReason='等待可用物资或连通的完整道路' end end;break end
  local u,c,cost
  if Matcher.Count(bids)>#idle then
   u=table.remove(idle,1);c,cost=Matcher.Choose(w,bids,u,api)
  else
   -- Original low-demand mode: choose delivery first, then its nearest serf.
   local remaining=bids
   while #remaining>0 and not u do
    c,cost=Matcher.Choose(w,remaining,nil,api)
    if not c then break end
    u=Matcher.ChooseSerf(w,c,idle,api)
    if not u then local keep={}for _,v in ipairs(remaining)do if v~=c then keep[#keep+1]=v end end;remaining=keep end
   end
   if u then for i,v in ipairs(idle)do if v==u then table.remove(idle,i);break end end end
  end
  if c and u then assign(w,u,c,cost)elseif not u then break end
 end
 -- Recover loose cargo only when an eligible warehouse still has room.
 local bs=buildingRows(w)
 local ground=sortedInto(work.ground,w.groundCargo)
 for _,u in ipairs(idle)do if not u.deliveryId then
  local chosen
  for _,g in ipairs(ground)do
   g.logisticsKind='ground'
   if g.carry and not g.reservedBy then
    local ware=g.carry.ware
    local point
    for _,store in ipairs(bs)do
     if store.type=='htStore'and store.state=='complete'and(store.inventory[ware]or 0)+(store.reservedIn[ware]or 0)+(g.carry.quantity or 1)<=target(store,ware,w)then
      point=point or siteApproach(w,u,g)
      if not point then break end
      if N.Find(w,point,N.Entrance(w,store),true)then
       chosen={s=g,d=store,ware=ware,ground=true,importance=0,demand={}};break
      end
     end
    end
   end
   if chosen then break end
  end
  if chosen then assign(w,u,chosen)end
 end end
end
-- Public read-only queries share the matcher's exact rules.
L.StockTarget=target
L.StockCapacity=capacity
return L
