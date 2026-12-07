-- Extend the real doorway handoff along the measured V3 entrance aisle.
-- The ledger still transfers cargo only after physical entry is complete.
local Library=require('scheme1.Library')
local Movement=require('reborn.Movement')
local Shelf=require('scheme1.ShelfAccess')
local P={}
local function locations(w,u,b)
 local d=u.job.door
 if d.shelfRoute then return d.shelfRoute end
 local model=require('scheme1.World').Definition(b)
 local entry=model.entranceRoute or(model.routes and model.routes.entry)
 if not entry or #entry==0 then entry={model.anchors.door} end
 local claim=w.book.claims[u.job.claim]
 local source=d.kind=='pickup'
 local slots=model.castRecipe and model.castRecipe.slots or {}
 local matches={};local slotGroup
 for _,group in ipairs(source and {'output','input'} or {'input','output'})do
  for _,slot in ipairs(slots[group] or {})do
   if claim and slot.ware==claim.ware and slot.transfer then matches[#matches+1]=slot end
  end
  if #matches>0 then slotGroup=group;break end
 end
 local path={};for i,p in ipairs(entry)do path[i]=p end
 if #matches>0 then
  local n=math.min(6,math.max(1,(b.inventory[claim.ware] or 0)+(source and 0 or 1)))
  local at=matches[(n-1)%#matches+1].transfer
  local roomPath=assert(require('scheme1.Navigation').Route(Library.navigation[b.type],entry[#entry],at.feet))
  for i=2,#roomPath do path[#path+1]=roomPath[i] end
  local slot=matches[(n-1)%#matches+1]
  d.shelfYaw=at.yawDeg;d.shelfSlot={group=slotGroup,index=slot.index,ware=claim.ware,origin=slot.origin,rotation=slot.rotation,scale=slot.scale,prop=slot.prop,handL=at.handL,handR=at.handR,yawDeg=at.yawDeg}
  if source then u.job.cargoVisual=d.shelfSlot end
 end
 if #path<2 and #matches==0 then return nil end
 d.shelfRoute=path
 return path
end
local function route(w,u,b,reverse)
 local source=locations(w,u,b)
 if not source then return nil end
 if not reverse then return source end
 local result={};for i=#source,1,-1 do result[#result+1]=source[i] end
 return result
end
function P.Handoff(u,d)
 if d.shelfRoute then
  u.scheme1DoorPose={buildingId=d.buildingId,position=d.shelfRoute[#d.shelfRoute],
   direction=u.direction or 'S',nativeYaw=d.shelfYaw,transferSlot=d.shelfSlot,mode=d.kind=='pickup' and 'take' or 'put',
   timer=d.task and d.task.elapsed or 0}
 end
end
function P.Begin(w,u,b,reverse)
 local path=route(w,u,b,reverse)
 if not path then return end
 local first=path[1]
 local a={reverse=reverse,index=2,position={first[1],first[2],first[3]},direction=u.direction or'S'}
 u.job.door.physicalEntry=a
 u.scheme1DoorPose={buildingId=b.id,position=a.position,direction=a.direction}
end
function P.Advance(w,u,b,reverse)
 local d=u.job.door
 local path=route(w,u,b,reverse)
 if not path then u.scheme1DoorPose=nil;return true end
 local a=d.physicalEntry
 if not reverse and d.shelfSlot and not Shelf.Enter(w,b,u,d,path[#path])then
  u.scheme1DoorPose={buildingId=b.id,position=path[1],direction=u.direction or 'S',mode='idle'}
  u.action='idle';return false
 end
 if not a or a.reverse~=reverse then
  P.Begin(w,u,b,reverse);a=d.physicalEntry
 end
 local budget=Library.cellSize*Movement.tilesPerStep
 while budget>0 do
  local target=path[a.index]
  if not target then if reverse then d.shelfAccess=nil end;u.scheme1DoorPose=nil;return true end
  local p=a.position;local dx,dy,dz=target[1]-p[1],target[2]-p[2],target[3]-p[3]
  local distance=math.abs(dx)+math.abs(dy)+math.abs(dz)
  if distance<1e-7 then a.index=a.index+1
  else
   assert(math.abs(dx)<1e-5 or math.abs(dz)<1e-5,'carrier entrance path must be cardinal')
   if math.abs(dx)>1e-5 then a.direction=dx>0 and'E'or'W'
   elseif math.abs(dz)>1e-5 then a.direction=dz>0 and'S'or'N'end
   local step=math.min(distance,budget);local fraction=step/distance
   a.position={p[1]+dx*fraction,p[2]+dy*fraction,p[3]+dz*fraction}
   if reverse then Shelf.Moved(d,a.position[1],a.position[2],a.position[3])end
   budget=budget-step
   if step==distance then a.index=a.index+1 end
  end
 end
 u.scheme1DoorPose={buildingId=b.id,position=a.position,direction=a.direction}
 u.action='walk';return false
end
return P
