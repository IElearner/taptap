-- SPDX-License-Identifier: AGPL-3.0-only
-- KaM-style ordered squads: the first living member carries the flag and owns
-- the formation anchor. Movement still uses Navigation's continuous walking.
local N=require('sim.Navigation');local F={}
local vectors={N={0,-1},NE={1,-1},E={1,0},SE={1,1},S={0,1},SW={-1,1},W={-1,0},NW={-1,-1}}
local classes={utMilitia='melee',utAxeFighter='melee',utSwordFighter='melee',utBarbarian='melee',utWarrior='melee',
 utLanceCarrier='antiHorse',utPikeman='antiHorse',utRebel='antiHorse',utBowman='ranged',utCrossbowman='ranged',utRogue='ranged',
 utScout='mounted',utKnight='mounted',utVagabond='mounted'}
local progressCache=setmetatable({}, {__mode='k'})
local reachCache=setmetatable({}, {__mode='k'})
local blockedTails=setmetatable({}, {__mode='k'})
local blockedCrossings=setmetatable({}, {__mode='k'})
local emptyResidents={}
---@type table<table, {tick: integer, cells: table<string, table<integer, boolean>>}>
local occupancyCache=setmetatable({}, {__mode='k'})
local direct
local function round(x)return math.floor(x+.5)end
local function cell(x,y)return round(x)..','..round(y)end
local function allocateSquadId(w)
 local nextId=w.nextSquadId or 0
 for id in pairs(w.squads or{})do if type(id)=='number'and id>nextId then nextId=id end end
 nextId=nextId+1;w.nextSquadId=nextId;return nextId
