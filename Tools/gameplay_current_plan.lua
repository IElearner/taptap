-- SPDX-License-Identifier: AGPL-3.0-only
-- Public-command player policy. Never writes authority stock/people/time/rules.
return function(Town,settings)
 local E=dofile('tests/mode-difficulty-v1/Evidence.lua')
 local Roads=dofile('tests/conquest-normal-v5/Roads.lua')
 local Nav=require('sim.Navigation');local Cmd=require('sim.Commands');local Flow=require('scheme1.NativeFlow')
 local Sight=require('sim.Exploration');local D=require('data.Definitions');local Geometry=require('scheme1.NativeGeometry')
 local log=assert(io.open(settings.caseDir..'/strategy-changes.jsonl','wb'))
 local function record(value)E.line(log,value);log:flush()end
 record({version=4,reason='v1 bank plot trap; v2 wet groundwork; v3 same-batch field/road collision and distant farm commute. Reserve road/house space before crops, keep workplaces within a real short inn path, repair disconnected roads and cancel dangerous home-return workplaces through public demolition.',onlyPublicCommands=true})
 local base=Town.Orders;local badSites={}
 local Game=require('sim.Game')
 local function siteKey(c)return c.houseType..':'..c.x..','..c.y end
 local function safeBuilding(w,c)
  if badSites[siteKey(c)]then return false end
  if require('data.DepositSites')[c.houseType]then return true end
  local cells=Geometry.Cells(w,{type=c.houseType,x=c.x,y=c.y})
  local occupied={}
  for _,p in ipairs(cells)do
   if not Nav.Passable(w,p.x,p.y,false)or w.terrain[p.x..','..p.y]=='sand'or w.terrain[p.x..','..p.y]=='water'then return false end
   occupied[p.x..','..p.y]=true
  end
  for _,u in pairs(w.units)do if u.alive and not u.inBuildingId and not u.inDoorway and occupied[math.floor(u.x+.5)..','..math.floor(u.y+.5)]then return false end end
  if c.houseType~='htInn'and c.houseType~='htStore'and w.tick>20000 then
   local entry=Nav.Entrance(w,{type=c.houseType,x=c.x,y=c.y});local reachable=false
   for _,inn in pairs(w.buildings)do if inn.type=='htInn'and inn.state=='complete'and inn.enabled~=false then
    local food=false;for _,ware in ipairs(D.chinese.foodWares)do if(inn.inventory[ware]or 0)>(inn.reservedOut[ware]or 0)then food=true end end
    if food and Nav.LengthDiag(entry,Nav.Entrance(w,inn))<=24 then
     local path=Nav.FindShared(w,entry,Nav.Entrance(w,inn),false)
     if path and #path<=40 then reachable=true;break end
    end
   end end
   if not reachable then return false end
  end
  return true
 end
 local function relocate(w,c)
  local positions={};for dy=-14,14 do for dx=-14,14 do positions[#positions+1]={x=c.x+dx,y=c.y+dy,dist=math.abs(dx)+math.abs(dy)}end end
  table.sort(positions,function(a,b)return a.dist==b.dist and(a.y==b.y and a.x<b.x or a.y<b.y)or a.dist<b.dist end)
  local origin=Nav.Entrance(w,w.buildings[w.campaign.startStoreId]);local sites=Flow.VisualSites(w)
  for _,p in ipairs(positions)do local candidate={kind='planBuilding',houseType=c.houseType,x=p.x,y=p.y}
   if safeBuilding(w,candidate)and Flow.CanPlanVisual(w,c.houseType,p.x,p.y,sites)then
    local state={};for k,v in pairs(w)do state[k]=v end;state.events={};local trial=Game.Snapshot(state);Geometry.Bind(trial)
    local ok,id=Game.Command(trial,candidate)
    if ok then Geometry.Bind(trial);local route=Roads.Route(trial,origin,Nav.Entrance(trial,trial.buildings[id]))
     if route then table.insert(route,1,candidate);record({tick=w.tick,change='relocate unsafe physical groundwork to dry empty public site',kind=c.houseType,from={c.x,c.y},to={p.x,p.y}});return route end
    end
   end
  end
 end
 local function safePlot(w,x,y)
  for dy=-1,1 do for dx=-1,1 do
   local terrain=w.terrain[(x+dx)..','..(y+dy)]
   if terrain=='water'or terrain=='sand'or terrain=='mountain'or terrain=='blocked'then return false end
  end end
  return Nav.Passable(w,x,y,false)
 end
 local function bankScout(w)
  local mines=0
  for _,b in pairs(w.buildings)do if b.type=='htGoldMine'and b.state~='destroyed'then mines=mines+1 end end
  if mines>0 or w.tick<10000 or w.tick%3500~=0 then return end
  local origin=Nav.Entrance(w,w.buildings[w.campaign.startStoreId]);local profile=require('data.DepositSites').htGoldMine
  local candidates={};local sites=Flow.VisualSites(w)
  for _,r in pairs(w.resources)do if r.kind=='gold'and(r.quantity or 0)>0 and not r.boundBuildingId then
   local x,y=r.x-profile.oreTile.x,r.y-profile.oreTile.y
   if Flow.CanPlanVisual(w,'htGoldMine',x,y,sites)then candidates[#candidates+1]={x=x,y=y}end
  end end
  table.sort(candidates,function(a,b)local ad=Nav.LengthDiag(a,origin);local bd=Nav.LengthDiag(b,origin);return ad==bd and(a.y==b.y and a.x<b.x or a.y<b.y)or ad<bd end)
  for _,p in ipairs(candidates)do
   local batch=Roads.Building(w,origin,'htGoldMine',p.x,p.y)
   if batch then record({tick=w.tick,change='plan real explored gold and connected roads',x=p.x,y=p.y});return batch end
  end
  local pending=0;for _,r in pairs(w.roads)do if r.state~='complete'then pending=pending+1 end end
  if pending>=6 then return end
  -- Walking builders discover the eastern frontier through normally completed road works.
  local goal={x=45,y=27};local q,seen={},{}
  for key,r in pairs(w.roads)do if r.state=='complete'and Nav.RoadConnected(w,origin,r)then q[#q+1]={x=r.x,y=r.y};seen[key]=true end end
  table.sort(q,function(a,b)return a.y==b.y and a.x<b.x or a.y<b.y end)
  local at,best=1,nil
  while q[at]do local p=q[at];at=at+1
   for _,d in ipairs({{1,0},{0,1},{0,-1},{-1,0}})do
    local x,y=p.x+d[1],p.y+d[2];local key=x..','..y
    if not seen[key]then seen[key]=true;local c={kind='planRoad',roadType='stone',x=x,y=y}
     if not w.roads[key]and Cmd.CanPlanTile(w,c)and Flow.CanPlanTileSpace(w,'planRoad',x,y)then
      local node={x=x,y=y,parent=p,command=c};q[#q+1]=node;local dist=math.abs(x-goal.x)+math.abs(y-goal.y)
      if not best or dist<best.dist then best={point=node,dist=dist}end
     end
    end
   end
  end
  local out={};local p=best and best.point
  while p and p.command do table.insert(out,1,p.command);p=p.parent end
  while #out>6 do table.remove(out)end
  if #out>0 then record({tick=w.tick,change='scout eastern frontier via legal connected road plans',commands=#out});return out end
 end
 function Town.Orders(w,state,food,locked)
  local raw=base(w,state,food,locked);local out,plots={},{}
  local blocked,alternative
  for _,c in ipairs(raw)do if c.kind=='planBuilding'and not safeBuilding(w,c)then blocked=true;alternative=relocate(w,c);break end end
  if blocked then local filtered={};for _,c in ipairs(raw)do if c.kind~='planBuilding'and c.kind~='planRoad'then filtered[#filtered+1]=c end end;raw=filtered
   for _,c in ipairs(alternative or{})do raw[#raw+1]=c end
  end
  local roadsReserved={}
  for _,c in ipairs(raw)do
   if c.kind=='planRoad'then roadsReserved[c.x..','..c.y]=true
   elseif c.kind=='planBuilding'then for _,p in ipairs(Geometry.Cells(w,{type=c.houseType,x=c.x,y=c.y}))do roadsReserved[p.x..','..p.y]=true end end
  end
  local cancel={}
  for _,u in pairs(w.units)do local t=u.task;local b=t and t.buildingId and w.buildings[t.buildingId]
   if u.alive and b and b.state=='complete'and t.kind=='economyReturn'and u.condition<500 and not cancel[b.id]then
    local home=Nav.Entrance(w,b);local route=Nav.FindShared(w,u,home,false)
    if route and #route>35 then
     cancel[b.id]=true;badSites[b.type..':'..b.x..','..b.y]=true
     out[#out+1]={kind='demolish',buildingId=b.id};record({tick=w.tick,change='publicly demolish distant workplace before home-return starvation; preserve all native cargo/cost consequences',buildingId=b.id,unitId=u.id,condition=u.condition,remainingPath=#route})
    end
   end
   if u.alive and t and t.kind=='construction'and b and b.state~='complete'and u.condition<720 and u.waitReason=='目的地不可通行'and not cancel[b.id]then
    cancel[b.id]=true;badSites[b.type..':'..b.x..','..b.y]=true
    out[#out+1]={kind='demolish',buildingId=b.id};record({tick=w.tick,change='cancel stuck unfinished site via public demolition',buildingId=b.id,unitId=u.id,condition=u.condition})
   end
  end
  -- Construction places its workers at the tile. Avoid fields whose flattening
  -- could consume a neighbouring shoreline dry-feet position.
  for _,c in ipairs(raw)do
   if c.kind~='planField'or safePlot(w,c.x,c.y)and not roadsReserved[c.x..','..c.y]then out[#out+1]=c;if c.kind=='planField'then plots[c.x..','..c.y]=true end
   else record({tick=w.tick,change='skip shoreline plot',x=c.x,y=c.y,buildingId=c.buildingId})end
  end
  local farms={};for _,b in pairs(w.buildings)do if(b.type=='htFarm'or b.type=='htVineyard')and b.state=='complete'then farms[#farms+1]=b end end
  table.sort(farms,function(a,b)return a.id<b.id end)
  local added=0
  for _,b in ipairs(farms)do
   local kind=b.type=='htFarm'and'corn'or'wine';local count=0;local target=b.type=='htFarm'and 14 or 10
   for _,f in pairs(w.fields)do if f.buildingId==b.id and f.kind==kind then count=count+1 end end
   for _,c in ipairs(out)do if c.kind=='planField'and c.buildingId==b.id then count=count+1 end end
   for dy=3,12 do for dx=-3,8 do if count<target and added<8 then
    local x,y=b.x+dx,b.y+dy;local key=x..','..y;local c={kind='planField',buildingId=b.id,fieldKind=kind,x=x,y=y}
    if not plots[key]and not roadsReserved[key]and safePlot(w,x,y)and Cmd.CanPlanTile(w,c)and Flow.CanPlanTileSpace(w,c.kind,x,y)then
     out[#out+1]=c;plots[key]=true;count=count+1;added=added+1
    end
   end end end
  end
  -- Road repairs are public plans on current topology, never direct road creation.
  if not locked and w.tick%3500==0 then
   local origin=Nav.Entrance(w,w.buildings[w.campaign.startStoreId]);local houses={}
   for _,b in pairs(w.buildings)do if b.state~='destroyed'and(b.team or'player')=='player'then houses[#houses+1]=b end end
   table.sort(houses,function(a,b)return a.id<b.id end)
   for _,b in ipairs(houses)do local entry=Nav.Entrance(w,b)
    if not Nav.RoadConnected(w,origin,entry)then local route=Roads.Route(w,origin,entry)
     if route and #route>0 then
      for _,c in ipairs(route)do out[#out+1]=c;roadsReserved[c.x..','..c.y]=true end
      record({tick=w.tick,change='repair disconnected supply route',buildingId=b.id,roads=#route});break
     end
    end
   end
  end
  if not locked then local scouting=bankScout(w);if scouting then for _,c in ipairs(scouting)do out[#out+1]=c end end end
  local final={};local roadKeys={}
  for _,c in ipairs(out)do if c.kind=='planRoad'then roadKeys[c.x..','..c.y]=true end end
  local population,serfs=0,0
  for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'then population=population+1;if u.type=='utSerf'then serfs=serfs+1 end end end
  for _,c in ipairs(out)do
   local holdSerf=c.kind=='queueUnit'and c.unitType=='utSerf'and serfs>=math.max(10,math.floor(population*.44))
   if not holdSerf and(c.kind~='planField'or not roadKeys[c.x..','..c.y])then final[#final+1]=c end
  end
  return final
 end
 return Town
end
