-- Persistent terrain levels, real cliffs, winding water and explicit passages.
local Space=require('reborn.Space')
local Noise=require('art.GroundNoise')
local G={version=5,levelRise=.7,coastRise=.6}
local function key(x,y)return x..','..y end
function G.Level(w,x,y)return(w.groundLevels or{})[key(x,y)]end
function G.HeightForLevel(level)return level and level>=0 and G.coastRise+level*G.levelRise or 0 end
function G.Water(w,x,y)return w.terrain[key(x,y)]=='water'end
function G.CellHeight(w,cx,cy,x,y)
 local rank=G.Level(w,cx,cy);if rank==nil or rank<0 then return 0 end
 local index=(w.spatial.rampCells or{})[Space.Key(cx,cy)];local ramp=index and w.ramps[index]
 if ramp then
  local t=((x-ramp.lowX)*ramp.dx+(y-ramp.lowY)*ramp.dy+.5)/2
  return G.HeightForLevel(ramp.lowLevel)+math.max(0,math.min(1,t))*G.levelRise
 end
 return G.HeightForLevel(rank)
end
function G.HeightAt(w,x,y)
 if w.fixedMap then return 0 end
 if not w.groundLevels then return 0 end
 local cx,cy=math.floor(x+.5),math.floor(y+.5);local bridge=(w.spatial.bridgeHeights or{})[Space.Key(cx,cy)]
 if bridge then return bridge end
 return G.CellHeight(w,cx,cy,x,y)
end
function G.RiverX(y)return 65+5*math.sin(y*.115)+4*math.sin(y*.052+1.2)end
function G.BranchY(x)return 50+2*math.sin(x*.15)+1.5*math.sin(x*.3)end
local function ellipse(x,y,cx,cy,rx,ry)return((x-cx)/rx)^2+((y-cy)/ry)^2 end
function G.Generate(w)
 if w.mapPlan then return G.GeneratePlan(w)end
 w.groundLevels={};w.waterKinds={};w.riverCentre={};w.ramps={};w.geographyVersion=G.version
 w.spatial.levels={};w.spatial.rampCells={};w.spatial.ramps=w.ramps;w.spatial.geoReserved={}
 w.spatial.bridgeHeights={};w.terrain={};w.spatial.blocked={}
 for y=1,w.height do
  local river=G.RiverX(y);w.riverCentre[y]=math.floor(river+.5)
  for x=1,w.width do
   local n=(Noise.Value(773,x*40,y*40,175,1)-.5)*.10
   local land=ellipse(x,y,23,18,27,20)<1+n or ellipse(x,y,37,37,28,25)<1+n or ellipse(x,y,33,54,31,19)<1+n
    or ellipse(x,y,78,30,17,26)<1+n or ellipse(x,y,49,85,27,12)<1+n
   local safe=x>=4 and x<=34 and y>=2 and y<=20
   if safe then land=true end
   local waterKind='sea';local width=2.6+.8*math.sin(y*.17)
   if y<=72 and math.abs(x-river)<=width then land=false;waterKind='river'end
   if x>=6 and x<river-2 and math.abs(y-G.BranchY(x))<=1.25 then land=false;waterKind='branch'end
   local k,sk=key(x,y),Space.Key(x,y)
   if not land then w.terrain[k]='water';w.waterKinds[k]=waterKind;w.groundLevels[k]=-1;w.spatial.blocked[sk]=true
   else
    local front=30+2.2*math.sin(x*.13)+1.2*math.sin(x*.31)
    local level=(y<front and x<60)and 1 or 0;local material='grass'
    if x>=63 and y<28 then level=1 end
    if ellipse(x,y,45,12,11,9)<1 or ellipse(x,y,81,19,10,8)<1 then level=2;material='rock'end
    if ellipse(x,y,47,7,5,4)<1 or ellipse(x,y,82,12,6,5)<1 then level=3;material='mountain';w.spatial.blocked[sk]=true end
    if y>74 and ellipse(x,y,40,87,8,4)<1 then level=2;material='mountain';w.spatial.blocked[sk]=true end
    if safe then level=1;material='grass';w.spatial.blocked[sk]=nil end
    w.terrain[k]=material;w.groundLevels[k]=level;w.spatial.levels[sk]=level
   end
  end
 end
 w.geoTargets={{name='东岸',x=78,y=35},{name='南部林地',x=54,y=82}}
 for _,p in ipairs(w.geoTargets)do for dy=-1,1 do for dx=-1,1 do w.spatial.geoReserved[Space.Key(p.x+dx,p.y+dy)]=true end end end
 w.terrainRevision=(w.terrainRevision or 0)+1
