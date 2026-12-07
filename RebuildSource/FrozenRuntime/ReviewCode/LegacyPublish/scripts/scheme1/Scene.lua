-- Scheme one: Blender-authored pixel-style 3D art driven by the existing game.
local G=require('reborn.Game')
local W=require('scheme1.World')
local A=require('scheme1.Assets')
local Actors=require('scheme1.Actors')
local AnimalModels=require('scheme1.AnimalModels')
local LeadingMotion=require('scheme1.LeadingMotion')
local Skinned=require('scheme1.SkinnedActors')
local ProductionMotion=require('scheme1.ProductionMotion')
local ProductionWorkWindow=require('scheme1.ProductionWorkWindow')
local ConstructionMotion=require('scheme1.ConstructionMotion')
local CastStations=require('scheme1.CastStations')
local Buildings=require('scheme1.Buildings')
local Environment=require('scheme1.Environment')
local Hud=require('scheme1.Hud')
local Flow=require('reborn.Workflow43')
local Save=require('reborn.Save')
local Space=require('reborn.Space')
local Lighting=require('scheme1.Lighting')
local Library=require('scheme1.Library')
local Orbit=require('scheme1.Orbit')
local TreeWork=require('scheme1.TreeWorkVisibility')
local C=require('reborn.Catalog')
local Definitions=require('data.Definitions')
local OutdoorMotion=require('scheme1.OutdoorMotion')
local NormalPlay=require('scheme1.NormalPlay')
local KamWorkTimeline=require('scheme1.KamWorkTimeline')
local Native=require('scheme1.NativeSession')
local MoneyHouseVisual=require('scheme1.MoneyHouseVisual')
local MotionPath=require('scheme1.MotionPath')
local SceneSurface=require('scheme1.SceneSurface')
local Performance=require('scheme1.Performance')
local VisualQuality=require('scheme1.VisualQuality')
local DistantActors=require('scheme1.DistantActors')
local ServiceStock=require('scheme1.ServiceStock')
local ViewResources=require('scheme1.ViewResources')
local M={}
local function stepInterval(s)return s.native and Native.wallStepSeconds or G.stepSeconds end
local function speedMultiplier(s)
 local value=s.gameSpeed or s.replaySpeed or 1
 -- Public 1x/2x correspond to the original 2x/4x wall-clock rates.
 return s.options.releaseGame and value*2 or value
end
local function setGameSpeed(s,value)
 if value~=1 and value~=2 and(value~=4 or s.options.releaseGame)then value=1 end
 s.gameSpeed=value
 -- Save the original multiplier so old and new saves share the same meaning.
 if s.native then s.native.authority.speed=speedMultiplier(s) end
end
local function restoreGameSpeed(s)
 local value=s.native.authority.speed
 if s.options.releaseGame then value=value==4 and 2 or 1 end
 setGameSpeed(s,value)
end
local state
local receiverNode,receiver
local previousSaveName
local function bind(name,handler)
 receiver:SubscribeToEvent(name,function(_,eventType,eventData)return handler(eventType,eventData)end)
end
local function bindDrawable(s)
 if not receiver then return end
 receiver:UnsubscribeFromEvent('SceneDrawableUpdateFinished')
 receiver:SubscribeToEvent(s.scene,'SceneDrawableUpdateFinished',function()
  local machines={}
  for _,actor in pairs(s.distantMachinePoses or{})do if actor.pose.buildingView then machines[actor.pose.buildingView]=actor end end
  for _,actor in pairs(s.actors)do if actor.skinned then
   Skinned.Attach(actor,s.environment and s.environment.waterY)
   ProductionMotion.UpdateWorkpiece(actor)
   ProductionMotion.UpdateTools(actor)
   local view=actor.pose and actor.pose.buildingView
   if actor.visible and view and view.definition and view.definition.machineMotion and (not machines[view] or actor.pose.mode=='work')then machines[view]=actor end
   require('scheme1.ProductionObjectMotion').Update(actor)
  end end
  for _,view in pairs(s.buildings)do if view.definition.machineMotion then require('scheme1.ProductionMachineMotion').Apply(view,machines[view])end end
  require('scheme1.CropEffects').Update(s.cropEffects,s)
  require('scheme1.ProductionEffects').Update(s.productionEffects,s)
  for _,v in pairs(s.buildings)do if v.moneyHouse then MoneyHouseVisual.Attach(v.moneyHouse)end end
 end)
end
local function step(s)
 local started=Performance.Clock(s)
 if s.native then Native.Step(s.native,Performance.StepProfile(s)) else G.Step(s.world) end
 Performance.Record(s,'sim',started)
end
local function newNative(s, saved)
 if s.native then Native.Close(s.native)end
 if not saved and s.replay then saved=require('scheme1.ProductionScenario').Open(s.replay,s.options.roadCheckpoint)end
 s.native=saved or Native.New(s.options.campaign and{seed=s.options.seed or require('sim.StartingLayout').NextSeed(),mode=s.options.campaign,difficulty=s.options.difficulty or'normal'}or s.options.seed or 17)
 s.world=s.native.view
end
local function worldPoint(v)return v[1],v[2],v[3]end
local function snapshotPositions(s)
 local previous={}
 for id,u in pairs(s.world.units)do
  local b=u.workplaceId and s.world.buildings[u.workplaceId]
  local localActor=b and b.workflowActor
  if s.native then localActor=u.nativeActor end
  if localActor and localActor.field then
   local f=localActor.field;local scale=Library.PixelsPerMetre()
   previous[id]={x=f.x/scale,z=f.y/scale,height=f.floorY or 0,direction=f.direction,localActor=true}
  elseif u.scheme1DoorPose then
   local d=u.scheme1DoorPose;local house=s.world.buildings[d.buildingId];local cx,cz=W.Center(house)
   previous[id]={x=cx+d.position[1],z=cz+d.position[3],height=d.position[2],direction=d.direction,localActor=true}
  elseif localActor and u.inBuildingId==localActor.house and not u.inDoorway and s.world.buildings[localActor.house] then
   local cx,cz=W.Center(s.world.buildings[localActor.house])
   previous[id]={x=cx+localActor.x*W.cell/40,z=cz+localActor.y*W.cell/40,height=localActor.floorY or 0,direction=localActor.direction,localActor=true}
  else local lane=u.walkOffset or{x=0,y=0};previous[id]={x=(u.x+lane.x)*W.cell,z=(u.y+lane.y)*W.cell,direction=u.direction,localActor=false}end
 end
 s.previous=previous
end
local function cameraUpdate(s)
 local height=graphics:GetHeight()/math.max(.5,graphics:GetDPR())
 local viewKey=table.concat({s.focusX,s.focusY or .7,s.focusZ,s.yaw,s.pitch,s.span,
  s.hud and s.hud.side or 280,graphics:GetWidth(),graphics:GetHeight(),graphics:GetDPR(),s.sectionFloor or '',
  s.hud and s.hud.live and s.hud.live.bottomInset or 0,tostring(s.cutaway),s.selectedId or ''},':')
 if s.viewKey==viewKey then return end
 s.viewKey=viewKey;s.cameraDirty=true
 s.yaw,s.pitch=Orbit.Angles(s.yaw,s.pitch)
 local frame=Orbit.Frame({s.focusX,s.focusY or .7,s.focusZ},s.yaw,s.pitch,s.span,s.hud and s.hud.side or 280,height)
 local bottom=s.hud and s.hud.live and not s.hud.management and s.hud.live.bottomInset
 if bottom and bottom>0 then
  local shift=bottom*.5*s.span/height
  for axis=1,3 do
   local offset=frame.up[axis]*shift;frame.target[axis]=frame.target[axis]-offset;frame.eye[axis]=frame.eye[axis]-offset
  end
 end
 s.cameraFrame=frame
 local target=A.V(frame.target)
 s.cameraNode.position=s.sectionFloor and (target+A.V(frame.back)*.84) or A.V(frame.eye)
 s.cameraNode:LookAt(target);s.camera.orthoSize=s.span
 -- An orthographic view needs one fitted shadow frustum. Four far
 -- cascades otherwise render the entire town several times even in close-up.
 local far=frame.radius+s.span*.8+10
 s.camera.farClip=far+20
 -- The near plane cuts actual foreground geometry. The orthographic camera
 -- still moves and rotates normally while examining a covered workstation.
 s.camera.nearClip=.1
 if s.sun and(not s.shadowFar or math.abs(s.shadowFar-far)>.1)then
  s.sun.shadowCascade=CascadeParameters(far,0,0,0,.85);s.shadowFar=far
 end
 if s.sun then
  -- Map gestures must not enable a town-wide shadow pass at a zoom threshold.
  -- Contact shadows remain in the map; the inspected room keeps dynamic ones.
  s.sun.castShadows=height/s.span>=24 and(not s.native or s.cutaway and s.selectedId~=nil)
 end
end
local function focus(s,id)
 local b=s.world.buildings[id];if not b then return end
 s.followUnit=nil;s.sectionFloor=nil
 local m=W.Definition(b);s.selectedId=id;s.focusX,s.focusZ=W.Center(b)
 s.span=math.max(10,m.width*W.cell*.80,m.height*W.cell+4)
 local bounds=m.bounds
 if bounds then
  local ratio=(graphics:GetWidth()/math.max(.5,graphics:GetDPR())-(s.hud and s.hud.side or 280))/(graphics:GetHeight()/math.max(.5,graphics:GetDPR()))
  if s.options.productionScenario and s.cutaway then
   local y=0
   for _,key in ipairs({'work','input','output','rest','door'})do local a=m.anchors[key];if a then y=math.max(y,a[2]or 0)end end
   bounds={min=bounds.min,max={bounds.max[1],math.min(bounds.max[2],y+3),bounds.max[3]}}
  end
  local center,span=Orbit.Fit(bounds,s.yaw or 0,s.pitch or 45,ratio)
  s.focusX=s.focusX+center[1];s.focusY=center[2];s.focusZ=s.focusZ+center[3];s.span=span
 else s.focusY=.7 end
 s.focusY=s.focusY+W.BaseY(s.world,b)
 cameraUpdate(s);if s.hud then Hud.Refresh(s.hud)end
end
-- The inn is an open dining terrace. A near-plane slice through a workstation
-- removes its front row of seats, so fit the occupied floor instead of slicing.
local function focusDining(s,b)
 if not s.native or not b or b.type~='htInn' then return false end
 local m=W.Definition(b);local seats=m.anchors.seats
 if not seats or #seats==0 then return false end
 local lo,hi={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}
 for _,p in ipairs(seats)do
  lo[1]=math.min(lo[1],p[1]-1.0);hi[1]=math.max(hi[1],p[1]+1.0)
  lo[2]=math.min(lo[2],p[2]);hi[2]=math.max(hi[2],p[2]+2.0)
  lo[3]=math.min(lo[3],p[3]-1.4);hi[3]=math.max(hi[3],p[3]+1.4)
 end
 local ratio=(graphics:GetWidth()/math.max(.5,graphics:GetDPR())-(s.hud and s.hud.side or 280))/(graphics:GetHeight()/math.max(.5,graphics:GetDPR()))
 local centre,span=Orbit.Fit({min=lo,max=hi},s.yaw,s.pitch,math.max(.4,ratio))
 local x,z=W.Center(b)
 s.focusX,s.focusY,s.focusZ=x+centre[1],centre[2]+W.BaseY(s.world,b),z+centre[3]
 s.span=math.max(8.2,span);s.sectionFloor=nil;s.cutaway=true
 return true
end
local function overview(s)
 s.sectionFloor=nil;s.followUnit=nil;s.selectedId=nil
 if s.options.productionScenario or s.options.releaseGame then
  local lo,hi={math.huge,0,math.huge},{-math.huge,0,-math.huge}
  for _,id in ipairs(s.ids)do
   local b=s.world.buildings[id]
   if (b.team or'player')=='player'then
    local x,z=W.Center(b);local bounds=W.Definition(b).bounds
    lo[1]=math.min(lo[1],x+bounds.min[1]);lo[3]=math.min(lo[3],z+bounds.min[3])
    hi[1]=math.max(hi[1],x+bounds.max[1]);hi[3]=math.max(hi[3],z+bounds.max[3]);hi[2]=math.max(hi[2],bounds.max[2]+W.BaseY(s.world,b))
   end
  end
  local dpr=math.max(.5,graphics:GetDPR())
  local aspect=(graphics:GetWidth()/dpr-(s.hud and s.hud.side or 0))/(graphics:GetHeight()/dpr)
  local c,span=Orbit.Fit({min=lo,max=hi},s.yaw,s.pitch,aspect)
  s.focusX,s.focusY,s.focusZ=c[1],c[2],c[3];s.span=span*1.04
 else
  s.focusX,s.focusY,s.focusZ=s.world.width*W.cell*.5,.7,s.world.height*W.cell*.5;s.span=s.world.height*W.cell*.83
 end
 cameraUpdate(s);s.visualDirty=true
end
local function interpolation(previous,x,z,alpha)
 if not previous or math.abs(previous.x-x)+math.abs(previous.z-z)>1 then return x,z end
 local dx,dz=x-previous.x,z-previous.z;local budget=(math.abs(dx)+math.abs(dz))*alpha
 local px,pz=previous.x,previous.z
 local function move(delta)
  local n=math.min(math.abs(delta),budget);budget=budget-n;return n*(delta>=0 and 1 or-1)
 end
 if previous.direction=='E'or previous.direction=='W'then px=px+move(dx);pz=pz+move(dz)
 else pz=pz+move(dz);px=px+move(dx)end
 return px,pz
end
local function interpolatedPoint(s,previous,x,z,alpha)
 if s.native then return x,z end
 return interpolation(previous,x,z,alpha)
