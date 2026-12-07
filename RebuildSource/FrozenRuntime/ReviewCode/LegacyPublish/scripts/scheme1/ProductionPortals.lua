local M={}
local profiles
function M.Get(house,name)
 if not profiles then
  local file=assert(cache:GetFile('production-feedback-v3/portals.json'))
  profiles=cjson.decode(file:ReadString());file:Close()
 end
 local row=profiles[house]
 return row and row[name=='SideDoor' and 'side' or 'front']
end
-- Return the distance along this path segment to the closed leaf plane.
-- A path along the wall or on the upper landing never opens a ground door.
local function doorwayCrossing(p,q,gate)
 local axis=gate.axis
 local width=4-axis
 local delta=q[axis]-p[axis]
 if math.abs(delta)<.00001 then return end
 local fraction=(gate.plane-p[axis])/delta
 if fraction<-.0001 or fraction>1.0001 then return end
 local across=p[width]+fraction*(q[width]-p[width])
 local height=p[2]+fraction*(q[2]-p[2])
 if across<gate.low-.06 or across>gate.high+.06 or math.abs(height-gate.floor)>.47 then return end
 local dx,dy,dz=q[1]-p[1],q[2]-p[2],q[3]-p[3]
 return math.max(0,fraction)*math.sqrt(dx*dx+dy*dy+dz*dz)
end
local function crossing(p,q,gate)
 local hit=doorwayCrossing(p,q,gate)
 if not gate.panels then return hit end
 -- The wooden weapons workshop has two leaves sitting obliquely across
 -- the front apron even at rest. Their actual board lies ahead of the frame.
 local dx,dz=q[1]-p[1],q[3]-p[3]
 for _,board in ipairs(gate.panels)do
  local a,b=board[1],board[2];local bx,bz=b[1]-a[1],b[2]-a[2]
  local det=dx*bz-dz*bx
  if math.abs(det)>.00001 then
   local x,z=a[1]-p[1],a[2]-p[3]
   local t=(x*bz-z*bx)/det;local u=(x*dz-z*dx)/det
   if t>=0 and t<=1 and u>=0 and u<=1 and math.abs(p[2]+t*(q[2]-p[2])-gate.floor)<=.47 then
    local d=t*math.sqrt(dx*dx+dz*dz+(q[2]-p[2])^2)
    hit=math.min(hit or d,d)
   end
  end
 end
 return hit
end
local function ahead(p,path,index,budget,gate)
 for i=index or 1,#(path or {}) do
  local q=path[i]
  local hit=crossing(p,q,gate)
  if hit and hit<=budget then return true end
  local dx,dy,dz=q[1]-p[1],q[2]-p[2],q[3]-p[3]
  budget=budget-math.sqrt(dx*dx+dy*dy+dz*dz)
  if budget<=0 then break end
  p=q
 end
 return false
end
function M.Interior(actor,gate,tick)
 local p=actor and actor.point
 if not p or actor.mode~='walk' or math.abs(p[gate.axis]-gate.plane)>(gate.lead or 1.15)+.06 then return false end
 local past=actor.traversal
 if past and past.tick==tick then
  for _,leg in ipairs(past.parts or {}) do
   if crossing(leg.from,leg.to,gate) then return true end
  end
 end
 return ahead(p,actor.path,actor.index,gate.lead or 1.15,gate)
end
function M.Occupies(point,gate)
 if not point or math.abs(point[2]-gate.floor)>.47 then return false end
 local lateral=point[4-gate.axis]
 if lateral>=gate.low and lateral<=gate.high and math.abs(point[gate.axis]-gate.plane)<.23 then return true end
 for _,polygon in ipairs(gate.swing or {})do
  local inside=true
  for _,edge in ipairs(polygon)do
   if point[1]*edge[1]+point[3]*edge[2]>edge[3] then inside=false;break end
  end
  if inside then return true end
 end
 return false
end
function M.Public(point,door,cell,gate,nextPath)
 -- WalkDoor follows the single public grid segment from the entrance below
 -- the house to its logical door. Recessed leaves belong to the indoor leg.
 local street={door[1],door[2],door[3]+cell}
 local lead=gate.lead or 1.15
 if math.abs(point[gate.axis]-gate.plane)>lead then return false end
 if crossing(street,door,gate) then return true end
 if not nextPath then return false end
 local dx,dy,dz=point[1]-door[1],point[2]-door[2],point[3]-door[3]
 local remaining=lead-math.sqrt(dx*dx+dy*dy+dz*dz)
 return remaining>0 and ahead(door,nextPath,1,remaining,gate)
end
return M
