-- SPDX-License-Identifier: AGPL-3.0-only
-- Reuse the frozen Scene's pure pose functions without constructing its old renderer/UI.
-- These guarded placeholders only allow module-level constants to be declared.
-- An attempt to call an engine operation fails explicitly, never inventing a result.
local function unsupported()error('Legacy engine operation reached the pure presentation adapter')end
local vectorMeta={__add=unsupported,__sub=unsupported,__mul=unsupported,__div=unsupported}
if not Vector3 then
 Vector3=setmetatable({},{__call=function(_,x,y,z)return setmetatable({x=x,y=y,z=z},vectorMeta)end})
 Vector3.UP=Vector3(0,1,0)
end
if not Color then Color=function(...)return{...}end end
if not GetTime then GetTime=function()return{GetElapsedTime=unsupported}end end
package.preload['urhox-libs/UI']=function()return setmetatable({},{__index=unsupported})end
package.preload['urhox-libs/UI/Core/Widget']=function()return{Extend=function()return{}end}end

local Scene=require('scheme1.Scene')
local Native=require('scheme1.NativeSession')
local World=require('scheme1.World')
local Deposits=require('data.DepositsV1')
local MineClearance=require('Tools.mine_collection_clearance')
local Game=require('reborn.Game')
local Codec=require('platform.Codec')
local function upvalue(fn,wanted)
 for i=1,100 do
  local name,value=debug.getupvalue(fn,i)
  if name==wanted then assert(type(value)=='function');return value end
  if not name then break end
 end
 error('Frozen Scene contract changed: missing '..wanted)
end
local pose=upvalue(Scene.Update,'pose')
local snapshot=upvalue(Scene.Update,'snapshotPositions')
local state
local skeletons,animationActors,recordAttachments
local production,catalogData,productionObjects,rooms,mounted,distantActors,readiness,transitions,night,money,meadow,binaryEncoder
local fields={'position','mode','direction','nativeYaw','visible','time','distance','walkPhase','stairDirection',
 'carry','military','buildingKind','cargoSourceKind','cargoSourceRecipe','dineProgress','workElapsed',
 'workProgress','workCount','workTotal','timer','fieldAction','nativeMode'}
local api={}
function api.Binary(encoder)assert(type(encoder)=='function');binaryEncoder=encoder end
function api.Production(recorder)production=recorder;if catalogData then production.Configure(catalogData)end end
function api.ProductionObjects(recorder)productionObjects=recorder end
function api.Rooms(recorder)rooms=recorder end
function api.Mounted(recorder)mounted=recorder end
function api.DistantActors(recorder) distantActors=recorder end
function api.Night(recorder)night=recorder end
function api.MoneyHouse(recorder)money=recorder end
function api.Meadow(recorder)meadow=recorder end
function api.Readiness(recorder)readiness=recorder end
function api.Transitions(recorder)transitions=recorder end
function api.Camera(camera)
 assert(state).cameraInput=camera;for key,value in pairs(camera)do state[key]=value end
 if __mk_frontend and camera.displayWidth then __mk_frontend.Size(camera.displayWidth,camera.displayHeight,camera.pixelRatio)end
 -- The source engine exposes display metrics even when its UI is absent.
 -- Preserve the frontend's own graphics boundary when it has been installed.
 if not graphics then graphics={
  GetWidth=function()return (assert(state.cameraInput.displayWidth,'Missing native display width'))end,
  GetHeight=function()return (assert(state.cameraInput.displayHeight,'Missing native display height'))end,
  GetDPR=function()return (assert(state.cameraInput.pixelRatio,'Missing native pixel ratio'))end}end
end
function api.AnimationActors()return animationActors end
function api.Attachments(recorder)recordAttachments=recorder end
function api.Configure(data)
 catalogData=data;if production then production.Configure(data)end
 skeletons={};for _,entry in ipairs(data.skeletons)do skeletons[entry.model]=entry.bones end
 animationActors={}
