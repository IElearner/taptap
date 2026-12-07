-- A handoff owns the standing space in front of the shelf until its bearer
-- has stepped clear. Requests live with their worker or door job, including
-- across save/load. A cancelled job or a dead unit therefore owns no space.
local S={clearance=.52}
local function overlaps(a,b)
 local dx,dz=a[1]-b[1],a[3]-b[3]
 return math.abs(a[2]-b[2])<.28 and dx*dx+dz*dz<S.clearance^2
end
local function prior(other,own)
 if not other or other==own then return false end
 if not (own.counterOrder and other.counterOrder) and not overlaps(own.feet,other.feet)then return false end
 return other.held or other.tick<own.tick or(other.tick==own.tick and other.unit<own.unit)
end
function S.Enter(w,b,u,actor,feet,liveUnits)
 local own=actor.shelfAccess
 local counterOrder=b.type=='htInn' and b.state=='complete' and u.deliveryId or nil
 if counterOrder and own and own.counterOrder==counterOrder then
  -- Stock can change while this order is waiting. Its queue position stays
  -- with the delivery when the next free display slot moves within the bay.
  own.feet=feet
 elseif not own or own.counterOrder~=counterOrder or own.unit~=u.id or own.feet[1]~=feet[1] or own.feet[2]~=feet[2] or own.feet[3]~=feet[3] then
  own={feet=feet,unit=u.id,tick=w.tick,counterOrder=counterOrder};actor.shelfAccess=own
 end
 if own.held then return true end
 local worker=b.workflowActor
 if worker and worker.shelfAccess and worker.shelfAccess~=own then
  -- A level-two workshop can have two workers. The visible handoff belongs
  -- to the worker named in the lease, independently of its primary employee.
  local resident=(liveUnits or w.units)[worker.shelfAccess.unit]
   if not resident or not resident.alive or resident.inBuildingId~=b.id or resident.inDoorway
      or (liveUnits and resident.workplaceId~=b.id and resident.barracksId~=b.id) then
   worker.shelfAccess=nil
  elseif prior(worker.shelfAccess,own) then return false end
 end
 for _,id in ipairs(w.carriers)do
  local person=w.units[id];local job=person and person.job;local door=job and job.door
  if door and door.buildingId==b.id and door.shelfAccess and door.shelfAccess~=own then
   local carrier=(liveUnits or w.units)[id]
   if not carrier or not carrier.alive or door.shelfAccess.unit~=carrier.id or (liveUnits and not carrier.deliveryId)
     or (door.shelfAccess.counterOrder and carrier.deliveryId~=door.shelfAccess.counterOrder) then door.shelfAccess=nil
   elseif prior(door.shelfAccess,own) then return false end
  end
 end
 own.held=true;own.enterTick=w.tick
 return true
end
function S.Leave(actor)
 local own=actor.shelfAccess
 if own and own.held then own.departing=true else actor.shelfAccess=nil end
end
function S.Moved(actor,x,y,z)
 local own=actor.shelfAccess
 -- The inn has one narrow aisle shared by all four windows. Keep the
 -- reservation through the return to the doorway; the actor releases it as
 -- the source leaves the room. Other buildings release at the standing spot.
 if own and own.departing and not own.counterOrder and not overlaps({x,y,z},own.feet)then actor.shelfAccess=nil end
end
return S
