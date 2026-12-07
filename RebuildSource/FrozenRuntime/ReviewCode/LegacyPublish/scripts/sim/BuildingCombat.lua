-- SPDX-License-Identifier: AGPL-3.0-only
-- Upstream c24539fd4a992850c83cf1d0c78ea0fb5a532bb5.
-- Source: KM_UnitTaskAttackHouse.Execute (6 tick windup/recovery, 2 melee
-- damage); KM_Houses.GetHealth; KM_Projectiles.UpdateState (1 ranged damage).
local D=require('data.Definitions')
local N=require('sim.Navigation')
local E=require('sim.Exploration')
local B={}
local ranged={utBowman=true,utCrossbowman=true,utRogue=true}
-- Derived geometry never enters saves. Building coordinates/types invalidate their
-- footprint entry; world navigation revisions invalidate legal exterior slots.
local footprints=setmetatable({},{__mode='k'})
local worlds=setmetatable({},{__mode='k'})
local function footprint(b)
 local c=footprints[b]
 if not c or c.x~=b.x or c.y~=b.y or c.kind~=b.type then
  c={x=b.x,y=b.y,kind=b.type,cells=N.Footprint(b)};footprints[b]=c
 end
 return c.cells
end
local function worldCache(w)
 local c=worlds[w]
 if not c then c={slots=setmetatable({},{__mode='k'})};worlds[w]=c end
 return c
end
local function team(o)return o.team or'player'end
function B.MaxHP(b)return (D.houses[b.type]or{}).maxHealth or 1 end
function B.Ensure(b)
 b.maxHp=B.MaxHP(b)
 if b.hp==nil then b.hp=math.max(1,math.floor(b.maxHp*(b.state=='complete'and 1 or(b.progress or 0)))) end
 return b.hp
end
function B.Alive(b)return b and b.state~='destroyed'and(b.hp==nil or b.hp>0)end
local function closest(u,b)
 local best,dd
 for _,p in ipairs(footprint(b))do local d=(p.x-u.x)^2+(p.y-u.y)^2;if not dd or d<dd then best,dd=p,d end end
 return best,math.sqrt(dd or math.huge)
end
function B.CanAttack(w,u,b)
 if not B.Alive(b)or team(u)==team(b)then return false end
 if team(u)=='player'then
  local visible=false;for _,p in ipairs(footprint(b))do if E.IsVisible(w,p.x,p.y)then visible=true;break end end
  if not visible then return false end
 end
 return true