end
local Skinned=require('scheme1.SkinnedActors')
local Production=require('scheme1.ProductionMotion')
local choose=upvalue(Skinned.Update,'choose')
local phaseTime=upvalue(Skinned.Update,'phaseTime')
local shelfPose=upvalue(Skinned.Update,'shelfPose')
local groomWindow=upvalue(Skinned.Update,'groomWindow')
local motionSet=upvalue(Skinned.WalkStride,'motionSet')
local stairPose=upvalue(Skinned.Update,'stairPose')
local bodyPose=upvalue(Skinned.Update,'bodyPose')
local function animationActor(id,role,definition)
 assert(definition,'Missing original actor definition '..role)
 local actor=animationActors[id]
 if not actor or actor.originalDefinition~=definition then
  if actor and productionObjects then productionObjects.ReleaseActor(actor)end
  actor={role=role,horse=Skinned.Mounted(definition),definition=definition,originalDefinition=definition,layers={},stopped={},model={}}
  local controller={}
  function controller:PlayExclusive(file,layer,loop,fade)
   actor.layers[layer]={file=file,layer=layer,loop=loop,fade=fade,excluded={}};actor.stopped[file]=nil;return true
  end
  function controller:SetSpeed(_,speed)assert(speed==0,'Original animation unexpectedly uses an independent clock')end
  function controller:SetTime(file,time)for _,value in pairs(actor.layers)do if value.file==file then value.time=time;return end end;error('Missing recorded animation state '..file)end
  function controller:Stop(file,fade)for layer,value in pairs(actor.layers)do if value.file==file then actor.layers[layer]=nil end end;actor.stopped[file]=fade end
  function controller:StopAll()actor.layers={}end
  actor.controller=controller
  actor.model.skeleton={numBones=#assert(skeletons[definition.model],'Missing original skeleton '..definition.model)}
  function actor.model.skeleton:GetBone(index)return{name=skeletons[actor.definition.model][index+1]}end
  function actor.model:GetAnimationState(file)
   for _,value in pairs(actor.layers)do if value.file==file then
    return{SetBoneWeight=function(_,name,weight)assert(weight==0);value.excluded[name]=true end}
   end end
  end
  if transitions then transitions.Wrap(actor)end
  animationActors[id]=actor
 end
 return actor
end
local function animate(id,role,p,definition)
 local a=animationActor(id,role,definition)
 local d=Skinned.InteractionDefinition(a.originalDefinition,p)
 if d~=a.definition then a.controller:StopAll();a.definition=d;a.clip=nil;a.mode=nil;a.rackLibrary=nil;a.bodyArms=nil;a.bodyGait=nil;a.stairFile=nil end
 a.model.skeleton.numBones=#assert(skeletons[d.model])
 local segment=shelfPose(a,p)
 local carry=p.carry and(p.mode=='walk'or p.mode=='idle'or p.benchTransfer or p.unprofiledPut)and shelfPose(a,p,true)
 local groom=groomWindow(a,p)
 local name=segment and'rack_transfer'or carry and'rack_carry'or groom and'groom_horse_bank'or choose(a,p)
 local workName,workTime=Production.FieldPlayback(d,p)
 a.workCompletedLoops=nil;a.workTotalLoops=nil
 if not workName then workName,workTime,a.workCompletedLoops,a.workTotalLoops=Production.WorkPlayback(d,p,name)end
 name=workName or name
 local clip=segment and{duration=a.rackLibrary.duration}or carry and{duration=a.rackCarryDuration}or groom and{duration=a.groomLibrary.duration}or assert(d.clips[name],name)
 if name~=a.clip or p.mode~=a.mode then
  a.started=p.time;a.mode=p.mode
  if name~=a.clip then
   local file=segment and a.rackFile or carry and a.rackCarryFile or groom and a.groomFile or clip.file or(d.animationRoot or d.model:match('^(.*/)'))..name..'.ani'
   local previous=a.clip and d.clips[a.clip]
   local diningChange=previous and(previous.seatTransition or clip.seatTransition or a.clip:match('^dine')and name:match('^dine'))
   local bridge=upvalue(Skinned.Update,'diningBridge')
   local fade=previous and not previous.courseBridge and not clip.courseBridge and not bridge(d,p)and diningChange and .12 or 0
   a.controller:PlayExclusive(file,0,true,fade);a.file=file;a.clip=name
  end
 end
 if segment then
  local u=math.min(1,(p.timer or 0)/12);if p.mode=='put'then u=1-u end
  a.clipTime=u<.5 and segment.start+(segment.contact-segment.start)*2*u or segment.contact+(segment['end']-segment.contact)*(2*u-1)
 elseif carry then
  local set=motionSet(d);local phase=p.mode=='walk'and(p.walkPhase or((p.distance or 0)/(set and set.stride or .94))%1)or 0
  a.clipTime=carry.carryStart+phase*(carry.carryEnd-carry.carryStart)
 elseif groom then a.clipTime=groom.start+(p.workElapsed or p.time)%(groom['end']-groom.start)
 else a.clipTime=workTime or phaseTime(a,p,clip)end
 a.controller:SetSpeed(a.file,0);a.controller:SetTime(a.file,math.min(a.clipTime,clip.duration-.00001))
 stairPose(a,p)
 bodyPose(a,p)
 local layers={};for _,layer in pairs(a.layers)do layers[#layers+1]=layer end
 table.sort(layers,function(x,y)return x.layer<y.layer end)
 local inn=p.mode=='dine'or p.dineProgress~=nil or p.dineInterior or p.buildingKind=='htInn'
 local rest=(p.stationProfile or{}).rest
 local supportOffset=0
 if clip.supportHeight and rest and rest.seatHeightAboveFloor then
  local supported=1
  if name=='rest_cot_enter'then supported=a.clipTime/clip.duration
  elseif name=='rest_cot_exit'then supported=1-a.clipTime/clip.duration
  elseif name=='rest_bench'and p.mode~='rest'then
   supported=math.min(1,a.clipTime/(clip.duration*.18),(clip.duration-a.clipTime)/(clip.duration*.18))
  end
  supportOffset=(rest.seatHeightAboveFloor-clip.supportHeight)*supported
 end
 local records=recordAttachments and recordAttachments(a,p,d,clip,d.sockets)
 if production then production.Actor(a,p)end
 local graphs=productionObjects and productionObjects.Actor(a,p,records,id)
 return {attachments=records,objectGraphs=graphs,supportOffset=supportOffset,model=inn and d.seatedModel and d.seatedModel.model or d.model,clip=a.clip,layers=layers,stopped=a.stopped,stance=clip.stanceAdjustmentLocalNative}
end
function api.Attach(session)
 if productionObjects then for _,actor in pairs(animationActors or{})do productionObjects.ReleaseActor(actor)end end
 if mounted then mounted.Reset()end;if distantActors then distantActors.Reset()end
 state={native=session,world=session.view,accumulator=0,time=0,buildings={},options={releaseGame=true},appearances={}}
 snapshot(state)
 if skeletons then animationActors={}end
end
function api.State()return assert(state)end
function api.BeforeStep()snapshot(assert(state,'Presentation is not attached'))end
function api.Frame(alpha,paused,engineDelta,frameToken,binary,onlyVisibleRooms)
 local s=assert(state,'Presentation is not attached')
 s.world.paused=paused;s.accumulator=alpha*Native.wallStepSeconds
 s.time=s.world.tick*Game.stepSeconds+(paused and 0 or alpha*Game.stepSeconds)
 local frame={tick=s.world.tick,time=s.time,units={},buildings={},atmosphere=require('scheme1.Atmosphere').Sample(s.time)}
 s.poses={}
 local seen={}
 for id,b in pairs(s.world.buildings)do
  local definition=World.Definition(b)
  s.buildings[id]=s.buildings[id]or{building=b,definition=definition};seen[id]=true
  local x,z=World.Center(b)
  local geology=b.boundDepositId and Deposits[b.type]
  frame.buildings[id]={id=id,kind=b.type,state=b.state,position={x,World.BaseY(s.world,b),z},
   prefab=geology and geology.buildingPrefab or definition.prefab,boundDeposit=geology and true or nil,
   recipeIndex=b.recipeIndex or 1,progress=b.progress,team=b.team}
  frame.buildings[id].bounds=definition.bounds
 end
 for id in pairs(s.buildings)do if not seen[id]then s.buildings[id]=nil end end
 local sampledPoses
 if s.cameraInput and __mk_frontend and __mk_frontend.TownVisualSelection then
  sampledPoses={}
  __mk_frontend.TownVisualSelection(s.cameraInput,nil,sampledPoses)
 end
 if s.visualSelection then for id,row in pairs(frame.buildings)do row.visual=s.visualSelection.buildings[id]end end
 if production then production.Prepare(s)end
 if productionObjects then productionObjects.Prepare(s)end
 if rooms then rooms.BeforeActors(s)end
 if meadow and s.cameraFrame then frame.meadow=meadow.Frame(s,__mk_graphics.Environment(s.world),__mk_graphics.FoliageEnvironment(s.world),__mk_graphics)end
 if night and rooms and s.span then frame.night=night.Update(s,rooms.Views(),meadow and meadow.State()or __mk_graphics and __mk_graphics.Environment(s.world))end
 if money and rooms then money.Update(s,rooms.Views())end
 if mounted then mounted.BeginFrame()end
 if distantActors then distantActors.Begin(s)end
 if readiness then readiness.Begin(s)end
 for id,u in pairs(s.world.units)do
  if u.alive then
   local p=sampledPoses and sampledPoses[id]
   local room=p and p.buildingView and p.buildingView.definition
   -- Dining props, animal contact, and machine grips use the room transforms
   -- updated between camera selection and actor projection.
   if not p or u.meal or room and (room.machine or room.animalWork or room.kind=='htSaltWell') then
    p=pose(s,u)
   end
   local goldFloor=MineClearance.ApplyPose(s.world,u,p)
   if rooms then rooms.AttachPose(s,id,p)end
   if mounted then mounted.AttachPose(id,p)end
   -- Preserve the upstream phase accumulator shared by near and distant actors.
   local definition=Skinned.Definition(u.type,p.buildingKind)
   if goldFloor then definition=MineClearance.GoldFloorDefinition(definition,Skinned.Definition(u.type,"htIronMine"))end
   local stride=p.mode=='walk'and Skinned.WalkStride(definition,p)or nil
   require('scheme1.DistantActors').Distance(s,id,p,stride)
   p.inView=p.visible~=false
   if s.visualSelection then p.inView=s.visualSelection.actorInView[id]==true end
   s.poses[id]=p
   local row={id=id,role=u.type,team=u.team}
   for _,key in ipairs(fields)do row[key]=p[key]end
   if skeletons then
   local wantsNear=p.inView and(not s.visualSelection or s.visualSelection.detailActors[id]==true)
   local nearReady=wantsNear and(not readiness or readiness.Probe(id,definition,p))
   local current=animationActors and animationActors[id]
   -- Scene.Update keeps an already drawn detail rig while its next pose
   -- loads. A ready distant instance must not displace it in this window.
   local hasNear=current and current.visible and p.inView
   local holdNear=wantsNear and not nearReady and hasNear
   local far=distantActors and distantActors.Actor(u,p,definition,p.inView and not nearReady and not holdNear)or{handled=false,ready=false}
   row.wantsNear=wantsNear;row.nearVisible=false
   if nearReady then
    row.animation=animate(id,u.type,p,definition);row.nearVisible=p.inView
   elseif hasNear and(holdNear or not far.ready)then
    row.animation=current.lastAnimation;row.nearVisible=true;row.heldForReady=true
   else
    if current then if productionObjects then productionObjects.ReleaseActor(current)end;current.visible=false end
    row.animation=current and current.lastAnimation or{model=definition.model,clip='',layers={},attachments={}}
   end
   if mounted then row.riderRootOffset=mounted.UpdateActor(id,definition,p,row.nearVisible,p.inView)end
   end
   frame.units[id]=row
  end
 end
 for id,actor in pairs(animationActors or{})do if not frame.units[id]then if productionObjects then productionObjects.ReleaseActor(actor)end;animationActors[id]=nil end end
 if distantActors then
  frame.distantActors=distantActors.Frame()
  if production and production.DistantMachines then production.DistantMachines(distantActors.State().distantMachinePoses)end
 end
 if readiness then frame.actorReadiness=readiness.Frame()end
 if mounted then frame.mounted=mounted.Frame()end
 if rooms then rooms.AfterActors(s,animationActors)end
 if transitions then for id,actor in pairs(animationActors or{})do if actor.visible and frame.units[id]and not frame.units[id].heldForReady then
  transitions.Update(actor,engineDelta or 0,frameToken)
  local animation=frame.units[id].animation;animation.layers=transitions.Layers(actor);actor.lastAnimation=Codec.Clone(animation)
 end end end
 if not transitions then for id,actor in pairs(animationActors or{})do if actor.visible and frame.units[id]and not frame.units[id].heldForReady then actor.lastAnimation=Codec.Clone(frame.units[id].animation)end end end
 if production then
  frame.workpieces=production.Frame(s)
  for id,b in pairs(s.world.buildings)do frame.buildings[id].roofVisibility=production.Roofs(s,b);frame.buildings[id].nodes=production.Nodes(s.buildings[id])end
 end
 if productionObjects then frame.productionObjects=productionObjects.Frame(s)end
 if rooms then
  frame.rooms=rooms.Frame(s,animationActors)
  if onlyVisibleRooms then
   -- Match TownRoomView before encoding; keep the source graph and geometry publication.
   for id,room in pairs(frame.rooms.rooms)do if room.visible==false then frame.rooms.rooms[id]=nil end end
  end
 end
 if money then frame.moneyHouse=money.Frame()end
 frame.visualSelection=s.visualSelection
 if binary then assert(binaryEncoder,'Presentation binary transport is not configured');return binaryEncoder(frame)end
 return Codec.Encode(frame,1)
end
return api
