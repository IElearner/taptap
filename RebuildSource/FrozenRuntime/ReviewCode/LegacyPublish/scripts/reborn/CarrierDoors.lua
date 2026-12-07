-- Real doorway movement and hidden handoffs; no stock changes from rendering.
local Space=require('reborn.Space')
local Clock=require('reborn.TaskClock')
local D={version=18}
function D.Begin(w,u,b,kind,legacyTask)
 if not b or b.state~='complete'then return false end
 local j=u.job;local door=Space.Door(w.spatial.buildings[b.id])
 j.phase='door';j.door={buildingId=b.id,kind=kind,phase='enter',task=legacyTask}
 j.task=nil;u.inDoorway=true;u.doorHouseId=b.id
 u.hidden=nil;u.inside=nil;u.inBuildingId=nil
 u.route={{x=door.x,y=door.y}};u.routeIndex=1
 return true
end
function D.Update(w,u,move,commit)
 local j=u.job;local d=j.door;local b=w.buildings[d.buildingId]
 local physical=w.scheme1 and w.scheme1.version>=3 and require('scheme1.CarrierPresentation')or nil
 if d.phase=='enter'then
  if(d.physicalEntry or move(u))and(not physical or physical.Advance(w,u,b,false))then
   u.hidden=true;u.inside=true;u.inBuildingId=b.id;u.inDoorway=nil;u.route=nil
   d.physicalEntry=nil;u.scheme1DoorPose=nil
   d.phase='inside'
   local measured=physical and d.shelfSlot
   j.task=d.task or Clock.New(d.kind,{{name='handoff',ticks=measured and 12 or 6,contact=measured and 6 or 4}})
   d.task=nil;u.action=d.kind
  end
 elseif d.phase=='inside'then
  u.action=d.kind
  if physical and d.shelfSlot and (not d.shelfAccess or not d.shelfAccess.held)
      and not require('scheme1.ShelfAccess').Enter(w,b,u,d,d.shelfRoute[#d.shelfRoute])then return false end
  if physical then physical.Handoff(u,d);if u.scheme1DoorPose then u.scheme1DoorPose.timer=j.task.elapsed or 0 end end
  Clock.Step(j.task,commit)
  if j.task.done then
   d.phase='exit';u.hidden=nil;u.inside=nil;u.inBuildingId=nil;u.inDoorway=true
   u.route={{x=b.entrance.x,y=b.entrance.y}};u.routeIndex=1;u.action='walk'
   if physical then require('scheme1.ShelfAccess').Leave(d);physical.Begin(w,u,b,true)end
  end
 elseif d.phase=='exit'then
  if physical and not physical.Advance(w,u,b,true)then return false end
  if move(u)then
   u.inDoorway=nil;u.doorHouseId=nil;u.scheme1DoorPose=nil;j.door=nil;j.task=nil;return true
  end
 end
 return false
end
function D.Check(w)
 for _,u in pairs(w.units)do local j=u.job
  if j and j.phase=='door'then
   local d=j.door;local b=d and w.buildings[d.buildingId]
   if not b then return false,'运输工门口任务丢失'end
   if d.phase=='inside'then local p=Space.Door(w.spatial.buildings[b.id])
    if not u.hidden or not u.inside or u.inBuildingId~=b.id or u.x~=p.x or u.y~=p.y then return false,'运输工未进门便交接'end
   end
  end
 end
 return true
end
return D
