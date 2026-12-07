local Arrival=require('sim.Arrival')
-- SPDX-License-Identifier: AGPL-3.0-only
-- KM_UnitTaskGoEat: complete the previous task, enter the inn, eat, leave.
local D=require('data.Definitions')
local N=require('sim.Navigation')
local H={}
local C=D.constants
local MAX=C.UNIT_MAX_CONDITION or 2700
local MIN=C.UNIT_MIN_CONDITION or 360
local PACE=C.UNIT_CONDITION_PACE or 10
local FULL=C.UNIT_CONDITION_FULL_THRESHOLD or .9
-- Failed decisions wait like KaM's idle actions. Derived caches never enter
-- saves; food/seat availability or collision changes wake them early.
local innStates=setmetatable({},{__mode='k'})
local failedSearches=setmetatable({},{__mode='k'})
local foods={}
for _,ware in ipairs(D.chinese.foodWares)do foods[#foods+1]={ware,D.chinese.foodRestore[ware]}end
local function ownsInn(u,b)
 return b and(u.team or'player')==(b.team or'player')
  and((u.team or'player')~='enemy'or u.campId==b.campId)
end
local function event(w,kind,u,b,ware,quantity)
 w.events[#w.events+1]={tick=w.tick,kind=kind,unitId=u.id,sourceId=b and b.id,ware=ware,quantity=quantity}
end
local function visual(u,t,action,elapsed,duration)
 local direction=u.direction or 'S';local counts=((D.units[u.type]or{}).animationCounts or{})[action]
 local count=math.max(1,type(counts)=='table'and(counts[direction]or 1)or(type(counts)=='number'and counts or 1))
 u.visualAnimation={version=1,owner='hunger',taskId=t.id,phase=t.phase,action=action,direction=direction,
  elapsedTicks=elapsed or 0,durationTicks=duration or 0,frameIndex0=math.max(0,(elapsed or 1)-1)%count,frameCount=count,
  loop=true,visibility=u.inDoorway and'door'or(u.inBuildingId and action~='uaEat'and'inside'or'world'),
  toolSemantic=action=='uaEat'and'food'or nil,sourceRef='src/units/tasks/KM_UnitTaskGoEat.pas'}
end
local function finish(w,u,b)
 local t=u.hungerTask
 innStates[w]=nil
 local failures=failedSearches[w];if failures then failures[u]=nil end
 if b and b.eaters and t and t.seat and b.eaters[t.seat]==u.id then b.eaters[t.seat]=nil end
 u.hungerTask=nil;u.inBuildingId=nil;u.inDoorway=nil;u.doorHouseId=nil
 if u.visualAnimation and u.visualAnimation.owner=='hunger'then u.visualAnimation=nil end
 u.action=u.alive and'idle'or'die';u.state=u.alive and'idle'or'dead';u.path=nil;u.waitReason=nil
end
function H.OnDeath(w,u)
 local t=u.hungerTask;if t then finish(w,u,w.buildings[t.innId])end
end
local function hasFood(b)
 for _,f in ipairs(foods)do if(b.inventory[f[1]]or 0)-(b.reservedOut[f[1]]or 0)>0 then return true end end
 return false
end
local function hasSpace(w,b)
 for seat=1,6 do
  local occupant=b.eaters and b.eaters[seat]and w.units[b.eaters[seat]]
  if not occupant or not occupant.alive then return true end
 end
 return false
end
local function innState(w)
 local old=innStates[w]
 if old and old.tick==w.tick then return old end
 local entries,count,changed={},0,old==nil
 for id,b in pairs(w.buildings)do if b.type=='htInn'and b.state~='destroyed'then
  count=count+1
  local food=b.state=='complete'and b.enabled~=false and hasFood(b)
  local space=food and hasSpace(w,b)
  local row={building=b,food=food,space=space,state=b.state,enabled=b.enabled}
  entries[id]=row
  local previous=old and old.entries[id]
  if not previous or previous.building~=b or previous.food~=food or previous.space~=space or previous.state~=b.state or previous.enabled~=b.enabled then changed=true end
 end end
 if old and old.count~=count then changed=true end
 local state={tick=w.tick,entries=entries,count=count,stamp=not changed and old.stamp or{}}
 innStates[w]=state;return state
end
local function emptySeat(w,b)
 b.eaters=b.eaters or{}
 -- Source chooses a random offset then the first empty slot around it.
 w.randomState=((w.randomState or w.seed or 1)*48271)%2147483647
 local offset=w.randomState%6
 for i=0,5 do local seat=(offset+i)%6+1;local occupant=b.eaters[seat]and w.units[b.eaters[seat]]
  if not occupant or not occupant.alive then return seat end
 end
end
local function begin(w,u)
 local home=u.inBuildingId and w.buildings[u.inBuildingId]
 local from=home and N.Entrance(w,home)or u
 local inns=innState(w);local revision=N.RouteRevision(w)
 local failures=failedSearches[w]
 if not failures then failures=setmetatable({},{__mode='k'});failedSearches[w]=failures end
 local failed=failures[u]
 if failed and w.tick<failed.retryAt and failed.stamp==inns.stamp and failed.revision==revision and failed.x==from.x and failed.y==from.y then return end
 local best,dist
 for _,row in pairs(inns.entries)do local b=row.building
  if ownsInn(u,b)and b.type=='htInn'and b.state=='complete'and b.enabled~=false and hasFood(b)and hasSpace(w,b)then
   local e=N.Entrance(w,b);local d=N.LengthDiag(from,e)
   if(not dist or d<dist or d==dist and b.id<best.id)and N.FindShared(w,from,e,false)then best,dist=b,d end
  end
 end
 if best then
  failures[u]=nil
  u.hungerSerial=(u.hungerSerial or 0)+1
  local t={id='hunger:'..u.id..':'..u.hungerSerial,innId=best.id,homeId=home and home.id,
   phase=home and'exitHome'or'travel',foodIndex=1,count=0,savedState=u.state}
  u.hungerTask=t;u.path=nil;event(w,'seekFood',u,best);return t
 end
 -- Spread failed residents over 16..20 ticks without consuming game RNG.
 -- Critical condition retries every tick; condition decay itself is unchanged.
 local delay=u.condition<MIN*.1 and 1 or(16+u.id%5)
 failures[u]={stamp=inns.stamp,revision=revision,x=from.x,y=from.y,retryAt=w.tick+delay}
end
-- Dispatchers call this at TaskDone before assigning another job in the same
-- tick. It does not advance hunger, movement, or an existing meal task.
function H.TryBeginIdle(w,u)
 local def=D.units[u.type]or{}
 if u.alive and not u.hungerTask and not u.task and not u.deliveryId and not def.isSoldier and def.kind~='animal'and(u.team or'player')~='enemy'and u.condition>0 and u.condition<MIN then return begin(w,u)end
 return u.hungerTask
end
-- Road/field builders may wait indefinitely for a supplier after digging.
-- Keep their site/task identity so incoming cargo and completed effort survive
-- the meal; Construction walks them back before resuming the laying clock.
function H.TryBeginConstructionWait(w,u)
 local t=u.task
 if not(u.alive and u.type=='utBuilder'and t and(t.kind=='road'or t.kind=='field'))or u.hungerTask or u.carry or u.deliveryId or(u.team or'player')=='enemy'or not(u.condition>0 and u.condition<MIN)then return u.hungerTask end
 local p=(t.kind=='road'and w.roads or w.fields)[t.key]
 local rules=require('data.ConstructionRules')
 local needed=t.kind=='field'and p and p.kind=='wine'and'wtTimber'or nil
 local dig=t.kind=='road'and rules.roadDigTicks or rules.wineDigTicks
 if p and p.builderId==u.id and(p.state=='planned'or p.upgrading)and needed and(p.workTicks or 0)>=dig and not p.materialConsumed and(p.inventory[needed]or 0)==0 and math.abs(u.x-p.x)<.00001 and math.abs(u.y-p.y)<.00001 then return begin(w,u)end
end
local function updateTask(w,u,t)
 local b=w.buildings[t.innId]
 if b and not ownsInn(u,b)then
  -- Repair a pre-fix meal target through its actual door, never teleport a
  -- saved visitor out of a foreign house or clear an unrelated home interior.
  if u.inBuildingId==b.id or u.inDoorway and u.doorHouseId==b.id then
   if not N.WalkDoor(w,u,b,false)then return end
  end
  local home,doorway,door=u.inBuildingId,u.inDoorway,u.doorHouseId
  finish(w,u,b)
  if home and home~=b.id then u.inBuildingId=home;u.inDoorway=doorway;u.doorHouseId=door end
  return
 end
 if not b or b.state~='complete'then finish(w,u,b);return end
 t.id=t.id or('hunger:legacy:'..u.id)
 t.foodIndex=t.foodIndex or 1;t.count=t.count or 0
 if t.phase=='exitHome'then
  local home=w.buildings[t.homeId]
  if not home or home.state=='destroyed'then u.inBuildingId=nil;u.inDoorway=nil;t.phase='travel'
  elseif N.WalkDoor(w,u,home,false)then t.phase='travel'end
  visual(u,t,'uaWalk',u.walkAnimationTicks,0)
 elseif t.phase=='travel'then
  u.state='seekingFood'
  if N.WalkCommute(w,u,N.Entrance(w,b))then t.phase='enterInn'end
  visual(u,t,'uaWalk',u.walkAnimationTicks,0)
 elseif t.phase=='enterInn'then
  if N.WalkDoor(w,u,b,true)then
   local seat=emptySeat(w,b)
   if seat then b.eaters[seat]=u.id;t.seat=seat;t.phase='select';event(w,'innSeated',u,b)
   else t.phase='exitInn';u.waitReason='食肆六席已满'end
  end
  visual(u,t,'uaWalk',u.walkAnimationTicks,0)
 elseif t.phase=='eat'then
  u.action='eat';u.state='eating';u.direction=(t.seat or 1)<=3 and'S'or'N'
  t.elapsed=(t.elapsed or(116-(t.remaining or 116)))+1;t.remaining=math.max(0,(t.remaining or 116)-1)
  visual(u,t,'uaEat',t.elapsed,116)
  if t.remaining<=0 then t.phase='select'end
 elseif t.phase=='select'then
  if not Arrival.Ready(w,'seat',u,b,t)then return end
  -- Older saves represented hidden units at the outside entrance.
  if t.seat and u.inBuildingId==b.id then local p=N.Door(w,b);u.x,u.y=p.x,p.y end
  local picked=false
  while t.foodIndex<=#foods and t.count<2 and u.condition<MAX*FULL do
   local f=foods[t.foodIndex];t.foodIndex=t.foodIndex+1
   if(b.inventory[f[1]]or 0)-(b.reservedOut[f[1]]or 0)>0 then
    b.inventory[f[1]]=b.inventory[f[1]]-1;t.count=t.count+1;t.remaining=116;t.elapsed=0;t.phase='eat';t.foodWare=f[1]
    local gain=math.min(MAX,u.condition+MAX*f[2])-u.condition;u.condition=u.condition+gain
    event(w,'foodConsumed',u,b,f[1],1);event(w,'conditionRestored',u,b,f[1],gain)
    u.action='eat';u.state='eating';u.direction=(t.seat or 1)<=3 and'S'or'N';visual(u,t,'uaEat',0,116)
    picked=true;break
   end
  end
  if not picked then t.phase='exitInn';visual(u,t,'uaWalk',u.walkAnimationTicks,0)end
 elseif t.phase=='exitInn'then
  if N.WalkDoor(w,u,b,false)then event(w,'innExit',u,b);finish(w,u,b)
  else visual(u,t,'uaWalk',u.walkAnimationTicks,0)end
 else finish(w,u,b)end
end
-- Enemy settlements explicitly invoke the same walk/door/seat/food state
-- machine. Their condition decay and job dispatch remain owned by EnemyBases.
function H.BeginMeal(w,u)
 if not u.hungerTask then return begin(w,u)end
 return u.hungerTask
end
function H.AdvanceMeal(w,u)
 if u.hungerTask then updateTask(w,u,u.hungerTask)end
end
function H.Update(w)
 local ids={}for id in pairs(w.units)do ids[#ids+1]=id end;table.sort(ids)
 for _,id in ipairs(ids)do local u=w.units[id];local def=D.units[u.type]or{}
  if u.alive and def.kind~='animal'then
   local t=u.hungerTask;u.conditionTicker=(u.conditionTicker or 0)+1
   if u.conditionTicker%PACE==0 and not(t and t.seat)then
    u.condition=u.condition-1;w.stats.conditionConsumed=(w.stats.conditionConsumed or 0)+1
   end
   if u.condition<=0 then
    u.alive=false;u.deathTick=w.tick;event(w,'hungerDeath',u);H.OnDeath(w,u);u.state='dead';u.action='die'
   else
    -- KM_Units.CheckCondition runs only when the preceding task has ended.
    if not t then t=H.TryBeginIdle(w,u)end
    if t then updateTask(w,u,t)end
   end
  end
 end
end
return H
