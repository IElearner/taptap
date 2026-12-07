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
local production,catalogData
local fields={'position','mode','direction','nativeYaw','visible','time','distance','walkPhase','stairDirection',
 'carry','military','buildingKind','cargoSourceKind','cargoSourceRecipe','dineProgress','workElapsed',
 'workProgress','workCount','workTotal','timer','fieldAction','nativeMode'}
local api={}
function api.Production(recorder)production=recorder;if catalogData then production.Configure(catalogData)end end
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
local function animationActor(id,role,building)
 local definition=assert(Skinned.Definition(role,building),'Missing original actor definition '..role)
 local actor=animationActors[id]
 if not actor or actor.originalDefinition~=definition then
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
  animationActors[id]=actor
 end
 return actor
end
local function animate(id,role,p)
 local a=animationActor(id,role,p.buildingKind)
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
 a.controller:SetTime(a.file,math.min(a.clipTime,clip.duration-.00001))
 upvalue(Skinned.Update,'stairPose')(a,p)
 upvalue(Skinned.Update,'bodyPose')(a,p)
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
 if production then production.Actor(a,p)end
 return {attachments=recordAttachments and recordAttachments(a,p,d,clip,d.sockets),supportOffset=supportOffset,model=inn and d.seatedModel and d.seatedModel.model or d.model,clip=a.clip,layers=layers,stopped=a.stopped,stance=clip.stanceAdjustmentLocalNative}
end
function api.Attach(session)
 state={native=session,world=session.view,accumulator=0,time=0,buildings={},options={releaseGame=true},appearances={}}
 snapshot(state)
 if skeletons then animationActors={}end
end
function api.State()return assert(state)end
function api.BeforeStep()snapshot(assert(state,'Presentation is not attached'))end
function api.Frame(alpha,paused)
 local s=assert(state,'Presentation is not attached')
 s.world.paused=paused;s.accumulator=alpha*Native.wallStepSeconds
 s.time=s.world.tick*Game.stepSeconds+(paused and 0 or alpha*Game.stepSeconds)
 local frame={tick=s.world.tick,time=s.time,units={},buildings={},atmosphere=require('scheme1.Atmosphere').Sample(s.time)}
 local seen={}
 for id,b in pairs(s.world.buildings)do
  local definition=World.Definition(b)
  s.buildings[id]=s.buildings[id]or{building=b,definition=definition};seen[id]=true
  local x,z=World.Center(b)
  frame.buildings[id]={id=id,kind=b.type,state=b.state,position={x,World.BaseY(s.world,b),z},
   prefab=definition.prefab,recipeIndex=b.recipeIndex or 1,progress=b.progress,team=b.team}
  frame.buildings[id].bounds=definition.bounds
 end
 for id in pairs(s.buildings)do if not seen[id]then s.buildings[id]=nil end end
 if production then production.Prepare(s)end
 for id,u in pairs(s.world.units)do
  if u.alive then
   local p=pose(s,u)
   -- Preserve the upstream phase accumulator shared by near and distant actors.
   local definition=Skinned.Definition(u.type,p.buildingKind)
   local stride=p.mode=='walk'and Skinned.WalkStride(definition,p)or nil
   require('scheme1.DistantActors').Distance(s,id,p,stride)
   local row={id=id,role=u.type,team=u.team}
   for _,key in ipairs(fields)do row[key]=p[key]end
   if skeletons then row.animation=animate(id,u.type,p)end
   frame.units[id]=row
  end
 end
 if production then
  frame.workpieces=production.Frame(s)
  for id,b in pairs(s.world.buildings)do frame.buildings[id].roofVisibility=production.Roofs(s,b);frame.buildings[id].nodes=production.Nodes(s.buildings[id])end
 end
 return Codec.Encode(frame,1)
end
return api
