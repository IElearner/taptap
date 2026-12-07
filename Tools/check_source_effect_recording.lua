-- SPDX-License-Identifier: AGPL-3.0-only
-- Isolated final-frame inputs. Effects and measured contact data are frozen source;
-- this checks their execution/graph, not a live animation's hand contact on screen.
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/presentation_adapter.lua'))();assert(loadfile('Tools/spatial_math.lua'))()
local function read(p)local f=assert(io.open(p,'rb'));local b=f:read('a');f:close();return b end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local F=assert(loadfile('Tools/source_effect_recording.lua'))();F.Configure(SDK,cjson.decode(read('.local-fixtures/source-effects-data.json')))
local N=require('scheme1.NativeSession');local Game=require('sim.Game');local Codec=require('platform.Codec');local Skin=require('scheme1.SkinnedActors');local A=require('scheme1.Assets')
local n=N.New{mode='peace',difficulty='normal',seed=17};local world=setmetatable({paused=false},{__index=n.view})
local state={world=world,time=1,focusX=0,focusZ=0,span=14,pitch=47,yaw=35,options={quality='high'},poses={},lastDetailActors={},buildings={}}
local before=Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},1)
local function xyz(v)return{v.x,v.y,v.z}end
local function frame(p,q)return{position=p,rotationXYZW=q or{0,0,0,1},scale={1,1,1},enabled=true}end
local finalRoot=frame({0,0,0})
local function definition(role,building)return assert(Skin.Definition(role,building))end
local function actor(d,clip,time,prop)
 local result={definition=d,clip=clip,clipTime=time,file=d.productionBank and d.productionBank.clips[clip]and d.productionBank.clips[clip].file,visible=true,mode='work',objectAttachmentNodes={}}
 if prop then result.objectAttachmentNodes.tool1=SDK.CreateProp(prop)end;return result
