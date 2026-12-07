-- Resource identity, coordinates and remaining stock are simulation data.
local Space=require('reborn.Space')
local C=require('reborn.Catalog')
local R={names={tree='树木',stone='石料',coal='煤矿',iron='铁矿',gold='金矿',fish='鱼群',brine='卤水',corn='麦田',wine='葡萄田'}}
local sourceFor={tree='tree',stone='stone',coal='coal',iron='ironOre',gold='goldOre',fish='fishWater',brine='brine',corn='cornField',wine='wineField'}
local kindFor={tree='tree',stone='stone',coal='coal',ironOre='iron',goldOre='gold',fishWater='fish',brine='brine',cornField='corn',wineField='wine'}
local mine={coal=true,ironOre=true,goldOre=true,brine=true}
local solidDeposit={coal=true,iron=true,gold=true,brine=true}
local function key(x,y)return x..','..y end
function R.Water(w,x,y)local v=w.terrain[key(x,y)];return v=='water'or type(v)=='table'and v.kind=='water'end
function R.Kind(r)return r.kind or r.type or kindFor[r.source]end
function R.Normalize(w)
 if w.mapPlan then w.spatial.resourceBlocks={}end
 for _,r in pairs(w.resources)do
  r.kind=R.Kind(r);r.type=r.type or r.kind;r.source=r.source or sourceFor[r.kind]
  if r.initialQuantity==nil then r.initialQuantity=math.max(0,r.quantity or 0)end
  if r.maxQuantity==nil then r.maxQuantity=r.initialQuantity end
  if w.mapPlan and solidDeposit[r.kind]and not r.removed and(r.quantity or 0)>0 then
   w.spatial.resourceBlocks[Space.Key(r.x,r.y)]={id=r.id,source=r.source}
  end
 end
end
function R.Add(w,kind,x,y,quantity)
 assert(sourceFor[kind]and x%1==0 and y%1==0 and quantity>=0,'invalid resource node')
 assert(kind~='fish'or R.Water(w,x,y),'fish must occupy actual water')
 local r={id=w.nextId,kind=kind,type=kind,source=sourceFor[kind],x=x,y=y,quantity=quantity,initialQuantity=quantity,maxQuantity=quantity}
 w.nextId=w.nextId+1;w.resources[r.id]=r;w.resourceRevision=(w.resourceRevision or 0)+1
 if w.navigationRevision~=nil then w.navigationRevision=w.navigationRevision+1 end
 if kind=='tree'or kind=='stone'then w.spatial.blocked[Space.Key(x,y)]=quantity>0 or nil end
 if w.mapPlan and solidDeposit[kind]and quantity>0 then
  w.spatial.resourceBlocks=w.spatial.resourceBlocks or{};w.spatial.resourceBlocks[Space.Key(x,y)]={id=r.id,source=r.source}
 end
 return r
end
function R.Available(w,r)
 return r and not r.removed and(r.quantity or 0)>0 and(r.source~='fishWater'or R.Water(w,r.x,r.y))
end
function R.Take(w,r,quantity)
 if not R.Available(w,r)or r.quantity<quantity then return false end
 if r.source~='cornField'and r.source~='wineField'then
  r.quantity=r.quantity-quantity;w.resourceRevision=(w.resourceRevision or 0)+1
  if r.quantity==0 then
   if w.navigationRevision~=nil then w.navigationRevision=w.navigationRevision+1 end
   r.depleted=true
   if R.Kind(r)=='tree'then r.state='stump'end
   if R.Kind(r)=='tree'or R.Kind(r)=='stone'then w.spatial.blocked[Space.Key(r.x,r.y)]=nil end
   if w.spatial.resourceBlocks then w.spatial.resourceBlocks[Space.Key(r.x,r.y)]=nil end
  end
 end
 return true
