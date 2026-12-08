-- SPDX-License-Identifier: AGPL-3.0-only
-- CPU-only instrumentation in a private native Lua VM. Frozen rules untouched.
local function read(path)local f=assert(io.open(path,'rb'));local b=f:read('a');f:close();return b end
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
__mk_frontend=assert(loadfile('Tools/frontend_adapter.lua'))();assert(loadfile('Tools/interface_adapter.lua'))()(__mk_frontend)
local P=assert(loadfile('Tools/presentation_adapter.lua'))()
local B=assert(loadfile('Tools/delivery_presentation_binary.lua'))();assert(type(__mk_binary_encode)=='function','Native encoder is required to isolate Frame CPU');P.Binary(B.Encode)
P.Configure(cjson.decode(read('UnityProject/Assets/Game/Imported/town-assets.json')))
__mk_files['saves/peace-population-300.json']=read('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json')
local session=assert(require('game.Persistence').ReadPeace300Review());P.Attach(session);__mk_presentation=P
local G=assert(loadfile('Tools/graphics_recording.lua'))();__mk_graphics=G
assert(loadfile('Tools/spatial_math.lua'))()
P.Attachments(assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAttachments.lua.txt'))())
local Production=assert(loadfile('Tools/production_adapter.lua'))();Production.BuildingMotion(assert(loadfile('UnityProject/Assets/Game/Resources/LegacyBuildingMotion.lua.txt'))());P.Production(Production)
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')));P.ProductionObjects(SDK)
local Rooms=assert(loadfile('Tools/room_recording.lua'))();Rooms.Configure(SDK);P.Rooms(Rooms)
local Mounted=assert(loadfile('Tools/mounted_recording.lua'))();Mounted.Configure(SDK);P.Mounted(Mounted)
local Far=assert(loadfile('Tools/distant_actor_recording.lua'))();Far.Configure(SDK,cjson.decode(read('.local-fixtures/distant-actor-data.json')),{readyResources={}});P.DistantActors(Far)
local Near=assert(loadfile('Tools/actor_readiness_recording.lua'))();Near.Configure(SDK,cjson.decode(read('.local-fixtures/actor-readiness-data.json')),{stream=Far});P.Readiness(Near)
local Transition=assert(loadfile('Tools/original_pose_transition.lua'))();Transition.Configure(SDK);P.Transitions(Transition)
local Money=assert(loadfile('Tools/money_house_recording.lua'))();Money.Configure(SDK,cjson.decode(read('.local-fixtures/money-house-data.json')));P.MoneyHouse(Money)
local Meadow=assert(loadfile('Tools/meadow_recording.lua'))();Meadow.Configure(cjson.decode(read('.local-fixtures/meadow-data.json')));P.Meadow(Meadow)
local Night=assert(loadfile('Tools/night_recording.lua'))();Night.Configure(SDK,cjson.decode(read('.local-fixtures/night-data.json')),assert(loadfile('Tools/night_model_recording.lua'))(),assert(loadfile('Tools/night_quality_recording.lua'))());P.Night(Night)
G.Terrain(session.view);G.Instances(session.view)
local Codec=require('platform.Codec');local Game=require('sim.Game');local function saved()return Codec.Encode({world=Game.Snapshot(session.authority),actors=session.actors,cargo=session.cargo},7)end
local before=saved();local tokens=0
__mk_frontend.StartTown(P.State(),1280,720,1)
local first=session.view.buildings[1];local cx,cz=require('scheme1.World').Center(first)
P.Camera({focusX=cx,focusY=1,focusZ=cz,span=30,yaw=30,pitch=32,displayWidth=1280,displayHeight=720,pixelRatio=1,cameraMoving=false,viewClock=0})
local function frame()tokens=tokens+1;return P.Frame(0,false,0,tokens,true)end
local ready=0
for i=1,400 do
 frame();local requests=Far.ResourceRequests();local complete={};for _,r in ipairs(requests)do complete[#complete+1]=r.key end;Near.ResourcesReady(complete)
 local current=Near.Frame();ready=0;for _,r in pairs(current.actors)do if r.ready then ready=ready+1 end end
 if #requests==0 and current.resources.queued==0 and current.resources.active==0 and i>24 then break end
end
-- Consume geometry to reproduce the ordinary bridge, while retaining the
-- original warm chunk history. No camera/world animation time is advanced.
Meadow.Geometry();SDK.Geometry();local stable=frame();local baseline,baselineLast={},nil;for i=1,30 do local t=os.clock();baselineLast=frame();baseline[i]=(os.clock()-t)*1000 end
local rows,restore={},{}
local function wrap(name,fn,arity)
 local row={calls=0,seconds=0};rows[name]=row
 if arity==2 then return function(...)local t=os.clock();local a,b=fn(...);row.seconds=row.seconds+os.clock()-t;row.calls=row.calls+1;return a,b end end
 return function(...)local t=os.clock();local a=fn(...);row.seconds=row.seconds+os.clock()-t;row.calls=row.calls+1;return a end
end
local function method(module,key,label,arity)
 local old=assert(module[key],label);module[key]=wrap(label,old,arity);restore[#restore+1]=function()module[key]=old end
end
local function upvalue(fn,key,label)
 for i=1,100 do local name,value=debug.getupvalue(fn,i);if name==key then debug.setupvalue(fn,i,wrap(label,value));restore[#restore+1]=function()debug.setupvalue(fn,i,value)end;return end;if not name then break end end;error('Missing source upvalue '..key)
end
upvalue(P.Frame,'pose','source.Scene.pose');upvalue(P.Frame,'animate','presentation.animate')
local lists={
 {Production,'production',{'Prepare','Actor','Frame','Roofs','Nodes'}},
 {SDK,'objects',{'Prepare','Actor','Frame'}},
 {Rooms,'rooms',{'BeforeActors','AttachPose','AfterActors','Frame'}},
 {Mounted,'mounted',{'BeginFrame','AttachPose','UpdateActor','Frame'}},
 {Far,'far',{'Begin','Actor','Frame'}},
 {Near,'near',{'Begin','Probe','Frame'}},
 {Transition,'transition',{'Update','Layers'}},
 {Night,'night',{'Update'}},{Money,'money',{'Update','Frame'}},{Meadow,'meadow',{'Frame'}},
 {__mk_frontend,'quality',{'TownVisualSelection'}},
}
for _,spec in ipairs(lists)do for _,key in ipairs(spec[3])do method(spec[1],key,spec[2]..'.'..key,spec[1]==Near and key=='Probe'and 2 or 1)end end
-- Keep the original function reference as P.Binary's callback so it measures
-- precisely the existing native encoding, without adding a second encoding.
P.Binary(wrap('native.Encode',B.Encode))
local measured={};local last
local okay,why=xpcall(function()for i=1,30 do local t=os.clock();last=frame();measured[i]=(os.clock()-t)*1000 end end,debug.traceback)
for i=#restore,1,-1 do restore[i]()end;P.Binary(B.Encode);assert(okay,why)
local function writeWire(name,bytes)local f=assert(io.open('.local-evidence/presentation-profile/'..name..'.bin','wb'));f:write(bytes);f:close()end
writeWire('baseline-first',stable);writeWire('baseline-last',baselineLast);writeWire('wrapped-last',last);writeWire('restored-last',frame())
assert(before==saved(),'Profiling changed authority, actors or cargo')
local data=Codec.Decode(P.Frame(0,false,0,tokens+1));local actors,near,far,rooms=0,0,0,0
for _,row in pairs(data.units)do actors=actors+1;if row.nearVisible then near=near+1 end end
for _,row in pairs((data.distantActors or{}).actors or{})do if row.handled then far=far+1 end end
for _ in pairs(data.rooms.rooms)do rooms=rooms+1 end
local function stats(values)table.sort(values);local sum=0;for _,x in ipairs(values)do sum=sum+x end;return{mean=sum/#values,median=values[math.floor(#values/2)+1],p95=values[math.ceil(#values*.95)]}end
for _,row in pairs(rows)do row.millisecondsPerFrame=row.seconds*1000/30;row.callsPerFrame=row.calls/30;row.seconds=nil end
local report={schema='original-complete-frame-cpu-profile-1',passed=true,baseline=stats(baseline),instrumented=stats(measured),sections=rows,
 actors=actors,near=near,far=far,rooms=rooms,wireBytes=#stable,authorityExactUnchanged=true,successiveUnwrappedFramesByteEqual=stable==baselineLast,firstToProfiledFrameByteEqual=stable==last,
 camera={focus={cx,1,cz},yaw=30,pitch=32,span=30,width=1280,height=720},worldAdvanced=false,viewEngineDelta=0,sourceTick=session.authority.tick,
 scope='Restored adopted 300-person source snapshot, actual complete projection SDK modules, original request/pump with explicit local ready completions; source callbacks only, not Unity/C#/GPU or live Player FPS',
 inclusiveTiming=true,nestedSectionTimesMustNotBeSummed=true,wrapperOverheadIncluded=true,UnityLaunched=false,GPU=false}
if __mk_profile_probe then __mk_profile_probe({P=P,Far=Far,Mounted=Mounted,frame=frame,stable=stable,saved=saved,before=before,report=report})end
local f=assert(io.open('Docs/validation/delivery-presentation-cpu-profile.json','wb'));f:write(cjson.encode(report));f:close();print(cjson.encode(report));return ''
