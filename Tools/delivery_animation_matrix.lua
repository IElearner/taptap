-- SPDX-License-Identifier: AGPL-3.0-only
-- Isolated source presentation QA; never creates/changes an authority world.
local tickSeconds=require('reborn.Game').stepSeconds
local M={};local SDK,P,Prod,Rooms,Mounted,animate,Codec;local originalAnimalInitializer,TransferSource
local function read(path)local f=assert(io.open(path,'rb'));local t=f:read('a');f:close();return t end
local function original(fn,key)for i=1,100 do local n,v=debug.getupvalue(fn,i);if n==key then return v end;if not n then break end end;error('Original callback missing '..key)end
local function initializeOriginalBeasts(b)
 if not originalAnimalInitializer then
  -- Execute the frozen NativeSession.building animal initializer verbatim.
  -- This block is pure projection data; do not construct an authority world.
  local source=read('../LegacyPrivate/LegacyPublish/scripts/scheme1/NativeSession.lua')
  local start=assert(source:find("    if (b.type=='htStables' or b.type=='htSwine') and b.state=='complete' and not p.beasts then",1,true))
  local stop=assert(source:find('\n    local c=b.construction',start,true))
  originalAnimalInitializer=assert(load('return function(b,p)\n'..source:sub(start,stop-1)..'\nend','frozen NativeSession building animal initializer','t',{}))()
 end
 originalAnimalInitializer(b,b);assert(b.beasts and #b.beasts==5,'Original animal initializer contract changed')
end
function M.Initialize()
 Codec=require('platform.Codec');SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
 P=assert(loadfile('Tools/presentation_adapter.lua'))();Prod=assert(loadfile('Tools/production_adapter.lua'))();Prod.BuildingMotion(assert(loadfile('UnityProject/Assets/Game/Resources/LegacyBuildingMotion.lua.txt'))())
 P.Production(Prod);P.ProductionObjects(SDK);P.Configure(cjson.decode(read('UnityProject/Assets/Game/Imported/town-assets.json')))
 Rooms=assert(loadfile('Tools/room_recording.lua'))();Rooms.Configure(SDK);Mounted=assert(loadfile('Tools/mounted_recording.lua'))();Mounted.Configure(SDK)
 P.Attachments(assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAttachments.lua.txt'))());animate=assert(original(P.Frame,'animate'))
 TransferSource=assert(loadfile('Tools/delivery_animation_transfer_source.lua'))()
end
local function stateFor(kind,index)
 local C=require('reborn.Catalog');local W=require('scheme1.World');local b={id=1,type=kind,recipeIndex=index,x=0,y=0,state='complete',enabled=true,inventory={},workerId=1,nativeBench=true,workflowInputsConsumed=true}
 local d=W.Definition(b);b.x=-(d.width-1)*.5;b.y=-(d.height-1)*.5
 local actor=require('scheme1.SkinnedActors').Definition(require('scheme1.CastStations').Data().buildings[kind].role,kind);local role=require('scheme1.CastStations').Data().buildings[kind].role
 local u={id=1,type=role,x=0,y=0,alive=true,inBuildingId=1,task={kind='production',acquired=true}};b.workflowActor={mode='work',materialPlaced=true,key='presentation-qa:work'}
 local w={tick=0,buildings={[1]=b},units={[1]=u},resources={},fields={},couriers={},carriers={},paused=true,book={accounts={['work:1']={stock={}}}}}
 if kind=='htStables'then initializeOriginalBeasts(b)end
 P.Attach({view=w});local s=P.State();s.time=0;s.cutaway=true;s.selectedId=1;s.buildings[1]={building=b,definition=d};return s,b,u,actor,C.Recipe(b)
end
local function renderFrame(s,b,role,p,seconds)
 local W=require('scheme1.World');SDK.ResetGeometry();s.time=seconds or 0;Prod.Prepare(s);SDK.Prepare(s);Rooms.BeforeActors(s)
 p.buildingView=s.buildings[b.id];p.visible=true;p.inView=true;p.time=seconds or 0
 local row={id=1,role=role,buildingKind=b.type,mode=p.mode,direction=p.direction,nativeYaw=p.nativeYaw,position=p.position,visible=true,nearVisible=true};row.animation=animate(1,role,p)
 Mounted.BeginFrame();row.riderRootOffset=Mounted.UpdateActor(1,require('scheme1.SkinnedActors').Definition(role,b.type),p,true,true);Rooms.AfterActors(s,P.AnimationActors())
 local x,z=W.Center(b);local br={id=1,kind=b.type,state='complete',recipeIndex=b.recipeIndex,position={x,W.BaseY(s.world,b),z},roofVisibility=Prod.Roofs(s,b)}
 local pieces=Prod.Frame(s);br.nodes=Prod.Nodes(s.buildings[1])
 return {time=seconds or 0,tick=0,atmosphere=require('scheme1.Atmosphere').Sample(0),units={[1]=row},buildings={[1]=br},workpieces=pieces,productionObjects=SDK.Frame(s),rooms=Rooms.Frame(s,P.AnimationActors()),mounted=Mounted.Frame()},SDK.Geometry(),row.animation
end
function M.Work(kind,index,stageIndex,fraction)
 local Stations=require('scheme1.CastStations');local Timeline=require('scheme1.KamWorkTimeline');local Window=require('scheme1.ProductionWorkWindow')
 local s,b,u,d,recipe=stateFor(kind,index);local station=Stations.Station(kind,recipe);local timeline=assert(Timeline.Describe(kind,recipe));local stage=assert(timeline.stages[stageIndex]);local elapsed=stage.ticks*fraction
 b.kamWork=assert(Timeline.At(kind,recipe,stage.startTick+elapsed));u.task.stages={};for i,v in ipairs(timeline.stages)do u.task.stages[i]={action=v.action,ticks=v.ticks}end
 local clip,at,duration=Window.At(u.task,station,d,Stations.Key(kind,station),stageIndex,elapsed)
 local name=clip or station.phaseClips and station.phaseClips[stage.action]or station.clip;name=d.clipAliases[name]or name;assert(d.clips[name],'Unbound original stage '..kind..'/'..tostring(name))
 if not clip then
  local first,last=stageIndex,stageIndex
  local function mapped(i)local v=timeline.stages[i];local n=station.phaseClips and station.phaseClips[v.action]or station.clip;return d.clipAliases[n]or n end
  while first>1 and mapped(first-1)==name do first=first-1 end;while last<#timeline.stages and mapped(last+1)==name do last=last+1 end
  at=stage.startTick-timeline.stages[first].startTick+elapsed;duration=timeline.stages[last].endTick-timeline.stages[first].startTick
 end
 local p={mode='work',position={table.unpack(assert(station.feet))},buildingKind=kind,buildingOrigin={0,0,0},stationProfile=station,tools=station.tools,toolsHeld={},activeTool=1,kamWork=b.kamWork,productionWorkClip=name,workElapsed=at*tickSeconds,workDuration=duration*tickSeconds,direction=require('scheme1.World').Definition(b).facing,nativeYaw=station.yawDeg}
 for i in ipairs(station.tools or{})do p.toolsHeld[i]=true end
 local frame,geometry,a=renderFrame(s,b,u.type,p,at*tickSeconds)
 return frame,geometry,{role=u.type,building=kind,recipe=index,stage=stageIndex,action=stage.action,stageFraction=fraction,requestedClip=name,selectedClip=a.clip,originalStageProvider=timeline.timingProvider,source='ProductionWorkWindow.At/WorkPlayback + original Station feet/yaw + Skinned.Attach/UpdateTools/ObjectMotion/Room',presentationQA=true,authorityWorldCreated=false}
end
function M.WorkCases()
 local C=require('reborn.Catalog');local Motion=require('scheme1.ProductionMotion');local Timeline=require('scheme1.KamWorkTimeline');local out={}
 for _,kind in ipairs(C.Keys(require('scheme1.Library').buildings))do if Motion.Bank(kind)then for index,recipe in ipairs(C.buildings[kind].recipes or{})do local clock=Timeline.Describe(kind,recipe);if clock then for stage,v in ipairs(clock.stages)do out[#out+1]={kind=kind,recipe=index,stage=stage,action=v.action}end end end end end
 return out
end
function M.TransferCases()
 local C=require('reborn.Catalog');local Stations=require('scheme1.CastStations');local Motion=require('scheme1.ProductionMotion');local result={}
 for _,kind in ipairs(C.Keys(require('scheme1.Library').buildings))do local bank=Motion.InteractionBank(kind)
  if bank and bank.benchBindings then for recipeIndex,recipe in ipairs(C.buildings[kind].recipes or{})do local key=Stations.Key(kind,Stations.Station(kind,recipe));local all=bank.benchBindings[key]or bank.benchBindings
   for _,mode in ipairs({'placeMaterial','collectOutput'})do for index,row in ipairs(all[mode]or{})do
    result[#result+1]={kind=kind,recipe=recipeIndex,mode=mode,index=index,clip=row.clip}
   end end
  end end
 end
 return result
end
function M.Transfer(kind,recipeIndex,mode,index,fraction)
 local Motion=require('scheme1.ProductionMotion');local Stations=require('scheme1.CastStations');local s,b,u,d,recipe=stateFor(kind,recipeIndex)
 local station=Stations.Station(kind,recipe);local key=Stations.Key(kind,station);local bank=Motion.InteractionBank(kind);local rows=(bank.benchBindings[key]or bank.benchBindings)[mode];local row=assert(rows[index])
 local binding=assert(Motion.Bench(kind,key,mode,row.ware,row.ordinal,row.animalIndex,row.animalAge));assert(binding.clip==row.clip,'Source bench overload requires a distinct original animal context')
 local animalContext
 if kind=='htStables'and row.animalIndex then
  local beast=assert(b.beasts[row.animalIndex],'Original animal slot missing');local savedAge=beast.age
  -- Select the explicitly authored age context without changing the actor
  -- pose/feet, source animal anchors or original Buildings animal renderer.
  if row.animalAge~=nil then beast.age=row.animalAge end
  assert(not beast.removed and not beast.empty and beast.alive~=false,'Original contact animal is unavailable')
  animalContext={source='Verbatim frozen NativeSession.building animal initializer, rendered by original Buildings.loadDetail/Update',index=row.animalIndex,initializedAge=savedAge,displayAge=beast.age,authoredAgeSelection=row.animalAge~=nil,authorityWorldCreated=false,legalProgressionClaim=false}
 end
 local actor,ownership=TransferSource.At(s,b,u,recipe,mode,row,fraction)
 local slot=assert(actor.transferSlot)
 -- NativeInterior owns the queue name; Scene.pose maps its collectOutput to
 -- take before SkinnedActors. Keep both names in QA metadata, not in playback.
 local renderMode=mode=='collectOutput'and'take'or mode
 d=require('scheme1.SkinnedActors').InteractionDefinition(d,{mode=renderMode,transferSlot=slot,buildingKind=kind});assert(d.clips[slot.clip]);local timer=actor.timer
 local p={mode=renderMode,position={table.unpack(row.feet)},direction=require('scheme1.World').Definition(b).facing,nativeYaw=slot.yawDeg,buildingKind=kind,buildingOrigin={0,0,0},stationProfile=station,tools=station.tools,toolsHeld=actor.toolsHeld,activeTool=actor.activeTool,transferSlot=slot,transferSourceVisual=actor.transferSourceVisual,transferTarget={yawDeg=slot.yawDeg,feet={table.unpack(row.feet)}},benchTransfer=true,timer=timer,actionDuration=actor.motionDuration,carry=actor.carryWare,cargoVisual=actor.cargoVisual,cargoSourceKind=actor.cargoVisual and actor.cargoVisual.sourceKind or kind,cargoSourceRecipe=actor.cargoVisual and actor.cargoVisual.sourceRecipe or key}
 local out,geometry,a=renderFrame(s,b,u.type,p,timer*tickSeconds)
 return out,geometry,{role=u.type,building=kind,recipe=recipeIndex,mode=mode,renderMode=renderMode,phase=fraction,selectedClip=a.clip,benchIndex=index,animalContext=animalContext,ownership=ownership,ownershipTick=6,ownershipSource='Original NativeInterior queue and Ready timer-six handoffs; selected isolated timeline, navigation skipped',source='Original ProductionMotion.Bench feet/yaw/slot + Scene collectOutput-to-take/cargoVisual mapping + Skinned.Attach + Tools/ObjectMotion + Room',precedingCarryHistoryVerified=true,precedingNavigationVerified=false,toolsHeldContext='Original preceding queue return/take callbacks',presentationQA=true,authorityWorldCreated=false}
end
function M.Field(kind,script,phase,fraction)
 local s,b,u,d,recipe=stateFor(kind,1);local station=require('scheme1.CastStations').Station(kind,recipe);local field=assert(station.field)
 local bank=require('scheme1.ProductionMotion').Bank(kind);local row=bank.fieldStageBindings and bank.fieldStageBindings[script]and bank.fieldStageBindings[script][phase]
 local action=phase=='sow'and'sow'or field.action;local name=row and row.clip or action=='sow'and'scatter_seed'or field.clip;name=d.clipAliases[name]or name
 local duration=row and row.duration or assert(d.clips[name]).duration
 local p={mode='work',position={table.unpack(field.feet)},direction='S',nativeYaw=field.yawDeg,buildingKind=kind,buildingOrigin={0,0,0},stationProfile=station,outdoorWork=true,fieldAction=action,tools=field.tools,toolsHeld={},activeTool=1,workElapsed=duration*fraction,workDuration=duration}
 for i in ipairs(field.tools or{})do p.toolsHeld[i]=not(action=='sow')end
 if row then p.fieldScript=script;p.fieldVisual={phase=phase,elapsedTicks=duration*fraction/tickSeconds+1,durationTicks=duration/tickSeconds};p.fieldTickAlpha=0;p.fieldTickSeconds=tickSeconds end
 local out,geometry,a=renderFrame(s,b,u.type,p,duration*fraction)
 return out,geometry,{role=u.type,building=kind,mode='work',fieldScript=script,fieldPhase=phase,phase=fraction,selectedClip=a.clip,source='Original field.feet/yaw + FieldPlayback/fieldAction/Attach/Tools/ObjectMotion/Room; actor-at-resource canonical space only, no fabricated world resource',presentationQA=true,authorityWorldCreated=false,worldFieldPlacementVerified=false}
end
function M.Appearance(kind,fraction)
 local s,b,u,d,recipe=stateFor(kind,1);local m=require('scheme1.World').Definition(b);local station=m.castRecipe or{};local feet=m.anchors.work or m.anchors.rest or m.anchors.door
 b.workflowActor.mode='idle';local p={mode='idle',position={table.unpack(feet)},direction=m.facing or'S',buildingKind=kind,buildingOrigin={0,0,0},stationProfile=station}
 local out,geometry,a=renderFrame(s,b,u.type,p,fraction)
 return out,geometry,{role=u.type,building=kind,mode='idle',phase=fraction,selectedClip=a.clip,source='Original building/occupation/room at original local anchor; appearance coverage only',presentationQA=true,authorityWorldCreated=false}
end
function M.Base(role,mode,fraction)
 local Skin=require('scheme1.SkinnedActors');local d=assert(Skin.Definition(role));P.Attach({view={buildings={},units={}}})
 local p={mode=mode,position={0,0,0},direction='S',visible=true,inView=true,time=0,military=(require('data.Definitions').units[role]or{}).isSoldier==true,walkPhase=fraction}
 local stride=mode=='walk'and Skin.WalkStride(d,p);p.distance=stride and fraction*stride or 0
 animate(1,role,p);local a=P.AnimationActors()[1];local duration=assert(a.definition.clips[a.clip]).duration;p.time=duration*fraction;local animation=animate(1,role,p)
 Mounted.Reset();Mounted.BeginFrame();Mounted.UpdateActor(1,d,p,true,true)
 if stride then local distance=p.distance;local steps=math.max(1,math.ceil(distance/.1));for i=1,steps do p.position={0,0,distance*i/steps};Mounted.BeginFrame();Mounted.UpdateActor(1,d,p,true,true)end end
 local row={id=1,role=role,position=p.position,direction=p.direction,mode=mode,visible=true,nearVisible=true,animation=animation,riderRootOffset=Skin.Mounted(d)and d.mount.riderRootOffsetNative or nil}
 return {time=0,atmosphere=require('scheme1.Atmosphere').Sample(0),units={[1]=row},buildings={},workpieces={},productionObjects={workpieces={},extras={}},rooms={rooms={}},mounted=Mounted.Frame()},SDK.Geometry(),{role=role,mode=mode,phase=fraction,selectedClip=animation.clip,source='Original Skinned choose/phaseTime/bodyPose/Attach + MountMotion.Update',presentationQA=true,authorityWorldCreated=false}
end
return M
