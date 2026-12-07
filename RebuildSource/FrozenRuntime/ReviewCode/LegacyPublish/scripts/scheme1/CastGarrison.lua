local C=require('reborn.Catalog')
local Book=require('reborn.StockBook')
local Space=require('reborn.Space')
local M={}
local function lane(w,reserved)
 local occupied=Space.Occupancy(w.spatial)
 for y=13,24 do
  for x=4,w.width-3 do
   local available=true
   for dx=0,2 do
    local key=Space.Key(x+dx,y)
    if reserved[key] or occupied[key] or w.roads[(x+dx)..','..y] or w.spatial.blocked[key] or (w.spatial.resourceBlocks or {})[key] then available=false end
   end
   if available then
    for dx=0,2 do reserved[Space.Key(x+dx,y)]=true end
    return {x=x,y=y},{x=x+2,y=y}
   end
  end
 end
 error('No clear patrol lane in the review district')
end
function M.Prepare(w,G,addUnit)
 if w.castReview then return end
 local barracks
 for _,b in pairs(w.buildings)do if b.type=='htBarracks'then barracks=b;break end end
 assert(barracks)
 local state={soldiers={},lanes={}}
 local reserved={}
 for _,role in ipairs(C.Keys(C.troops))do
  local home,other=lane(w,reserved)
  local account='b:'..barracks.id
  for ware,n in pairs(C.troops[role].equipment)do
   assert(Book.Introduce(w.book,account,ware,n,'全镇检阅驻军配给'))
  end
  assert(G.Train(w,role))
  local squad=w.squads[#w.squads];local u=assert(w.units[squad.leaderId])
  u.x,u.y=home.x,home.y;squad.x,squad.y=home.x,home.y
  squad.slots[u.id]={x=home.x,y=home.y}
  state.soldiers[role]=u.id;state.lanes[#state.lanes+1]={squad=squad.id,home=home,other=other,stage=1,elapsed=#state.lanes%6}
 end
 local start,site
 for _,id in ipairs(C.Keys(w.buildings))do
  local b=w.buildings[id]
  if b.type=='htStore' then
   for _,offset in ipairs({{-1,0},{1,0},{0,1},{0,-1}})do
    local x,y=b.entrance.x+offset[1],b.entrance.y+offset[2]
    if not w.roads[x..','..y] and G.CanRoad(w,x,y) then start=b.entrance;site={x=x,y=y};break end
   end
   if start then break end
  end
 end
 if not site then
  for y=2,w.height-1 do
   for x=2,w.width-1 do
    if not w.roads[x..','..y] and w.roads[(x-1)..','..y] and G.CanRoad(w,x,y) then start={x=x-1,y=y};site={x=x,y=y};break end
   end
   if site then break end
  end
 end
 assert(site,'No construction cell by an existing supply road')
 local builder=addUnit(w,'utBuilder',start.x,start.y,'builder')
 state.builder=builder.id;state.site=site;state.builderStand=start
 builder.shovelMode='takeTool';builder.shovelTimer=0;builder.shovelHeld=false;builder.roadCooldown=13
 assert(G.PlanRoad(w,site.x,site.y))
 w.castReview=state
end
function M.Step(w,military,move)
 local state=w.castReview;local u=w.units[state.builder];local stand=state.builderStand
 if stand and u then
  if u.shovelMode=='takeTool' or u.shovelMode=='returnTool' then
   u.shovelTimer=u.shovelTimer+1
   if u.shovelTimer==6 then u.shovelHeld=u.shovelMode=='takeTool' end
   if u.shovelTimer>=12 then u.shovelMode=nil;u.shovelTimer=nil end
  elseif u.shovelReturnRoute then
   if move(u) then u.shovelReturnRoute=nil;u.shovelMode='returnTool';u.shovelTimer=0;u.direction='S' end
  elseif u.shovelHeld and not u.roadTaskKey and w.roads[state.site.x..','..state.site.y].state=='complete' then
   local route=Space.Route(w.spatial,{x=math.floor(u.x+.5),y=math.floor(u.y+.5)},stand,false)
   if route then u.route=Space.AlignRoute(u,route);u.routeIndex=1;u.shovelReturnRoute=true end
  end
 end
 for _,lane in ipairs(w.castReview.lanes)do
  local g=w.squads[lane.squad];local u=w.units[g.leaderId]
  if g.state~='marching' then
   lane.elapsed=lane.elapsed+1
   if lane.stage==1 or lane.stage==3 then
    local target=lane.stage==1 and lane.other or lane.home
    local face=lane.stage==1 and 'E' or 'W'
    assert(military.Order(w,g.id,target.x,target.y,'line',face));lane.stage=lane.stage+1;lane.elapsed=0
   else
    u.action=lane.stage==2 and 'train' or 'attack'
    if lane.elapsed>=28 then lane.stage=lane.stage%4+1;lane.elapsed=0 end
   end
  end
 end
end
return M
