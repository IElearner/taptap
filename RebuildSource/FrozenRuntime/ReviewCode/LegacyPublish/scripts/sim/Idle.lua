-- SPDX-License-Identifier: AGPL-3.0-only
-- Idle labourers take one short, interruptible trip to a nearby clear tile.
local N=require('sim.Navigation')
local I={delayTicks=90,waitingRadius=4}
local noPlace='附近没有空闲候工位'
local function occupied(w,u)
 local taken={}
 for _,b in pairs(w.buildings)do if b.state~='destroyed'then
  local e=N.Entrance(w,b)
  taken[e.x..','..e.y]=true
 end end
 for _,v in pairs(w.units)do if v~=u and v.alive then
  local q=v.idleReturn and v.idleReturn.target or v
  -- A moving unit can straddle neighboring integer tiles. Index exactly the
  -- tiles that the old .8-distance vacancy test would have rejected.
  for x=math.floor(q.x)-1,math.ceil(q.x)+1 do if math.abs(q.x-x)<.8 then
   for y=math.floor(q.y)-1,math.ceil(q.y)+1 do if math.abs(q.y-y)<.8 then taken[x..','..y]=true end end
  end end
 end end
 return taken
end
local function choose(w,u)
 local cx,cy=math.floor(u.x+.5),math.floor(u.y+.5)
 local options={};local taken=occupied(w,u)
 for dy=-I.waitingRadius,I.waitingRadius do for dx=-I.waitingRadius,I.waitingRadius do
  local d=math.max(math.abs(dx),math.abs(dy))
  if d>=2 and d<=I.waitingRadius then
   local p={x=cx+dx,y=cy+dy}
   if N.Passable(w,p.x,p.y,false)and not taken[p.x..','..p.y]then
    local spread=((p.x*31+p.y*17+u.id*13)%23)/23
    options[#options+1]={target=p,score=d+spread}
   end
  end
 end end
 table.sort(options,function(a,b)
  if a.score~=b.score then return a.score<b.score end
  return a.target.y<b.target.y or a.target.y==b.target.y and a.target.x<b.target.x
 end)
 for i=1,math.min(12,#options)do
  local t=options[i]
  if N.Find(w,u,t.target,false)then return t end
 end
end
function I.Update(w)
 local units={};for _,u in pairs(w.units)do units[#units+1]=u end
 table.sort(units,function(a,b)return a.id<b.id end)
 for _,u in ipairs(units)do
  local eligible=u.alive and not u.annexedLegacy and(u.type=='utSerf'or u.type=='utBuilder')and not u.task and not u.deliveryId and not u.hungerTask and not u.carry and not u.inBuildingId and not u.inDoorway and not u.retraining
  if not eligible then
   if u.waitReason=='在附近候工'or u.waitReason==noPlace then u.waitReason=nil end
   u.idleReturn=nil;u.idleSince=nil;u.idleRetryTick=nil
  else
   u.idleSince=u.idleSince or w.tick
   if w.tick-u.idleSince>=I.delayTicks and w.tick>=(u.idleRetryTick or 0)then
    local t=u.idleReturn
    if t and t.storeId then u.idleReturn=nil;t=nil end -- old warehouse waiting save
    -- The chosen resting tile is owned by this idle trip. Other workers can
    -- walk through it without forcing another search; only a blocked tile or
    -- a new job invalidates the trip.
    if t and not N.Passable(w,t.target.x,t.target.y,false)then
     u.idleReturn=nil;u.path=nil;t=nil
    end
    if not t then t=choose(w,u);u.idleReturn=t end
    if not t then u.waitReason=noPlace;u.idleRetryTick=w.tick+120
    elseif not t.arrived then
     if N.Walk(w,u,t.target,false)then t.arrived=true;u.action='idle';u.waitReason='在附近候工' end
    else u.action='idle';u.waitReason='在附近候工' end
   end
  end
 end
end
return I
