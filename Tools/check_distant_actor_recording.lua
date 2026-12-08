-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
assert(loadfile('Tools/spatial_math.lua'))()
local function read(path)local f=assert(io.open(path,'rb'));local t=f:read('a');f:close();return t end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local D=assert(loadfile('Tools/distant_actor_recording.lua'))();D.Configure(SDK,cjson.decode(read('.local-fixtures/distant-actor-data.json')))
local Skin=require('scheme1.SkinnedActors');local Codec=require('platform.Codec');local Game=require('sim.Game')
local binding={world={},time=0};local u={id=1,type='utSerf'};local d=Skin.Definition(u.type)
local p={visible=true,inView=true,position={1,0,2},direction='S',mode='walk',time=0,distance=0,walkPhase=.3}
for i=1,6 do D.Begin(binding);D.Actor(u,p,d,true);D.Frame()end
local old=assert(D.State().distantActors[1]);local group=D.State().distantGroups[old];assert(group)
local previous=group.model.name
p.carry='wtTimber';D.Begin(binding);local decision=D.Actor(u,p,d,true)
assert(decision.ready and decision.heldForReady,'New carry action must retain compatible old body until actual pose arrives')
assert(D.State().distantGroups[old].model.name==previous,'Cold action changed body before sockets/props ready')
for i=1,6 do D.Begin(binding);D.Actor(u,p,d,true);D.Frame()end
assert(D.State().distantProps[1].cargo,'Original baked carry socket must instantiate original cargo')
local carry=D.State().distantProps[1].cargo.node;assert(D.State().distantGroups[carry])
D.Begin(binding);D.Actor(u,p,d,false);D.Frame();assert(not D.State().distantGroups[carry]and not D.State().distantGroups[old],'Near switch must detach all original far instances')
-- The original Request/Pump queue executes with deferred claim even though the
-- offline SDK load callback is synchronous. No fabricated static poses are used.
D.Configure(SDK,nil,{readyResources={}})
for i=1,4 do
 D.Begin(binding);local pending=D.Actor(u,p,d,true)
 assert(not pending.ready,'Unready external resource must not display carry bind mesh')
 assert(not D.Frame().carrierEntryReady,'Entry must wait for actual external carrier resources')
end
assert(#D.ResourceRequests()>0,'External loader must receive source Pump requests')
local loaded={}
local entryFrame
for i=1,40 do
 local paths={};for _,request in ipairs(D.ResourceRequests())do paths[#paths+1]=request.key;loaded[request.key]=true end
 D.ResourcesReady(paths);D.Begin(binding);D.Actor(u,p,d,true);entryFrame=D.Frame()
 if entryFrame.carrierEntryReady then break end
end
assert(entryFrame.carrierEntryReady,'Original carrier warm set did not complete during entry')
assert(D.State().distantActors[1]and D.State().distantGroups[D.State().distantActors[1]],'True external completion must unlock original pose')
for _,carry in ipairs({false,'wtTimber'})do
 p.carry=carry or nil
 local _,frames=Skin.LodPose(d,p,0)
 local poses={}
 for i=0,19 do
  p.walkPhase=i/20
  local expected=assert(Skin.LodPose(d,p,0)).model
  assert(loaded['Model:'..expected],'Entry skipped an original carrier pose '..expected)
  D.Begin(binding);D.Actor(u,p,d,true);D.Frame()
  local node=assert(D.State().distantActors[1])
  local shown=D.State().distantGroups[node].model.name
  assert(shown==expected,'Warmed carrier must immediately display the original phase mesh')
  poses[shown]=true
 end
 local count=0;for _ in pairs(poses)do count=count+1 end
 assert(count==#frames,'Walking must sample all original meshes through one cycle')
end
D.Configure(SDK)
local P=assert(loadfile('Tools/presentation_adapter.lua'))()
__mk_files['saves/peace-population-300.json']=read('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json')
local session=assert(require('game.Persistence').ReadPeace300Review());local Rooms=assert(loadfile('Tools/room_recording.lua'))();Rooms.Configure(SDK);P.Rooms(Rooms);P.Attach(session)
local before=Codec.Encode({world=Game.Snapshot(session.authority),actors=session.actors,cargo=session.cargo},7)
P.Frame(0,false);local s=P.State();local total=0;for _,unit in pairs(s.world.units)do if unit.alive then total=total+1 end end
local frame
for tick=1,180 do
 D.Begin(s)
 for id,unit in pairs(s.world.units)do if unit.alive then local pose=s.poses[id];D.Actor(unit,pose,Skin.Definition(unit.type,pose.buildingKind),true)end end
 frame=D.Frame()
end
assert(before==Codec.Encode({world=Game.Snapshot(session.authority),actors=session.actors,cargo=session.cargo},7),'Distant projection changed authority')
Rooms.AfterActors(s,{})
local dining=0;for id,parts in pairs(D.State().distantProps)do local held=parts.dining;if held and held.setting and D.State().distantGroups[held.node]then
 dining=dining+1;local field=held.seatKey=='cup'and'distantCupOwner'or'distantSpoonOwner';assert(held.setting[field]==id,'Distant utensil owner must remain original source actor');assert(held.parked.enabled==false,'Held distant utensil must not remain parked')
end end;assert(dining>0,'Real review must exercise original far dining ownership')
assert(s.distantProps==D.State().distantProps and s.distantGroups==D.State().distantGroups,'Room utensil sync must use the same original distant graph')
local groups,instances,ready,props=0,0,0,0
for _,g in pairs(frame.groups)do groups=groups+1;for _ in pairs(g.instances)do instances=instances+1 end end
for _,a in pairs(frame.actors)do if a.ready then ready=ready+1 end end
for _,parts in pairs(D.State().distantProps)do for _,part in pairs(parts)do if D.State().distantGroups[part.node]then props=props+1 end end end
assert(ready==total,'Not all original review actors acquired compatible baked/static bodies: '..ready..'/'..total)
local report={schema='distant-actor-recording-1',actors=total,ready=ready,groups=groups,instances=instances,propInstances=props,distantDiningOwners=dining,roomSharedOwnership=true,resources=frame.resources,originalUpdate=true,originalRequestPump=true,compatibleCarryColdBarrier=true,originalNearDetach=true,externalReadinessBarrier=true,sourceCarrierEntryWarm=true,sourceCarrierPhaseMeshes=true,authorityUnchanged=true,originalStaticFramesOnly=true,unityVerified=false,passed=true}
local f=assert(io.open('Docs/validation/delivery-distant-actor-recording.json','wb'));f:write(cjson.encode(report));f:close();print(cjson.encode(report))