end
-- One authoritative tick may include a turn or a stair landing. Sample its
-- recorded segments, then face the segment being drawn rather than an old heading.
local function movementPose(s,u,p,previous,alpha,trace,houseId)
 local active=trace and trace.tick==s.world.tick
 if p.mode~='walk'and not(active and alpha<(trace.elapsed or 0)-1e-8)then return p end
 local at,yaw,stairs
 local cx,cz
 if active and trace.space=='local'and houseId and s.world.buildings[houseId]then
  cx,cz=W.Center(s.world.buildings[houseId])
 end
 if active then at,yaw,stairs=MotionPath.Sample(trace,alpha,previous,cx,cz)end
 if at then
  if cx then at[1],at[3]=at[1]+cx,at[3]+cz end
  if trace.grid then at[2]=p.position[2]end
  p.position=at;p.nativeYaw=yaw or p.nativeYaw;p.stairDirection=stairs;p.mode='walk'
  -- Keep gait phase advancing on interior stairs and door transfers, where the
  -- source grid remains stationary. Subtract the unrendered part of this tick.
  local walked,remaining=0,0
  for _,part in ipairs(trace.parts)do
   local dx,dy,dz=part.to[1]-part.from[1],part.to[2]-part.from[2],part.to[3]-part.from[3]
   local length=math.sqrt(dx*dx+dy*dy+dz*dz);local prior=walked
   local duration=part.untilTime-prior
   remaining=remaining+length*(1-math.max(0,math.min(1,(alpha-prior)/math.max(1e-8,duration))))
   walked=part.untilTime
  end
  local a=u.nativeActor
  if a and not trace.grid then p.distance=math.max(0,(a.distance or 0)/Library.PixelsPerMetre()-remaining)end
 elseif previous then
  local target=p.position;local dy=target[2]-(previous.height or target[2])
  local dx,dz=target[1]-previous.x,target[3]-previous.z
  if dx*dx+dz*dz+dy*dy<9 then
   p.position={previous.x+dx*alpha,(previous.height or target[2])+dy*alpha,previous.z+dz*alpha}
   p.nativeYaw=dx*dx+dz*dz>1e-10 and math.deg(math.atan(dx,dz))or nil
   p.stairDirection=math.abs(dy)>.001 and(dy>0 and'up'or'down')or nil
  end
 end
 return p
end
local function slotFacing(worker,slots,fallback)
 local slot=slots and slots[1];if not slot then return fallback end
 local dx,dz=slot[1]-worker[1],slot[3]-worker[3]
 return math.abs(dx)>math.abs(dz)and(dx>0 and'E'or'W')or(dz>0 and'S'or'N')
end
local function changingUtensil(s,u,meal,task)
 if not task or task.phase~='eat' or (task.count or 0)<2 then return false end
 -- The source menu serves wine once, after bread/meat and before fish.
 if meal.foodWare=='wtWine' then return true end
 if meal.foodWare~='wtSaltFish' or not s.native then return false end
 local start=s.world.tick-(meal.elapsedTicks or 0)
 local appearance=s.appearances and s.appearances[u.id]
 if appearance and appearance.diningStart==start and appearance.diningInn==meal.innId then return appearance.followedWine end
 local followedWine=false
 local events=s.native.authority.events
 for i=#events,1,-1 do
  local e=events[i]
  if e.tick<start and e.kind=='foodConsumed' and e.unitId==u.id then
   followedWine=e.sourceId==meal.innId and e.ware=='wtWine'
   break
  end
 end
 if appearance then appearance.diningStart=start;appearance.diningInn=meal.innId;appearance.followedWine=followedWine end
 return followedWine
end
local function beginDiningClock(appearance,p,receipt)
 local bridge=p.mode=='dine' and Skinned.DiningBridge(appearance.definition,p)
 if not bridge or not receipt then appearance.courseClock=nil;p.dineClockAge=nil;return end
 local clock=appearance.courseClock
 if not clock or clock.receipt~=receipt then clock={receipt=receipt,delay=0};appearance.courseClock=clock end
 local duration=p.dineDuration
 if not duration or duration<=bridge.duration then return end
 p.dineClockAge=clock.heldAge or math.max(0,p.dineAge-clock.delay)*duration/math.max(.001,duration-clock.delay)
 return clock,bridge.duration
end
local function finishDiningClock(clock,p,bridgeDuration,held)
 if not clock then return end
 if held and p.dineClockAge<bridgeDuration then
  clock.heldAge=clock.heldAge or clock.displayedAge or 0
 elseif not held then
  if clock.heldAge then
   -- Resume at the exact retained pose, still landing at the end of these same 116 source ticks.
   clock.delay=math.max(0,(p.dineAge-clock.heldAge)/(1-clock.heldAge/p.dineDuration))
   clock.heldAge=nil
  end
  clock.displayedAge=p.dineClockAge
 end