end
function G.PlanRiverX(y,river)return(river and river.x or 43)+3*math.sin(y*.17)+1.5*math.sin(y*.47)end
function G.PlanBranchY(x,branch)return(branch and branch.y or 34)+1.8*math.sin(x*.16)+.9*math.sin(x*.44)end
function G.GeneratePlan(w)
 w.groundLevels={};w.waterKinds={};w.riverCentre={};w.ramps={};w.geographyVersion=6
 w.spatial.levels={};w.spatial.rampCells={};w.spatial.ramps=w.ramps
 w.spatial.geoReserved={};w.spatial.bridgeHeights={};w.terrain={};w.spatial.blocked={}
 local plan=w.mapPlan
 for y=1,w.height do local river=G.PlanRiverX(y,plan.river);w.riverCentre[y]=math.floor(river+.5)
  for x=1,w.width do
   local n=(Noise.Value(plan.terrainSeed,x*40,y*40,135,3)-.5)*.12
   local land=false;for _,p in ipairs(plan.landmasses)do if ellipse(x,y,p[1],p[2],p[3],p[4])<1+n then land=true;break end end
   local safe=x>=plan.safeArea.x0 and x<=plan.safeArea.x1 and y>=plan.safeArea.y0 and y<=plan.safeArea.y1;if safe then land=true end
   local waterKind='sea'
   if y<=plan.river.yMax and math.abs(x-river)<=plan.river.halfWidth+plan.river.widthWave*math.sin(y*.25)then land=false;waterKind='river'end
   if x>=plan.branch.xMin and x<river-1 and math.abs(y-G.PlanBranchY(x,plan.branch))<=plan.branch.halfWidth then land=false;waterKind='branch'end
   local k,sk=key(x,y),Space.Key(x,y)
   if not land then w.terrain[k]='water';w.waterKinds[k]=waterKind;w.groundLevels[k]=-1;w.spatial.blocked[sk]=true
   else
    local level=(y<plan.villagePlateau.y+1.6*math.sin(x*.2)+.8*math.sin(x*.5)and x<plan.villagePlateau.xMax)and plan.villagePlateau.level or 0
    if x>=plan.eastPlateau.xMin and y<plan.eastPlateau.yMax then level=plan.eastPlateau.level end
    local material='grass'
    for _,p in ipairs(plan.shelves)do if ellipse(x,y,p.x,p.y,p.rx,p.ry)<1 then level=p.level;material=p.terrain;w.spatial.blocked[sk]=p.blocked end end
    if safe then level=plan.safeArea.level;material='grass';w.spatial.blocked[sk]=nil end
    w.terrain[k]=material;w.groundLevels[k]=level;w.spatial.levels[sk]=level
   end
  end
 end
 for _,p in ipairs(plan.tiles)do
  local k,sk=key(p.x,p.y),Space.Key(p.x,p.y);w.terrain[k]=p.terrain;w.groundLevels[k]=p.level
  w.spatial.levels[sk]=p.level>=0 and p.level or nil;w.spatial.blocked[sk]=p.terrain=='water'or p.blocked or nil
  if p.terrain=='water'then w.waterKinds[k]='pond'end
 end
 w.geoTargets=w.mapPlan.targets
 for _,p in ipairs(w.geoTargets)do for dy=-1,1 do for dx=-1,1 do w.spatial.geoReserved[Space.Key(p.x+dx,p.y+dy)]=true end end end
 w.terrainRevision=(w.terrainRevision or 0)+1