end
function R.Plantable(r)return r and not r.removed and R.Kind(r)=='tree'and(r.quantity or 0)<math.max(1,r.maxQuantity or 1)end
function R.RestoreTree(w,r)
 if not R.Plantable(r)or w.roads[r.x..','..r.y]or Space.Occupancy(w.spatial)[Space.Key(r.x,r.y)]then return false end
 -- A newly planted trunk must not seal the cell a returning worker occupies.
 -- Woodcutters use sub-cell contact positions, so use the navigation cell.
 for _,u in pairs(w.units or{})do
  if u.alive and not u.inBuildingId and math.floor(u.x+.5)==r.x and math.floor(u.y+.5)==r.y then return false end
  if u.alive and u.route then for i=u.routeIndex or 1,#u.route do
   local p=u.route[i];if math.floor(p.x+.5)==r.x and math.floor(p.y+.5)==r.y then return false end
  end end
 end
 r.quantity=math.min(math.max(1,r.maxQuantity or 1),r.quantity+1);r.depleted=nil;r.state=nil;r.removed=nil
 w.spatial.blocked[Space.Key(r.x,r.y)]=true;w.resourceRevision=(w.resourceRevision or 0)+1
 if w.navigationRevision~=nil then w.navigationRevision=w.navigationRevision+1 end
 return true
end
local function spatialFor(w,b)
 if b.id then return w.spatial end
 local s={width=w.spatial.width,height=w.spatial.height,blocked=w.spatial.blocked,roads=w.spatial.roads,buildings={},levels=w.spatial.levels,rampCells=w.spatial.rampCells,ramps=w.spatial.ramps,resourceBlocks=w.spatial.resourceBlocks}
 for id,v in pairs(w.spatial.buildings)do s.buildings[id]=v end
 s.buildings.preview={id='preview',x=b.x,y=b.y,layout=C.Layout(b)};return s