end
local directions={{0,-1},{1,0},{0,1},{-1,0},{1,-1},{1,1},{-1,1},{-1,-1}}
-- A group command needs connectivity, not 100 independently materialized
-- routes. Label each static walk component once for all squads ordered in the
-- same tick; Navigation still supplies each warrior's actual path on walking.
local function component(w,x,y)
 x,y=round(x),round(y)
 local cache=reachCache[w]
 if not cache or cache.navigation~=(w.navigationRevision or 0)or cache.resources~=(w.resourceRevision or 0)
  or cache.terrain~=w.terrain or cache.buildings~=w.buildings or cache.resourceTable~=w.resources then
  cache={navigation=w.navigationRevision or 0,resources=w.resourceRevision or 0,terrain=w.terrain,buildings=w.buildings,resourceTable=w.resources,labels={},nextId=0};reachCache[w]=cache
 end
 local key=x..','..y
 if cache.labels[key]then return cache.labels[key]end
 if not N.Passable(w,x,y,false)then return nil end
 cache.nextId=cache.nextId+1;local id=cache.nextId
 local qx,qy={x},{y};local head=1;cache.labels[key]=id
 while head<=#qx do
  local cx,cy=qx[head],qy[head];head=head+1
  for _,dir in ipairs(directions)do
   local nx,ny=cx+dir[1],cy+dir[2];local nk=nx..','..ny
   if not cache.labels[nk]and N.Passable(w,nx,ny,false)
    and(dir[1]==0 or dir[2]==0 or N.Passable(w,cx+dir[1],cy,false)and N.Passable(w,cx,cy+dir[2],false))then
    cache.labels[nk]=id;qx[#qx+1]=nx;qy[#qy+1]=ny
   end
  end
 end
 return id
end
function F.Reachable(w,u,x,y)
 local source=component(w,u.x,u.y)
 if source then return source==component(w,x,y)end
 return N.FindShared(w,u,{x=x,y=y},false)~=nil
end
function F.ValidFacing(v)return vectors[v]~=nil end
function F.Class(kind)return classes[type(kind)=='table'and kind.type or kind]end
function F.Compatible(selected)
 if not selected or #selected==0 then return false,'先选择士兵'end
 local class=F.Class(selected[1]);if not class then return false,'兵种不能编队'end
 for _,u in ipairs(selected)do if F.Class(u)~=class then return false,'只能合编同类兵种'end end
 return true,class
end
---@return table[]
function F.Members(w,g,readOnly)
 local a={};for _,id in ipairs(g.unitIds)do local u=w.units[id];if u and u.alive and u.squadId==g.id then a[#a+1]=u end end
 if not readOnly then
  if #a~=#g.unitIds then g.unitIds={};for _,u in ipairs(a)do g.unitIds[#g.unitIds+1]=u.id end end
  g.leaderId=g.unitIds[1]
  if #a>0 then
   if g.class==nil then
    local class=F.Class(a[1]);for i=2,#a do if F.Class(a[i])~=class then class=nil;break end end
    g.class=class
   end
   g.width=math.max(1,math.min(g.width or 1,#a))
  end
 end
 return a
end
function F.Group(w,selected,width,face)
 local compatible,class=F.Compatible(selected);if not compatible then return nil,class end
 w.squads=w.squads or{};local g=selected[1].squadId and w.squads[selected[1].squadId]
 local same=g~=nil;for _,u in ipairs(selected)do if not g or u.squadId~=g.id then same=false end end
 if not same or #selected~=#F.Members(w,g)then
  local previous={}
  for _,u in ipairs(selected)do if u.squadId and w.squads[u.squadId]then previous[u.squadId]=w.squads[u.squadId]end end
  local squadId=allocateSquadId(w);g={id=squadId,unitIds={},width=math.ceil(math.sqrt(#selected)),facing=selected[1].direction or'S',class=class,stance='aggressive',state='ready'};w.squads[g.id]=g
  for _,u in ipairs(selected)do u.squadId=g.id;u.combatOrder=nil;u.path=nil;u.formationWait=0;g.unitIds[#g.unitIds+1]=u.id end
  for _,prior in pairs(previous)do local remaining=F.Members(w,prior)
   if #remaining==0 then prior.state='empty';prior.order=nil;prior.slots=nil;prior.route=nil;prior.routeDistance=nil;prior.marchTargets=nil;prior.chokeCells=nil end
   if #remaining>0 and prior.state=='marching'then prior.needsRelayout=true end
   if prior.slots then for id in pairs(prior.slots)do if not w.units[id]or w.units[id].squadId~=prior.id then prior.slots[id]=nil end end end
   if prior.marchTargets then for id in pairs(prior.marchTargets)do if not w.units[id]or w.units[id].squadId~=prior.id then prior.marchTargets[id]=nil end end end
  end
 end
 if width then g.manualFormation=true end
 g.leaderId=g.unitIds[1];g.class=class;g.width=math.max(1,math.min(#selected,math.floor(width or g.width)));g.facing=face or g.facing
 return g
end
function F.Slots(w,g,x,y,selected)
 local members=selected or F.Members(w,g);local v=vectors[g.facing]or vectors.S;local used,slots={},{}
 if #members==0 or not N.FindShared(w,members[1],{x=x,y=y},false)then return nil,'队伍锚点不可达'end
 local leader=members[1];local anchor={x=x,y=y};local anchorComponent
 for i,u in ipairs(members)do
  local joined=u==leader or direct(w,u,leader)~=nil
  local sourceComponent=not joined and component(w,u.x,u.y)
  local row=math.floor((i-1)/g.width);local col=(i-1)%g.width
  -- Flag bearer occupies front centre; other columns alternate right / left.
  local side=col==0 and 0 or math.ceil(col/2)*(col%2==1 and 1 or-1)
  local tx,ty=x-v[2]*side-v[1]*row,y+v[1]*side-v[2]*row
  local best
  for radius=0,math.min(12,math.max(w.width,w.height))do
   for dy=-radius,radius do for dx=-radius,radius do if math.max(math.abs(dx),math.abs(dy))==radius then
    local px,py=tx+dx,ty+dy;local key=px..','..py
    if not best and not used[key]and N.Passable(w,px,py,false)then
     local reachable=joined and direct(w,anchor,{x=px,y=py})~=nil
     if not reachable then
      anchorComponent=anchorComponent or component(w,x,y)
      local candidateComponent=component(w,px,py)
      reachable=sourceComponent and candidateComponent==sourceComponent
       or joined and candidateComponent==anchorComponent
       or not joined and not sourceComponent and N.FindShared(w,u,{x=px,y=py},false)~=nil
     end
     if reachable then best={x=px,y=py};used[key]=true end
    end
   end end end
   if best then break end
  end
  if not best then return nil,'队列没有足够可达位置'end
  slots[u.id]=best
 end
 return slots
end
local function targetAt(w,g,members)
 local route=g.route or{};local anchor=route[g.routeIndex]
 g.marchPlanVersion=4
 if not anchor or g.routeIndex>=#route then g.marchTargets=nil;return end
 local prev=route[math.max(1,g.routeIndex-1)] or anchor
 local dx,dy=anchor.x-prev.x,anchor.y-prev.y
 local sideX,sideY=-dy,dx
 local pinched=g.chokeCells and g.chokeCells[cell(anchor.x,anchor.y)] or false
 local used={};local targets={};local narrow=pinched;local passedRoute={}
 for i=1,g.routeIndex-1 do local p=route[i];passedRoute[p.x..','..p.y]=true end
 for i,u in ipairs(members)do
  -- Only the front rank takes intermediate orders. Rear ranks keep their
  -- terminal routes and follow the bounded progress of the front rank.
  -- At a choke bend an inner wing slot can park across the outer wing's
  -- approach. Stage only the flag bearer here so the column keeps moving.
  if i<=g.width and (i==1 or not pinched) then
   local col=i-1;local side=col==0 and 0 or math.ceil(col/2)*(col%2==1 and 1 or-1)
   local tx,ty=anchor.x+sideX*side,anchor.y+sideY*side
   local pick
   local key=tx..','..ty
   if N.Passable(w,tx,ty,false)and not used[key]and(i==1 or not passedRoute[key])then pick={x=tx,y=ty}end
   if not pick then
    narrow=true
    -- A front member staged on a preceding route cell blocks the flag bearer
    -- from reaching the waypoint which would release that very member.
    -- Use its real terminal path, just like the rear ranks, until the next
    -- waypoint has room. Keep ordinary physical collision and choke yielding.
   end
   if pick then used[pick.x..','..pick.y]=true;targets[u.id]={x=pick.x,y=pick.y}end
  end
 end
 for j=math.max(1,g.routeIndex-8),math.min(#route,g.routeIndex+8)do
  local p=route[j]
  if not N.Passable(w,p.x+sideX,p.y+sideY,false)or not N.Passable(w,p.x-sideX,p.y-sideY,false)then narrow=true;break end
 end
 g.marchTargets=targets
 g.narrow=narrow
 progressCache[w]=nil
end
local function markChoke(w,g)
 local route=g.route or{};local chokepoints={};local first
 for i=2,#route do local a,b=route[i-1],route[i]
  local dx,dy=b.x-a.x,b.y-a.y
  if not N.Passable(w,b.x-dy,b.y+dx,false)or not N.Passable(w,b.x+dy,b.y-dx,false)then
   first=first or i
   for j=math.max(1,i-4),math.min(#route,i+4)do local p=route[j];chokepoints[cell(p.x,p.y)]=true end
   chokepoints[cell(b.x-dy,b.y+dx)]=true;chokepoints[cell(b.x+dy,b.y-dx)]=true
  end
 end
 g.chokeCells=next(chokepoints)and chokepoints or nil
 g.chokeStart=first
end
function F.Order(w,g,x,y,preparedSlots,kind)
 kind=kind or'move';if kind~='move'and kind~='attackMove'then return false,'无效行军命令'end
 local slots,reason=preparedSlots;if not slots then slots,reason=F.Slots(w,g,x,y)end;if not slots then return false,reason end
 local members=F.Members(w,g,true);if #members==0 then return false,'队伍已无成员'end
 local route=N.FindShared(w,members[1],{x=x,y=y},false)
 if not route then return false,'队伍锚点不可达'end
 g.x,g.y,g.slots,g.state=x,y,slots,'marching';g.navigationRevision=w.navigationRevision or 0;g.order={kind=kind,x=x,y=y};g.stance=g.stance or'aggressive'
 g.route={};for i,p in ipairs(route)do g.route[i]={x=p.x,y=p.y}end
 g.routeDistance={};local previous=members[1];local accumulated=0
 for i,p in ipairs(g.route)do accumulated=accumulated+N.LengthDiag(previous,p);g.routeDistance[i]=accumulated;previous=p end
 markChoke(w,g)
 g.routeIndex=math.min(8,#g.route);targetAt(w,g,members)
 for i,u in ipairs(members)do local p=slots[u.id];u.combatOrder={kind=kind,x=p.x,y=p.y,squadId=g.id,startDistance=math.max(1,N.LengthDiag(u,p)),travel=0,lastX=u.x,lastY=u.y,row=math.floor((i-1)/g.width)};u.path=nil;u.formationWait=0 end
 progressCache[w]=nil
 return true
end
-- Keep rank progress close in travelled distance; detours do not reverse the
-- apparent progress as endpoint-distance estimates would.
function F.ShouldWait(w,u,order)
 if not order.squadId then return false end
 local g=w.squads and w.squads[order.squadId];if not g or g.state~='marching'then return false end
 if g.narrow or g.chokeCells or order.formationOffset==nil or order.yieldPoint then return false end
 local cache=progressCache[w];if not cache or cache.tick~=w.tick then cache={tick=w.tick,groups={}};progressCache[w]=cache end
 local slow=cache.groups[g.id]
 if slow==nil then
  slow=math.huge
  for _,id in ipairs(g.unitIds)do local member=w.units[id];local o=member and member.alive and member.combatOrder
   local p=g.marchTargets and g.marchTargets[id] or o
   local staged=p and member and math.abs(member.x-p.x)<.001 and math.abs(member.y-p.y)<.001
   if o and o.squadId==g.id and(o.kind=='move'or o.kind=='attackMove')and o.formationOffset~=nil and not o.yieldPoint and (member.formationWait or 0)<12 and not staged then slow=math.min(slow,(o.travel or 0)+(o.formationOffset or 0)+(o.row or 0))end
  end
  cache.groups[g.id]=slow
 end
 return slow<math.huge and(order.travel or 0)+(order.formationOffset or 0)+(order.row or 0)>slow+1.5
end
direct=function(w,from,to)
 local x,y=round(from.x),round(from.y);local tx,ty=round(to.x),round(to.y)
 local path={};local limit=math.max(math.abs(tx-x),math.abs(ty-y))+1
 for _=1,limit do
  if x==tx and y==ty then return path end
  local dx=tx>x and 1 or tx<x and-1 or 0
  local dy=ty>y and 1 or ty<y and-1 or 0
  local nx,ny
  if dx~=0 and dy~=0 and N.Passable(w,x+dx,y+dy,false)
   and N.Passable(w,x+dx,y,false)and N.Passable(w,x,y+dy,false)then nx,ny=x+dx,y+dy
  elseif dx~=0 and N.Passable(w,x+dx,y,false)then nx,ny=x+dx,y
  elseif dy~=0 and N.Passable(w,x,y+dy,false)then nx,ny=x,y+dy
  else return nil end
  path[#path+1]={x=nx,y=ny};x,y=nx,ny
 end
 return nil
end
local function sharedPath(w,u,g,to,limit)
 local route=g.route;if not route or #route==0 then return nil end
 limit=math.min(limit or #route,#route)
 -- At the destination, use a clear direct approach to the member's own slot.
 -- Rejoining the shared anchor first can send rear members through a leader
 -- who is already standing at that anchor, blocking the final deployment.
 if g.routeIndex>=#route and limit==#route then
  local path=direct(w,u,to)
  if path then return path,g.routeDistance and g.routeDistance[#route]or 0 end
 end
 ---@type {index: integer, distance: number}[]
 local candidates={}
 for i=1,limit do
  local p=route[i];local distance=N.LengthDiag(u,p)
  local at=#candidates+1
  while at>1 and candidates[at-1].distance>distance do at=at-1 end
  if at<=8 then
   table.insert(candidates,at,{index=i,distance=distance})
   if #candidates>8 then candidates[9]=nil end
  end
 end
 for _,candidate in ipairs(candidates)do
  local join=candidate.index
  local path=direct(w,u,route[join])
  if path then
   local endPoint=route[limit]
   local tail=direct(w,endPoint,to)
   if tail then
    for i=join+1,limit do path[#path+1]={x=route[i].x,y=route[i].y}end
    for _,p in ipairs(tail)do path[#path+1]=p end
    if #path==0 then path[1]={x=to.x,y=to.y}end
    return path,(g.routeDistance and g.routeDistance[join]or 0)-N.LengthDiag(u,route[join])
   end
  end
 end
 return nil
end
local function occupancy(w)
 local cached=occupancyCache[w]
 if cached and cached.tick==w.tick then return cached end
 cached={tick=w.tick,cells={}}
 for _,other in pairs(w.units)do if other.alive and F.Class(other)then
  local key=cell(other.x,other.y);local entries=cached.cells[key]
  if not entries then entries={};cached.cells[key]=entries end
  entries[other.id]=true
 end end
 occupancyCache[w]=cached;return cached
end
local function localCentres(w,u,target)
 local points,signature={},{}
 local minX,maxX=math.min(u.x,target.x)-6,math.max(u.x,target.x)+6
 local minY,maxY=math.min(u.y,target.y)-6,math.max(u.y,target.y)+6
 for _,other in pairs(w.units)do
  if other.id~=u.id and other.alive and F.Class(other)and not other.inBuildingId and not other.inDoorway
   and other.x>=minX and other.x<=maxX and other.y>=minY and other.y<=maxY then
   points[#points+1]={x=other.x,y=other.y}
   signature[#signature+1]=other.id..'@'..math.floor(other.x*50+.5)..','..math.floor(other.y*50+.5)
  end
 end
 table.sort(signature)
 return points,table.concat(signature,';')
end
local function betweenPath(w,u,target,centres)
 local path=N.FindBetweenUnits(w,u,target,centres)
 if path then return path end
 -- A rear rank may still be far from its committed slot. Bypass only a
 -- bounded nearby part of the real route, then retain the untouched tail.
 local route=N.FindShared(w,u,target,false)
 if not route then return nil end
 local tried={}
 for _,wanted in ipairs({16,12,8})do
  local index=math.min(wanted,#route-1);local point=route[index]
  if point and not tried[index]and N.LengthDiag(u,point)>=2 then
   tried[index]=true
   path=N.FindBetweenUnits(w,u,point,centres)
   if path then
    for i=index+1,#route do path[#path+1]={x=route[i].x,y=route[i].y}end
    return path
   end
  end
 end
 return nil
end
local function assignAround(w,u,target,blocked,centres)
 local path=N.FindAround(w,u,target,blocked,true)
 if path and N.AssignPath(w,u,target,path,false)then
  u.pathPrecision=.5;u.formationWait=0;return true
 end
 path=betweenPath(w,u,target,centres)
 if path and N.AssignPath(w,u,target,path,false,true)then u.formationWait=0;return true end
 return false
end
local function bodyBlocked(w,u,occupied)
 local budget=math.max(N.EffectiveSpeed(u.type,false,w),N.EffectiveSpeed(u.type,true,w)*math.sqrt(2))*N.stoneRoadMultiplier
 local ax,ay=u.x,u.y
 for _,point in ipairs(u.path or{})do
  local dx,dy=point.x-ax,point.y-ay;local length=math.sqrt(dx*dx+dy*dy)
  if length>1e-9 then
   local travel=math.min(length,budget);local bx,by=ax+dx/length*travel,ay+dy/length*travel
   local vx,vy=bx-ax,by-ay;local length2=vx*vx+vy*vy
   for x=math.floor(math.min(ax,bx))-1,math.ceil(math.max(ax,bx))+1 do
    for y=math.floor(math.min(ay,by))-1,math.ceil(math.max(ay,by))+1 do
     for id in pairs(occupied.cells[cell(x,y)]or emptyResidents)do local other=w.units[id]
      if id~=u.id and other and other.alive and not other.inBuildingId and not other.inDoorway then
       local t=math.max(0,math.min(1,((other.x-ax)*vx+(other.y-ay)*vy)/length2))
       local rx,ry=ax+vx*t-other.x,ay+vy*t-other.y
       local start2=(ax-other.x)^2+(ay-other.y)^2;local end2=(bx-other.x)^2+(by-other.y)^2
       if rx*rx+ry*ry<.16-1e-8 and(rx*rx+ry*ry<start2-1e-8 or end2<=start2+1e-8)then return true end
      end
     end
    end
   end
   budget=budget-travel;ax,ay=bx,by
   if budget<1e-8 then break end
  end
 end
 return false
end
local function settleAround(w,u,g,target,before,occupied)
 if g.state~='marching' or not g.route or g.routeIndex<#g.route or g.marchTargets or not g.slots
    or u.pathPrecision and(u.formationWait or 0)<12
    or (u.formationWait or 0)%12~=0 then return end
 local nextPoint=u.path and u.path[1]
 if not nextPoint then return end
 local ahead=cell(nextPoint.x,nextPoint.y)
 if ahead==before or not g.chokeCells[ahead] or not occupied.cells[ahead] then return end
 local parked,cells={},{}
 for _,id in ipairs(g.unitIds) do
  local member,slot=w.units[id],g.slots[id]
  if id~=u.id and member and member.alive and member.squadId==g.id and slot
     and math.abs(member.x-slot.x)<.001 and math.abs(member.y-slot.y)<.001 then
   local key=cell(slot.x,slot.y)
   parked[key]=true
   cells[#cells+1]=key
  end
 end
 if not parked[ahead] then return end
 table.sort(cells)
 local centres,positions=localCentres(w,u,target)
 local attempt=before..'>'..cell(target.x,target.y)..':'..N.RouteRevision(w)..':'..table.concat(cells,';')..':'..positions
 if blockedTails[u]==attempt then return end
 -- A shared march route can still lead through a teammate's final slot.
 -- Keep that soldier in place and find a passable tail to our own slot.
 if assignAround(w,u,target,parked,centres) then
  blockedTails[u]=nil
 else
  blockedTails[u]=attempt
 end
end
local function crossAround(w,u,g,target,before,ahead,occupied,residents)
 if (u.formationWait or 0)<12 or u.formationWait%12~=0 then return end
 local reciprocal=false
 for id in pairs(residents)do
  local other=w.units[id]
  local nextPoint=other and other.path and other.path[1]
  if id~=u.id and other and other.alive and other.squadId==g.id and nextPoint
   and cell(nextPoint.x,nextPoint.y)==before then reciprocal=true;break end
 end
 if not reciprocal then return end
 local blocked,cells={},{}
 for key,entries in pairs(occupied.cells)do if key~=before then
  for id in pairs(entries)do local other=w.units[id]
   if id~=u.id and other and other.alive and (other.team or 'player')==(u.team or 'player')then
    blocked[key]=true;cells[#cells+1]=key;break
   end
  end
 end end
 if not blocked[ahead]then return end
 table.sort(cells)
 local centres,positions=localCentres(w,u,target)
 local attempt=before..'>'..cell(target.x,target.y)..':'..N.RouteRevision(w)..':'..table.concat(cells,';')..':'..positions
 if blockedCrossings[u]==attempt then return end
 -- Two approaching members cannot both wait for the other's occupied cell.
 -- Find a real route around the current friendly centres; keep every final
 -- slot, the normal movement budget, and terrain corner restrictions intact.
 if assignAround(w,u,target,blocked,centres)then blockedCrossings[u]=nil
 else blockedCrossings[u]=attempt end
end
local function close(a,b)
 return (a.x-b.x)^2+(a.y-b.y)^2<.16-1e-8
end
local function yieldReciprocal(w,u,g,target,centres)
 if not g or g.marchTargets then return end
 for _,id in ipairs(g.unitIds)do
  local other=w.units[id]
  local order=other and other.combatOrder
  if id>u.id and other and other.alive and other.squadId==g.id and not other.inBuildingId and not other.inDoorway
     and order and (other.formationWait or 0)>=12 and
     order.squadId==g.id and (order.kind=='move'or order.kind=='attackMove') and not order.yieldPoint
     and close(target,other) and close(order,u) then
   -- Both final positions are physically held by the opposite traveller.
   -- Only the lower ID yields; a side step releases the original slot.
   local x,y=round(u.x*2)*.5,round(u.y*2)*.5
   local horizontal=math.abs(target.x-u.x)>=math.abs(target.y-u.y)
   for _,side in ipairs({.5,-.5,1,-1})do
    local point={x=x+(horizontal and 0 or side),y=y+(horizontal and side or 0)}
    if not close(point,order) and not close(point,target)then
     local path=N.FindBetweenUnits(w,u,point,centres)
     if path and N.AssignPath(w,u,point,path,false,true)then
      point.blocker=id;return point
     end
    end
   end
   return
  end
 end
end
function F.Walk(w,u,order)
 local g=order.squadId and w.squads and w.squads[order.squadId]
 local p=g and g.state=='marching'and g.marchTargets and g.marchTargets[u.id]
 if not p then p={x=order.x,y=order.y}end
 local yielding=order.yieldPoint
 if yielding then
  local blocker=w.units[yielding.blocker]
  local arrived=math.abs(u.x-yielding.x)<.00001 and math.abs(u.y-yielding.y)<.00001
  if not arrived or blocker and blocker.alive and not blocker.inBuildingId and not blocker.inDoorway
     and close(p,blocker)then p=yielding
  else order.yieldPoint=nil end
 end
 if g and g.state=='marching'and g.route and(math.abs(u.x-p.x)>.00001 or math.abs(u.y-p.y)>.00001)then
  local token=p.x..','..p.y..'false:'..N.RouteRevision(w)
  if u._pathTarget~=token or not u.path or #u.path==0 then
   local prepared,offset=sharedPath(w,u,g,p,g.marchTargets and g.marchTargets[u.id]and g.routeIndex or #g.route)
   if prepared and N.AssignPath(w,u,p,prepared,false)and order.formationOffset==nil then order.formationOffset=offset end
  end
 end
 local occupied=g and occupancy(w);local before=occupied and cell(u.x,u.y)
 if occupied and g.chokeCells then settleAround(w,u,g,p,before,occupied) end
 if occupied and bodyBlocked(w,u,occupied)then
  u.formationWait=(u.formationWait or 0)+1
  if u.formationWait>=12 and u.formationWait%12==0 then
   local centres,positions=localCentres(w,u,p)
   local attempt='body:'..cell(u.x,u.y)..'>'..cell(p.x,p.y)..':'..N.RouteRevision(w)..':'..positions
   if blockedCrossings[u]~=attempt then
    local path=betweenPath(w,u,p,centres)
    if path and N.AssignPath(w,u,p,path,false,true)then
     blockedCrossings[u]=nil;u.formationWait=0
    elseif not order.yieldPoint then
     order.yieldPoint=yieldReciprocal(w,u,g,p,centres)
     if order.yieldPoint then blockedCrossings[u]=nil;u.formationWait=0
     else blockedCrossings[u]=attempt end
    else blockedCrossings[u]=attempt end
   end
  end
  u.action='idle';u.state='regrouping';return false
 end
 local nextPoint=occupied and g.chokeCells and not u.pathPrecision and u.path and u.path[1]
 if nextPoint then
  local ahead=cell(nextPoint.x,nextPoint.y)
  if ahead~=before and(g.routeIndex and g.chokeStart and g.routeIndex>=g.chokeStart-12 and g.routeIndex<#g.route or g.chokeCells[ahead])then
   local residents=occupied.cells[ahead]
   if residents then
    local same,others=0,0
    for id in pairs(residents)do if id~=u.id then
     others=others+1
     if w.units[id]and w.units[id].squadId==g.id then same=same+1 end
    end end
    if others>0 then
     u.formationWait=(u.formationWait or 0)+1
     -- Different squads may need to pass in opposite directions. Yield first,
     -- then permit one bounded push-through instead of freezing both columns.
     local sourceCount=0;for _ in pairs(occupied.cells[before]or{})do sourceCount=sourceCount+1 end
     local easing=not g.chokeCells[ahead]and same>0 and(others<sourceCount or others<=2 and u.formationWait>=12+u.id%5)
     if not easing and(same>0 or others>1 or u.formationWait<8+u.id%5)then
      crossAround(w,u,g,p,before,ahead,occupied,residents)
      u.action='idle';u.state='regrouping';return false
     end
    end
   end
  end
 end
 local arrived=N.Walk(w,u,p,false)
 if u._movedTick==w.tick then u.formationWait=0 end
 local after=occupied and cell(u.x,u.y)
 if occupied and after~=before then
  local old=occupied.cells[before];if old then old[u.id]=nil;if not next(old)then occupied.cells[before]=nil end end
  local new=occupied.cells[after];if not new then new={};occupied.cells[after]=new end;new[u.id]=true
 end
 return arrived and(not g or not g.marchTargets)and math.abs(u.x-order.x)<.001 and math.abs(u.y-order.y)<.001
end
function F.Stop(w,g,hold)
 local members=F.Members(w,g,true);if #members==0 then return nil,'队伍已无成员'end
 local leader=members[1];g.x,g.y=round(leader.x),round(leader.y)
 g.order=nil;g.slots=nil;g.route=nil;g.routeDistance=nil;g.routeIndex=nil;g.marchTargets=nil;g.chokeCells=nil;g.chokeStart=nil;g.narrow=nil
 g.state=hold and'holding'or'ready';g.stance=hold and'hold'or'aggressive'
 for _,u in ipairs(members)do u.combatOrder=nil;u.path=nil;u.action='idle';u.state=hold and'holding'or'idle'end
 progressCache[w]=nil
 return true
end
-- Default split takes the rear of the ordered member list, preserving the
-- current flag bearer. Explicit IDs permit the command layer to split a
-- selected proper subset. Validation is complete before world mutation.
function F.Split(w,g,idsOrCount)
 local members=F.Members(w,g,true)
 if #members<2 then return nil,'队伍人数不足'end
 local moving={}
 if type(idsOrCount)=='number'then
  if idsOrCount%1~=0 or idsOrCount<1 or idsOrCount>=#members then return nil,'拆队人数无效'end
  for i=#members-idsOrCount+1,#members do moving[members[i].id]=true end
 elseif type(idsOrCount)=='table'then
  if #idsOrCount==0 or #idsOrCount>=#members then return nil,'拆队人数无效'end
  local owned={};for _,u in ipairs(members)do owned[u.id]=true end
  for _,id in ipairs(idsOrCount)do if not owned[id]or moving[id]then return nil,'拆队成员无效'end;moving[id]=true end
 else return nil,'拆队成员无效'end
 local keep,split={},{}
 for _,u in ipairs(members)do if moving[u.id]then split[#split+1]=u else keep[#keep+1]=u end end
 local compatible,class=F.Compatible(split);if not compatible then return nil,class end
 local id=allocateSquadId(w)
 local fresh={id=id,unitIds={},width=math.min(g.width or 1,#split),facing=g.facing,class=class,manualFormation=g.manualFormation,stance='aggressive',state='ready'}
 w.squads[fresh.id]=fresh
 g.unitIds={};for _,u in ipairs(keep)do g.unitIds[#g.unitIds+1]=u.id end
 for _,u in ipairs(split)do u.squadId=fresh.id;fresh.unitIds[#fresh.unitIds+1]=u.id end
 g.leaderId=g.unitIds[1];fresh.leaderId=fresh.unitIds[1];g.width=math.min(g.width or 1,#keep)
 F.Stop(w,g,false);F.Stop(w,fresh,false)
 return fresh
end
-- Linking repeats the destination group's order, as KaM OrderLinkTo does.
-- Validate the enlarged formation before changing any squad membership.
function F.JoinSlots(w,g,members,width)
 local leader=members[1]
 local x,y=g.x,g.y
 if not g.order or(g.order.kind~='move'and g.order.kind~='attackMove')then x,y=round(leader.x),round(leader.y)end
 local preview={width=width or g.width or 1,facing=g.facing}
 for _,u in ipairs(members)do if not F.Reachable(w,u,x,y)then return nil,'新兵无法到达目标队伍'end end
 return F.Slots(w,preview,x,y,members)
end
function F.Join(w,g,incoming,slots,width)
 local Codec=require('platform.Codec')
 local oldOrder=g.order and Codec.Clone(g.order)
 local oldStance=g.stance
 local leader=F.Members(w,g,true)[1]
 g.leaderId=leader.id
 local leaderOrder=leader and leader.combatOrder and Codec.Clone(leader.combatOrder)
 for _,u in ipairs(incoming)do u.squadId=g.id;g.unitIds[#g.unitIds+1]=u.id;u.path=nil;u.formationWait=0 end
 g.width=width or g.width;g.class=F.Class(leader)
 if oldOrder and(oldOrder.kind=='attack'or oldOrder.kind=='attackBuilding')then
  for _,u in ipairs(incoming)do
   u.combatOrder=leaderOrder and leaderOrder.kind==oldOrder.kind and Codec.Clone(leaderOrder)or Codec.Clone(oldOrder)
   u.combatOrder.squadId=g.id;u.combatOrder.originX=u.x;u.combatOrder.originY=u.y
  end
 else
  local x,y=g.x,g.y
  if not oldOrder or(oldOrder.kind~='move'and oldOrder.kind~='attackMove')then x,y=round(leader.x),round(leader.y)end
  F.Order(w,g,x,y,slots,oldOrder and oldOrder.kind=='attackMove'and'attackMove'or'move')
  if oldOrder and oldOrder.halt then g.order.halt=true end
 end
 g.stance=oldStance or'aggressive';progressCache[w]=nil;occupancyCache[w]=nil
 return g
end
function F.Merge(w,source,target)
 if not source or not target or source.id==target.id then return nil,'不能并入自身队伍'end
 local from,to=F.Members(w,source,true),F.Members(w,target,true)
 if #from==0 or #to==0 then return nil,'队伍已无成员'end
 local combined={};for _,u in ipairs(to)do combined[#combined+1]=u end;for _,u in ipairs(from)do combined[#combined+1]=u end
 local okay,reason=F.Compatible(combined);if not okay then return nil,reason end
 local slots,slotReason=F.JoinSlots(w,target,combined);if not slots then return nil,slotReason end
 F.Join(w,target,from,slots)
 source.unitIds={};source.leaderId=nil;source.state='empty';source.order=nil;source.slots=nil
 source.route=nil;source.routeDistance=nil;source.marchTargets=nil;source.chokeCells=nil
 return target
end
-- KaM searches a five-tile square for the closest warrior of the same class.
-- The pending marker is set only by real training; old saves stay unchanged.
function F.WarriorTrained(w,u)
 if not u.alive or not F.Class(u)or u.squadId then return end
 local candidates={}
 for _,other in pairs(w.units)do
  if other~=u and other.alive and not other.inBuildingId and(other.team or'player')==(u.team or'player')
   and F.Class(other)==F.Class(u)and other.squadId and w.squads and w.squads[other.squadId]
   and math.abs(other.x-u.x)<=5 and math.abs(other.y-u.y)<=5 then
   candidates[#candidates+1]={unit=other,distance=(other.x-u.x)^2+(other.y-u.y)^2}
  end
 end
 table.sort(candidates,function(a,b)return a.distance<b.distance or a.distance==b.distance and a.unit.id<b.unit.id end)
 local seen={}
 for _,candidate in ipairs(candidates)do local g=w.squads[candidate.unit.squadId]
  if not seen[g.id]then
   seen[g.id]=true;local members=F.Members(w,g,true);local safe=F.Compatible(members)
   for _,member in ipairs(members)do
    if(member.team or'player')~=(u.team or'player')or F.Class(member)~=F.Class(u)or F.Class(member)~='ranged'and member.action=='attack'and member.state=='fighting'then safe=false;break end
   end
   if safe then
    members[#members+1]=u
    local width=g.manualFormation and g.width or math.ceil(math.sqrt(#members))
    local slots=F.JoinSlots(w,g,members,width)
    if slots then return F.Join(w,g,{u},slots,width)end
   end
  end
 end
 return F.Group(w,{u})
end
-- Old saves may contain mixed classes because the first prototype allowed
-- them. Restore stays byte-exact; the first simulation update partitions only
-- legacy class-less squads. Soldiers retain their combat/movement state and
-- committed per-member destinations, so an edge-of-map rank is never silently
-- given an unreachable replacement slot.
local function normalizeLegacy(w)
 local legacy={};local highest=w.nextSquadId or 0
 for id,g in pairs(w.squads or{})do
  if type(id)=='number'and id>highest then highest=id end
  if g.class==nil and not g.legacyNormalized then legacy[#legacy+1]=g end
 end
 if #legacy==0 then return end
 table.sort(legacy,function(a,b)return a.id<b.id end)
 local Codec=require('platform.Codec')
 for _,g in ipairs(legacy)do
  local members=F.Members(w,g,true)
  if #members==0 then
   g.unitIds={};g.leaderId=nil;g.state='empty';g.order=nil;g.slots=nil;g.marchTargets=nil;g.legacyNormalized=true
  else
   local byClass,classesInOrder={},{}
   for _,u in ipairs(members)do local class=F.Class(u)
    if class then
     if not byClass[class]then byClass[class]={};classesInOrder[#classesInOrder+1]=class end
     byClass[class][#byClass[class]+1]=u
    end
   end
   if #classesInOrder==1 then
    g.unitIds={};for _,u in ipairs(members)do g.unitIds[#g.unitIds+1]=u.id end
    g.leaderId=g.unitIds[1];g.class=classesInOrder[1]
   elseif #classesInOrder>1 then
    local original=Codec.Clone(g)
    for index,class in ipairs(classesInOrder)do
     local squad
     if index==1 then squad=g
     else highest=highest+1;squad=Codec.Clone(original);squad.id=highest;w.squads[highest]=squad end
     local inClass=byClass[class];squad.class=class;squad.unitIds={};squad.width=math.max(1,math.min(original.width or 1,#inClass))
     squad.slots=original.slots and{}or nil;squad.marchTargets=original.marchTargets and{}or nil
     for _,u in ipairs(inClass)do
      squad.unitIds[#squad.unitIds+1]=u.id;u.squadId=squad.id
      if u.combatOrder and u.combatOrder.squadId==g.id then u.combatOrder.squadId=squad.id end
      if original.slots and original.slots[u.id]then squad.slots[u.id]=Codec.Clone(original.slots[u.id])
      elseif squad.state=='marching'and u.combatOrder and(u.combatOrder.kind=='move'or u.combatOrder.kind=='attackMove')then
       squad.slots=squad.slots or{};squad.slots[u.id]={x=u.combatOrder.x,y=u.combatOrder.y}
      end
      if original.marchTargets and original.marchTargets[u.id]then squad.marchTargets[u.id]=Codec.Clone(original.marchTargets[u.id])end
     end
     squad.leaderId=squad.unitIds[1]
     -- The old shared corridor belonged to the mixed leader. Existing unit
     -- paths still lead to their own slots; next explicit order builds a new
     -- class-specific corridor, with no forced regroup during migration.
     squad.route=nil;squad.routeDistance=nil;squad.routeIndex=nil;squad.marchTargets=nil
     squad.chokeCells=nil;squad.chokeStart=nil;squad.narrow=nil;squad.needsRelayout=nil
    end
   else
    -- Nonwarrior ghosts cannot remain assigned to a military squad.
    g.unitIds={};g.leaderId=nil;g.state='empty';g.order=nil;g.slots=nil;g.marchTargets=nil;g.legacyNormalized=true
   end
  end
 end
 w.nextSquadId=highest
 progressCache[w]=nil;occupancyCache[w]=nil
end
local function occupiedTerminalWaypoint(w,g,leader,p,members)
 -- A rear rank can already occupy its final slot on the flag bearer's last
 -- staging segment. Requiring arrival at that occupied staging point would
 -- lock the whole squad even when its real final slots remain reachable.
 if #g.route-g.routeIndex>8 or (leader.formationWait or 0)<12
    or leader.formationWait%12~=0 then return false end
 local final=g.slots and g.slots[leader.id]
 if not final then return false end
 for _,other in ipairs(members)do local slot=g.slots[other.id]
  if other~=leader and slot and not other.inBuildingId and not other.inDoorway
     and close(p,other) and math.abs(other.x-slot.x)<.001 and math.abs(other.y-slot.y)<.001 then
   local centres,positions=localCentres(w,leader,final)
   local attempt='terminal:'..g.id..':'..g.routeIndex..':'..p.x..','..p.y..'>'..final.x..','..final.y..':'..N.RouteRevision(w)..':'..positions
   if blockedTails[leader]==attempt then return false end
   if N.FindBetweenUnits(w,leader,final,centres)then blockedTails[leader]=nil;return true end
   blockedTails[leader]=attempt;return false
  end
 end
 return false
end
function F.Update(w)
 normalizeLegacy(w)
 local trained={};for _,u in pairs(w.units)do if u.pendingMilitaryGroup and not u.inBuildingId and not u.task and not u.hungerTask then trained[#trained+1]=u end end
 table.sort(trained,function(a,b)return a.id<b.id end)
 for _,u in ipairs(trained)do u.pendingMilitaryGroup=nil;F.WarriorTrained(w,u)end
 local groups={};for _,g in pairs(w.squads or{})do groups[#groups+1]=g end
 table.sort(groups,function(a,b)return a.id<b.id end)
 for _,g in ipairs(groups)do
  local before=#(g.unitIds or{});local members=F.Members(w,g)
  if #members==0 then g.state='empty';g.order=nil;g.slots=nil;g.route=nil;g.routeDistance=nil;g.marchTargets=nil;g.chokeCells=nil;g.chokeStart=nil
  elseif g.state=='marching'then
   for _,u in ipairs(members)do local o=u.combatOrder
    if o and(o.kind=='move'or o.kind=='attackMove')then
     local dx,dy=u.x-(o.lastX or u.x),u.y-(o.lastY or u.y)
     o.travel=(o.travel or 0)+math.sqrt(dx*dx+dy*dy);o.lastX,o.lastY=u.x,u.y
    end
   end
   if g.route and g.marchPlanVersion~=4 then
    targetAt(w,g,members)
    for _,u in ipairs(members)do u.path=nil;u._pathTarget=nil end
   end
   if g.route and g.marchTargets then
    local leader=members[1];local p=g.route[g.routeIndex]
    if p and not N.Passable(w,p.x,p.y,false)then
     local replacement=N.FindShared(w,leader,{x=g.x,y=g.y},false)
     if replacement then
      g.route={};for i,q in ipairs(replacement)do g.route[i]={x=q.x,y=q.y}end
      g.routeDistance={};local previous=leader;local accumulated=0
      for i,q in ipairs(g.route)do accumulated=accumulated+N.LengthDiag(previous,q);g.routeDistance[i]=accumulated;previous=q end
      markChoke(w,g)
      g.routeIndex=math.min(8,#g.route);targetAt(w,g,members)
     end
    elseif p and occupiedTerminalWaypoint(w,g,leader,p,members)then
     g.routeIndex=#g.route;targetAt(w,g,members)
     for _,u in ipairs(members)do u.path=nil;u._pathTarget=nil end
    elseif p and math.abs(leader.x-p.x)<.001 and math.abs(leader.y-p.y)<.001 then
     g.routeIndex=math.min(#g.route,g.routeIndex+8);targetAt(w,g,members)
    end
   end
   local needsSlots=g.needsRelayout or #members~=before
   for _,u in ipairs(members)do local p=g.slots and g.slots[u.id]
    if not p or not N.Passable(w,p.x,p.y,false)then needsSlots=true;break end
   end
   local relayoutFailed=false
   if needsSlots then
    local slots=F.Slots(w,g,g.x,g.y,members)
    if slots then
     g.slots=slots;g.needsRelayout=nil;targetAt(w,g,members)
     for i,u in ipairs(members)do local o=u.combatOrder;local p=slots[u.id]
      if not o or o.kind=='move'or o.kind=='attackMove'then
       u.combatOrder={kind=g.order and g.order.kind or'move',x=p.x,y=p.y,squadId=g.id,startDistance=math.max(1,N.LengthDiag(u,p)),travel=o and o.travel or 0,lastX=u.x,lastY=u.y,formationOffset=o and o.formationOffset,row=math.floor((i-1)/g.width)};u.path=nil
      end
     end
    else
     relayoutFailed=true
     for _,u in ipairs(members)do u.waitReason='队列位置被阻挡，等待通路'end
    end
   end
   local done=not relayoutFailed and g.marchTargets==nil and g.slots~=nil
   for _,u in ipairs(members)do local p=g.slots and g.slots[u.id];local o=u.combatOrder
    if not p or not N.Passable(w,p.x,p.y,false)or math.abs(u.x-p.x)>.001 or math.abs(u.y-p.y)>.001 or o and o.kind=='attack'then done=false;break end
   end
   if done then
    g.state='ready';g.order=nil;g.route=nil
    for _,u in ipairs(members)do local o=u.combatOrder
     if o and(o.kind=='move'or o.kind=='attackMove')and o.squadId==g.id then u.combatOrder=nil;u.direction=g.facing;u.action='idle';u.state='idle'end
    end
   end
  end
 end
end
return F
