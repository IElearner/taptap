local World=require('sim.World')
local Nav=require('sim.Navigation')
local D=require('data.Definitions')
local Flow=require('scheme1.NativeFlow')
local Geo=require('scheme1.NativeGeometry')
local S={}
local locations={htWoodcutters={9,20},htSawmill={16,19},htQuarry={35,23},htStoneWorks={26,19},htFarm={12,29},htMill={23,27},htBakery={24,17},htWeaponWorkshop={31,16},htBarracks={31,29}}
local function route(w,goal)
 local queue,seen,parent={},{},{}
 local starts={}
 for _,r in pairs(w.roads)do if type(r)=='table'and r.state=='complete'and Nav.Passable(w,r.x,r.y,false)then starts[#starts+1]=r end end
 table.sort(starts,function(a,b)return a.y==b.y and a.x<b.x or a.y<b.y end)
 for _,r in ipairs(starts)do
  local k=r.x..','..r.y;seen[k]=true;queue[#queue+1]=r;if r.x==goal.x and r.y==goal.y then return{}end
 end
 local head=1
 while queue[head]do local p=queue[head];head=head+1
  for _,d in ipairs({{0,-1},{1,0},{0,1},{-1,0}})do
   local x,y=p.x+d[1],p.y+d[2];local k=x..','..y
   if x>=2 and x<=54 and y>=2 and y<=44 and not seen[k]then
    seen[k]=true
    if not w.fields[k]and Nav.Passable(w,x,y,false)and Flow.CanPlanTileSpace(w,'planRoad',x,y)then
     local v={x=x,y=y};parent[k]=p;queue[#queue+1]=v
     if x==goal.x and y==goal.y then local a={};while parent[v.x..','..v.y]do a[#a+1]=v;v=parent[v.x..','..v.y]end;return a end
    end
   end
  end
 end
end
function S.RoadRoute(w,goal)return route(w,goal)end
local function addHouse(w,kind)
 local target=locations[kind]or{27,25};local candidates={};local sites=Flow.VisualSites(w)
 for y=3,40 do for x=3,52 do candidates[#candidates+1]={x=x,y=y,score=math.abs(x-target[1])+math.abs(y-target[2])}end end
 table.sort(candidates,function(a,b)return a.score==b.score and(a.y==b.y and a.x<b.x or a.y<b.y)or a.score<b.score end)
 for _,p in ipairs(candidates)do
  if Flow.CanPlanVisual(w,kind,p.x,p.y,sites)then
   local shadow=require('platform.Codec').Clone(w);Geo.Bind(shadow)
   local site=select(1,require('sim.DepositBinding').Site(shadow,{type=kind,x=p.x,y=p.y}))
   local test=World.AddBuilding(shadow,kind,p.x,p.y,true)
   if site then require('sim.DepositBinding').Claim(shadow,test,site)end
   Geo.Bind(shadow)
   local path=route(shadow,Nav.Entrance(shadow,test))
   if path then
    local realSite=select(1,require('sim.DepositBinding').Site(w,{type=kind,x=p.x,y=p.y}))
    local b=World.AddBuilding(w,kind,p.x,p.y,true)
    if realSite then require('sim.DepositBinding').Claim(w,b,realSite)end
    Geo.Bind(w)
    for _,at in ipairs(path)do w.roads[at.x..','..at.y]={x=at.x,y=at.y,state='complete',roadType='stone'}end
    Nav.Invalidate(w)
    local role=D.houses[kind].worker
    if role and role~='utNone'and kind~='htBarracks'then local e=Nav.Entrance(w,b);World.AddUnit(w,role,e.x,e.y)end
    if kind=='htBakery'then b.orders.wtBread=999 end
    return b
   end
  end
 end
 error('无法放置起步建筑 '..kind)
end
function S.Apply(w,rules)
 Geo.RepairLegacy(w)
 local opening=rules.opening
 w.unlockedHouses=w.unlockedHouses or{}
 for _,kind in ipairs(opening.houses)do w.unlockedHouses[kind]=true end
 for _,kind in ipairs(opening.houses)do addHouse(w,kind)end
 for _,b in pairs(w.buildings)do if(b.team or'player')=='player'and b.type=='htFarm'then
  local planted=0
  for dy=3,10 do for dx=-3,9 do
   local x,y=b.x+dx,b.y+dy;local k=x..','..y
   if planted<12 and not w.fields[k]and require('sim.Commands').CanPlanTile(w,{kind='planField',x=x,y=y,fieldKind='corn'})and Flow.CanPlanTileSpace(w,'planField',x,y)then
    w.fields[k]={x=x,y=y,kind='corn',buildingId=b.id,state='complete',age=255,stage='ripe'};planted=planted+1
   end
  end end
 end end
 local army={}
 local kinds={};for kind in pairs(opening.army)do kinds[#kinds+1]=kind end;table.sort(kinds)
 for _,kind in ipairs(kinds)do local n=opening.army[kind];for _=1,n do
  local placed
  for y=15,33 do for x=3,51 do
   local k=x..','..y
   if not placed and not w.fields[k]and Nav.Passable(w,x,y,false)then
    local free=true;for _,u in pairs(w.units)do if u.alive and(u.x-x)^2+(u.y-y)^2<.8 then free=false;break end end
    if free then local u=World.AddUnit(w,kind,x,y);u.hp=D.units[kind].hp;u.condition=2400;army[#army+1]=u;placed=true end
   end
  end;if placed then break end end
  assert(placed,'起步驻军缺少站位')
 end end
 local groups={};local F=require('sim.Formation')
 for _,u in ipairs(army)do local k=F.Class(u);groups[k]=groups[k]or{};groups[k][#groups[k]+1]=u end
 local classes={};for class in pairs(groups)do classes[#classes+1]=class end;table.sort(classes)
 for _,class in ipairs(classes)do local list=groups[class];F.Group(w,list,math.min(4,#list),'E')end
 local houses,people=0,0
 for _,b in pairs(w.buildings)do if(b.team or'player')=='player'then houses=houses+1 end end
 for _,u in pairs(w.units)do if(u.team or'player')=='player'then people=people+1 end end
 w.campaign.opening={name=opening.name,houses=houses,people=people,soldiers=#army}
end
return S