end
function G.AddRampNear(w,x,y,lowLevel)
 local best,score
 for yy=3,w.height-2 do for xx=3,w.width-2 do
  if G.Level(w,xx,yy)==lowLevel and not w.spatial.blocked[Space.Key(xx,yy)]then
   for _,d in ipairs({{0,-1},{1,0},{0,1},{-1,0}})do
    local hx,hy=xx+d[1],yy+d[2];local ex,ey=hx+d[1],hy+d[2];local ax,ay=xx-d[1],yy-d[2]
    if G.Level(w,hx,hy)==lowLevel+1 and G.Level(w,ex,ey)==lowLevel+1 and G.Level(w,ax,ay)==lowLevel then
     local okay=true
     for _,p in ipairs({{xx,yy},{hx,hy},{ex,ey},{ax,ay}})do
      local k=Space.Key(p[1],p[2]);if w.spatial.blocked[k]or w.spatial.rampCells[k]or w.spatial.roads[k]or w.spatial.geoReserved[k]then okay=false;break end
     end
     local s=(xx-x)^2+(yy-y)^2
     if okay and(not score or s<score)then score=s;best={lowX=xx,lowY=yy,highX=hx,highY=hy,dx=d[1],dy=d[2],lowLevel=lowLevel}end
    end
   end
  end
 end end
 assert(best,'没有可用的坡道位置')
 local id=#w.ramps+1;best.id=id;w.ramps[id]=best
 w.spatial.rampCells[Space.Key(best.lowX,best.lowY)]=id;w.spatial.rampCells[Space.Key(best.highX,best.highY)]=id
 for t=-1,2 do local xx,yy=best.lowX+best.dx*t,best.lowY+best.dy*t
  for dy=-1,1 do for dx=-1,1 do w.spatial.geoReserved[Space.Key(xx+dx,yy+dy)]=true end end
 end
 return best
end
function G.Reachable(w,start)
 local occupied=Space.Occupancy(w.spatial);local seen={[Space.Key(start.x,start.y)]=true};local queue={{x=start.x,y=start.y}};local head=1
 while queue[head]do local p=queue[head];head=head+1
  for _,d in ipairs({{0,-1},{1,0},{0,1},{-1,0}})do local x,y=p.x+d[1],p.y+d[2];local k=Space.Key(x,y)
   if x>=1 and y>=1 and x<=w.width and y<=w.height and not seen[k]and not w.spatial.blocked[k]and not occupied[k]and Space.CanStep(w.spatial,p,{x=x,y=y})then seen[k]=true;queue[#queue+1]={x=x,y=y}end
  end
 end
 return seen
end
function G.CreatePassages(w)
 if w.mapPlan then for _,p in ipairs(w.mapPlan.rampHints)do G.AddRampNear(w,p[1],p[2],p[3])end;return end
 G.AddRampNear(w,24,31,0);G.AddRampNear(w,46,31,0)
 G.AddRampNear(w,37,17,1);G.AddRampNear(w,76,28,0);G.AddRampNear(w,78,25,1)
end
function G.UnprojectY(w,x,flatY)
 if w.fixedMap then return flatY,false end
 local cx=math.floor(x+.5);local best
 for cy=math.max(1,math.floor(flatY)-1),math.min(w.height,math.ceil(flatY+4))do
  local a,b=cy-.5,cy+.5;local bridge=(w.spatial.bridgeHeights or{})[Space.Key(cx,cy)]
  local ha=bridge or G.CellHeight(w,cx,cy,x,a);local hb=bridge or G.CellHeight(w,cx,cy,x,b)
  local y0,y1=a-ha,b-hb
  if flatY>=y0-1e-7 and flatY<=y1+1e-7 then
   local y=a+(flatY-y0)/(y1-y0);if not best or y>best then best=y end
  end
 end
 if best then return best,false end
 -- A point in the visible front face of a cliff has no walkable top there.
 for cy=math.max(1,math.floor(flatY)),math.min(w.height,math.ceil(flatY+4))do
  local upper=G.HeightForLevel(G.Level(w,cx,cy));local lower=G.HeightForLevel(G.Level(w,cx,cy+1));local edge=cy+.5
  if upper>lower and flatY>=edge-upper and flatY<=edge-lower then return cy+.49,true end
 end
 return flatY,false
end
function G.FishSites(w,count)
 local candidates={}
 for y=2,w.height-1 do for x=2,w.width-1 do local sk=Space.Key(x,y)
  if G.Water(w,x,y)and not w.spatial.bridgeHeights[sk]then
   for _,d in ipairs({{0,-1},{1,0},{0,1},{-1,0}})do local nx,ny=x+d[1],y+d[2]
    if G.Level(w,nx,ny)==0 and w.spatial.geoReachable[Space.Key(nx,ny)]then
     candidates[#candidates+1]={x=x,y=y,score=Noise.Hash(w.fixedMap and 38129 or w.seed,x,y,9)+(w.waterKinds[key(x,y)]=='sea'and 4294967296 or 0)};break
    end
   end
  end
 end end
 table.sort(candidates,function(a,b)return a.score<b.score end);local result={}
 for _,p in ipairs(candidates)do
  local okay=true;for _,r in ipairs(result)do if math.abs(p.x-r.x)+math.abs(p.y-r.y)<6 then okay=false;break end end
  if okay then result[#result+1]=p;if #result==count then return result end end
 end
 error('没有足够的安全渔点')
end
return G