end
-- Paid spark: cross the original event phase with its actual measured tool tip.
local d=definition('utSmith','htArmorSmithy');local e=d.productionBank.effects[1];local duration=d.productionBank.clips[e.clip].duration
local a=actor(d,e.clip,(e.phase-.01)*duration,e.prop);state.poses[1]={mode='work',visible=true,inView=true,actorPixels=100,position={0,0,0}};state.lastDetailActors[1]=true
local at=A.V(e.expectedActor)-A.V(e.tip);local tool=frame(xyz(at));tool.prop=e.prop;tool.socket=e.socket
local finals={['1']={root=finalRoot,attachments={tool1=tool},bones={}}};F.AfterBones(state,{[1]=a},finals,.4)
state.time=state.time+.02;a.clipTime=(e.phase+.005)*duration;local emitted=F.AfterBones(state,{[1]=a},finals,.4)
assert(emitted.production.emitted==3 and emitted.production.active==3 and emitted.production.last.kind==e.kind)
local sourceTime=state.time;local frozen=Codec.Encode(emitted.graph,1);world.paused=true
assert(Codec.Encode(F.AfterBones(state,{[1]=a},finals,.4).graph,1)==frozen,'Paused source particles cannot advance on render frames');world.paused=false
state.time=state.time+.5;local expired=F.AfterBones(state,{[1]=a},finals,.4);assert(expired.production.active==0)
F.Reset();state.lastDetailActors={};state.poses={};state.time=2
-- Nursery can: final nozzle actually points downward over the measured soil rectangle.
d=definition('utForester','htForesters');local nursery=require('scheme1.CastStations').Data().buildings.htForesters.recipes.service.nursery
local can=SDK.CreateProp('wateringCan');a=actor(d,nursery.clip,0);a.objectAttachmentNodes.can=can;a.mode='nurseryCare'
state.poses[2]={mode='nurseryCare',nurseryCan=true,stationProfile={nursery=nursery},buildingOrigin={0,0,0},time=state.time,visible=true,inView=true,actorPixels=100,position={0,0,0}}
local q=Quaternion(45,Vector3.RIGHT);local nozzle=Vector3(-1.2,1,-1.5);local canAt=nozzle-q*A.V(nursery.tools[1].tip)
local cf=frame(xyz(canAt),{q.x,q.y,q.z,q.w});cf.prop='wateringCan';cf.socket='ToolSocketR'
finals={['2']={root=finalRoot,attachments={can=cf},bones={}}};local watered=F.AfterBones(state,{[2]=a},finals,.4)
assert(watered.crop.water==18 and watered.crop.emitters==1 and watered.crop[2].forwardDot>.95)
local bad=frame({0,0,0});bad.prop='wateringCan';bad.socket='ToolSocketR';finals['2'].attachments.can=bad
assert(F.AfterBones(state,{[2]=a},finals,.4).crop.water==0,'Level/unevaluated can must not pour onto a floor')
F.Reset();state.time=3;state.poses={};state.lastDetailActors={}
-- Scatter kernels are released only during the actual source outward-hand phase.
d=definition('utFarmer','htFarm');local clip=assert(d.clips.scatter_seed);a=actor(d,'scatter_seed',clip.duration*.6)
state.poses[3]={mode='work',fieldAction='sow',visible=true,inView=true,actorPixels=100,position={0,0,0},contact={0,0,0},workElapsed=.6,time=3}
finals={['3']={root=finalRoot,attachments={},bones={['mixamorig:RightHandMiddle2']=frame({0,1,0})}}}
F.AfterBones(state,{[3]=a},finals,.4);state.time=3.04;state.poses[3].workElapsed=.64
local sown=F.AfterBones(state,{[3]=a},finals,.4);assert(sown.crop.seeds>0 and sown.crop.emitters==1)
F.Reset();state.time=4;state.poses={};state.lastDetailActors={[4]=true}
-- Linen uses its authored pierced hole and releases beyond the original interval.
d=definition('utCarpenter','htArmorWorkshop');e=d.productionBank.processContacts[1];duration=d.productionBank.clips[e.clip].duration
a=actor(d,e.clip,(e.phase-.01)*duration,'needle');state.poses[4]={mode='work',visible=true,inView=true,actorPixels=100,position={0,0,0},buildingOrigin={0,0,0}}
local tip=A.V(e.holeBuilding)+Vector3(0,.01,0);tool=frame(xyz(tip-A.V(e.tip)));tool.prop='needle';tool.socket=e.socket
finals={['4']={root=finalRoot,attachments={tool1=tool},bones={}}};F.AfterBones(state,{[4]=a},finals,.4)
state.time=4.02;a.clipTime=(e.phase+.005)*duration;local threaded=F.AfterBones(state,{[4]=a},finals,.4);local _,prod=F.States();assert(prod.threads and prod.threads[1].scale.y>0)
state.time=4.04;a.clipTime=(e.releasePhase+.01)*duration;F.AfterBones(state,{[4]=a},finals,.4);assert(prod.threads[1].scale.y==0)
F.Reset();state.time=5;state.poses={};state.lastDetailActors={}
-- Actors.Update's independent woodcutter effect is active for the adopted v3
-- clip too. Use its real definition/contact time; guards stay in WoodImpact.
d=definition('utWoodcutter','htWoodcutters');clip=assert(d.clips.fell_tree)
assert(clip.file:find('woodcutter-chop-v3',1,true),'Must exercise actual adopted v3, not an obsolete replacement')
local contact=clip.contact or clip.duration*.65
a=actor(d,'fell_tree',contact+.04);a.role='utWoodcutter'
local pose={mode='work',visible=true,inView=true,actorPixels=80,position={2,0,3},contact={2.6,.8,3.4},outdoorPlan={action='chop'},workElapsed=clip.duration*2+.04,time=5}
state.poses[5]=pose
local yaw=Quaternion(41,Vector3.UP);local root=frame({2,0,3},{yaw.x,yaw.y,yaw.z,yaw.w})
finals={['5']={root=root,attachments={},bones={}}}
local burst=F.AfterBones(state,{[5]=a},finals,.4);assert(burst.woodImpact.active==6 and burst.woodImpact.pooled==6)
local wa=assert(F.WoodActors()[5]);local pool=wa.woodImpact;local firstKey=pool.chips[1].key
local age=.04;local spread=math.sin(2.31+2*.73);local shift=Vector3(spread*.8,.79,-.93)*age+Vector3(0,-2.5*age*age,-.015)
local expected=A.V(pose.contact)+yaw*shift
assert((pool.chips[1].worldPosition-expected).length<1e-6,'Wood chips must use original contact, cycle and actor world rotation')
local exported=false;for key,row in pairs(burst.graph)do if key==firstKey then exported=true;assert(row.models or row.parts or row.draws or row.components)end end
assert(exported,'Actor-local chips must actually reach exported effect graph')
local frozenWood=Codec.Encode(burst.graph,1);world.paused=true
assert(Codec.Encode(F.AfterBones(state,{[5]=a},finals,.4).graph,1)==frozenWood,'Paused repeated finalization must keep source clip age')
world.paused=false
local function hidden(change,restore)
 change();assert(F.AfterBones(state,{[5]=a},finals,.4).woodImpact.active==0)
 restore();assert(F.AfterBones(state,{[5]=a},finals,.4).woodImpact.active==6)
 assert(F.WoodActors()[5].woodImpact.chips[1].key==firstKey,'Original six-fragment pool must be reused')
end
hidden(function()pose.actorPixels=79.999 end,function()pose.actorPixels=80 end)
hidden(function()pose.inView=false end,function()pose.inView=true end)
hidden(function()pose.visible=false end,function()pose.visible=true end)
hidden(function()a.visible=false end,function()a.visible=true end)
hidden(function()pose.outdoorPlan.action='plant' end,function()pose.outdoorPlan.action='chop' end)
hidden(function()pose.mode='walk' end,function()pose.mode='work' end)
hidden(function()pose.contact=nil end,function()pose.contact={2.6,.8,3.4} end)
hidden(function()a.role='utFarmer' end,function()a.role='utWoodcutter' end)
hidden(function()a.clip='idle' end,function()a.clip='fell_tree' end)
hidden(function()a.clipTime=contact-.001 end,function()a.clipTime=contact+.04 end)
hidden(function()a.clipTime=contact+.24 end,function()a.clipTime=contact+.04 end)
assert(F.AfterBones(state,{[5]=a},{},.4).woodImpact.active==0,'Uncaptured/offscreen actor must hide its fragments')
assert(F.AfterBones(state,{[5]=a},finals,.4).woodImpact.active==6)
assert(F.AfterBones(state,{}, {},.4).woodImpact.pooled==0,'Removed actor must release private effect roots')
assert(before==Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},1),'Cosmetic source effects changed simulation or inventory')
print('Original source effects PASS: paid spark, nursery, seed, linen; actual v3 WoodImpact source contact/yaw/cycle/80px guards/six-chip pool/pause/hide/export/lifetime; authority exact; isolated final frames, live visual pending')
