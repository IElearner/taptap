-- Saved geology for new mineral districts. Removing a site releases the mineral
-- claim. It never reverses the ground work already carried out on this land.
local G={}
local key=function(x,y)return x..','..y end
local function world(w)return rawget(w,'_navigationWorld') or w end
local indexes=setmetatable({},{__mode='k'})
local function index(w)
 local ground=world(w).depositGround
 if not ground or ground.version~=1 then return end
 local idx=indexes[ground]
 if idx then return idx end
 idx={groups={},cells={}}
 for _,g in pairs(ground.groups)do
  for _,id in ipairs(g.memberIds)do idx.groups[id]=g;idx.cells[id]={} end
  for k,id in pairs(g.ownerByCell)do
   local x,y=k:match('^(%-?%d+),(%-?%d+)$')
   local rows=idx.cells[id];rows[#rows+1]={x=tonumber(x),y=tonumber(y)}
  end
 end
 for _,rows in pairs(idx.cells)do table.sort(rows,function(a,b)return a.y==b.y and a.x<b.x or a.y<b.y end)end
 indexes[ground]=idx;return idx
end
function G.Group(w,id)local idx=index(w);return idx and idx.groups[id]end
function G.Cells(w,id)local idx=index(w);return idx and idx.cells[id]end
function G.IsExcavated(w,x,y)
 local ground=world(w).depositGround
 return ground and ground.excavated[key(x,y)]==true or false
end
local directions={{-1,0},{0,-1},{1,0},{0,1}}
-- Only remove a walkable cell if paths through it can detour around the
-- surrounding eight cells with cardinal steps. This protects remote passes.
local function safeDetour(w,x,y,added,nav)
 local open,first={},nil
 for dy=-1,1 do for dx=-1,1 do if dx~=0 or dy~=0 then
  local k=key(dx,dy)
  if not added[key(x+dx,y+dy)] and nav.Passable(w,x+dx,y+dy,false) then
   open[k]=true;if math.abs(dx)+math.abs(dy)==1 then first={dx,dy} end
  end
 end end end
 if not first then return true end
 local q={first};open[key(first[1],first[2])]=nil
 for i=1,8 do local p=q[i];if not p then break end
  for _,d in ipairs(directions)do local a,b=p[1]+d[1],p[2]+d[2];local k=key(a,b)
   if open[k]then open[k]=nil;q[#q+1]={a,b} end
  end
 end
 for _,d in ipairs(directions)do if open[key(d[1],d[2])]then return false end end
 return true
end
function G.Initialize(w)
 if w.depositGround then return end
 local N=require('sim.Navigation');local Geo=require('scheme1.NativeGeometry')
 local D=require('sim.DepositBinding');local terrain=require('sim.Terrain')
 local old=D.Index(w);local protected,added,resources,byCell={},{},{},{}
 local function guard(x,y)protected[key(x,y)]=true end
 for k in pairs(w.roads)do protected[k]=true end
 for k in pairs(w.fields)do protected[k]=true end
 local function guardHouse(b)
  for _,p in ipairs(Geo.Cells(w,b))do guard(p.x,p.y) end
  local e=N.Entrance(w,b);guard(e.x,e.y);guard(e.x,e.y+1)
 end
 for _,b in pairs(w.buildings)do guardHouse(b)end
 for _,u in pairs(w.units)do if u.alive then guard(math.floor(u.x+.5),math.floor(u.y+.5))end end
 local houses={stone='htQuarry',iron='htIronMine',gold='htGoldMine',brine='htSaltWell',coal='htCoalMine'}
 for _,r in pairs(w.resources)do
  guard(r.x,r.y)
  if houses[r.kind] and r.kind~='brine' and (r.team or 'player')=='player' and not r.removed and not r.boundBuildingId and r.depositGeometryVersion~=0 then
   resources[#resources+1]=r;byCell[key(r.x,r.y)]=r
  end
 end
 for kind,p in pairs(w.startingSites or{})do if houses[kind]then guardHouse({type=houses[kind],x=p.houseX,y=p.houseY})end end
 for _,p in ipairs(w.frontierSites or{})do local house=houses[p.kind]
  if house then local profile=D.sites[house];guardHouse({type=house,x=p.x-(profile and profile.oreTile.x or 0),y=p.y-(profile and profile.oreTile.y or -3)})end
 end
 local function guardMine(r)
  local house=houses[r.kind];local profile=D.sites[house]
  guardHouse({type=house,x=r.x-profile.oreTile.x,y=r.y-profile.oreTile.y})
 end
 for _,r in ipairs(resources)do if r.kind=='coal'then guardMine(r)end end
 table.sort(resources,function(a,b)
  if (a.kind=='coal')~=(b.kind=='coal')then return a.kind=='coal'end
  return a.id<b.id
 end)
 local data={version=1,revision=0,groups={},excavated={}}
 local seen={}
 local guardedOtherMines=false
 for _,start in ipairs(resources)do if not seen[start.id]then
  if start.kind~='coal' and not guardedOtherMines then
   for _,r in ipairs(resources)do if r.kind~='coal'then guardMine(r)end end
   guardedOtherMines=true
  end
  local profile=D.sites[houses[start.kind]]
  local rows={start};seen[start.id]=true;local cursor=1
  while rows[cursor]do local p=rows[cursor];cursor=cursor+1
   for dy=-3,3 do for dx=-3,3 do if dx*dx+dy*dy<=11 then local r=byCell[key(p.x+dx,p.y+dy)]
    if r and r.kind==start.kind and not seen[r.id]then seen[r.id]=true;rows[#rows+1]=r end
   end end end
  end
  table.sort(rows,function(a,b)return a.id<b.id end)
  local group={rootId=start.id,kind=start.kind,memberIds={},ownerByCell={}}
  local candidates={}
  for _,r in ipairs(rows)do
   group.memberIds[#group.memberIds+1]=r.id
   for _,off in ipairs(profile.collisionCells)do
    local x,y=r.x+off.x,r.y+off.y;local k=key(x,y)
    local owner=byCell[k]
    if (not owner or owner.kind==start.kind) and not added[k]then
     group.ownerByCell[k]=owner and owner.id or group.ownerByCell[k] or r.id
    end
   end
   local shoulder=start.kind=='gold' and 5 or 3
   local forward=start.kind=='gold' and 2 or 0
   for dy=-shoulder,forward do for dx=-shoulder,shoulder do local dist=dx*dx+dy*dy
    if dist<=shoulder*shoulder+1 then local x,y=r.x+dx,r.y+dy;local k=key(x,y);local prev=candidates[k]
     if not prev or dist<prev.dist then candidates[k]={x=x,y=y,k=k,id=r.id,dist=dist}end
    end
   end end
  end
  local sequence={};for _,p in pairs(candidates)do sequence[#sequence+1]=p end
  table.sort(sequence,function(a,b)if a.dist~=b.dist then return a.dist<b.dist end
   if a.y~=b.y then return a.y>b.y end;return a.x<b.x end)
  for _,p in ipairs(sequence)do
   if not protected[p.k] and not old.cells[p.k] and not added[p.k] and w.terrain[p.k]~='water'
    and terrain.DryFeet(w,p.x,p.y) and terrain.Pass(w,p.x,p.y,18) and N.Passable(w,p.x,p.y,false)then
    local touches=false
    for _,d in ipairs(directions)do if group.ownerByCell[key(p.x+d[1],p.y+d[2])]then touches=true;break end end
    if touches and safeDetour(w,p.x,p.y,added,N)then group.ownerByCell[p.k]=p.id;added[p.k]=true end
   end
  end
  for k in pairs(group.ownerByCell)do added[k]=true end
  data.groups[start.id]=group
 end end
 w.depositGround=data;w.resourceRevision=(w.resourceRevision or 0)+1;N.Invalidate(w)
end
-- A strike applies to the actual groundwork tile, including the shared edge
-- of an adjacent member. Untouched shoulder cells remain rock after building.
function G.Excavate(w,b,source)
 w=world(w);local group=G.Group(w,b.boundDepositId)
 if not group then return end
 local k=key(source.x,source.y);local ground=w.depositGround
 if not group.ownerByCell[k] or ground.excavated[k] then return end
 ground.excavated[k]=true
 ground.revision=ground.revision+1
 w.resourceRevision=(w.resourceRevision or 0)+1
 require('sim.Navigation').Invalidate(w)
end
return G
