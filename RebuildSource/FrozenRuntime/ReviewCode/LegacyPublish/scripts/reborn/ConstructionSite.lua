-- Prepared ground, delivered materials and hammer effort belong to the site.
local C=require('reborn.Catalog')
local Space=require('reborn.Space')
local Book=require('reborn.StockBook')
local rules=require('data.ConstructionRules')
local Site={}
local function release(b,u)
 if u then u.constructionId=nil;u.route=nil;u.action='idle';u.state='idle'end
 b.builderId=nil;b.site.goal=nil
end
local function workMap(w,b)
 local s=setmetatable({buildings={},blocked={},resourceBlocks={}},{__index=w.spatial})
 for id,entry in pairs(w.spatial.buildings)do if id~=b.id then s.buildings[id]=entry end end
 for k,v in pairs(w.spatial.blocked)do s.blocked[k]=v end
 for k,v in pairs(w.spatial.resourceBlocks or{})do s.resourceBlocks[k]=v end
 for _,p in ipairs(C.Layout(b).cells)do local k=Space.Key(b.x+p.x,b.y+p.y)
  if s.resourceBlocks[k] then s.resourceBlocks[k]=nil;s.blocked[k]=nil end
 end
 return s
end
local function go(w,b,u,p,move,inside,task)
 local st=task or b.site
 local x,y=p.workX or p.x,p.workY or p.y
 if u.x==x and u.y==y then return true end
 if not st.goal or st.goal.x~=x or st.goal.y~=y or not u.route then
  local path=Space.Route(inside and workMap(w,b)or w.spatial,{x=math.floor(u.x+.5),y=math.floor(u.y+.5)},p,false)
  if not path then return false end
  if p.workX then path[#path+1]={x=x,y=y}end
  u.route=Space.AlignRoute(u,path);u.routeIndex=1;st.goal={x=x,y=y}
 end
 move(u);return u.x==x and u.y==y
end
local inward={N={0,-1},S={0,1},E={1,0},W={-1,0}}
local function positionHammerSpot(w,p)
 if w.normalVersion and w.scheme1 and not p.workX then
  local d=inward[p.direction]
  -- In a 2.8 m cell this leaves 0.42 m from the worker's feet to the wall.
  p.workX=p.x+d[1]*.35;p.workY=p.y+d[2]*.35
 end
end
local function perimeter(b)
 local l=C.Layout(b);local cells,added,spots={},{},{}
 for _,p in ipairs(l.cells)do cells[Space.Key(b.x+p.x,b.y+p.y)]=true end
 for _,p in ipairs(l.cells)do for _,d in ipairs({{0,1,'N'},{1,0,'W'},{0,-1,'S'},{-1,0,'E'}})do
  local x,y=b.x+p.x+d[1],b.y+p.y+d[2];local k=Space.Key(x,y)
  if not cells[k]and not added[k]then added[k]=true;spots[#spots+1]={x=x,y=y,direction=d[3]}end
 end end
 return spots
end
local function material(b)
 local total=0
 for _,ware in ipairs({'wtTimber','wtStone'})do
  total=total+(b.required[ware]or 0)*rules.reservePerMaterial
  if b.site.effort<total then return ware end
 end
end
local function releaseCrew(w,b)
 local s=b.site
 for id in pairs(s.crew or{})do local u=w.units[id]
  if u and u.constructionId==b.id then release(b,u)end
 end
 s.crew={};b.builderId=nil
end
local function hammer(w,b,api)
 local s=b.site
 if not s.crew then
  s.crew={};if b.builderId then s.crew[b.builderId]={ticks=0,hits=0}end
 end
 for id in pairs(s.crew)do local u=w.units[id]
  if not u or not u.alive or u.meal or u.constructionId~=b.id then s.crew[id]=nil end
 end
 local ware=material(b)
 if not b.enabled or (s.reserve==0 and Book.Available(w.book,api.aid(b),ware)<1)then
  b.phase=b.enabled and'工地等候建材'or'停工';releaseCrew(w,b);return
 end
 local crew=C.Keys(s.crew);local maxCrew=rules.maxWorkers[b.type]or 4
 if #crew<maxCrew and w.tick>=(s.nextBid or 0)then
  s.nextBid=w.tick+11
  for _,id in ipairs(C.Keys(w.units))do local u=w.units[id]
   if u.role=='builder'and u.alive and not(u.commute or u.meal or u.roadTaskKey or u.constructionId or u.roadCooldown)
      and api.setRoute(w,u,b.entrance,false)then
    u.constructionId=b.id;s.crew[id]={ticks=0,hits=0};crew=C.Keys(s.crew);break
   end
  end
 end
 b.builderId=crew[1];s.peakCrew=math.max(s.peakCrew or 0,#crew)
 local spots=perimeter(b);local occupied={}
 for _,t in pairs(s.crew)do if t.spot then occupied[Space.Key(t.spot.x,t.spot.y)]=true end end
 for _,id in ipairs(crew)do local u,t=w.units[id],s.crew[id]
  if not t.spot then
   for _=1,#spots do
    s.spotCursor=(s.spotCursor or 0)%#spots+1;local p=spots[s.spotCursor];local k=Space.Key(p.x,p.y)
    if not occupied[k]and api.setRoute(w,u,p,false)then t.spot=p;t.hits=0;occupied[k]=true;break end
   end
  end
  if t.spot then positionHammerSpot(w,t.spot)end
  if t.spot and go(w,b,u,t.spot,api.move,false,t)then
   u.direction=t.spot.direction;u.action='work';u.state='hammer';t.ticks=t.ticks+1
   if t.ticks==rules.windupTicks then
    ware=material(b)
    if s.reserve==0 then
     if not Book.Consume(w.book,api.aid(b),ware,1,'施工投入单件建材')then t.ticks=t.ticks-1;return end
     s.spent[ware]=(s.spent[ware]or 0)+1;s.reserve=rules.reservePerMaterial
    end
    s.reserve=s.reserve-rules.effortPerHit;s.effort=s.effort+rules.effortPerHit
    if not material(b)then
     s.stage='complete';s.completed=w.tick;b.state='complete';b.required=nil
     w.metrics.constructed=w.metrics.constructed+1;releaseCrew(w,b);return
    end
   end
   if t.ticks>=rules.windupTicks+rules.recoveryTicks then
    t.ticks=0;t.hits=t.hits+1
    if t.hits>=rules.hitsPerSpot then t.spot=nil;t.goal=nil end
   end
  end
 end
 b.phase=#crew==0 and'等候营造匠'or(ware=='wtTimber'and'架设木构'or'砌筑石墙')
end
function Site.Update(w,b,api)
 local s=b.site
 if s.stage=='build'then return hammer(w,b,api)end
 local u=w.units[b.builderId]
 if u and(not u.alive or u.constructionId~=b.id)then release(b,u);u=nil end
 if not b.enabled then if u then release(b,u)end;b.phase='停工';return end
 if not u then
  if w.tick<(s.nextBid or 0)then return end;s.nextBid=w.tick+10
  for _,id in ipairs(C.Keys(w.units))do local a=w.units[id]
   if a.role=='builder'and a.alive and not(a.meal or a.roadTaskKey or a.constructionId or a.fieldJob or a.roadCooldown)and
      api.setRoute(w,a,b.entrance,false)then b.builderId=id;a.constructionId=b.id;u=a;break end
  end
  if not u then b.phase='等候营造匠';return end
 end
 if s.stage=='prepare'then
  local cells=C.Layout(b).cells;local p=cells[s.cell]
  if p then
   local goal={x=b.x+p.x,y=b.y+p.y}
   if go(w,b,u,goal,api.move,true)then
    u.action='work';u.state='dig';s.ticks=s.ticks+1
    if s.ticks>=rules.prepareHitsPerTile*rules.prepareHitTicks then s.cell=s.cell+1;s.ticks=0;s.goal=nil end
   end
   b.phase='逐格平整地基'
  elseif go(w,b,u,b.entrance,api.move,true)then
   s.stage='build';s.goal=nil;s.spotCursor=0;u.route=nil;b.state='building'
  end
  return
 end
end
return Site