end
local function flatPose(s,u)
 local b=u.workplaceId and s.world.buildings[u.workplaceId];local m=b and W.Definition(b)
 -- A paused frame already showed this tick's endpoint. Do not replay its
 -- earlier path when the public pause button resets the accumulator.
 if s.world.paused then s.motionPoseEndpointTick=s.world.tick end
 local clockAlpha=s.world.paused and 0 or math.min(1,s.accumulator/stepInterval(s))
 local alpha=(s.world.paused or s.motionPoseEndpointTick==s.world.tick)and 1 or clockAlpha
 local previous=s.previous[u.id]
 local lane=not u.inBuildingId and not u.inDoorway and u.walkOffset or{x=0,y=0}
 local point=u.siteFeet and {table.unpack(u.siteFeet)}or{(u.x+lane.x)*W.cell,0,(u.y+lane.y)*W.cell}
 local mode=u.action=='walk'and'walk'or'idle';local direction=u.direction or'S'
 local cargo=type(u.carry)=='table'and u.carry.ware or u.carry
 local p={position=point,mode=mode,direction=direction,time=s.time,visible=u.alive,carry=cargo,
  cargoVisual=u.job and u.job.cargoVisual,buildingKind=b and b.type,buildingView=b and s.buildings[b.id],military=u.squadId~=nil or s.native~=nil and (Definitions.units[u.type] or{}).isSoldier==true}
 if s.native and mode=='walk' then
  local dx,dz=u.x-(u.previousX or u.x),u.y-(u.previousY or u.y)
  if dx*dx+dz*dz>1e-10 then p.nativeYaw=math.deg(math.atan(dx,dz)) end
 end
 local source=u.job and s.world.buildings[u.job.sourceId]
 if p.cargoVisual and p.cargoVisual.sourceRecipe then
  p.cargoSourceKind=p.cargoVisual.sourceKind;p.cargoSourceRecipe=p.cargoVisual.sourceRecipe
 elseif source then p.cargoSourceKind=source.type;p.cargoSourceRecipe=CastStations.Key(source.type,W.Definition(source).castRecipe)end
 if u.waitPosition then p.position=u.waitPosition;p.direction=u.waitDirection or p.direction;p.nativeYaw=nil;return p end
 local ownRoom=u.meal and u.nativeActor and b and u.nativeActor.house==b.id and u.inBuildingId==b.id
 if u.meal and not ownRoom then
  local meal=u.meal;local inn=s.world.buildings[meal.innId]
  local a=u.nativeActor
  local diningTransition=a and a.house==meal.innId and(a.mode=='dineStart'or a.mode=='dineRise')
  if inn and meal.seat and(meal.phase=='eat'or meal.phase=='choose'or diningTransition)then
   local model=W.Definition(inn);local at=model.castRecipe.dining[meal.seat];local x,z=W.Center(inn)
   local enter=diningTransition and a.mode=='dineStart'and(not a.finished or a.updated==s.world.tick)
   local rising=diningTransition and a.mode=='dineRise'
   local progress=(enter or rising)and math.min(1,(s.world.paused and a.timer or math.max(0,(a.timer or 0)-1+alpha))/6)or 1
   local seated=rising and 1-progress or progress
   local approach=model.anchors.seatApproaches[meal.seat]
   local task=u.hungerTask
   local entryWine=false
   if task and not meal.foodWare then
    local pantry=s.native and s.native.authority.buildings[meal.innId]or inn
    for _,ware in ipairs(Definitions.chinese.foodWares)do
     local reserved=pantry.reservedOut and pantry.reservedOut[ware] or 0
     if (pantry.inventory[ware] or 0)>reserved then entryWine=ware=='wtWine';break end
    end
   end
   local fraction=seated
   if enter or rising then
    local appearance=s.appearances and s.appearances[u.id]
    local definition=appearance and appearance.definition or Skinned.Definition(u.type,b and b.type)
    fraction=require('scheme1.DiningRepairs').SeatFraction(definition,meal.seat,meal.foodWare=='wtWine'or not meal.foodWare and entryWine,seated)
   end
   local target={x+approach[1]+(at.feet[1]-approach[1])*fraction,approach[2]+(at.feet[2]-approach[2])*fraction,z+approach[3]+(at.feet[3]-approach[3])*fraction}
   local d={position=target,mode='dine',visible=u.alive,time=s.time,dineAge=((meal.elapsedTicks or 0)+clockAlpha)*G.stepSeconds,
    dineSeat=meal.seat,dineWare=meal.foodWare,dineDuration=meal.durationTicks and meal.durationTicks*G.stepSeconds,
    dineSwitch=changingUtensil(s,u,meal,task),dineAwaiting=task and task.phase~='eat',dineEntryWine=entryWine,
    dineReceipt=task and task.phase=='eat' and s.world.tick-(meal.elapsedTicks or 0) or nil,
    dineInterior=true,dineProgress=(enter or rising)and progress or nil,dineRising=rising,
    direction=model.seatFacing[meal.seat],nativeYaw=at.yawDeg,seatHeight=at.seatHeightAboveFloor,
    buildingKind=inn.type,stationProfile=model.castRecipe,
    diningItem=s.buildings[inn.id] and s.buildings[inn.id].dining and s.buildings[inn.id].dining[meal.seat]}
   return movementPose(s,u,d,previous,alpha,a and a.traversal,inn.id)
  end
  if meal.room and meal.position then
   local house=s.world.buildings[meal.room]
   if house then
    local x,z=W.Center(house);p.position={x+meal.position[1],meal.position[2],z+meal.position[3]}
    p.mode=u.action=='walk'and'walk'or'idle';p.visible=u.alive;p.carry=nil;p.dineInterior=house.type=='htInn';p.buildingKind=house.type
    local mealActor=u.nativeActor;p.direction=mealActor and mealActor.direction or p.direction;p.nativeYaw=nil
    return movementPose(s,u,p,previous,alpha,mealActor and mealActor.traversal,meal.room)
   end
  end
  p.visible=u.alive and not u.hidden;p.carry=nil
  point[1],point[3]=interpolatedPoint(s,previous,point[1],point[3],alpha)
  return movementPose(s,u,p,previous,alpha,u.walkPath)
 end
 if b then
  p.stationProfile=CastStations.Station(b.type,C.Recipe(b))
  p.kamWork=b.kamWork or KamWorkTimeline.FromClock(b.type,C.Recipe(b),b.task,clockAlpha)
  local ticks=b.task and b.task.elapsed or (b.workflowActor and b.workflowActor.timer) or 0
  if s.native and u.task and u.task.kind=='gather'then ticks=u.task.elapsed or 0 end
  if s.native and u.task and u.task.kind=='production' and u.task.stage=='processing' then
   ticks=u.task.totalTicks or 0
   local stages=s.native.authority.units[u.id].task.stages
   local duration=0
   for _,stage in ipairs(stages)do duration=duration+stage.ticks end
   p.workDuration=duration*G.stepSeconds
   -- An explicit change of avatar clip starts its own playback interval.
   -- Keep one clip continuous through any number of original house stages.
   local clips=p.stationProfile and p.stationProfile.phaseClips
   if clips and p.kamWork then
    local definition=Skinned.Definition(u.type,b.type)
    local elapsed=p.kamWork.stageElapsedTicks
    duration=stages[p.kamWork.stageIndex].ticks
    local function mapped(action)
     local name=clips[action]
     if name and definition then
      name=definition.clipAliases[name] or name
      if definition.clips[name] then return name end
     end
     return p.stationProfile.clip
    end
    local active=mapped(p.kamWork.action)
    for i=p.kamWork.stageIndex-1,1,-1 do
     if mapped(stages[i].action)~=active then break end
     elapsed=elapsed+stages[i].ticks
     duration=duration+stages[i].ticks
    end
    for i=p.kamWork.stageIndex+1,#stages do
     if mapped(stages[i].action)~=active then break end
     duration=duration+stages[i].ticks
    end
    ticks=elapsed
    p.workDuration=duration*G.stepSeconds
   end
  end
  p.workElapsed=ticks*G.stepSeconds+clockAlpha*G.stepSeconds
  if s.native and p.kamWork and u.task and u.task.kind=='production'and u.task.stage=='processing'then
   local definition=Skinned.Definition(u.type,b.type)
   local task=s.native.authority.units[u.id].task
   local clip,elapsed,duration=ProductionWorkWindow.At(task,p.stationProfile,definition,
    CastStations.Key(b.type,p.stationProfile),p.kamWork.stageIndex,ProductionWorkWindow.ElapsedTicks(p.kamWork,clockAlpha))
   if clip then
    p.productionWorkClip=clip;p.workElapsed=elapsed*G.stepSeconds;p.workDuration=duration*G.stepSeconds
   end
  end
 end
 if u.type=='utBuilder' and not b then
  local mobile=CastStations.Data().mobileRoles.utBuilder
  p.stationProfile=mobile;p.tools=mobile.tools;p.toolsHeld={u.shovelHeld~=false};p.activeTool=1
  p.buildingView=s.builderStand and {tools={s.builderStand}} or nil
  if u.shovelMode then p.mode=u.shovelMode;p.timer=u.shovelTimer;p.direction='S' end
  if s.world.normalVersion and u.state=='hammer' then
   local house=s.world.buildings[u.constructionId]
   local crew=house and house.site and house.site.crew[u.id]
   local clip=Skinned.Definition('utBuilder').clips.house_hammer
   if crew and clip then
    p.mode='work';p.stationProfile={clip='house_hammer'};p.tools={clip.attachment};p.toolsHeld={true};p.buildingView=nil
    p.workClock={elapsed=((crew.ticks or 0)+clockAlpha)*G.stepSeconds,contact=.5,duration=1.1}
   end
  end
 end
 if p.military and (u.action=='train' or u.action=='attack') then
  p.mode=u.action;local formationLane=s.world.castReview and s.world.castReview.lanes[u.squadId]
  p.motionElapsed=(formationLane and formationLane.elapsed or s.world.tick)*G.stepSeconds
 end
 if u.scheme1DoorPose then
  local d=u.scheme1DoorPose;local house=s.world.buildings[d.buildingId];local cx,cz=W.Center(house)
  point[1],point[3]=interpolatedPoint(s,previous,cx+d.position[1],cz+d.position[3],alpha)
  if d.transferSlot then
   p.transferSlot=d.transferSlot;p.buildingKind=house.type;p.stationProfile=W.Definition(house).castRecipe;p.buildingOrigin={cx,0,cz}
  end
  point[2]=d.position[2];p.mode=d.mode or 'walk';p.direction=d.direction;p.nativeYaw=d.nativeYaw;p.timer=d.timer;p.visible=u.alive
  if s.native and u.type=='utSerf'and(p.mode=='take'or p.mode=='put')then
   p.timer=require('scheme1.NativeInterior').TransferTime(u.nativeActor,u.delivery,clockAlpha)
   if d.cargoOnShelf then p.carry=nil end
  end
  p.unprofiledPut=s.native~=nil and p.mode=='put' and not d.transferSlot and p.cargoVisual~=nil
  local a=u.nativeActor
  return movementPose(s,u,p,previous,alpha,a and a.traversal,d.buildingId)
 end
 local localActor=b and b.workflowActor
  if s.native then localActor=u.nativeActor end
 if b and m and m.diningOnly and u.id==b.designPersonId then p.visible=false;return p end
 if localActor and m and m.nursery then
  p.nurseryCarry=localActor.carrySapling;p.nurseryPickupLow=localActor.nurseryPickupLow;p.nurseryPickupSide=localActor.nurseryPickupSide
  p.nurseryCan=localActor.holdsNurseryCan or false
  if m.nursery.toolGrip then
   local cx,cz=W.Center(b);local grip=m.nursery.toolGrip
   p.nurseryParkGrip={cx+grip[1],grip[2],cz+grip[3]}
   p.nurseryParkRotation=m.nursery.toolRotation or{0,0,0}
  end
 end
 if b and m and localActor and localActor.equipmentVersion==2 then
  local cx,cz=W.Center(b)
  p.toolSystem=true;p.toolsHeld=localActor.toolsHeld;p.activeTool=localActor.activeTool;p.timer=(localActor.timer or 0)+clockAlpha;p.actionDuration=localActor.motionDuration
  if not s.world.paused and(localActor.mode=='restStart'or localActor.mode=='rise')then p.timer=math.max(0,(localActor.timer or 0)-1+alpha)end;p.tools={}
  for _,station in ipairs(m.toolStations or{})do
   local t={};for k,v in pairs(station)do t[k]=v end
   t.worldGrip={cx+station.grip[1],station.grip[2],cz+station.grip[3]};p.tools[#p.tools+1]=t
  end
  if m.machine then
   local at=m.machine.grip
   p.machineGrip=OutdoorMotion.MachineGrip(s.buildings[b.id],m)or{cx+at[1],at[2],cz+at[3]}
  end
 end
 if b and localActor and u.inBuildingId==b.id and not u.inDoorway then
  p.visible=Flow.ActorVisible(localActor)
  if not p.visible then return p end
  local cx,cz=W.Center(b)
  point[1],point[3]=cx+localActor.x*W.cell/40,cz+localActor.y*W.cell/40
  if localActor.transferTarget then p.transferTarget=localActor.transferTarget end
  p.transferSlot=localActor.transferSlot;p.transferSourceVisual=localActor.transferSourceVisual;p.buildingOrigin={cx,0,cz};p.cargoVisual=localActor.cargoVisual
  p.cargoSourceKind=p.cargoVisual and p.cargoVisual.sourceKind or b.type
  p.cargoSourceRecipe=p.cargoVisual and p.cargoVisual.sourceRecipe or CastStations.Key(b.type,m.castRecipe)
  p.mode=localActor.mode;p.direction=localActor.direction or m.facing
  if s.native then
   local indoorRecipe=m.castRecipe or{}
   p.nativeYaw=p.mode=='walk'and localActor.walkYaw or p.mode=='rest'and indoorRecipe.rest and indoorRecipe.rest.yawDeg or p.mode=='work'and indoorRecipe.yawDeg or nil
  end
  p.benchTransfer=s.native~=nil and(p.mode=='collectOutput' or p.mode=='placeMaterial')
  point[2]=localActor.floorY or 0
  p.distance=localActor.distance*W.cell/40;p.carry=localActor.carryWare
  if localActor.mode=='work'or localActor.mode=='placeMaterial'then
   local bench=m.benchTransfer
   point[2]=(bench and bench.feet or m.anchors.work)[2];p.direction=bench and bench.facing or m.facing;p.work=bench and bench.workKind or m.workKind
   if bench then p.nativeYaw=bench.yawDeg end
   local contact=bench and bench.contact or m.anchors.contact;p.contact={cx+contact[1],contact[2],cz+contact[3]}
   p.contact=OutdoorMotion.MachineWorkGrip(s.buildings[b.id],m)or p.contact
  elseif localActor.mode=='take'then p.direction=slotFacing(m.anchors.input,m.slots.input,m.facing);point[2]=m.anchors.input[2]
  elseif localActor.mode=='collectOutput'then p.mode='take';p.direction=m.benchTransfer and m.benchTransfer.facing or m.facing;if m.benchTransfer then p.nativeYaw=m.benchTransfer.yawDeg end
  elseif localActor.mode=='put'then p.direction=slotFacing(m.anchors.output,m.slots.output,m.facing);point[2]=m.anchors.output[2]
  elseif localActor.mode=='takeTool'or localActor.mode=='returnTool'then
   local tool=m.toolStations[localActor.activeTool]
   p.direction=tool.facing
   if ProductionMotion.Bank(b.type)then p.nativeYaw=tool.yawDeg end
  elseif localActor.mode=='nurseryCare'then
   p.mode='nurseryCare';p.work='water';p.direction=m.nursery.facing or m.facing
   local contact=m.nursery.contact;p.contact=contact and{cx+contact[1],contact[2],cz+contact[3]}
  elseif localActor.mode=='nurseryTake'or localActor.mode=='nurseryReturn'then
   p.direction=m.nursery.wateringCanFacing or m.nursery.facing or m.facing
  elseif localActor.mode=='nurseryPick'then
   p.mode='take'
  elseif localActor.mode=='machineOn'or localActor.mode=='machineOff'then p.direction=m.machine.facing
  elseif localActor.mode=='rest'or localActor.mode=='restStart'or localActor.mode=='rise'then
   local rest=localActor.restProfile or m.castRecipe and m.castRecipe.rest or{}
   local feet=rest.feet or m.anchors.rest;local seat=rest.seat
   if not localActor.restProfile then seat=seat or m.anchors.restSeat end
   p.stationProfile=setmetatable({rest=rest},{__index=p.stationProfile})
   point[1],point[2],point[3]=cx+feet[1],feet[2],cz+feet[3]
   p.rest=rest.mode or m.restMode;p.direction=rest.facing or m.restFacing
   p.nativeYaw=rest.yawDeg;p.visible=p.visible and rest.visible~=false
   p.seatHeight=(rest.seatTopY or m.seatHeight)-point[2]
   if p.rest=='stand'then p.mode='idle'
   elseif seat then
    if p.rest=='idle'then p.rest='sit'end
    local ticks=rest.clip=='rest_cot_doze'and 8 or 6
    local progress=math.max(0,math.min(1,(p.timer or 0)/ticks))
    p.restProgress=p.mode=='rest'and 1 or progress
    local seated=p.mode=='restStart'and progress or p.mode=='rise'and(1-progress)or 1
    point[1],point[2],point[3]=cx+feet[1]+(seat[1]-feet[1])*seated,feet[2]+(seat[2]-feet[2])*seated,cz+feet[3]+(seat[3]-feet[3])*seated
    p.seatHeight=(rest.seatTopY or m.seatHeight)-point[2]
   end
   local contact=rest.contact or m.anchors.restContact;p.restContact=contact and{cx+contact[1],contact[2],cz+contact[3]}
  end
 else
  p.visible=u.alive and not u.hidden and not u.inside and(not u.inBuildingId or u.inDoorway)
  if u.inDoorway and m then point[2]=m.anchors.door[2]
  elseif s.world.roads[math.floor(u.x+.5)..','..math.floor(u.y+.5)]then point[2]=.045 end
  if u.action=='work'or u.action=='plant'then
   p.mode='work';p.work=m and m.workKind or'work'
   if b and b.workflow3dProfile.outdoor then
    p.outdoorWork=true;p.crouch=b.type=='htFarm'or b.type=='htForesters'
    local workDirection=({S={0,1},E={1,0},N={0,-1},W={-1,0}})[p.direction] or {0,1}
    local height=b.type=='htForesters'and .30 or b.type=='htFarm'and .45 or b.type=='htVineyard'and .95 or b.type=='htFishermans'and .10 or .8
    local reach=b.type=='htFishermans'and 1.0 or .78
    p.contact={point[1]+workDirection[1]*reach,height,point[3]+workDirection[2]*reach}
   end
   if b and b.workerJob and b.workerJob.treePlan then
    local t=b.workerJob.treePlan;local tree=s.world.resources[t.treeId]
    p.contact={t.contactX*W.cell,.8,(tree and tree.y or t.contactY)*W.cell};p.work='chop'
   end
  end
 end
 if localActor and localActor.outdoorPlan and localActor.field then
  local f=localActor.field;local plan=localActor.outdoorPlan;local scale=Library.PixelsPerMetre()
  point[1],point[3]=interpolatedPoint(s,previous,f.x/scale,f.y/scale,alpha);point[2]=f.floorY or 0
  p.outdoorPlan=plan;p.direction=plan.facing;p.nativeYaw=nil
  if s.native then p.distance=localActor.distance/scale end
  if localActor.fieldEntering or localActor.fieldReturning then
   p.mode='walk';p.direction=f.direction or plan.facing;p.outdoorWork=false;p.crouch=false
  elseif b.enabled~=false then
   p.mode='work';p.work=plan.action;p.outdoorWork=true;p.contact=plan.contact;p.crouch=plan.crouch
  else p.mode='idle';p.outdoorWork=false;p.crouch=false end
 end
 if m and m.animalWork and p.mode=='work'then
  local chosen=localActor and localActor.animalPlan
  local animal=chosen and OutdoorMotion.AnimalPose(s.world,b,m,s.buildings[b.id],s.time,chosen.index)
  if animal then
   point[2]=chosen.feet[2];p.contact=animal.contact;p.direction=animal.facing
   if animal.yawDeg then p.nativeYaw=animal.yawDeg end
   p.groomSlot,p.groomAge=animal.index,animal.age
   p.crouch=animal.crouch;p.crouchHeight=animal.crouchHeight
  else p.mode='idle'end
 end
 if s.native then
  -- Earlier branches may have applied legacy display interpolation; the
  -- authoritative route sampler below supplies all three coordinates together.
  local trace,houseId=u.walkPath,nil
  if localActor and localActor.fieldTraversal and localActor.fieldTraversal.tick==s.world.tick then trace=localActor.fieldTraversal
  elseif localActor and u.inBuildingId==localActor.house then trace=localActor.traversal;houseId=localActor.house end
  p=movementPose(s,u,p,previous,alpha,trace,houseId);point=p.position
 elseif p.mode=='walk'then
  point[1],point[3]=interpolatedPoint(s,previous,point[1],point[3],alpha)
 end
 if s.native and p.transferSlot and localActor and (p.mode=='take' or p.mode=='put'or p.mode=='placeMaterial') then
  p.transferTarget={yawDeg=p.transferSlot.yawDeg,feet=localActor.point}
 end
 if p.transferTarget and (p.mode=='take' or p.mode=='put'or p.mode=='placeMaterial') then
  p.nativeYaw=p.transferTarget.yawDeg;point[2]=p.transferTarget.feet[2]
 end
 if s.native and u.type=='utBuilder' then
  ConstructionMotion.Apply(p,u,s.world,clockAlpha)
  local t=u.task;local field=t and t.kind=='field'and s.world.fields[t.key]
  if field and u.action=='fieldwork'and p.mode=='work'then
   local rules=require('data.ConstructionRules')
   local lay=field.kind=='wine'and(t.work or 0)>=rules.wineDigTicks+rules.wineLayTicks*.5
   p.fieldAction=lay and'plantVine'or(u.visualAnimation and(u.visualAnimation.phase=='fieldDig'or u.visualAnimation.phase=='prepareDig'))and'cultivate'or nil
  end
 end
 if p.outdoorWork and u.task then
  if b.type=='htFarm'then
   local sow=u.task.script=='gsFarmerSow'
   local split=(u.task.workTicks or 1)*.3
   p.fieldAction=sow and((u.task.elapsed or 0)<split and'cultivate'or'sow')or'harvest'
   if sow and p.fieldAction=='sow'then p.workElapsed=math.max(0,p.workElapsed-split*G.stepSeconds)end
  elseif s.native and b.type=='htFishermans' and u.task.script=='gsFisherCatch' then
   local visual=u.visualAnimation
   if visual and visual.owner=='economy' and visual.taskId==u.task.id then
    p.fieldScript=u.task.script;p.fieldVisual=visual
    p.fieldTickAlpha=alpha;p.fieldTickSeconds=G.stepSeconds
   end
  elseif b.type=='htVineyard'then p.fieldAction='pickGrapes'
  elseif b.type=='htForesters'and u.task.script=='gsWoodCutterPlant'then p.plantProgress=u.task.acquired and 1 or((u.task.elapsed or 0)+clockAlpha)/math.max(1,u.task.workTicks or 1)end
 end
 if s.native and b and b.type=='htFarm' then require('scheme1.FarmerMotion').ApplyPose(p,u,b,s.world) end
 return p
end
-- Interior anchors stay in building-local metres. Add the actual ground
-- elevation exactly once after the existing work/door/stair pose is resolved.
local function pose(s,u)
 local p=flatPose(s,u)
 if not s.world.heightMap then return p end
 local room=u.inBuildingId and s.world.buildings[u.inBuildingId]
 local y=room and W.BaseY(s.world,room)or W.Ground(s.world,p.position[1],p.position[3])
 local function lift(q)return q and{q[1],q[2]+y,q[3]}end
 p.position=lift(p.position)
 for _,key in ipairs({'contact','restContact','buildingOrigin','machineGrip','nurseryParkGrip'})do p[key]=lift(p[key])end
 for _,tool in ipairs(p.tools or{})do tool.worldGrip=lift(tool.worldGrip)end
 return p
end
local function releaseAppearance(s,id)
 local actor=s.actors[id]
 if actor then
  if actor.skinned then
   Skinned.Release(actor)
   actor.attachments={};actor.proxies={}
  end
  -- The actor owns its proxy children. Work tools and spoons stay under their building.
  actor.node:Remove();s.actors[id]=nil
 end
 DistantActors.Remove(s,id)
end
local function trimDetailActors(s,keep)
 if s.cameraMoving then return end
 local count,oldest,age=0,nil,-1
 for id,actor in pairs(s.actors)do
  count=count+1
  if keep[id]then actor.lastViewUse=s.viewClock or 0
  else
   local unused=(s.viewClock or 0)-(actor.lastViewUse or 0)
   if unused>age then oldest,age=id,unused end
  end
 end
 -- The active quality's detailed residents plus a small warm set. A full tour must not
 -- retain a skin rig and its proxy mesh for every resident ever inspected.
 if oldest and (count>VisualQuality.Profile(s).actorLimit+4 or age>20)then
  local actor=s.actors[oldest]
  Actors.SetVisible(actor,false)
  if actor.skinned then Skinned.Release(actor)end
  local path=actor.visualPath
  actor.node:Remove();s.actors[oldest]=nil
  if path then cache:ReleaseResource('Model',path,false)end
 end
end
local function syncAppearances(s)
 for id,u in pairs(s.world.units) do
  -- Work and dining poses can refer to another building for a transfer or meal.
  -- A uniform belongs to the assigned workplace for the whole trip.
  local home=s.world.buildings[u.workplaceId]
  local kind=home and home.type
  local def=Skinned.Definition(u.type,kind) or require('data.Scheme1Characters').roles[u.type]
  local previous=s.appearances[id]
  local model=def and def.model
  local source=def and def.sourceSHA256
  if not previous or previous.role~=u.type or previous.building~=kind
   or previous.model~=model or previous.source~=source then
   if previous then releaseAppearance(s,id);s.visualDirty=true end
   s.appearances[id]={role=u.type,building=kind,model=model,source=source,definition=def}
  end
 end
end
local function clearServiceViews(s)
 for _,view in pairs(s.buildings or{})do
  if view.moneyHouse then MoneyHouseVisual.Dispose(view.moneyHouse);view.moneyHouse=nil end
 end
end
local function syncBuildings(s)
 local changed=false
 for _,id in ipairs(C.Keys(s.world.buildings))do
  local b=s.world.buildings[id];local view=s.buildings[id]
  if b.state~='destroyed'and(not view or view.recipeIndex~=b.recipeIndex)then
   if view then
    if Buildings.Unbatch then Buildings.Unbatch(view,true)end
    if view.moneyHouse then MoneyHouseVisual.Dispose(view.moneyHouse);view.moneyHouse=nil end
   if view.construction then require('scheme1.ConstructionView').Destroy(view.construction)end
    view.container:Remove()
   end
   if not b.workflow3dProfile then
    if s.native then b.workflow3dProfile=W.PresentationProfile(b)else W.PrepareBuilding(s.world,b)end
   end
   view=Buildings.Create(s.scene,s.world,b,s.viewResources);view.recipeIndex=b.recipeIndex;s.buildings[id]=view;changed=true
  end
 end
 for id,view in pairs(s.buildings)do
  local b=s.world.buildings[id]
  if not b or b.state=='destroyed'then
   if Buildings.Unbatch then Buildings.Unbatch(view,true)end
   if view.moneyHouse then MoneyHouseVisual.Dispose(view.moneyHouse);view.moneyHouse=nil end
   if view.construction then require('scheme1.ConstructionView').Destroy(view.construction)end
   view.container:Remove();s.buildings[id]=nil;changed=true
  end
 end
 if changed then
  s.ids=C.Keys(s.buildings);Lighting.Create(s,s.zone);s.visualDirty=true;s.rosterDirty=false
 end
 s.unitCount=0;for _,u in pairs(s.world.units)do if u.alive and(not s.native or(u.team or'player')=='player')then s.unitCount=s.unitCount+1 end end
end
local function inspectionObstructions(s)
 local selected=s.cutaway and s.selectedId and s.buildings[s.selectedId]
 if not selected then return {}end
 local key=table.concat({s.selectedId,s.focusX,s.focusY or 0,s.focusZ,s.yaw,s.pitch,s.world.nextId or 0},':')
 if s.inspectionObstructionKey==key then return s.inspectionObstructionSet end
 local function rectangle(view)
  local bounds=W.Definition(view.building).bounds
  local p=view.container.position
  local lo,hi={math.huge,math.huge},{-math.huge,-math.huge}
  for _,x in ipairs({bounds.min[1],bounds.max[1]})do
   for _,y in ipairs({bounds.min[2],bounds.max[2]})do
    for _,z in ipairs({bounds.min[3],bounds.max[3]})do
     local u,v=Orbit.Project({p.x+x,p.y+y,p.z+z},s.cameraFrame)
     lo[1],lo[2]=math.min(lo[1],u),math.min(lo[2],v)
     hi[1],hi[2]=math.max(hi[1],u),math.max(hi[2],v)
    end
   end
  end
  local center={p.x+(bounds.min[1]+bounds.max[1])*.5,p.y+(bounds.min[2]+bounds.max[2])*.5,p.z+(bounds.min[3]+bounds.max[3])*.5}
  return lo,hi,Orbit.Dot(center,s.cameraFrame.back)
 end
 local a,b,depth=rectangle(selected);local hidden={}
 for id,view in pairs(s.buildings)do if id~=s.selectedId then
  local c,d,otherDepth=rectangle(view)
  if otherDepth>depth+.3 and math.min(b[1],d[1])-math.max(a[1],c[1])>.25 and math.min(b[2],d[2])-math.max(a[2],c[2])>.25 then hidden[id]=true end
 end end
 s.inspectionObstructionKey=key;s.inspectionObstructionSet=hidden
 return hidden
end
local MeadowTufts=require('scheme1.MeadowTufts')
local Atmosphere=require('scheme1.Atmosphere')
local RiverMeadow=require('scheme1.RiverMeadow')
local function updateView(s)
 MeadowTufts.Update(s)
 RiverMeadow.Update(s)
 -- A paused town has no new poses, stock or moving mechanisms. Camera and
 -- cameraDirty handles projection/culling without rebuilding the world view.
 local waiting=s.viewLoading
 s.viewLoading=ViewResources.Pump(s.viewResources,s.cameraMoving)
 DistantActors.Trim(s)
 if s.lastRenderTime==s.time and not s.visualDirty and not s.cameraDirty and not s.detailPending and not s.exteriorPending and not waiting and not s.viewLoading then
  trimDetailActors(s,s.lastDetailActors or{});return
 end
 local reusePoses=s.poseTime==s.time and not s.visualDirty and s.poses~=nil and not waiting and not s.viewLoading
 if s.lastSyncTick~=s.world.tick or s.visualDirty then
  syncBuildings(s)
  syncAppearances(s)
  s.lastSyncTick=s.world.tick
 end
 local distant=VisualQuality.EnvironmentDistant(s,s.environment.distant)
 local moving=s.cameraMoving or false
 -- Keep the existing environment mesh set during camera gestures. Avoid
 -- changing hundreds of instance buffers on a single pinch threshold.
 if not moving or s.environment.distant==nil then Environment.SetDetail(s.environment,distant)end
 if moving and s.sun and not(s.cutaway and s.selectedId)then s.sun.castShadows=false end
 local changed=s.lastViewTick~=s.world.tick or s.visualDirty
 if changed or s.cameraDirty or waiting or s.viewLoading then
  local nearBuildings=VisualQuality.NearBuildings(s)
  local workOverviews=require('scheme1.ProductionOverview').Select(s,nearBuildings)
  local obstructions=inspectionObstructions(s)
  s.visibleDiningTables={}
  for id,view in pairs(s.buildings)do
   local wasPending=view.pendingExterior~=nil
   if wasPending and not Buildings.ReadyExterior(view,s.viewResources)then s.viewLoading=true end
   local wasNear=view.nearLoaded
   local cutaway=s.cutaway and id==s.selectedId and view.building.state=='complete'
   if view.heightRevision~=s.world.heightRevision then
    local x,z=W.Center(view.building);local y=W.BaseY(s.world,view.building)
    local old=view.container.position
    if math.abs(old.x-x)>1e-5 or math.abs(old.y-y)>1e-5 or math.abs(old.z-z)>1e-5 then
     if Buildings.Unbatch then Buildings.Unbatch(view)end
     view.container.position=Vector3(x,y,z)
    end
    view.heightRevision=s.world.heightRevision
   end
   local p=view.container.position
   if not view.cameraCenter then
    local bounds=W.Definition(view.building).bounds
    local a,b=bounds.min,bounds.max
    view.cameraCenter={(a[1]+b[1])*.5,(a[2]+b[2])*.5,(a[3]+b[3])*.5}
    view.cameraRadius=math.sqrt((b[1]-a[1])^2+(b[2]-a[2])^2+(b[3]-a[3])^2)*.5
   end
   local center=view.cameraCenter
   view.hiddenByInspection=obstructions[id]or false
   local offscreen=view.hiddenByInspection or not Orbit.InView({p.x+center[1],p.y+center[2],p.z+center[3]},s.cameraFrame,s.span,graphics:GetWidth()/graphics:GetHeight(),view.cameraRadius)
   local returning=view.renderVisible==false and not offscreen
   if offscreen and view.renderVisible~=false then
    if Buildings.Unbatch then Buildings.Unbatch(view)end
    if view.moneyHouse and s.native then
     local w=s.native.authority
     MoneyHouseVisual.Update(view.moneyHouse,w.buildings[id],w.events,s.time,false)
    end
    if view.nearLoaded then Buildings.Update(view,s.scene,s.world,s.time,false,true);view.renderDistant=true end
    Buildings.ClearOverview(view)
    A.SetCompositeEnabled(view.container,false)
   elseif returning then A.SetCompositeEnabled(view.container,true)end
   view.renderVisible=not offscreen
   -- Map detail follows the quality's bounded district budget. Inspection
   -- continues to open only its selected room; streaming stays budgeted.
   local closeExterior=nearBuildings[id]
   local overviewChanged=view.overviewWanted~=(workOverviews[id]==true);view.overviewWanted=workOverviews[id]==true
   local exteriorOnly=s.native and id~=s.selectedId and not closeExterior or s.cutaway and s.selectedId~=nil and id~=s.selectedId
   local far=(distant and not closeExterior or offscreen or exteriorOnly)and not cutaway
   local wantsDetail=not offscreen and not far
   if not wantsDetail and Buildings.CancelDetail then Buildings.CancelDetail(view)end
   if wantsDetail and not view.nearLoaded and (moving or Buildings.ReadyDetail and not Buildings.ReadyDetail(view,s.viewResources))then
    far=true;s.viewLoading=true
   end
   if not offscreen and not view.pendingExterior and(changed or overviewChanged or wasPending or returning or view.renderDistant~=far or view.cutaway~=cutaway)then
    if far and view.nearLoaded and view.moneyHouse and s.native then
     local w=s.native.authority
     MoneyHouseVisual.Update(view.moneyHouse,w.buildings[id],w.events,s.time,false)
    end
    Buildings.Update(view,s.scene,s.world,s.time,cutaway,far);view.renderDistant=far
    if s.atmosphere then Lighting.BindView(s,view)end
   end
   if wasNear~=view.nearLoaded then reusePoses=false end
   if view.renderVisible and view.serviceStock and view.serviceStock.diningPlaces and next(view.serviceStock.diningPlaces)then
    s.visibleDiningTables[#s.visibleDiningTables+1]=view
   end
  end
  s.environment.cutawayId=s.cutaway and s.selectedId or nil
  if changed then Environment.Update(s.environment)end
  s.lastViewTick=s.world.tick;s.visualDirty=false;s.cameraDirty=false
 end
 -- Detail loading can finish in a paused view. Refresh lamps after its new
 -- nearLoaded/cutaway state exists, before unchanged frames can skip updates.
 if s.atmosphere then Atmosphere.Update(s)end
 if s.lamps then Lighting.Update(s)end
 if not s.world.paused then
  for _,view in pairs(s.buildings)do
   if view.renderVisible and view.building.type=='htSwine'then
    require('scheme1.PenAnimals').Update(view,s.scene,view.building,s.time,view.renderDistant,s.world.paused)
   end
  end
 end
 for id,view in pairs(s.buildings)do
  if view.renderVisible~=false then Buildings.Animate(view,s.time)end
  if s.native and view.renderVisible~=false and view.building.type=='htMoneyHouse' and view.building.state=='complete'then
   local w=s.native.authority;local b=w.buildings[id]
   if not view.moneyHouse then view.moneyHouse=MoneyHouseVisual.Create(s.scene,view,b,w.events,s.time)end
   MoneyHouseVisual.Update(view.moneyHouse,b,w.events,s.time,view.nearLoaded)
  end
 end
 if Buildings.BatchExteriors then s.exteriorPending=Buildings.BatchExteriors(s,moving)end
 if s.builderStand then
  local u=s.world.units[s.world.castReview.builder];local item=s.builderStand
  if not u.shovelHeld then item.tool.position=item.park;item.tool.rotation=item.rotation;item.tool.scale=item.scale end
  A.SetCompositeEnabled(item.tool,not u.shovelHeld)
 end
 local poses,candidates,detailActors=reusePoses and s.poses or{}, {}, {}
 local displayWidth,displayHeight=graphics:GetWidth(),graphics:GetHeight()
 local displayAspect=displayWidth/displayHeight
 local quality=VisualQuality.Profile(s)
 local projectedHeight=VisualQuality.ActorPixels(s)
 local previousDetail=s.lastDetailActors or{}
 TreeWork.Begin(s.environment.treeWork)
 for id,u in pairs(s.world.units)do
  local p=poses[id]
  if not reusePoses or not p then
   p=pose(s,u)
   local stride=p.mode=='walk'and Skinned.WalkStride(s.appearances[id].definition,p)or nil
   DistantActors.Distance(s,id,p,stride);poses[id]=p
  end
  local room=u.inBuildingId and s.buildings[u.inBuildingId]
  p.inView=p.visible and not(room and room.hiddenByInspection)and Orbit.InView(p.position,s.cameraFrame,s.span,displayAspect,3.5)
  local threshold=previousDetail[id]and quality.actorExit or quality.actorEnter
  p.actorPixels=projectedHeight
  if not s.environment.distant and s.span<=36 then TreeWork.Consider(s.environment.treeWork,id,p,s.focusX,s.focusZ,s.followUnit or s.selectedUnitId)end
  if p.inView and projectedHeight>=threshold then
   local priority=id==s.followUnit and -2 or u.inBuildingId==s.selectedId and s.selectedId~=nil and -1 or 0
   candidates[#candidates+1]={id=id,priority=priority,distance=(p.position[1]-s.focusX)^2+(p.position[3]-s.focusZ)^2}
  end
 end
 TreeWork.Flush(s.environment,s.cameraFrame,s.span)
 table.sort(candidates,function(a,b)
  if a.priority~=b.priority then return a.priority<b.priority end
  if a.distance~=b.distance then return a.distance<b.distance end
  return a.id<b.id
 end)
 for i=1,math.min(quality.actorLimit,#candidates)do detailActors[candidates[i].id]=true end
 local created=0;s.detailPending=false
 -- Select by focus priority and distance, rather than table iteration order.
 if not moving then
  for _,candidate in ipairs(candidates)do
   local id=candidate.id
   if detailActors[id] and not s.actors[id]then
    local appearance=s.appearances[id];local u=s.world.units[id]
    local d=appearance.definition
    local ready=require('scheme1.SkinnedActors').ReadyPose(d,poses[id],s.viewResources)
    if ready then
     local actor=Actors.CreateTown(s.scene,u.type,appearance.building)
     actor.node.name='Unit-'..id;actor.distance=0;actor.lastViewUse=s.viewClock or 0
     s.actors[id]=actor;created=1
    end
    break
   end
  end
 end
 for id,u in pairs(s.world.units)do
  local actor=s.actors[id];local p=poses[id]
  if p.mode=='dine' and u.meal then
   local room=s.buildings[u.meal.innId];local i=u.meal.seat
   p.diningItem=ServiceStock.DiningSeat(room,i) or (room and room.dining and room.dining[i])
  end
  local guest=s.guests[id]
  if guest then
   local b=s.world.buildings[guest.buildingId];local m=W.Definition(b);local at=m.anchors.seats[guest.seat]
   local x,z=W.Center(b);local seat=m.castRecipe and m.castRecipe.dining[guest.seat]
   at=seat and seat.feet or at
   p={diningItem=s.buildings[b.id].dining and s.buildings[b.id].dining[guest.seat],visible=true,position={x+at[1],at[2],z+at[3]},direction=m.seatFacing[guest.seat],nativeYaw=seat and seat.yawDeg,mode='dine',
    rest='tea',seatHeight=seat and seat.seatHeightAboveFloor or m.seatHeight-at[2],time=s.time,
    buildingKind=b.type,stationProfile=m.castRecipe}
  end
  local inView=p.inView
  if inView==nil then inView=p.visible and Orbit.InView(p.position,s.cameraFrame,s.span,displayAspect,3.5)end
  local appearance=s.appearances[id]
  if inView and p.mode=='dine' and p.dineSeat then
   if appearance.warmDiningSeat~=p.dineSeat then
    Skinned.WarmDiningBridge(appearance.definition,p.dineSeat,s.viewResources);appearance.warmDiningSeat=p.dineSeat
   end
  else appearance.warmDiningSeat=nil end
  local courseClock,bridgeDuration=beginDiningClock(appearance,p,p.dineReceipt)
  local close=inView and detailActors[id] and true or false
  local heldForReady=false
  if close and not require('scheme1.SkinnedActors').ReadyPose(s.appearances[id].definition,p,s.viewResources)then
   heldForReady=actor and actor.skinned and actor.visible==true and p.visible==true or false
   s.detailPending=true;close=false
  end
  -- Retain the instanced person until its detailed rig is ready. Camera
  -- movement never synchronously constructs an entire crowd of high meshes.
  if close and not actor then s.detailPending=not moving or s.detailPending;close=false end
  local livestock=p.carry=='wtPig'and'pig'or p.carry=='wtHorse'and'horse'
  if livestock then p.carry=nil;p.leading=true end
  local actorDistant=not inView or not close and not heldForReady and DistantActors.Update(s,u,p,appearance.definition)
  if inView and p.visible and actorDistant and actor and actor.skinned and actor.visible then
   local far=s.distantActors[id]
   if not far or not s.distantGroups[far]then
    -- Camera LOD changes also wait for a complete replacement before hiding.
    heldForReady=true;actorDistant=false;s.detailPending=true
   end
  end
  if not inView then DistantActors.Hide(s,id)end
  if not actorDistant and not actor then actor=Actors.CreateTown(s.scene,u.type,appearance.building);actor.node.name='Unit-'..id;actor.distance=0;s.actors[id]=actor;created=created+1 end
  if close or heldForReady then DistantActors.Hide(s,id)end
  if livestock and inView then
   local follower=s.followers[id]
   if not follower or follower.kind~=livestock then
    if follower then follower.node:Remove() end
    local walking=AnimalModels.Led(livestock)
    if walking then follower=LeadingMotion.Create(s.scene,livestock,walking,id)
    else
     local definition=require('data.Scheme1Characters').animals[livestock]
     follower={node=A.Prefab(s.scene,definition.prefab,nil,'Livestock-'..id),kind=livestock}
    end
    s.followers[id]=follower
   end
   if follower.d then LeadingMotion.Update(follower,p,not close)
   else
    A.SetCompositeEnabled(follower.node,p.visible)
    local heading=({S=0,E=90,N=180,W=270})[p.direction]or 0
    local rotation=Quaternion(0,heading,0);local behind=rotation*Vector3(0,0,-.95)
    follower.node.position=A.V(p.position)+behind;follower.node.rotation=rotation
    for i,name in ipairs({'LegFrontL','LegFrontR','LegHindL','LegHindR'})do
     local leg=follower.node:GetChild(name,true)
     if leg then leg.rotation=Quaternion(p.mode=='walk'and math.sin(s.time*9+i%2*math.pi)*22 or 0,0,0)end
    end
   end
  elseif s.followers[id] then
   local follower=s.followers[id]
   if follower.d then LeadingMotion.Hide(follower) else A.SetCompositeEnabled(follower.node,false) end
  end
  if actor and p.mode=='walk'and actor.lastPosition then
   local dx,dz=p.position[1]-actor.lastPosition[1],p.position[3]-actor.lastPosition[3]
   local d=math.sqrt(dx*dx+dz*dz);if d<1 then actor.distance=actor.distance+d end
  end
  if actor then
   actor.heldForReady=heldForReady
   if close or heldForReady then actor.lastViewUse=s.viewClock or 0 end
   actor.lastPosition=p.position;p.distance=p.distance or actor.distance
   if not heldForReady then
    if actorDistant then Actors.SetVisible(actor,false)else Actors.Update(actor,p)end
   end
  end
  finishDiningClock(courseClock,p,bridgeDuration,inView and (heldForReady or s.distantHeldForReady and s.distantHeldForReady[id]))
 end
 for _,view in ipairs(s.visibleDiningTables or{})do ServiceStock.SyncDiningUtensils(s,view)end
 s.lastDetailActors=detailActors;trimDetailActors(s,detailActors)
 s.poses=poses;s.poseTime=s.time
 if s.hud and s.hud.game then require('game.UnitThoughts').Update(s,poses)end
 s.lastRenderTime=s.time
end
local function buildWorld(s)
 Performance.Close(s)
 SceneSurface.Dispose(s.sceneSurface);s.sceneSurface=nil
 s.visualDirty=true;s.cameraDirty=true;s.viewKey=nil;s.poses=nil;s.poseTime=nil
 s.lastRenderTime=nil;s.lastViewTick=nil;s.lastSyncTick=nil
 s.inspectionReturn=nil;s.cutaway=false
 s.viewResources=ViewResources.New();s.viewLoading=false;s.exteriorPending=false
 s.actorLodUsage={};s.distantPoses={};s.lastDetailActors=nil
 if not s.backgroundFinishMs then s.backgroundFinishMs=cache:GetFinishBackgroundResourcesMs()end
 cache:SetFinishBackgroundResourcesMs(2)
 s.scene=Scene();s.scene:CreateComponent('Octree')
 s.buildingAtmosphere=nil
 if Library.version>=3 then
  local zone,sun=VisualQuality.Create(s.scene)
  s.zone=zone;s.sun=sun;s.shadowFar=nil
  cache:SetMemoryBudget('Model',96*1024*1024)
 else
 local lg=s.scene:CreateChild('LightGroup',LOCAL)
 local zone=lg:CreateComponent('Zone')
 if zone then
  zone.boundingBox=BoundingBox(Vector3(-1000,-100,-1000),Vector3(1000,500,1000))
  zone.ambientSource=AMBIENT_COLOR;zone.ambientColor=Color(.10,.13,.16)
  zone.fogColor=Color(.32,.41,.25);zone.depthFogStart=350;zone.depthFogEnd=700
  zone.bloomWeight=0;zone.bloomThreshold=8;zone.tonemapMode=TONEMAP_MODE_ACES
 end
 local sunNode=lg:CreateChild('Sun',LOCAL);sunNode.direction=Vector3(.35,-1,-.45)
 local sun=sunNode:CreateComponent('Light');sun.lightType=LIGHT_DIRECTIONAL
 sun.brightness=2.15;sun.color=Color(1,.92,.78);sun.castShadows=true
 s.sun=sun;s.shadowFar=nil
 sun.shadowBias=BiasParameters(.00015,.35)
 renderer.shadowMapSize=2048;renderer.shadowQuality=SHADOWQUALITY_PCF_24BIT
 renderer.textureFilterMode=FILTER_NEAREST
  s.zone=zone
 end
 s.environment=Environment.Create(s.scene,s.world,s.options.environmentAtmosphere==true,s.options.environmentDetail)
 s.atmosphere=nil
 if s.options.environmentAtmosphere then
  s.atmosphere=Atmosphere.Create(s)
 end
 s.cropEffects=require('scheme1.CropEffects').Create(s.scene)
 s.productionEffects=require('scheme1.ProductionEffects').Create(s.scene)
 s.buildings={};s.actors={};s.guests={};s.followers={};s.distantActors={};s.distantHorses={};s.distantWeapons={};s.distantProps={};s.motionDistances={};s.actorLodGroups={};s.distantGroups={};s.appearances={};s.ids={};s.unitCount=0;s.builderStand=nil;s.mapDetailSelection=nil
 for _,id in ipairs(s.world.workflowTown and s.world.workflowTown.buildingIds or C.Keys(s.world.buildings))do
  local b=s.world.buildings[id];s.buildings[id]=Buildings.Create(s.scene,s.world,b,s.viewResources);s.buildings[id].recipeIndex=b.recipeIndex;s.ids[#s.ids+1]=id
  for i,uid in ipairs(b.diners or{})do s.guests[uid]={buildingId=id,seat=i}end
 end
 for _,u in pairs(s.world.units)do if u.alive and(not s.native or(u.team or'player')=='player')then s.unitCount=s.unitCount+1 end end
 Lighting.Create(s,s.zone)
 if s.world.castReview then
  local stand=s.world.castReview.builderStand
  if stand then
   local t=CastStations.Data().mobileRoles.utBuilder.tools[1]
   local root=s.scene:CreateChild('BuilderToolStand',LOCAL);root.position=Vector3(stand.x*W.cell,0,stand.y*W.cell)
   local rack=A.Prefab(s.scene,t.rackPrefab,root,'ShovelRack');rack.position=A.V(t.grip)
   local shovel=A.Prop(s.scene,t.prop,root);shovel.position=A.V(t.grip);shovel.rotation=Quaternion(table.unpack(t.parkRotation))
   s.builderStand={tool=shovel,park=shovel.position,rotation=shovel.rotation,scale=shovel.scale}
  end
 end
 s.cameraNode=s.scene:CreateChild('Camera',LOCAL);s.camera=s.cameraNode:CreateComponent('Camera')
 s.camera.orthographic=true;s.camera.nearClip=.1;s.camera.farClip=1200
 s.camera.viewMask=2147483647 -- Exclude pick-only copies of batched exteriors.
 s.viewport=Viewport:new(s.scene,s.camera);renderer:SetViewport(0,s.viewport)
 snapshotPositions(s)
 if s.options.productionScenario then overview(s)else focus(s,s.ids[11]or s.ids[1])end
 updateView(s);bindDrawable(s)
 if s.hud and s.options.nativeResolution~=true then s.sceneSurface=SceneSurface.Create(s.viewport,s.hud.root,s.options.renderLongEdge)end
end
local function rememberInspection(s)
 if s.inspectionReturn then return end
 local h=s.hud and s.hud.live
 s.inspectionReturn={focusX=s.focusX,focusY=s.focusY,focusZ=s.focusZ,yaw=s.yaw,pitch=s.pitch,span=s.span,
  selectedId=nil,cutaway=false,sectionFloor=nil,followUnit=nil,
  tab=h and h.tab,drawer=h and h.drawer}
end
local function leaveInspection(s)
 local old=s.inspectionReturn
 if not old then
  if not s.cutaway and not s.sectionFloor then return false end
  s.cutaway=false;s.sectionFloor=nil;s.selectedId=nil;s.followUnit=nil
  cameraUpdate(s);s.visualDirty=true;return true
 end
 s.inspectionReturn=nil
 for _,key in ipairs({'focusX','focusY','focusZ','yaw','pitch','span','selectedId','cutaway','sectionFloor','followUnit'})do s[key]=old[key]end
 if s.hud and s.hud.live then s.hud.live.tab=old.tab;s.hud.live.drawer=old.drawer;Hud.Resize(s.hud)end
 cameraUpdate(s);s.visualDirty=true;if s.hud then Hud.Refresh(s.hud)end
 return true
end
local function action(kind,value)
 local s=state;if not s then return end
 if kind=='sourceCommand'and s.native then
  local ok,why=NormalPlay.SourceCommand(s,value)
  s.message=ok and'已下达命令。'or require('ui.Labels').Translate(why or'无法执行此命令。')
  s.messageUntil=s.world.tick+50;s.visualDirty=true;s.rosterDirty=true
  if s.hud then s.hud.listKey=nil;Hud.Refresh(s.hud)end
  return ok,why
 elseif kind=='armyCommand'and s.native then
  local ids=NormalPlay.SelectedTroops(s)
  if #ids==0 then s.message='请先选择一支队伍。';return end
  if value=='hold'or value=='stop'then return action('sourceCommand',{kind=value,unitIds=ids})end
  NormalPlay.Begin(s,'armyPoint',{order=value,unitIds=ids});s.message=value=='attackMove'and'点击敌军目标或选择进攻方向。'or'点击地图选择目的地。'
  s.hud.drawer=false;Hud.Resize(s.hud);return
 elseif kind=='gameSpeed'then
  local nextSpeed=s.gameSpeed==1 and 2 or 1
  if not s.options.releaseGame and s.gameSpeed==2 then nextSpeed=4 end
  setGameSpeed(s,nextSpeed)
  Hud.Refresh(s.hud);return
 elseif kind=='mapFocus'then
  leaveInspection(s)
  s.focusX,s.focusY,s.focusZ=value.x*W.cell,.7+W.Ground(s.world,value.x*W.cell,value.y*W.cell),value.y*W.cell;s.followUnit=nil;cameraUpdate(s);return
 elseif kind=='returnToMenu'then
  if s.options.onExit then s.options.onExit()end;return
 elseif kind=='restartCampaign'and s.native then
  if s.options.onRestart then local w=s.native.authority;s.options.onRestart({mode=w.campaign and w.campaign.mode or'peace',difficulty=w.difficulty,seed=w.seed})end
  return
 elseif kind=='loadSlot'and s.native then
  local loaded,message,_,savedCamera=require('game.Persistence').Read(value)
  if not loaded then s.message=message;return false,message end
  require('game.Interface').CloseDialog(s.hud)
  NormalPlay.Cancel(s);clearServiceViews(s);s.scene:Clear();newNative(s,loaded)
  s.options.peace300Review=nil
  s.selectedId=nil;s.selectedUnitId=nil;s.followUnit=nil;s.accumulator=0;s.time=s.world.tick*G.stepSeconds
  buildWorld(s)
  if savedCamera then for key,v in pairs(savedCamera)do s[key]=v end end
  restoreGameSpeed(s);s.lastAutoSave=s.world.tick
  s.loadFailure=nil;s.hud.loadErrorShown=nil;s.hud.listKey=nil;s.hud.resultShown=nil;s.message='进度已载入。';s.messageUntil=s.world.tick+60
  ViewResources.BeginEntry(s);Hud.Refresh(s.hud);cameraUpdate(s);return true
 end
 if kind=='performance'then Performance.Toggle(s);return end
 if kind=='placeBuilding'or kind=='placeRoad'or kind=='placeField'or kind=='placeArmy'then leaveInspection(s)end
 if NormalPlay.Action(s,kind,value)then
  if s.hud then
   if kind=='placeBuilding'or kind=='placeRoad'or kind=='placeField'or kind=='placeArmy'then s.hud.drawer=false;Hud.Resize(s.hud);cameraUpdate(s)end
   Hud.Refresh(s.hud)
  end
  return
 end
 if kind=='leaveInspection'then leaveInspection(s);return
 elseif kind=='building'then
  local building=s.world.buildings[value]
  if not building or building.state=='destroyed'then return end
  rememberInspection(s);s.cutaway=building.state=='complete'
  if s.hud.game then s.hud.page='inspect';s.hud.drawer=true;s.hud.listKey=nil end
  if s.options.productionScenario and not s.hud.management then
   s.cutaway=true;s.hud.live.tab='details';s.hud.live.drawer=s.hud.live.portrait;Hud.Resize(s.hud)
  end
  focus(s,value)
  s.span=s.options.inspectionSpan or 16
  if building.state=='complete'then focusDining(s,building)end
  cameraUpdate(s);s.visualDirty=true
 elseif kind=='reviewManagement'and s.hud.live then
  s.hud.management=not s.hud.management
  if not s.hud.management then NormalPlay.Cancel(s)end
  Hud.Resize(s.hud);Hud.Refresh(s.hud);cameraUpdate(s);s.visualDirty=true
 elseif kind=='roadReplay'and s.options.roadReview and s.options.onRoadCheckpoint then
  if value=='world'or value=='complete'then s.options.onRoadCheckpoint(value)end
 elseif kind=='roadSample'and s.hud.live then
  local h=s.hud.live;local choices=h.roadChoices or require('scheme1.LogisticsReview').Roads(s.native.authority)
  local rows=choices[value];if not rows or #rows==0 then return end
  local index=s.roadFocus and s.roadFocus.mode==value and s.roadFocus.index%#rows+1 or 1
  local spot=rows[index]
  s.roadFocus={x=spot.x,y=spot.y,mode=value,index=index};s.sectionFloor=nil;s.selectedId=nil;s.followUnit=nil
  s.focusX,s.focusY,s.focusZ=spot.x*W.cell,.1+W.Ground(s.world,spot.x*W.cell,spot.y*W.cell),spot.y*W.cell;s.span=15;s.cutaway=false
  cameraUpdate(s);s.visualDirty=true;Hud.Refresh(s.hud)
 elseif kind=='cameraRefresh'then Hud.Resize(s.hud);cameraUpdate(s);s.visualDirty=true
 elseif kind=='cameraStep'or kind=='pitchStep'then
  s.detailHoldUntil=(s.inputClock or 0)+.18
  if kind=='cameraStep'then s.yaw=Orbit.Step(s.yaw,value)
  else s.pitch=Orbit.Clamp(s.pitch+5*(value or 1),25,75)end
  cameraUpdate(s)
  Hud.Refresh(s.hud)
 elseif kind=='reviewSpeed'and s.options.productionScenario then
  s.replaySpeed=({[1]=2,[2]=4,[4]=1})[s.replaySpeed or 1] or 1;Hud.Refresh(s.hud)
 elseif kind=='unit' then
  local u=s.world.units[value];if not u then return end
  s.sectionFloor=nil;s.selectedId=u.workplaceId or (s.options.productionScenario and (u.inBuildingId or s.selectedId)) or nil;s.cutaway=s.selectedId~=nil;s.followUnit=value;s.span=5.5
  local p=pose(s,u);s.focusX,s.focusY,s.focusZ=p.position[1],p.position[2]+.85,p.position[3]
  cameraUpdate(s);s.visualDirty=true;if s.hud then Hud.Refresh(s.hud)end
 elseif kind=='next'then
  local index=1;for i,id in ipairs(s.ids)do if id==s.selectedId then index=i;break end end
  focus(s,s.ids[(index-1+(value or 1))%#s.ids+1]);s.visualDirty=true
 elseif kind=='pause'then s.world.paused=not s.world.paused;s.accumulator=0;Hud.Refresh(s.hud)
 elseif kind=='constructionSpeed'and s.options.constructionReplay then s.replaySpeed=s.replaySpeed==8 and 1 or 8
 elseif kind=='roof'then
  s.cutaway=not s.cutaway
  if s.options.productionScenario and s.selectedId then focus(s,s.selectedId)end
  s.visualDirty=true
 elseif kind=='section'then
  local b=s.world.buildings[s.selectedId]
  if focusDining(s,b)then
   -- Tables and all six seats share one open floor, not a clipped room.
  elseif s.sectionFloor then
   s.sectionFloor=nil
   if b and s.options.productionScenario then focus(s,b.id)end
  elseif b then
   local u=s.world.units[b.presentationWorkerId or b.workerId or b.designPersonId]
   if s.options.productionScenario and (not u or u.inBuildingId~=b.id)then
    for _,id in ipairs(require('reborn.Catalog').Keys(b.workerIds or{}))do
     local candidate=s.world.units[id]
     if candidate and candidate.inBuildingId==b.id and candidate.workplaceId==b.id then u=candidate;break end
    end
   end
   local at=u and pose(s,u)
   if s.options.productionScenario and (not at or u.inBuildingId~=b.id)then
    local m=W.Definition(b);local station=m.anchors.work or m.anchors.input or m.anchors.door
    local x,z=W.Center(b)
    if station then at={position={x+station[1],station[2],z+station[3]}}end
   end
   if at then
    s.focusX,s.focusY,s.focusZ=at.position[1],at.position[2]+.8,at.position[3]
    s.span=math.min(s.span,5.5);s.cutaway=true;s.sectionFloor=at.position[2]
   end
  end
  cameraUpdate(s);s.visualDirty=true
 elseif kind=='overview'then
  s.inspectionReturn=nil
  if s.hud.live and not s.hud.management then s.hud.live.tab='chains';s.hud.live.drawer=false;Hud.Resize(s.hud)end
  overview(s);Hud.Refresh(s.hud)
 elseif kind=='zoom'then
  s.detailHoldUntil=(s.inputClock or 0)+.18
  s.span=math.max(6,math.min(250,s.span*(value or 1)));cameraUpdate(s)
 elseif kind=='camera'then
  s.detailHoldUntil=(s.inputClock or 0)+.18
  s.yaw,s.pitch=Orbit.Angles(value.yaw or s.yaw,value.pitch or s.pitch);cameraUpdate(s)
 elseif kind=='resetCamera'then
  s.yaw,s.pitch=Orbit.defaultYaw,Orbit.defaultPitch
  if s.selectedId then focus(s,s.selectedId)else cameraUpdate(s)end;s.visualDirty=true
 elseif kind=='tour'then s.tour=not s.tour;s.tourClock=0
 elseif kind=='exit'then if s.options.onExit then s.options.onExit()end
 elseif (kind=='save'or kind=='load')and s.options.peace300Review then
  s.message='测试城镇不覆盖个人存档。'
 elseif (kind=='save' or kind=='load') and s.replay then
  s.message='实测存档仅供试玩，返回后可从原进度重新进入'
 elseif kind=='save'and s.native then
  local okay,message=require('scheme1.NativeSave').Write(s.native);s.message=message;print('NATIVE_3D_SAVE',okay,message)
 elseif kind=='load'and s.native then
  local saved,message=require('scheme1.NativeSave').Read()
  if saved then NormalPlay.Cancel(s);clearServiceViews(s);s.scene:Clear();newNative(s,saved);restoreGameSpeed(s);s.accumulator=0;buildWorld(s);s.visualDirty=true;s.hud.listKey=nil
  else s.message=message end
 elseif kind=='save'then
  Save.filename=s.world.normalVersion and'reborn-normal-valley-3d-v1.json'or Library.SaveName();local okay,message=Save.Write(s.world);s.message=message;print('SCHEME1_SAVE',okay,message)
 elseif kind=='load'then
  local w,message=require('scheme1.SaveSlots').Read(s.world.normalVersion and'reborn-normal-valley-3d-v1.json'or nil)
  if w then
   NormalPlay.Cancel(s);W.Prepare(w);clearServiceViews(s);s.scene:Clear();s.world=w;s.accumulator=0;buildWorld(s);s.visualDirty=true;s.hud.listKey=nil
  else s.message=message end
 end
end
local function groundPoint(s,x,y)
 local g=GetGraphics();local ray=s.camera:GetScreenRay(x/g:GetWidth(),y/g:GetHeight())
 if math.abs(ray.direction.y)<1e-6 then return nil end
 local at=ray.origin+ray.direction*(-ray.origin.y/ray.direction.y)
 if s.world.mapStyle=='river-valley-relief-v1' then
  local o,d=ray.origin,ray.direction
  local t=require('sim.Terrain').Pick(s.world,o.x,o.y,o.z,d.x,d.y,d.z,W.cell)
  if t then return o+d*t end
  return at
 end
 if s.world.heightMap then
  for _=1,8 do
   local ground=W.Ground(s.world,at.x,at.z)
   local nextAt=ray.origin+ray.direction*((ground-ray.origin.y)/ray.direction.y)
   if(nextAt-at).length<.001 then return nextAt end
   at=nextAt
  end
 end
 return at
end
local function drag(s,x,y,oldX,oldY)
 local pending=s.pendingCameraPan
 if pending then
  pending.x=pending.x+x-oldX;pending.y=pending.y+y-oldY
 else s.pendingCameraPan={x=x,y=y,oldX=oldX,oldY=oldY}end
 s.detailHoldUntil=(s.inputClock or 0)+.18
end
local function rotate(s,dx,dy)
 s.pendingCameraDX=(s.pendingCameraDX or 0)+dx
 s.pendingCameraDY=(s.pendingCameraDY or 0)+dy
 s.detailHoldUntil=(s.inputClock or 0)+.18
end
-- Input events can arrive many times between rendered frames. Apply their
-- accumulated displacement once, without replaying old camera matrices.
local function flushCameraInput(s)
 local p=s.pendingCameraPan
 if p then
  s.pendingCameraPan=nil
  local current,previous=groundPoint(s,p.x,p.y),groundPoint(s,p.oldX,p.oldY)
  if current and previous then
   s.followUnit=nil;s.focusX=s.focusX+previous.x-current.x;s.focusZ=s.focusZ+previous.z-current.z
  end
 end
 local dx,dy=s.pendingCameraDX or 0,s.pendingCameraDY or 0
 s.pendingCameraDX,s.pendingCameraDY=nil,nil
 local dpr=math.max(.5,graphics:GetDPR())
 if dx~=0 or dy~=0 then
  s.yaw,s.pitch=Orbit.Angles(s.options.productionScenario and s.yaw or s.yaw-dx/dpr*.35,s.pitch+dy/dpr*.20)
 end
 if p or dx~=0 or dy~=0 then cameraUpdate(s)end
end
local function touchPair(s)
 local ids={};for id,touch in pairs(s.touches)do if touch.world then ids[#ids+1]=id end end
 table.sort(ids)
 if #ids<2 then s.touchPair=nil;return end
 local a,b=s.touches[ids[1]],s.touches[ids[2]]
 a.pinched=true;b.pinched=true
 local sample={a.x,a.y,b.x,b.y};local old=s.touchPair
 s.touchPair={a=ids[1],b=ids[2],sample=sample}
 if not old or old.a~=ids[1]or old.b~=ids[2]then return end
 local gesture=Orbit.Gesture(old.sample,sample,graphics:GetDPR())
 if not gesture then return end
 if NormalPlay.StrokeMode(s)then
  local cx,cy=(a.x+b.x)*.5,(a.y+b.y)*.5
  local px,py=(old.sample[1]+old.sample[3])*.5,(old.sample[2]+old.sample[4])*.5
  if cx~=px or cy~=py then drag(s,cx,cy,px,py);flushCameraInput(s)end
  if math.abs(gesture.zoom-1)>1e-6 then s.span=Orbit.Clamp(s.span*gesture.zoom,6,250);cameraUpdate(s)end
  return
 end
 if math.abs(gesture.yaw)+math.abs(gesture.pitch)+math.abs(gesture.zoom-1)<1e-6 then return end
 if not s.options.productionScenario and not s.options.releaseGame then s.yaw,s.pitch=Orbit.Angles(s.yaw+gesture.yaw,s.pitch+gesture.pitch)end
 s.span=Orbit.Clamp(s.span*gesture.zoom,6,250);cameraUpdate(s)
end
local function inspectPerson(s,uid)
 local u=s.native and s.native.authority.units[uid]
 if not s.hud.game or not u or not u.alive then return false end
 if u.team=='enemy'and not require('sim.Exploration').IsVisible(s.native.authority,u.x,u.y)then return false end
 if(u.team or'player')=='player'and require('sim.Combat').IsSoldier(u)then
  local group=u.squadId and s.native.authority.squads[u.squadId];local ids={uid}
  if group then ids={};for _,member in ipairs(require('sim.Formation').Members(s.native.authority,group,true))do ids[#ids+1]=member.id end end
  action('selectArmy',ids)
 end
 require('game.Interface').SelectPerson(s.hud,uid);Hud.Refresh(s.hud);cameraUpdate(s);return true
end
local function personAt(s,x,y,ray,hit)
 if not s.hud.game then return end
 local best,score;local width,height=graphics:GetWidth(),graphics:GetHeight()
 local padding=8*math.max(1,graphics:GetDPR())
 for id,u in pairs(s.world.units)do
  local actual=s.native and s.native.authority.units[id]
  local visible=not actual or actual.team~='enemy'or require('sim.Exploration').IsVisible(s.native.authority,actual.x,actual.y)
  if visible and u.alive and(s.actors[id]or s.distantActors[id])then
   local p=pose(s,u)
   if p.visible~=false then
    local position=p.position;local feet=s.camera:WorldToScreenPoint(Vector3(position[1],position[2]+.2,position[3]))
    local head=s.camera:WorldToScreenPoint(Vector3(position[1],position[2]+1.65,position[3]))
    local ax,ay,bx,by=feet.x*width,feet.y*height,head.x*width,head.y*height
    local dx,dy=bx-ax,by-ay;local t=math.max(0,math.min(1,((x-ax)*dx+(y-ay)*dy)/math.max(1,dx*dx+dy*dy)))
    local distance=(x-ax-dx*t)^2+(y-ay-dy*t)^2
    local radius=math.max(padding,height/s.span*.42)
    local ox,oy,oz=position[1]-ray.origin.x,position[2]+.9-ray.origin.y,position[3]-ray.origin.z
    local depth=ox*ray.direction.x+oy*ray.direction.y+oz*ray.direction.z
    if depth>0 and distance<=radius*radius and(not hit or not hit.node or hit.distance+1.2>=depth)and(not score or distance<score)then best=id;score=distance end
   end
  end
 end
 return best
end
local function select(s,x,y)
 if Performance.Frozen(s)then return end
 if s.placement then
  if s.placement.kind=='armyPoint'and s.placement.value.order=='attackMove'then
   local ray=s.camera:GetScreenRay(x/graphics:GetWidth(),y/graphics:GetHeight())
   local hit=s.scene:GetComponent('Octree'):RaycastSingle(ray,RAY_TRIANGLE,1500,DRAWABLE_GEOMETRY,3221225471)
   local node=hit and hit.node
   while node do
    local bid=tonumber(node.name:match('^Building%-(%d+)$'))
    local uid=tonumber(node.name:match('^Unit%-(%d+)$'))
    local b=bid and s.native.authority.buildings[bid];local u=uid and s.native.authority.units[uid]
    local command=b and b.team=='enemy'and{kind='attackBuilding',targetBuildingId=bid}or u and u.team=='enemy'and{kind='attack',targetId=uid}
    if command then command.unitIds=s.placement.value.unitIds;local okay=action('sourceCommand',command);if okay then NormalPlay.Cancel(s)end;return end
    node=node.parent
   end
  end
  local at=groundPoint(s,x,y)
  if at then NormalPlay.Place(s,math.floor(at.x/W.cell+.5),math.floor(at.z/W.cell+.5));Hud.Refresh(s.hud)end
  return
 end
 local ray=s.camera:GetScreenRay(x/graphics:GetWidth(),y/graphics:GetHeight())
 local hit=s.scene:GetComponent('Octree'):RaycastSingle(ray,RAY_TRIANGLE,1500,DRAWABLE_GEOMETRY,3221225471)
 local person=personAt(s,x,y,ray,hit)
 if person and inspectPerson(s,person)then return end
 local node=hit and hit.node
 while node do
  local id=tonumber(node.name:match('^Building%-(%d+)$'))
  if id then action('building',id);return end
  local uid=tonumber(node.name:match('^Unit%-(%d+)$')or node.name:match('^DistantUnit%-(%d+)$'))
  if uid then
   local u=s.world.units[uid]
   if inspectPerson(s,uid)then return end
   if s.inspectionReturn and u and not u.inBuildingId then leaveInspection(s);return end
   if u and u.workplaceId then action('building',u.workplaceId);return end
  end
  local resourceId=tonumber(node.name:match('^Deposit_(%d+)$'))
  if resourceId and s.hud.game then
   local interface=require('game.Interface')
   if require('game.ResourceInfo').Resolve(s.native.authority,resourceId)then
    leaveInspection(s)
    interface.SelectResource(s.hud,resourceId);Hud.Refresh(s.hud);cameraUpdate(s);return
   end
  end
  node=node.parent
 end
 if s.hud.game then require('game.Interface').ClearResource(s.hud)end
 leaveInspection(s)
end
local function worldInput(s,x,y)
 if s.entryPreparation then return false end
 if Performance.BlocksInput(s,x,y)then return false end
 if s.hud.game then return not require('game.Interface').BlocksInput(s.hud,x,y)end
 local scale=math.max(.5,graphics:GetDPR())
 local width,height=graphics:GetWidth()/scale,graphics:GetHeight()/scale
 x,y=x/scale,y/scale
 if s.hud.live and not s.hud.management then
  return y>=52 and y<height-48 and x<width-s.hud.side and not(s.hud.live.portrait and s.hud.live.drawer and y>=s.hud.live.panelTop)
 end
 return y>=58 and x<width-s.hud.side and not(y>height-58 and x<190)
end
local function roadPointer(s,x,y,start)
 if Performance.Frozen(s)then return false end
 if not NormalPlay.StrokeMode(s)then return false end
 if x<0 or y<0 or x>=graphics:GetWidth()or y>=graphics:GetHeight()or not worldInput(s,x,y)then
  return false
 end
 local at=groundPoint(s,x,y)
 if not at then return false end
 if start then NormalPlay.StartStroke(s,at.x/W.cell,at.z/W.cell)
 else NormalPlay.ExtendStroke(s,at.x/W.cell,at.z/W.cell)end
 return true
end
function M.Update(dt)
 local s=state;if not s then return end
 local updateStarted=Performance.Clock(s)
 Performance.BeforeUpdate(s)
 s.viewClock=(s.viewClock or 0)+dt
 s.inputClock=(s.inputClock or 0)+dt
 local moving=s.drag and s.drag.distance>0
 local touches=0
 for _,touch in pairs(s.touches)do
  if touch.world then touches=touches+1;moving=moving or touch.distance>0 end
 end
 moving=moving or touches>=2
 if moving then s.detailHoldUntil=s.inputClock+.18 end
 local held=moving or(s.detailHoldUntil or 0)>s.inputClock
 if s.cameraMoving~=held then s.cameraMoving=held;s.cameraDirty=true end
 flushCameraInput(s)
 touchPair(s)
 NormalPlay.RefreshStroke(s)
 local tickStart=s.world.tick
 if not s.world.paused and not s.entryPreparation then
  s.accumulator=s.accumulator+math.min(dt,.2)*speedMultiplier(s)
  local interval=stepInterval(s)
  while s.accumulator>=interval do snapshotPositions(s);step(s);s.accumulator=s.accumulator-interval end
 end
 s.time=s.world.tick*G.stepSeconds+(s.world.paused and 0 or s.accumulator*G.stepSeconds/stepInterval(s))
 if s.native and not s.roadStroke and s.placement and s.placement.x and tickStart~=s.world.tick then
  NormalPlay.Preview(s,s.placement.x,s.placement.y)
 end
 if s.messageUntil and s.world.tick>s.messageUntil then s.message=nil;s.messageUntil=nil end
 if s.followUnit then
  local u=s.world.units[s.followUnit];local p=u and pose(s,u)
  if p and p.visible then s.focusX,s.focusY,s.focusZ=p.position[1],p.position[2]+.85,p.position[3];cameraUpdate(s)end
 end
 SceneSurface.Resize(s.sceneSurface,s.cutaway and s.selectedId~=nil,s.cameraMoving)
 Performance.ApplyRenderMode(s)
 local viewStarted=Performance.Clock(s)
 updateView(s)
 ViewResources.EntryTick(s)
 Performance.Record(s,'view',viewStarted)
 s.hudClock=(s.hudClock or 0)+dt
 if s.hudClock>=.3 then s.hudClock=0;Hud.Refresh(s.hud);Hud.Resize(s.hud);cameraUpdate(s)end
 if s.tour then s.tourClock=s.tourClock+dt;if s.tourClock>12 then s.tourClock=0;action('next',1)end end
 if tickStart~=s.world.tick and s.world.tick%100==0 then if s.native then assert(Native.Check(s.native))else assert(W.Check(s.world))end end
 if s.hud.game and not s.entryPreparation and not s.loadFailure and not s.world.paused then
  local settings=require('game.Profile').Get().settings
  if settings.autosave and not s.options.conquestReview and not s.options.peace300Review and s.world.tick-(s.lastAutoSave or 0)>=3000 then
   s.lastAutoSave=s.world.tick
   require('game.Persistence').Write(s.native,'auto',{focusX=s.focusX,focusY=s.focusY,focusZ=s.focusZ,span=s.span,yaw=s.yaw,pitch=s.pitch})
  end
 end
 Performance.Record(s,'update',updateStarted)
end
function M.Start(options)
 local s={options=options or{},accumulator=0,time=0,focusX=0,focusZ=0,span=14,yaw=Orbit.defaultYaw,pitch=Orbit.defaultPitch,cutaway=false,tour=false,tourClock=0,visualDirty=true,touches={}}
 -- A historical population checkpoint always runs through current scenery,
 -- building definitions and restored indoor appointments, never an old demo.
 if s.options.peace300Review then
  s.options.releaseGame=true;s.options.environmentAtmosphere=true;s.options.environmentDetail=true
 end
 if s.options.releaseGame and s.options.environmentAtmosphere==nil then s.options.environmentAtmosphere=true end
 s.options.quality=s.options.quality or(s.options.releaseGame and require('game.Profile').Get().settings.quality)or'high'
 s.options.renderLongEdge=s.options.renderLongEdge or VisualQuality.Profile(s).renderLongEdge
 s.replay=s.options.roadReview and'kam-road-review' or s.options.productionScenario and'production-nine' or s.options.constructionReplay and'sawmill-construction'
 state=s;previousSaveName=Save.filename
 if s.options.normalPlay then
  if s.options.peace300Review then
   local loaded,why=require('game.Persistence').ReadPeace300Review()
   newNative(s,loaded)
   if not loaded then s.loadFailure=why;s.message=why end
  elseif s.options.conquestReview then
   local loaded,why=require('game.Persistence').ReadConquestReview()
   newNative(s,loaded)
   if not loaded then s.loadFailure=why;s.message=why end
  else newNative(s,s.options.nativeSession)end
 else
  local f=assert(cache:GetFile('saves/workflow-town-v43-review.json'))
  local raw=f:ReadString();f:Close();s.reviewSnapshot=raw;s.world=W.Create(raw)
 end
 s.world.paused=s.replay=='sawmill-construction' or s.replay=='kam-road-review'
 if s.loadFailure then s.world.paused=true end
 if s.options.productionScenario then s.yaw=Orbit.defaultYaw end
 if s.replay then s.lightHour=11 end
 if options and options.loadSaved and s.native then
  local saved,message,reason,savedCamera
  if options.releaseGame and not options.legacySave then saved,message,reason,savedCamera=require('game.Persistence').Read(options.saveSlot)
  else saved,message,reason=require('scheme1.NativeSave').Read()end
  if saved then newNative(s,saved)
   s.savedCamera=savedCamera
  elseif options.releaseGame then s.loadFailure=message or'无法读取进度。';s.message=message;s.world.paused=true
  elseif reason=='missing' then
   local slots=require('scheme1.SaveSlots')
   local old,why,previousReason=slots.Read('reborn-normal-valley-3d-v1.json')
   if not old and previousReason=='missing' then old,why=slots.Read()end
   if old then Native.Close(s.native);s.native=nil;s.world=W.Prepare(old);s.world.paused=false else s.message=why or message end
  else s.message=message end
 elseif options and options.loadSaved then
  local saved,message,reason=require('scheme1.SaveSlots').Read('reborn-normal-valley-3d-v1.json')
  if not saved and reason=='missing'then saved,message=require('scheme1.SaveSlots').Read()end
  if saved then s.world=W.Prepare(saved);s.world.paused=false else s.message=message end
 end
 if s.options.castReview then G.PrepareCastReview(s.world)end
 buildWorld(s);s.hud=Hud.Create(s,action)
 if s.options.releaseGame then
  restoreGameSpeed(s);s.lastAutoSave=s.world.tick
  if not s.options.environmentAtmosphere then s.lightHour=11 end
 end
 if s.options.nativeResolution~=true then s.sceneSurface=SceneSurface.Create(s.viewport,s.hud.root,s.options.renderLongEdge)end
 if s.options.constructionReplay then
  for _,id in ipairs(s.ids)do local site=s.world.buildings[id]
   if site.type=='htSawmill' and site.state~='complete'then s.selectedId=id;break end
  end
 end
 if s.options.productionScenario then
  overview(s)
  if s.options.roadReview then
   s.hud.live.tab='roads';Hud.Refresh(s.hud)
   if s.options.roadCheckpoint=='world' then
    local region=require('scheme1.LogisticsReview').roadSampleBounds
    local sites={};for _,r in pairs(s.world.roads)do
     if r.state~='complete'and r.x>=region.minX and r.x<=region.maxX and r.y>=region.minY and r.y<=region.maxY then sites[#sites+1]=r end
    end
    table.sort(sites,function(a,b)return a.y==b.y and a.x<b.x or a.y<b.y end)
    if #sites>0 then s.focusX,s.focusY,s.focusZ=sites[1].x*W.cell,.1+W.Ground(s.world,sites[1].x*W.cell,sites[1].y*W.cell),sites[1].y*W.cell;s.span=14;cameraUpdate(s)end
   else action('roadSample','s')end
  end
  Hud.Refresh(s.hud)
 elseif s.options.releaseGame and not s.options.loadSaved then overview(s)
 else focus(s,s.selectedId);cameraUpdate(s)end
 if s.savedCamera then for key,v in pairs(s.savedCamera)do s[key]=v end;s.savedCamera=nil;cameraUpdate(s)end
 ViewResources.BeginEntry(s)
 receiverNode=Node();receiver=receiverNode:CreateScriptObject('LuaScriptObject')
 bindDrawable(s)
 bind('Update',function(_,e)M.Update(e:GetFloat('TimeStep'))end)
 bind('EndRendering',function()Performance.EndFrame(s)end)
 bind('MouseButtonDown',function(_,e)
  local button=e:GetInt('Button')
  if next(s.touches)or(button~=MOUSEB_LEFT and button~=MOUSEB_RIGHT)then return end
  local p=input:GetMousePosition()
  if not worldInput(s,p.x,p.y)then return end
  s.drag={x=p.x,y=p.y,startX=p.x,startY=p.y,distance=0,button=button,road=button==MOUSEB_LEFT and roadPointer(s,p.x,p.y,true)}
 end)
 bind('MouseMove',function()
  local p=input:GetMousePosition()
  if s.placement and not next(s.touches)and not(s.drag and s.drag.road)and worldInput(s,p.x,p.y)then
   local at=groundPoint(s,p.x,p.y)
   if at then NormalPlay.Preview(s,math.floor(at.x/W.cell+.5),math.floor(at.z/W.cell+.5))end
  end
  if not s.drag or next(s.touches)then return end;local d=s.drag
  if d.road then roadPointer(s,p.x,p.y,false)elseif d.button==MOUSEB_RIGHT then rotate(s,p.x-d.x,p.y-d.y)else drag(s,p.x,p.y,d.x,d.y)end
  d.distance=d.distance+math.abs(p.x-d.x)+math.abs(p.y-d.y);d.x,d.y=p.x,p.y
 end)
 bind('MouseButtonUp',function(_,e)
  if not s.drag or e:GetInt('Button')~=s.drag.button then return end
  if s.drag.road then
   local p=input:GetMousePosition();roadPointer(s,p.x,p.y,false);NormalPlay.EndStroke(s);Hud.Refresh(s.hud)
  elseif s.drag.button==MOUSEB_LEFT and s.drag.distance<8 then flushCameraInput(s);select(s,s.drag.x,s.drag.y)
  elseif s.hud.game and s.drag.button==MOUSEB_RIGHT and s.drag.distance<8 then
   if s.placement then action('cancelPlacement')
   elseif #(s.selectedTroops or{})>0 then
    action('armyCommand','attackMove');select(s,s.drag.x,s.drag.y)
   end
  end
  s.drag=nil
 end)
 bind('MouseWheel',function(_,e)
  local p=input:GetMousePosition();if worldInput(s,p.x,p.y)then NormalPlay.EndStroke(s);action('zoom',e:GetInt('Wheel')>0 and .87 or 1.15)end
 end)
 bind('KeyDown',function(_,e)
  if s.hud.game then
   local key=e:GetInt('Key');local gameUI=require('game.Interface')
   if key==KEY_ESCAPE then gameUI.Back(s.hud);return end
   if s.hud.modal then return end
   local pages={[KEY_B]='build',[KEY_U]='recruit',[KEY_M]='army',[KEY_O]='goals',[KEY_I]='stock'}
   if pages[key]then gameUI.OpenPage(s.hud,pages[key]);return end
   if key==KEY_Q then action('cameraStep',-1);return elseif key==KEY_E then action('cameraStep',1);return end
   if key==KEY_F5 then gameUI.Save(s.hud,'quick');return end
  end
  if e:GetInt('Key')==KEY_SPACE then action('pause')elseif e:GetInt('Key')==KEY_ESCAPE then
   if s.placement then action('cancelPlacement')else action('exit')end
  end
 end)
 bind('TouchBegin',function(_,e)
  flushCameraInput(s)
  local x,y=e:GetInt('X'),e:GetInt('Y')
  if s.drag and s.drag.road then NormalPlay.EndStroke(s)end
  s.drag=nil
  local overlapping=next(s.touches)~=nil
  local touch={x=x,y=y,distance=0,world=worldInput(s,x,y)}
  s.touches[e:GetInt('TouchID')]=touch
  if NormalPlay.StrokeMode(s)then
   if overlapping then
    NormalPlay.EndStroke(s)
    for _,finger in pairs(s.touches)do finger.pinched=true end
   elseif touch.world then touch.road=roadPointer(s,x,y,true)end
  end
  if not s.touchPair then touchPair(s)end
 end)
 bind('TouchMove',function(_,e)
  local id=e:GetInt('TouchID');local old=s.touches[id];local x,y=e:GetInt('X'),e:GetInt('Y')
  if not old then return end
  local other;for k,v in pairs(s.touches)do if k~=id and v.world then other=v;break end end
  if old.road then
   if not old.pinched and not other then roadPointer(s,x,y,false)end
  elseif not other and old.world and not(old.pinched and NormalPlay.StrokeMode(s))then drag(s,x,y,old.x,old.y)end
  old.distance=old.distance+math.abs(x-old.x)+math.abs(y-old.y)
  old.x,old.y=x,y
 end)
 bind('TouchEnd',function(_,e)
  local id=e:GetInt('TouchID');local touch=s.touches[id]
  -- Preserve the final pinch sample even when both fingers end between frames.
  if s.touchPair then touchPair(s)end
  if touch and touch.road then
   if not touch.pinched and s.roadStroke then
    local x,y=e:GetInt('X'),e:GetInt('Y')
    if x==0 and y==0 then x,y=touch.x,touch.y end
    roadPointer(s,x,y,false);NormalPlay.EndStroke(s);Hud.Refresh(s.hud)
   end
  elseif touch and touch.world and not touch.pinched and touch.distance<10 then flushCameraInput(s);select(s,touch.x,touch.y)end
  s.touches[id]=nil
  if s.touchPair and(s.touchPair.a==id or s.touchPair.b==id)then s.touchPair=nil end
 end)
 _G.Scheme1Test={State=function()return state end,World=function()return state.world end,Authority=function()return state.native and state.native.authority or state.world end,Action=action,
  Select=function(x,y)select(s,x,y)end,
  Command=function(kind,args)local okay,why,result=NormalPlay.Command(s,kind,args);updateView(s);Hud.Refresh(s.hud);return okay,why,result end,
  Place=function(x,y)local okay,why,result=NormalPlay.Place(s,x,y);updateView(s);Hud.Refresh(s.hud);return okay,why,result end,
  Pose=function(uid)return pose(s,assert(s.world.units[uid]))end,
  Lighting=function(hour)s.lightHour=hour;s.visualDirty=true;updateView(s)end,
  Reset=function()
   if s.world.normalVersion then
    NormalPlay.Cancel(s);clearServiceViews(s);s.scene:Clear();if s.native then newNative(s)else s.world=W.Prepare(G.CreateStart(s.options.seed or 17))end;s.world.paused=true
    s.accumulator=0;s.time=0;s.lastViewTick=nil;buildWorld(s);s.hud.listKey=nil;Hud.Refresh(s.hud);return
   end
   -- Review each profession from the same genuine saved town. Reuse static
   -- geometry; no inventory, timer or animation pose is manufactured here.
   s.world=W.Create(s.reviewSnapshot);s.world.paused=true;s.accumulator=0
   if s.options.castReview then G.PrepareCastReview(s.world)end
   s.environment.world=s.world
   for id,view in pairs(s.buildings)do
    view.building=assert(s.world.buildings[id])
    for _,entry in pairs(view.stocks)do entry.count=-1 end
   end
   for _,actor in pairs(s.actors)do actor.lastPosition=nil;actor.distance=0 end
   s.time=s.world.tick*G.stepSeconds;s.lastViewTick=nil;s.visualDirty=true;snapshotPositions(s)
  end,
  Focus=function(kind)for _,id in ipairs(s.ids)do if s.world.buildings[id].type==kind then action('building',id);return id end end end,
  Step=function(n)s.world.paused=false;for _=1,n or 1 do snapshotPositions(s);step(s)end;s.world.paused=true;s.accumulator=0;s.time=s.world.tick*G.stepSeconds;updateView(s);Hud.Refresh(s.hud)end}
 print('SCHEME1_READY',#s.ids,s.unitCount,s.world.tick)
end
function M.Stop()
 if state then Performance.Close(state)end
 if receiver then receiver:UnsubscribeFromAllEvents();receiver=nil end
 if receiverNode then receiverNode:Dispose();receiverNode=nil end
 renderer:SetViewport(0,nil);if state then
  SceneSurface.Dispose(state.sceneSurface)
  ViewResources.Close(state)
  require('scheme1.SkinnedActors').ClearReadiness()
  if state.backgroundFinishMs then cache:SetFinishBackgroundResourcesMs(state.backgroundFinishMs)end
 end;Hud.Stop()
 if state and state.native then Native.Close(state.native)end
 if state and state.scene then clearServiceViews(state);state.scene:Clear();state.scene:Dispose()end
 Save.filename=previousSaveName;state=nil;_G.Scheme1Test=nil
 collectgarbage('collect')
 cache:ReleaseAllResources(false)
end
return M
