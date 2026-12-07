-- Seeded public campaign layouts. Only World.New invokes Apply.
local L={}
local modulus=2147483647
local serial=0
local tiers={novice={salt=773,percent=125},normal={salt=1931,percent=100},master={salt=5381,percent=75}}
local function tier(w)return tiers[w.layoutDifficulty] or tiers.normal end
function L.NextSeed()
 serial=(serial+1)%modulus
 return 1+((os.time()%modulus)*48271+math.floor(os.clock()*10000)+serial*7919)%(modulus-1)
end
function L.StreamSeed(w,stream)return 1+(w.seed*48271+tier(w).salt*7919+stream*97)%(modulus-1) end
local houses={stone='htQuarry',coal='htCoalMine',iron='htIronMine',gold='htGoldMine',brine='htSaltWell'}
local sectors={{7,28},{14,36},{30,36},{44,23},{47,11},{32,6},{7,18},{30,27}}
local Nav=require('sim.Navigation')
local Terrain=require('sim.Terrain')
local Deposits=require('sim.DepositBinding')
local Geo=require('scheme1.NativeGeometry')
local function key(x,y)return x..','..y end
local function revise(w)
 w.resourceRevision=(w.resourceRevision or 0)+1
 Nav.Invalidate(w)
end
local function shuffle(a,rand)
 for i=#a,2,-1 do local j=rand(i);a[i],a[j]=a[j],a[i]end
end
function L.Apply(w)
 local state=L.StreamSeed(w,37)
 local function rand(n)state=state*48271%modulus;return 1+state%n end
 local groups,occupied,centres,veins={},{},{},{}
 for id,r in pairs(w.resources)do
  if id<=w.startingResourceLastId and (houses[r.kind] or r.kind=='tree') then
   groups[r.kind]=groups[r.kind] or {};table.insert(groups[r.kind],r)
  else occupied[key(r.x,r.y)]=true end
  if (id<=w.startingResourceLastId or r.frontier) and r.initialQuantity then
   local n=math.max(1,math.floor(r.initialQuantity*tier(w).percent/100+.5))
   r.quantity=n;r.initialQuantity=n;r.maxQuantity=n
  end
 end
 for _,rows in pairs(groups)do table.sort(rows,function(a,b)return a.id<b.id end)
  for _,r in ipairs(rows)do r.x,r.y=-r.id,-1 end
 end
 revise(w)
 for _,b in pairs(w.buildings)do
  for _,p in ipairs(Geo.Cells(w,b))do occupied[key(p.x,p.y)]=true end
  local e=Nav.Entrance(w,b);occupied[key(e.x,e.y)]=true
 end
 for _,u in pairs(w.units)do
  if u.alive and not u.inBuildingId then occupied[key(math.floor(u.x+.5),math.floor(u.y+.5))]=true end
 end
 local function clear(x,y)
  local k=key(x,y)
  return x>=2 and x<w.width and y>=2 and y<w.height and not occupied[k] and not w.fields[k] and not w.roads[k]
   and w.terrain[k]~='water' and w.terrain[k]~='mountain' and Terrain.DryFeet(w,x,y) and Terrain.Pass(w,x,y,18)
 end
 local order={}
 for i,s in ipairs(sectors)do order[i]=s end
 shuffle(order,rand)
 local function try(kind,x,y)
  for _,c in ipairs(centres)do if (x-c.x)^2+(y-c.y)^2<110 then return false end end
  -- Leave the settlement's expansion terrace and its road approaches open.
  if x>=8 and x<=28 and y>=7 and y<=22 then return false end
  local rows=groups[kind];local house=houses[kind];local profile=house and Deposits.sites[house]
  local b=house and {type=house,x=x-(profile and profile.oreTile.x or 0),y=y-(profile and profile.oreTile.y or -3)}
  local cells=b and Geo.Cells(w,b) or {};local e=b and Nav.Entrance(w,b) or {x=x,y=y+1}
  for _,p in ipairs(cells)do if not clear(p.x,p.y)then return false end end
  local positions={}
  for i=1,#rows do
   local col=(i-1)%4;local px=x+({0,1,-1,2})[col+1];local py=y-math.floor((i-1)/4)
   if kind=='gold' and i>1 then px=x+((i-2)%3)-1;py=y-3-math.floor((i-2)/3) end
   if house then
    for _,q in ipairs(veins) do if (px-q.x)^2+(py-q.y)^2<25 then return false end end
   end
   positions[i]={x=px,y=py}
   for _,o in ipairs(profile and profile.collisionCells or {{x=0,y=0}})do
    if not clear(px+o.x,py+o.y) or px+o.x==e.x and py+o.y==e.y then return false end
   end
   if not clear(px,py) then return false end
  end
  if not clear(e.x,e.y) or not clear(e.x,e.y+1) then return false end
  for i,r in ipairs(rows)do r.x,r.y=positions[i].x,positions[i].y end
  revise(w)
  local blocked={}
  for _,p in ipairs(cells)do blocked[key(p.x,p.y)]='blocked' end
  local proposed=setmetatable({terrain=setmetatable(blocked,{__index=w.terrain})},{__index=w})
  local buildable=true
  if b then
   local survey=setmetatable({exploration=false,unlockedHouses={[house]=true}},{__index=w})
   buildable=require('scheme1.NativeFlow').CanPlanVisual(survey,house,b.x,b.y)
  end
  local path=buildable and Nav.Find(proposed,{x=6,y=16},e,false)
  if path and b then
   local buildings={}
   for id,other in pairs(w.buildings)do buildings[id]=other end
   b.id=-1;b.state='complete';buildings[-1]=b
   proposed.buildings=buildings
   Nav.Invalidate(proposed)
   path=require('game.ScenarioSetup').RoadRoute(proposed,e)
  end
  if not path then
   for _,r in ipairs(rows)do r.x,r.y=-r.id,-1 end
   revise(w);return false
  end
  if house then for _,p in ipairs(positions) do veins[#veins+1]=p end end
  centres[#centres+1]={x=x,y=y}
  w.startingSites[kind]={x=x,y=y,houseX=b and b.x,houseY=b and b.y,entryX=e.x,entryY=e.y}
  return true
 end
 w.startingSites={}
 for _,kind in ipairs({'tree','stone','coal','iron','gold','brine'})do
  local found=false
  -- Keep the opening forester's working forest within gathering range.
  local candidates=kind=='tree' and {{7,25},{11,25},{14,25}} or order
  for _,s in ipairs(candidates)do
   for i=1,12 do if try(kind,s[1]+rand(7)-4,s[2]+rand(7)-4)then found=true;break end end
   if found then break end
  end
  if not found then
   for y=4,40 do for x=5,51 do if try(kind,x,y)then found=true;break end end;if found then break end end
  end
  assert(found,'No reachable starter site for '..kind)
 end
end
return L
