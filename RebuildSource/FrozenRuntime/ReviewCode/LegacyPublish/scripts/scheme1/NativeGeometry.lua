-- The public grid and the authored building reserve the same land. Bindings
-- are derived, not serialized meshes; old non-3D simulators remain unchanged.
local Library=require('scheme1.Library')
local Nav=require('sim.Navigation')
local M={}
local bound=setmetatable({},{__mode='k'})
local pendingRelocations=setmetatable({},{__mode='k'})
function M.TakeRelocations(w)local rows=pendingRelocations[w];pendingRelocations[w]=nil;return rows end
function M.Cells(w,b)
 local model=Library.buildings[b.type]
 if not model then return Nav.SourceFootprint(b)end
 local cell=Library.cellSize;local door=Nav.Door(w,b);local entry=Nav.Entrance(w,b)
 local ox,oz=door.x*cell-model.anchors.door[1],door.y*cell-model.anchors.door[3]
 local lo,hi=model.bounds.min,model.bounds.max
 local out,seen={},{}
 local function add(x,y)
  if x==entry.x and y==entry.y then return end
  local key=x..','..y;if not seen[key]then seen[key]=true;out[#out+1]={x=x,y=y}end
 end
 for _,p in ipairs(Nav.SourceFootprint(b))do add(p.x,p.y)end
 -- Include the actor's body clearance, while keeping the measured public
 -- doorway approach open. Roof overhangs may reserve land, never cut a street.
 for y=math.ceil((oz+lo[3]-.22)/cell),math.floor((oz+hi[3]+.22)/cell)do
  for x=math.ceil((ox+lo[1]-.22)/cell),math.floor((ox+hi[1]+.22)/cell)do add(x,y)end
 end
 return out
end
function M.Bind(w)
 local changed=false
 for _,b in pairs(w.buildings)do
  if b.state~='destroyed' and not bound[b]then
   local cells=M.Cells(w,b);Nav.SetPhysicalFootprint(b,cells);bound[b]=true;changed=true
  end
 end
 if changed then Nav.Invalidate(w)end
 return changed
end
function M.RepairLegacy(w)
 M.Bind(w)
 if w.nativeGeometryVersion==3 then return end
 local removed={}
 -- Older review layouts placed roads under the now-measured house bounds.
 -- Remove the conflicting tiles from authority and visuals together. The
 -- rebuilt review checkpoint restores their paid work on legal detours.
 for key,r in pairs(w.roads)do
  local x,y=key:match('^(%d+),(%d+)$');x,y=tonumber(x),tonumber(y)
  if x and not Nav.Passable(w,x,y,false)then removed[#removed+1]=key end
 end
 for _,key in ipairs(removed)do w.roads[key]=nil end
 if #removed>0 then Nav.Invalidate(w)end
 -- A person already on an old road can be enclosed by its replacement house.
 -- Migrate only that initial impossible outdoor position before first render.
 -- Cargo, task, reservations, condition and deadlines remain authoritative.
 local relocated={}
 for id,u in pairs(w.units)do
  if u.alive and not u.inBuildingId and not u.inDoorway and
     not Nav.Passable(w,math.floor(u.x+.5),math.floor(u.y+.5),false)then
   local best,score
   for key,r in pairs(w.roads)do
    if r==true or r.state=='complete'then
     local x,y=key:match('^(%d+),(%d+)$');x,y=tonumber(x),tonumber(y)
     local d=x and(x-u.x)^2+(y-u.y)^2
     if d and d<=16 and(not score or d<score)and Nav.Passable(w,x,y,true)then best={x=x,y=y};score=d end
    end
   end
   if best then
    relocated[id]={from={u.x,u.y},to={best.x,best.y}}
    u.x,u.y=best.x,best.y;u.previousX,u.previousY=u.x,u.y
    u.path=nil;u._pathTarget=nil;u._sourceRouteToken=nil;u._roadApproach=nil
   end
  end
 end
 pendingRelocations[w]=relocated
 w.nativeGeometryVersion=3
 return removed
end
return M