end
function B.Slots(w,u,b)
 local s=(D.units[u.type]or{}).combat or D.units[u.type]or{}
 local min,max=0,1.42;if ranged[u.type]then min,max=s.rangeMin or 4,s.rangeMax or 10.99 end
 local cache=worldCache(w);local geometry=footprints[b]
 footprint(b);geometry=footprints[b]
 local stored=cache.slots[b]
 local revision=w.navigationRevision or 0
 if not stored or stored.revision~=revision or stored.geometry~=geometry then
  stored={revision=revision,geometry=geometry,ranges={}};cache.slots[b]=stored
 end
 local rangeKey=min..':'..max
 local points=stored.ranges[rangeKey]
 if not points then
  points={};local seen={};local radius=math.ceil(max)
  for _,cell in ipairs(geometry.cells)do
   for dy=-radius,radius do for dx=-radius,radius do
    local x,y=cell.x+dx,cell.y+dy;local k=x..','..y
    if not seen[k]then seen[k]=true
     if N.Passable(w,x,y,false)then local _,d=closest({x=x,y=y},b)
      if d>=min and d<=max then points[#points+1]={x=x,y=y}end
     end
    end
   end end
  end
  stored.ranges[rangeKey]=points
 end
 local found={}
 for _,p in ipairs(points)do found[#found+1]={x=p.x,y=p.y,cost=(p.x-u.x)^2+(p.y-u.y)^2}end
 table.sort(found,function(a,c)if a.cost~=c.cost then return a.cost<c.cost end;if a.x~=c.x then return a.x<c.x end;return a.y<c.y end)
 return found
end
function B.Reachable(w,u,b)
 for _,p in ipairs(B.Slots(w,u,b))do if N.Find(w,u,p,false)then return true end end
 return false
end
function B.Destroy(w,b,attacker)
 if b.state=='destroyed'then return end
 if B.OnDestroy then B.OnDestroy(w,b,attacker)elseif w.onBuildingDestroyed then w.onBuildingDestroyed(w,b,attacker)end
 require('sim.DepositBinding').Release(w,b)
 b.hp=0;b.state='destroyed';b.workerId=nil;N.Invalidate(w)
 w.events[#w.events+1]={tick=w.tick,kind='buildingDestroyed',buildingId=b.id,sourceId=attacker and attacker.id,reason='combat'}
end
function B.Damage(w,b,attacker,power)
 if not B.Alive(b)then return false end
 B.Ensure(b);b.hp=math.max(0,b.hp-(power or 2));b.damage=B.MaxHP(b)-b.hp
 w.events[#w.events+1]={tick=w.tick,kind='buildingDamage',buildingId=b.id,unitId=attacker and attacker.id,power=power or 2,hp=b.hp}
 if b.hp<=0 then B.Destroy(w,b,attacker)end
 return true
end
local CELL=8
local function buildingIndex(w)
 local c=worldCache(w);local revision=w.navigationRevision or 0
 if c.indexTick~=w.tick or c.indexRevision~=revision then
  c.indexTick=w.tick;c.indexRevision=revision;c.index={}
  for _,b in pairs(w.buildings)do if B.Alive(b)then
   local faction=team(b);local cells=c.index[faction]
   if not cells then cells={};c.index[faction]=cells end
   local seen={}
   for _,p in ipairs(footprint(b))do
    local k=math.floor(p.x/CELL)..','..math.floor(p.y/CELL)
    if not seen[k]then
     seen[k]=true;local bucket=cells[k]or{};cells[k]=bucket;bucket[#bucket+1]=b
    end
   end
  end end
 end
 return c.index
end
function B.AutoTarget(w,u,range)
 local best,dd;local seen={};local factions=buildingIndex(w)
 for faction,index in pairs(factions)do if faction~=team(u)then
 for cy=math.floor((u.y-range)/CELL),math.floor((u.y+range)/CELL)do
  for cx=math.floor((u.x-range)/CELL),math.floor((u.x+range)/CELL)do
   for _,b in ipairs(index[cx..','..cy]or{})do if not seen[b]then
    seen[b]=true
    if B.Alive(b)and team(u)~=team(b)then local _,d=closest(u,b)
     if d<=range and(not u.campId or u.raidId or (b.x-(u.guardX or u.x))^2+(b.y-(u.guardY or u.y))^2<=144)
      and(not dd or d<dd or d==dd and b.id<best.id)and B.CanAttack(w,u,b)then best,dd=b,d end
    end
   end end
  end
 end
 end end
 return best
end
function B.Tick(w,u,b,reserved,shoot)
 local s=(D.units[u.type]or{}).combat or D.units[u.type]or{}
 local cell,d=closest(u,b);local min,max=0,1.42
 if ranged[u.type]then min,max=s.rangeMin or 4,s.rangeMax or 10.99 end
 if d>=min and d<=max and N.Passable(w,math.floor(u.x+.5),math.floor(u.y+.5),false)then
  u.path=nil;u.action='attack';u.state='fighting';u.waitReason=nil
  local dx,dy=cell.x-u.x,cell.y-u.y
  u.direction=math.abs(dx)<.3 and(dy<0 and'N'or'S')or(math.abs(dy)<.3 and(dx<0 and'W'or'E')or(dy<0 and(dx<0 and'NW'or'NE')or(dx<0 and'SW'or'SE')))
  if u.siegeTargetId~=b.id then u.siegeTargetId=b.id;u.siegePhase=0 end
  local phase=u.siegePhase or 0
  if ranged[u.type]then
   local ticks=s.attackTicks or(s.attackTicksByDirection or{})[u.direction]or 30
   if phase==(s.firingStep or 0)and(not u.lastShotTick or w.tick-u.lastShotTick>=ticks)then
    if shoot(w,u,cell)then u.lastShotTick=w.tick end
   end
   u.siegePhase=(phase+1)%ticks
  else
   if phase==6 then B.Damage(w,b,u,2)end
   u.siegePhase=(phase+1)%12
  end
  return
 end
 u.siegePhase=nil;u.siegeTargetId=nil
 local old=u.siegeApproach
 if old and old.buildingId==b.id and old.revision==(w.navigationRevision or 0)
  and N.Passable(w,old.x,old.y,false)and(not reserved[old.x..','..old.y]or reserved[old.x..','..old.y]==u.id)then
  reserved[old.x..','..old.y]=u.id;N.Walk(w,u,old,false);u.state='marching';return
 end
 for _,p in ipairs(B.Slots(w,u,b))do local k=p.x..','..p.y
  if not reserved[k]or reserved[k]==u.id then
   if N.Find(w,u,p,false)then u.siegeApproach={buildingId=b.id,x=p.x,y=p.y,revision=w.navigationRevision or 0};reserved[k]=u.id;N.Walk(w,u,p,false);u.state='marching';return end
  end
 end
 u.path=nil;u.action='idle';u.state='idle';u.waitReason='建筑周围没有可达战位'
end
function B.Check(w,check)
 for _,b in pairs(w.buildings or{})do
  if b.hp~=nil then
   local valid=type(b.hp)=='number'and b.hp==b.hp and b.hp>=0 and b.hp<=B.MaxHP(b)and b.hp%1==0
   check(valid,'建筑生命值无效 '..tostring(b.id))
   if b.state=='destroyed'then check(b.hp==0,'已摧毁建筑仍有生命值 '..tostring(b.id))
   else check(b.hp>0,'存活建筑生命值为零 '..tostring(b.id))end
  end
  if b.maxHp~=nil then check(b.maxHp==B.MaxHP(b),'建筑生命上限无效 '..tostring(b.id))end
 end
 for _,u in pairs(w.units or{})do if u.combatOrder and u.combatOrder.kind=='attackBuilding'then
  check(type(u.combatOrder.targetBuildingId)=='number','攻城目标编号无效 '..tostring(u.id))
 end end
end
return B