end
function R.Sites(w,b,r)
 local s=spatialFor(w,b);local occupied=Space.Occupancy(s);local candidates={}
 local function add(x,y)
  local k=Space.Key(x,y)
  if(s.rampCells or{})[k]then return end
  if w.groundLevels then
   if r.source=='fishWater'then if Space.Level(s,x,y)~=0 then return end
   elseif Space.Level(s,x,y)~=Space.Level(s,r.x,r.y)then return end
  end
  if x>=1 and y>=1 and x<=w.width and y<=w.height and not R.Water(w,x,y)and not s.blocked[k]and not(s.resourceBlocks or{})[k]and not occupied[k]then
   local p={x=x,y=y}
   if b.type~='htWoodcutters'or require('reborn.WoodcutterChop').Plan(r,p,b.geometryVersion)then candidates[#candidates+1]=p end
  end
 end
 if r.source=='cornField'or r.source=='wineField'then add(r.x,r.y)
 elseif r.source=='fishWater'then
  -- Cast from reachable dry bank cells, independent of the river's orientation.
  for radius=1,3 do for dy=-radius,radius do for dx=-radius,radius do if math.abs(dx)+math.abs(dy)==radius then add(r.x+dx,r.y+dy)end end end end
 else for _,p in ipairs({{0,1},{-1,0},{1,0},{0,-1}})do add(r.x+p[1],r.y+p[2])end end
 local e=b.entrance
 table.sort(candidates,function(a,c)local da=math.abs(a.x-e.x)+math.abs(a.y-e.y);local dc=math.abs(c.x-e.x)+math.abs(c.y-e.y);return da==dc and(a.y==c.y and a.x<c.x or a.y<c.y)or da<dc end)
 return candidates,s
end
local function distanceToFootprint(b,r)
 local d=C.Layout(b);local best=math.huge
 for _,p in ipairs(d.cells)do best=math.min(best,math.max(math.abs(r.x-b.x-p.x),math.abs(r.y-b.y-p.y)))end
 return best
end
function R.Find(w,b)
 local wanted=C.buildings[b.type].source;if not wanted then return nil end
 local planting=b.type=='htForesters';local list={}
 for _,r in pairs(w.resources)do
  local source=r.source or sourceFor[R.Kind(r)]
  if not r.removed and source==wanted and(planting and R.Plantable(r)or not planting and R.Available(w,r))then
   local dist=math.abs(r.x-b.entrance.x)+math.abs(r.y-b.entrance.y)
   local sameLevel=not w.groundLevels or Space.Level(w.spatial,r.x,r.y)==Space.Level(w.spatial,b.entrance.x,b.entrance.y)
   if mine[wanted]and sameLevel and distanceToFootprint(b,r)<=1 or not mine[wanted]and dist<=12 then list[#list+1]={r=r,d=dist}end
  end
 end
 table.sort(list,function(a,c)return a.d==c.d and a.r.id<c.r.id or a.d<c.d end)
 for _,v in ipairs(list)do
  if mine[wanted]then return v.r end
  local sites,spatial=R.Sites(w,b,v.r)
  for _,p in ipairs(sites)do if Space.Route(spatial,b.entrance,p,false)then return v.r end end
 end
 return nil
end
function R.Bind(w,b)
 local wanted=C.buildings[b.type].source;if not wanted then return true end
 local r=b.sourceId and w.resources[b.sourceId]
 local planting=b.type=='htForesters'
 if r and not r.removed and(r.source or sourceFor[R.Kind(r)])==wanted and(planting and R.Plantable(r)or not planting and R.Available(w,r))then return true end
 r=R.Find(w,b);b.sourceId=r and r.id or nil;return r~=nil
end
-- Planning may precede roads, but a real road corridor must be possible.
-- Include the proposed footprint and every live resource when checking it.
function R.AccessPath(w,b)
 local warehouse=w.warehouseId and w.buildings[w.warehouseId]
 if not warehouse then return nil end
 local original=spatialFor(w,b)
 local s={width=original.width,height=original.height,buildings=original.buildings,roads=original.roads,
  blocked={},levels=original.levels,rampCells=original.rampCells,ramps=original.ramps}
 for k,v in pairs(original.blocked)do s.blocked[k]=v end
 for _,r in pairs(w.resources)do if R.Available(w,r)then s.blocked[Space.Key(r.x,r.y)]=true end end
 return Space.Route(s,warehouse.entrance,b.entrance,false)
end
function R.Placement(w,kind,x,y,version)
 local wanted=C.buildings[kind].source
 if not wanted or not(mine[wanted]or wanted=='fishWater')then return true end
 local b={type=kind,x=x,y=y,geometryVersion=version or (w.normalVersion and 43)};b.entrance=Space.Street({x=x,y=y,layout=C.Layout(b)})
 local r=R.Find(w,b)
 if not r then return false,wanted=='fishWater'and'需要附近存在可达河岸与鱼群'or'需要建在对应矿脉上或紧邻矿脉'end
 if w.groundLevels and w.warehouseId and not R.AccessPath(w,b)then
  return false,wanted=='fishWater'and'河岸没有可连接仓库的通道，请先接通坡道或桥梁'or'矿区没有可连接仓库的通道，请先接通坡道或桥梁'
 end
 return true,nil,r.id,w.groundLevels and w.warehouseId~=nil
end
function R.FindBuildingSite(w,kind,validate)
 local d=C.buildings[kind];local version=w.normalVersion and 43;local layout=C.Layout({type=kind,geometryVersion=version})
 for y=3,w.height-3 do for x=3,w.width-3 do
  if Space.CanPlace(w.spatial,layout,x,y,d.source)then
   local b={type=kind,x=x,y=y,geometryVersion=version,entrance=Space.Street({x=x,y=y,layout=layout})}
   if not d.source or R.Find(w,b)then
    local okay
    if validate then okay=validate(w,kind,x,y)else okay=R.Placement(w,kind,x,y)end
    if okay then local path=R.AccessPath(w,b);if path then return b,path end end
   end
  end
 end end
 return nil
end
function R.At(w,x,y)
 for _,r in pairs(w.resources)do if r.x==x and r.y==y and not r.removed then return r end end
end
-- Retain node IDs in saves while releasing exhausted land for a new use.
function R.ClearExhausted(w,x,y)
 local r=R.At(w,x,y)
 if r and(r.quantity or 0)<=0 then r.removed=true;w.resourceRevision=(w.resourceRevision or 0)+1 end
end
return R
