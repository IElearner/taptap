-- Seeded organic resource groups. Nodes remain authoritative integer-grid data.
local Resources=require('reborn.Resources')
local Space=require('reborn.Space')
local L={version=3}
local function random(seed)
 local state=math.max(1,math.floor(seed)%2147483647)
 return function(a,b)state=state*48271%2147483647;return a+state%(b-a+1)end
end
local function key(x,y)return x..','..y end
function L.Populate(w,beforeDecor)
 local rng=random(w.seed);local occupied=Space.Occupancy(w.spatial);local reserved={};local placed={}
 -- Leave the original buildings, frontage and first expansion strip clear.
 for _,b in pairs(w.buildings)do for dy=-1,1 do for dx=-1,1 do reserved[key(b.entrance.x+dx,b.entrance.y+dy)]=true end end end
 local function free(x,y)
  local sk=Space.Key(x,y)
  return x>2 and y>3 and x<w.width-2 and y<w.height-2 and not occupied[sk]and not reserved[key(x,y)]and not w.roads[key(x,y)]and not Resources.Water(w,x,y)and not placed[key(x,y)]and not Resources.At(w,x,y)
   and not w.spatial.blocked[sk]and not(w.spatial.geoReserved or{})[sk]and(not w.spatial.geoReachable or w.spatial.geoReachable[sk])
 end
 local groups=w.mapPlan and w.mapPlan.resources or{
  {kind='tree',x=15,y=28,rx=6,ry=4,n=14,q=1},
  {kind='tree',x=7,y=5,rx=6,ry=4,n=6,q=1},
  {kind='tree',x=33,y=6,rx=5,ry=3,n=6,q=1},
  {kind='tree',x=38,y=60,rx=5,ry=4,n=6,q=1},
  {kind='tree',x=55,y=84,rx=4,ry=3,n=4,q=1},
  {kind='stone',x=37,y=26,rx=5,ry=4,n=8,q=40},
  {kind='coal',x=46,y=11,rx=4,ry=3,n=6,q=100},
  {kind='gold',x=81,y=23,rx=4,ry=3,n=6,q=100},
  {kind='iron',x=49,y=34,rx=5,ry=3,n=6,q=100},
  {kind='brine',x=44,y=62,rx=3,ry=2,n=3,q=200},
 }
 for groupId,g in ipairs(groups)do
  local cx,cy=g.x+rng(-2,2),g.y+rng(-1,1);local points={}
  local preferredLevel
  if w.groundLevels and g.kind~='tree'then
   local counts={}
   for yy=cy-g.ry,cy+g.ry do for xx=cx-g.rx,cx+g.rx do if free(xx,yy)and((xx-cx)/g.rx)^2+((yy-cy)/g.ry)^2<=1 then local level=Space.Level(w.spatial,xx,yy);counts[level]=(counts[level]or 0)+1 end end end
   local largest=0;for level,n in pairs(counts)do if n>largest or n==largest and(preferredLevel==nil or level<preferredLevel)then preferredLevel=level;largest=n end end
   assert(largest>=g.n,'矿区可用平地不足：'..g.kind)
  end
  for _=1,g.n do
   local accepted
   for attempt=1,(g.kind=='tree'and 6000 or 1200)do
    local expansion=g.kind=='tree'and math.floor((attempt-1)/1200)or 0
    local rx,ry=g.rx+expansion,g.ry+expansion
    local x,y
    if g.kind~='tree'and #points>0 and attempt<700 then
     local p=points[rng(1,#points)];local delta=({{0,-1},{1,0},{0,1},{-1,0}})[rng(1,4)];x,y=p.x+delta[1],p.y+delta[2]
    else x,y=cx+rng(-rx,rx),cy+rng(-ry,ry)end
    local ellipse=((x-cx)/rx)^2+((y-cy)/ry)^2
    local okay=ellipse<=1 and free(x,y)and(preferredLevel==nil or Space.Level(w.spatial,x,y)==preferredLevel)
    if okay and g.kind=='tree'then
     for _,p in ipairs(points)do if(x-p.x)^2+(y-p.y)^2<2 then okay=false;break end end
    end
    if okay then
     local node=Resources.Add(w,g.kind,x,y,g.q);node.clusterId=groupId;node.artVariant=rng(1,2)
     node.artOffsetX=g.kind=='tree'and rng(-6,6)or rng(-10,10)
     node.artOffsetY=g.kind=='tree'and rng(-3,3)or rng(-6,6)
     placed[key(x,y)]=true;points[#points+1]=node;accepted=true;break
    end
   end
   assert(accepted,'could not place organic resource group '..groupId..' '..g.kind..' at '..cx..','..cy..' accepted '..#points..'/'..g.n)
  end
 end
 if beforeDecor then beforeDecor(w)end
 -- Cosmetic flora use their own IDs and cannot create harvestable fake nodes.
 w.decorations={};local candidates={};local blocked=Space.Occupancy(w.spatial)
 for y=4,w.height-3 do for x=3,w.width-3 do
  if not blocked[Space.Key(x,y)]and not w.spatial.blocked[Space.Key(x,y)]and not(w.spatial.rampCells or{})[Space.Key(x,y)]and not w.roads[key(x,y)]and not Resources.Water(w,x,y)and not Resources.At(w,x,y)then candidates[#candidates+1]={x=x,y=y}end
 end end
 local flora={'flowers_white','flowers_yellow','flowers_pink','grass_tuft','grass_tuft','grass_tuft','small_shrub'}
 for decorationIndex=1,w.mapPlan and w.mapPlan.floraCount or 1000 do
  local p=candidates[rng(1,#candidates)];local nearRoad=false
  for _,d in ipairs({{0,-1},{1,0},{0,1},{-1,0}})do if w.roads[key(p.x+d[1],p.y+d[2])]then nearRoad=true;break end end
  local id=#w.decorations+1;local flowery=(p.x<33 and p.y<39)or nearRoad
  local kind=flora[rng(1,flowery and 3 or #flora)]
  if decorationIndex>550 then kind=rng(1,8)<=6 and'grass_tuft'or kind end
  if w.terrain[key(p.x,p.y)]=='sand'and rng(1,2)==1 then kind='reeds'end
  w.decorations[id]={id='flora-'..id,x=p.x,y=p.y,kind=kind,offsetX=rng(-13,13),offsetY=rng(-11,11)}
 end
 w.mapLayoutVersion=L.version
end
return L
