-- SPDX-License-Identifier: AGPL-3.0-only
-- Melee hit chance follows KM_UnitActionFight; scenario and orders are new prototype content.
local Projectiles=require('sim.combat.Projectiles')
local Formation=require('sim.Formation')
local BuildingCombat=require('sim.BuildingCombat')
local Exploration=require('sim.Exploration')
local D=require('data.Definitions');local Catalog=require('data.KamCatalog');local Nav=require('sim.Navigation');local C={}
local SOLDIERS={};for _,id in ipairs(Catalog.barracksMenu)do SOLDIERS[id]=true end;for _,id in ipairs(Catalog.townHallMenu)do SOLDIERS[id]=true end
local DIR={N=0,NE=1,E=2,SE=3,S=4,SW=5,W=6,NW=7}
local MOUNTED={utScout=true,utKnight=true,utVagabond=true}
local RANGED={utBowman=true,utCrossbowman=true,utRogue=true}
local function orderedUnits(w)
 local ids={};for id in pairs(w.units)do ids[#ids+1]=id end;table.sort(ids)
 local result={};for _,id in ipairs(ids)do result[#result+1]=w.units[id]end;return result
end
function C.IsSoldier(u)return u and SOLDIERS[u.type]==true end
local function rng(w,n)w.combatSeed=((w.combatSeed or w.seed or 1)*48271)%2147483647;return w.combatSeed%n end
local function stat(u)local d=D.units[u.type]or{};return d.combat or d end
local function alive(u)return u and u.alive end
local function team(u)return u.team or'player'end
local function visibleTo(w,u,target)
 return not target.inBuildingId and(team(u)~='player' or Exploration.IsVisible(w,target.x,target.y))
end
local function distance(a,b)local x,y=a.x-b.x,a.y-b.y;return math.sqrt(x*x+y*y)end
local function facing(a,b)local dx,dy=b.x-a.x,b.y-a.y;if math.abs(dx)<.3 then return dy<0 and'N'or'S'end;if math.abs(dy)<.3 then return dx<0 and'W'or'E'end;return dy<0 and(dx<0 and'NW'or'NE')or(dx<0 and'SW'or'SE')end
-- Keep ordinary attack paths; extend to a reachable firing bank only when needed.
local function rangedSites(w,u,target,range,minimum,reserved)
 local tx,ty=math.floor(target.x+.5),math.floor(target.y+.5)
 local radius=math.ceil(range);local sites={}
 for dx=-radius,radius do for dy=-radius,radius do if dx~=0 or dy~=0 then
  local x,y=tx+dx,ty+dy;local p={x=x,y=y};local dt=distance(p,target)
  if dt<=range and dt>=minimum and Nav.Passable(w,x,y,false)and not(reserved and reserved[x..','..y])then
   sites[#sites+1]={x=x,y=y,cost=distance(u,p)}
  end
 end end end
 table.sort(sites,function(a,b)if a.cost~=b.cost then return a.cost<b.cost end;if a.x~=b.x then return a.x<b.x end;return a.y<b.y end)
 return sites
end
local function rangedReachable(w,u,target,s)
 local sites=rangedSites(w,u,target,s.rangeMax or 0,s.rangeMin or 4)
 for i=1,math.min(12,#sites)do if Nav.Find(w,u,sites[i],false)then return true end end
 return false
end
function C.Command(w,command)
 local ids=command.unitIds or{};if #ids==0 and command.unitId then ids={command.unitId}end
 local selected,seen={},{};for _,id in ipairs(ids)do if seen[id]then return false,'重复士兵选择'end;seen[id]=true; local u=w.units[id];if not alive(u)or not C.IsSoldier(u)or team(u)~='player'then return false,'只能指挥己方士兵'end;selected[#selected+1]=u end
 if #selected==0 then return false,'先选择士兵'end
 if not command.unitIds and #selected==1 and selected[1].squadId and w.squads and w.squads[selected[1].squadId]
  and command.kind~='splitSquad'and command.kind~='mergeSquads'then
  selected=Formation.Members(w,w.squads[selected[1].squadId],true)
 end
 local function locked(list)
  for _,u in ipairs(list)do if not RANGED[u.type]and u.action=='attack'and u.state=='fighting'then return true end end
  return false
 end
 if command.kind=='splitSquad'then
  local g=selected[1].squadId and w.squads and w.squads[selected[1].squadId]
  if not g then return false,'士兵未编组'end
  local members=Formation.Members(w,g,true)
  if #members<2 then return false,'队伍人数不足'end
  if locked(members)then return false,'近战交战中无法重整队伍'end
  local subset=command.memberIds or command.count
  if not subset and command.unitIds then
   for _,u in ipairs(selected)do if u.squadId~=g.id then return false,'只能拆分一支队伍'end end
   subset=#selected==#members and math.floor(#members/2)or ids
  end
  subset=subset or math.floor(#members/2)
  local split,reason=Formation.Split(w,g,subset)
  return split~=nil,reason
 elseif command.kind=='mergeSquads'then
  local idsToMerge,marked,loose={},{},{}
  for _,u in ipairs(selected)do
   if u.squadId and w.squads and w.squads[u.squadId]then
    if not marked[u.squadId]then idsToMerge[#idsToMerge+1]=u.squadId;marked[u.squadId]=true end
   else loose[#loose+1]=u end
  end
  local explicitTarget=command.targetSquadId or(command.targetUnitId and w.units[command.targetUnitId]and w.units[command.targetUnitId].squadId)
  local targetId=explicitTarget or idsToMerge[1]
  if explicitTarget and not marked[explicitTarget]then idsToMerge[#idsToMerge+1]=explicitTarget;marked[explicitTarget]=true end
  if command.sourceSquadId and not marked[command.sourceSquadId]then return false,'未选择源队伍'end
  if #idsToMerge+#loose<2 then return false,'请选择队伍与新兵，或两支队伍'end
  local target=targetId and w.squads and w.squads[targetId]
  if targetId and not target then return false,'目标队伍不存在'end
  local combined={}
  -- Target members lead, even if selection starts with an ungrouped recruit.
  if target then for _,u in ipairs(Formation.Members(w,target,true))do combined[#combined+1]=u end end
  for _,id in ipairs(idsToMerge)do
   local g=w.squads[id];if not g then return false,'队伍不存在'end
   local members=Formation.Members(w,g,true)
   if #members==0 then return false,'队伍已无成员'end
   if id~=targetId then for _,u in ipairs(members)do combined[#combined+1]=u end end
  end
  for _,u in ipairs(loose)do combined[#combined+1]=u end
  local compatible,class=Formation.Compatible(combined)
  if not compatible then return false,class end
  for _,u in ipairs(combined)do if team(u)~='player'then return false,'只能指挥己方士兵'end end
  if locked(combined)then return false,'近战交战中无法合队'end
  if not target then
   local preview={width=math.ceil(math.sqrt(#combined)),facing=combined[1].direction or'S'}
   local x,y=math.floor(combined[1].x+.5),math.floor(combined[1].y+.5)
   for _,u in ipairs(combined)do if not Formation.Reachable(w,u,x,y)then return false,'新兵无法到达目标队伍'end end
   local slots,reason=Formation.Slots(w,preview,x,y,combined)
   if not slots then return false,reason end
   local g,groupReason=Formation.Group(w,combined)
   if not g then return false,groupReason end
   return Formation.Order(w,g,x,y,slots)
  end
  local incoming={};local targetCount=#Formation.Members(w,target,true)
  for i=targetCount+1,#combined do incoming[#incoming+1]=combined[i]end
  local slots,reason=Formation.JoinSlots(w,target,combined)
  if not slots then return false,reason end
  Formation.Join(w,target,incoming,slots)
  for _,id in ipairs(idsToMerge)do if id~=targetId then
   local source=w.squads[id];source.unitIds={};source.leaderId=nil;source.state='empty';source.order=nil;source.slots=nil
   source.route=nil;source.routeDistance=nil;source.marchTargets=nil;source.chokeCells=nil
  end end
  return true
 end
 local touched={}
 for _,u in ipairs(selected)do
  local id=u.squadId
  if id and w.squads and w.squads[id]then touched[id]=true
  elseif locked({u})then return false,'近战交战中不能改令'end
 end
 for id in pairs(touched)do
  if locked(Formation.Members(w,w.squads[id],true))then return false,'近战交战中不能改令'end
 end
 if command.facing and not Formation.ValidFacing(command.facing)then return false,'无效队列朝向'end
 if command.width and(type(command.width)~='number'or command.width~=command.width or command.width<1 or command.width%1~=0)then return false,'无效队列宽度'end
 -- Preserve existing squads even when several of the same KaM class receive
 -- one command. Only ungrouped soldiers of a class form a new group together.
 local groups,byKey={},{}
 for _,u in ipairs(selected)do local class=Formation.Class(u)
  if not class then return false,'兵种不能编队'end
  local existing=u.squadId and w.squads and w.squads[u.squadId]
  local key=existing and('squad:'..u.squadId..(existing.class==nil and':'..class or''))or'class:'..class
  if not byKey[key]then local entry={units={},existing=existing};groups[#groups+1]=entry;byKey[key]=entry end
  local entry=byKey[key];entry.units[#entry.units+1]=u
 end
 -- UI sends sorted IDs, while a merged KaM group retains its established
 -- flag bearer and member order. A complete selection must use that order for
 -- both slot validation and the actual command; subsets still split explicitly.
 for _,entry in ipairs(groups)do if entry.existing then
  local members=Formation.Members(w,entry.existing,true)
  if #members==#entry.units then entry.units=members end
 end end
 for _,entry in ipairs(groups)do local compatible,reason=Formation.Compatible(entry.units)
  if not compatible then return false,reason end
 end
 if command.kind=='hold'then
  for _,entry in ipairs(groups)do local g,reason=Formation.Group(w,entry.units,command.width,command.facing)
   if not g then return false,reason end
   local ok,stopReason=Formation.Stop(w,g,true);if not ok then return false,stopReason end
  end
  return true
 end
 if command.kind=='attackBuilding'then
  local b=w.buildings[command.targetBuildingId or command.targetId]
  for _,u in ipairs(selected)do
   if not BuildingCombat.CanAttack(w,u,b)then return false,'请选择已探明敌方建筑'end
   if not BuildingCombat.Reachable(w,u,b)then return false,'敌方建筑不可达'end
  end
  for _,entry in ipairs(groups)do
   local g,reason=Formation.Group(w,entry.units,command.width,command.facing)
   if not g then return false,reason end
   g.order={kind='attackBuilding',targetBuildingId=b.id};g.state='engaging';g.stance='aggressive'
   for _,u in ipairs(entry.units)do u.combatOrder={kind='attackBuilding',targetBuildingId=b.id,squadId=g.id};u.path=nil end
  end
 elseif command.kind=='attack'then
  local target=w.units[command.targetId];if not alive(target)or target.inBuildingId or team(target)=='player'then return false,'请选择敌军目标'end
  if not Exploration.IsVisible(w,target.x,target.y)then return false,'敌军目标尚未探明'end
  local targetX,targetY=math.floor(target.x+.5),math.floor(target.y+.5)
  for _,u in ipairs(selected)do local s=stat(u);if not RANGED[u.type]or distance(u,target)>(s.rangeMax or 0)then
   if not Formation.Reachable(w,u,targetX,targetY)and not(RANGED[u.type]and rangedReachable(w,u,target,s))then return false,'敌军目标不可达'end
  end end
  for _,entry in ipairs(groups)do
   local g,reason=Formation.Group(w,entry.units,command.width,command.facing)
   if not g then return false,reason end
   g.order={kind='attack',targetId=target.id};g.state='engaging';g.stance='aggressive'
   for _,u in ipairs(entry.units)do u.combatOrder={kind='attack',targetId=target.id,squadId=g.id,originX=u.x,originY=u.y};u.path=nil end
  end
 elseif command.kind=='moveTroops'or command.kind=='attackMove'or command.kind=='formation'or command.kind=='stop'then
  local destinationX,destinationY=command.x,command.y
  if command.kind~='formation'and command.kind~='stop'and(type(destinationX)~='number'or type(destinationY)~='number'
   or destinationX~=destinationX or destinationY~=destinationY or destinationX%1~=0 or destinationY%1~=0
   or not Nav.Passable(w,destinationX,destinationY,false))then return false,'目的地不可通行'end
  -- Validate every class before mutating any squad or movement state. Halt
  -- reforms around the current flag bearer, like KM_UnitGroup.OrderHalt.
  local haltSlots={}
  for index,entry in ipairs(groups)do
   local list=entry.units;local leader=list[1]
   local x,y=destinationX,destinationY
   if command.kind=='formation'or command.kind=='stop'then x,y=math.floor(leader.x+.5),math.floor(leader.y+.5)
   elseif index>1 then x=x+(index-1)*2 end
   local existing=leader.squadId and w.squads and w.squads[leader.squadId]
   local same=existing~=nil
   for _,u in ipairs(list)do if not existing or u.squadId~=existing.id then same=false end end
   if same and #Formation.Members(w,existing,true)~=#list then same=false end
   entry.width=command.square==true and math.ceil(math.sqrt(#list))or command.width
   local preview={width=math.max(1,math.min(#list,entry.width or(same and existing.width)or math.ceil(math.sqrt(#list)))),facing=command.facing or(same and existing.facing)or leader.direction or'S'}
   local slots,reason
   if command.kind=='stop'then
    local anchorX,anchorY=x,y
    for radius=0,3 do
     for dy=-radius,radius do for dx=-radius,radius do
      if not slots and math.max(math.abs(dx),math.abs(dy))==radius then
       local px,py=anchorX+dx,anchorY+dy
       if Nav.Passable(w,px,py,false)then
        local allReach=true
        for _,member in ipairs(list)do if not Formation.Reachable(w,member,px,py)then allReach=false;break end end
        local candidate=allReach and Formation.Slots(w,preview,px,py,list)
        if candidate then
         local vacant=true
         for _,p in pairs(candidate)do if haltSlots[p.x..','..p.y]then vacant=false;break end end
         if vacant then x,y,slots=px,py,candidate end
        end
       end
      end
     end end
     if slots then break end
    end
    if not slots then return false,'附近没有足够可达阵位'end
    for _,p in pairs(slots)do haltSlots[p.x..','..p.y]=true end
   else
    if not Nav.Find(w,leader,{x=x,y=y},false)then return false,'队伍锚点不可达'end
    slots,reason=Formation.Slots(w,preview,x,y,list)
    if not slots then return false,reason end
   end
   entry.x,entry.y,entry.slots=x,y,slots
  end
  for _,entry in ipairs(groups)do
   local g,reason=Formation.Group(w,entry.units,entry.width,command.facing)
   if not g then return false,reason end
   if command.square==true then g.manualFormation=false end
   local ok,orderReason=Formation.Order(w,g,entry.x,entry.y,entry.slots,command.kind=='attackMove'and'attackMove'or'move')
   if not ok then return false,orderReason end
   if command.kind=='stop'then g.order.halt=true;g.stance='aggressive'end
  end
  return true
 else return false,'未知军令'end
 return true
end
local function kill(w,u,attacker)
 if u.team=='enemy'then require('sim.EnemyBases').OnUnitDeath(w,u)end
 require('sim.Hunger').OnDeath(w,u)
 if require('sim.Economy').OnDeath then require('sim.Economy').OnDeath(w,u)end
 require('sim.Construction').OnDeath(w,u)
 u.alive=false;u.action='die';u.state='dead';u.path=nil;u.combatOrder=nil;u.deathTick=w.tick
 if u.workplaceId then local b=w.buildings[u.workplaceId];if b and b.workerId==u.id then b.workerId=nil end;u.workplaceId=nil end
 w.events[#w.events+1]={tick=w.tick,kind='death',unitId=u.id,sourceId=attacker and attacker.id,reason='combat'}
 if team(u)=='enemy'then w.stats.enemiesDefeated=(w.stats.enemiesDefeated or 0)+1 else w.stats.combatDeaths=(w.stats.combatDeaths or 0)+1 end
end
local function alert(w,victim,attacker)
 if not attacker or not victim or team(victim)==team(attacker)then return end
 victim.defendTargetId=attacker.id
 local g=victim.squadId and w.squads and w.squads[victim.squadId]
 if g then for _,id in ipairs(g.unitIds)do
  local ally=w.units[id];if ally and ally.alive and C.IsSoldier(ally)and team(ally)==team(victim)then ally.defendTargetId=attacker.id end
 end end
 if victim.campId then for _,ally in pairs(w.units)do
  if ally.alive and ally.campId==victim.campId and C.IsSoldier(ally)
   and distance(ally,victim)<=8 then ally.defendTargetId=attacker.id end
 end end
end
local function damage(w,target,amount,attacker)
 local maximum=stat(target).hp or stat(target).hitPoints
 target.hp=target.hp or maximum
 if target.hp==maximum then target.hpRestoreCounter=1 end
 target.hp=target.hp-amount
 if target.hp<=0 then kill(w,target,attacker)end
end
local function hit(w,u,target)
 local s,t=stat(u),stat(target);local attack=s.attack;local defence=t.defence
 if not attack or not defence then u.waitReason='原版战斗属性尚未核实';return end
 local strength=attack+(MOUNTED[target.type]and(s.attackHorse or 0)or 0)
 local difference=math.abs((DIR[u.direction]or 0)-(((DIR[target.direction]or 0)+4)%8));if difference>4 then difference=8-difference end
 local chance=math.floor(strength*(difference+1)/math.max(1,defence))
 alert(w,target,u)
 local landed=chance>=rng(w,101)
 w.events[#w.events+1]={tick=w.tick,kind='strike',unitId=u.id,targetId=target.id,hit=landed}
 if landed then damage(w,target,1,u)end
end
local projectileQuery
local function occupancy(w,x,y,rounded)
 local found,score
 local function consider(u)if u.alive and not u.inBuildingId then
  local d=(u.x-x)^2+(u.y-y)^2
  local matches=rounded and math.floor(u.x+.5)==x and math.floor(u.y+.5)==y or not rounded and d<1
  if matches and(not score or d<score or d==score and u.id<found.id)then found,score=u,d end
 end end
 if projectileQuery then projectileQuery(x,y,2,consider)
 else for _,u in pairs(w.units)do consider(u)end end
 return found
end
local projectileAPI={
 houseAtRounded=function(w,x,y)
  for _,b in pairs(w.buildings)do if BuildingCombat.Alive(b)then
   for _,p in ipairs(Nav.Footprint(b))do if p.x==x and p.y==y then return b end end
  end end
 end,
 hitHouse=function(w,b,ownerId)BuildingCombat.Damage(w,b,w.units[ownerId],1)end,
 randomInt=rng,random=function(w)return rng(w,1000000)/1000000 end,
 movementVector=function(w,u)
  local point=u.path and u.path[1]
  if point and u.action=='walk'then local dx,dy=point.x-u.x,point.y-u.y;local length=math.sqrt(dx*dx+dy*dy);local diagonal=math.abs(dx)>.00001 and math.abs(dy)>.00001;local component=Nav.EffectiveSpeed(u.type,diagonal,w);local speed=component*(diagonal and math.sqrt(2)or 1);if length>0 then return dx/length*speed,dy/length*speed end end
  return u._movedTick==w.tick and(u.x-(u.previousX or u.x))or 0,u._movedTick==w.tick and(u.y-(u.previousY or u.y))or 0
 end,
 unitAtRounded=function(w,x,y)return occupancy(w,x,y,true)end,unitAtPoint=function(w,x,y)return occupancy(w,x,y,false)end,
 flatY=function(w,x,y)return y end,
 allied=function(w,id,u)return w.units[id]and team(w.units[id])==team(u)end,
 enemy=function(w,id,u)return w.units[id]and team(w.units[id])~=team(u)end,
 hitUnit=function(w,u,ownerId,p)
  alert(w,u,w.units[ownerId])
  w.events[#w.events+1]={tick=w.tick,kind='projectileHit',unitId=ownerId,targetId=u.id,projectileId=p.id}
  damage(w,u,1,w.units[ownerId])
 end,
}
-- The original terrain hit test queries a small neighbourhood, not every unit.
-- Build a transient index each combat tick; no derived data enters save games.
local function battlefield(units)
 -- Separate factions before querying: settlement workers must not be visited
 -- by their own guards. Coordinates and liveness are still sampled every tick.
 local factions={}
 for _,u in ipairs(units)do if u.alive and not u.inBuildingId then
  local t=team(u);local cells=factions[t]
  if not cells then cells={};factions[t]=cells end
  local cx,cy=math.floor(u.x/6),math.floor(u.y/6)
  local row=cells[cy];if not row then row={};cells[cy]=row end
  local bucket=row[cx];if not bucket then bucket={};row[cx]=bucket end
  bucket[#bucket+1]=u
 end end
 return function(x,y,r,visit,excludedTeam)
  local x0,x1=math.floor((x-r)/6),math.floor((x+r)/6)
  local y0,y1=math.floor((y-r)/6),math.floor((y+r)/6)
  for faction,cells in pairs(factions)do if faction~=excludedTeam then
   for cy=y0,y1 do local row=cells[cy];if row then for cx=x0,x1 do
    local bucket=row[cx]
    if bucket then for _,u in ipairs(bucket)do if u.alive then visit(u)end end end
   end end end
  end end
 end
end
local function autoTarget(w,u,range,query,assigned)
 local best,score
 query(u.x,u.y,range,function(other)
  if other~=u and team(other)~=team(u)and not other.inBuildingId and visibleTo(w,u,other)
   and(not u.campId or u.raidId or distance(other,{x=u.guardX,y=u.guardY})<=12)then
   local dd=distance(u,other)
   if dd<=range then
    local rating=dd+(assigned[other.id]or 0)*2
    if not score or rating<score or rating==score and other.id<best.id then best,score=other,rating end
   end
  end
 end,team(u))
 if best then assigned[best.id]=(assigned[best.id]or 0)+1 end
 return best
end
-- A front rank intercepts a march/attack before the attacker can cross it.
-- Preserve the player's original order so it resumes after the blocker falls.
local function intercept(w,u,goal,query)
 if not goal then return nil end
 local dx,dy=goal.x-u.x,goal.y-u.y;local length=math.sqrt(dx*dx+dy*dy)
 if length<.0001 then return nil end
 local best,along
 query(u.x,u.y,2.2,function(v)
  if v~=u and team(v)~=team(u)and not v.inBuildingId and visibleTo(w,u,v)then
   local vx,vy=v.x-u.x,v.y-u.y
   local front=(vx*dx+vy*dy)/length
   local side=math.abs(vx*dy-vy*dx)/length
   if front>0 and front<math.min(length,2.2)and side<.65 and(not along or front<along or front==along and v.id<best.id)then best,along=v,front end
  end
 end,team(u))
 return best
end
local function marchDetourTarget(w,u,radius)
 local old=u.combatApproach
 local path=u.path;local last=path and path[#path]
 if not old or not old.marchDetour or not last or last.x~=old.x or last.y~=old.y
  or old.revision~=(w.navigationRevision or 0)then return nil end
 local target=w.units[old.targetId]
 if alive(target)and team(target)~=team(u)and visibleTo(w,u,target)
  and math.floor(target.x+.5)==old.targetX and math.floor(target.y+.5)==old.targetY
  and(not u.campId or u.raidId or distance(target,{x=u.guardX,y=u.guardY})<=12)then return target end
end
local function leavesDetection(u,path,target,radius)
 if radius then
  if distance(u,target)>radius then return true end
  for _,p in ipairs(path)do if distance(p,target)>radius then return true end end
 end
 return nil
end
local function approach(w,u,target,range,reserved,marchDetection)
 local old=u.combatApproach
 local tx,ty=math.floor(target.x+.5),math.floor(target.y+.5)
 -- Cache only the new failed full-range fallback; ordinary paths stay unchanged.
 if old and old.rangeFallback and not old.x and old.targetId==target.id and old.targetX==tx and old.targetY==ty
  and old.revision==(w.navigationRevision or 0)and w.tick<(old.retryTick or 0)then
  u.waitReason='敌人周围没有可达战位';return
 end
 if old and old.targetId==target.id and old.targetX==tx and old.targetY==ty
  and old.revision==(w.navigationRevision or 0)and w.tick<(old.retryTick or 0)
  and old.x and Nav.Passable(w,old.x,old.y,false)
  and(not reserved[old.x..','..old.y]or reserved[old.x..','..old.y]==u.id)then
  reserved[old.x..','..old.y]=u.id;Nav.Walk(w,u,old,false);return
 end
 local s=stat(u);local min=RANGED[u.type]and(s.rangeMin or 4)or 0
 local radius=RANGED[u.type]and math.ceil(min+1)or 2
 local candidates={}
 for dx=-radius,radius do for dy=-radius,radius do if dx~=0 or dy~=0 then
  local x,y=tx+dx,ty+dy;local p={x=x,y=y};local dt=distance(p,target)
  if dt<=range and dt>=min and Nav.Passable(w,x,y,false)and not reserved[x..','..y]then
   candidates[#candidates+1]={x=x,y=y,cost=distance(u,p)}
  end
 end end end
 table.sort(candidates,function(a,b)if a.cost~=b.cost then return a.cost<b.cost end;if a.x~=b.x then return a.x<b.x end;return a.y<b.y end)
 for i=1,math.min(12,#candidates)do local p=candidates[i]
  local path=Nav.Find(w,u,p,false)
  if path then
   reserved[p.x..','..p.y]=u.id
   u.combatApproach={targetId=target.id,targetX=tx,targetY=ty,x=p.x,y=p.y,
    revision=w.navigationRevision or 0,retryTick=w.tick+12,
    marchDetour=leavesDetection(u,path,target,marchDetection)}
   Nav.Walk(w,u,p,false);return
  end
 end
 if RANGED[u.type]then
  local banks=rangedSites(w,u,target,range,min,reserved)
  for i=1,math.min(12,#banks)do local p=banks[i]
   if Nav.Find(w,u,p,false)then
    reserved[p.x..','..p.y]=u.id
    u.combatApproach={targetId=target.id,targetX=tx,targetY=ty,x=p.x,y=p.y,
     revision=w.navigationRevision or 0,retryTick=w.tick+12,rangeFallback=true}
    Nav.Walk(w,u,p,false);return
   end
  end
 end
 u.combatApproach={targetId=target.id,targetX=tx,targetY=ty,
  revision=w.navigationRevision or 0,retryTick=w.tick+12,rangeFallback=RANGED[u.type]and true or nil}
 u.waitReason='敌人周围没有可达战位'
end
local function rangedTick(w,u,target,s,ticks)
 if u.fightTargetId~=target.id then u.fightTargetId=target.id;u.fightPhase=0;u.rangedDelay=(s.aimingDelayMin or 0)+rng(w,s.aimingDelayRandomExclusive or 1);u.projectileReleased=false end
 if(u.rangedDelay or 0)>0 then u.rangedDelay=u.rangedDelay-1;return end
 local phase=u.fightPhase or 0
 if phase==(s.firingStep or 0)and not u.projectileReleased then
  -- KM_UnitWarrior.LastShootTime prevents retargeting from resetting a volley.
  if u.lastShotTick and w.tick-u.lastShotTick<ticks then return end
  local shot=Projectiles.Shoot(w,u,target,projectileAPI)
  if shot then u.lastShotTick=w.tick end
  u.projectileReleased=true
 end
 u.fightPhase=phase+1
 if u.fightPhase>=ticks then u.fightPhase=0;u.projectileReleased=false;u.rangedDelay=(s.aimingDelayMin or 0)+rng(w,s.aimingDelayRandomExclusive or 1)end
end
function C.Update(w,preparedUnits)
 Formation.Update(w)
 local units=preparedUnits or orderedUnits(w);local query=battlefield(units)
 local reserved,assigned={},{}
 -- KM_Units.UpdateHitPoints / KM_Defaults.HITPOINT_RESTORE_PACE (100).
 -- The personal clock resets only on a first hit at full health, even in combat.
 for _,u in ipairs(units)do if alive(u)then
  local maximum=stat(u).hp or stat(u).hitPoints
  if maximum then
   u.hp=u.hp or maximum;local clock=u.hpRestoreCounter or 1
   if clock%100==0 and u.hp<maximum then u.hp=u.hp+1 end
   u.hpRestoreCounter=clock+1
  end
 end end
 for _,u in ipairs(units)do if alive(u)and C.IsSoldier(u)then
  local s=stat(u);if s.hp or s.hitPoints then u.hp=u.hp or s.hp or s.hitPoints end
  if not u.hungerTask and not u.enemySupplyTask and not u.enemyRecruitExit and u.hp then
   local order=u.combatOrder;local target=order and order.targetId and w.units[order.targetId]
   if not alive(target)or(target and(team(target)==team(u)or not visibleTo(w,u,target)))then target=nil end
   local defend=u.defendTargetId and w.units[u.defendTargetId]
   if alive(defend)and team(defend)~=team(u)and visibleTo(w,u,defend)and distance(u,defend)<=10
    and(not u.campId or u.raidId or distance(defend,{x=u.guardX,y=u.guardY})<=12)then
    if not target then target=defend end
   else u.defendTargetId=nil end
   if u.campId and not u.raidId and distance(u,{x=u.guardX,y=u.guardY})>12 then target=nil;u.combatOrder=nil;order={kind='move',x=u.guardX,y=u.guardY}end
   local stance=w.squads and w.squads[(order and order.squadId)or u.squadId]
   stance=stance and stance.stance
   if not target and order and order.kind=='attack'then
    local g=order.squadId and w.squads and w.squads[order.squadId]
    if g and g.order and g.order.kind=='attack'and g.order.targetId==order.targetId then
     g.order=nil;g.state=g.stance=='hold'and'holding'or'ready'
    end
    u.combatOrder=nil;order=nil
   end
   local marchDetection
   if not target and (not order or order.kind=='attackMove')then
    local radius=RANGED[u.type]and(s.rangeMax or 10.99)or(team(u)=='enemy'and 10 or 4)
    if stance=='hold'then radius=RANGED[u.type]and(s.rangeMax or 0)or 1.42 end
    target=autoTarget(w,u,radius,query,assigned)
    if order and order.kind=='attackMove'and stance~='hold'and not RANGED[u.type]then
     marchDetection=radius
     -- A reachable melee approach can briefly leave the acquisition radius
     -- at a bend. Complete that path while the original target stays valid.
     if not target then
      target=marchDetourTarget(w,u)
      if target then assigned[target.id]=(assigned[target.id]or 0)+1 end
     end
    end
   elseif target then assigned[target.id]=(assigned[target.id]or 0)+1
   end
   local building=order and order.kind=='attackBuilding'and w.buildings[order.targetBuildingId]
   if building and not BuildingCombat.CanAttack(w,u,building)then building=nil end
   if not building and order and order.kind=='attackBuilding'then
    local g=order.squadId and w.squads and w.squads[order.squadId]
    if g and g.order and g.order.kind=='attackBuilding'then g.order=nil;g.state='ready'end
    u.combatOrder=nil;order=nil
   end
   if not target and not building and(not order or order.kind=='attackMove')and stance~='hold'then
    building=BuildingCombat.AutoTarget(w,u,team(u)=='enemy'and 10 or 4)
   end
   local goal=target or building or order and(order.kind=='move'or order.kind=='attackMove')and order
   local blocker=intercept(w,u,goal,query)
   if blocker then target=blocker;building=nil end
   if not target and building then
    BuildingCombat.Tick(w,u,building,reserved,function(world,owner,point)
     return Projectiles.Shoot(world,owner,point,projectileAPI)
    end)
   end
   if target then
    local range=RANGED[u.type]and(s.rangeMax or 0)or 1.42
    local dd=distance(u,target)
    if dd<=range and(not RANGED[u.type]or dd>=(s.rangeMin or 4))then
     u.direction=facing(u,target);u.path=nil;u.action='attack';u.state='fighting'
     local ticks=s.attackTicks or(s.attackTicksByDirection and s.attackTicksByDirection[u.direction])
     if ticks then
      if RANGED[u.type]then rangedTick(w,u,target,s,ticks)else
      if u.fightTargetId~=target.id then u.fightTargetId=target.id;u.fightPhase=0;u.fightPausePhase=nil end
      local phase=u.fightPhase or 0
      if (phase==0 or phase==3 or phase==6)and u.fightPausePhase~=phase then u.fightPause=rng(w,2);u.fightPausePhase=phase end
      if (u.fightPause or 0)>0 then u.fightPause=u.fightPause-1 else
       if phase==5 then hit(w,u,target)end
       u.fightPhase=phase+1;if u.fightPhase>=math.max(6,ticks)then u.fightPhase=0;u.fightPausePhase=nil end
      end
      end
     else u.waitReason='原版攻击动画时钟尚未核实'end
    elseif blocker and RANGED[u.type]and dd<(s.rangeMin or 4)then
     u.path=nil;u.action='idle';u.state='blocked'
    elseif stance~='hold'and (not order or blocker or order.kind=='attack' or order.kind=='attackMove')
      and(not u.campId or u.raidId or distance(target,{x=u.guardX,y=u.guardY})<=12)then
     approach(w,u,target,range,reserved,not blocker and marchDetection)
    else
     target=nil
    end
   end
   if not target and not building and order and(order.kind=='move'or order.kind=='attackMove')then
    if Formation.ShouldWait(w,u,order)then u.action='idle';u.state='regrouping'
    else
     local arrived=Formation.Walk(w,u,order)
     if arrived then if not order.squadId then u.combatOrder=nil end;u.action='idle';u.state=order.squadId and'regrouping'or'idle';if order.squadId then local g=w.squads[order.squadId];if g then u.direction=g.facing end end
     else u.state='marching' end
    end
   elseif not target and not building then u.action='idle';u.state=stance=='hold'and'holding'or'idle'end
  end
 end end
 if w.projectiles and #w.projectiles>0 then projectileQuery=battlefield(units)end
 Projectiles.Update(w,projectileAPI)
 projectileQuery=nil
 Formation.Update(w)
end
return C
