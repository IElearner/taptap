-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/spatial_math.lua'))()
local function read(path)local f=assert(io.open(path,'rb'));local s=f:read('a');f:close();return s end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local Far=assert(loadfile('Tools/distant_actor_recording.lua'))();Far.Configure(SDK,cjson.decode(read('.local-fixtures/distant-actor-data.json')),{readyResources={}})
local Near=assert(loadfile('Tools/actor_readiness_recording.lua'))();Near.Configure(SDK,cjson.decode(read('.local-fixtures/actor-readiness-data.json')),{stream=Far})
local Rooms=assert(loadfile('Tools/room_recording.lua'))();Rooms.Configure(SDK)
local P=assert(loadfile('Tools/presentation_adapter.lua'))();P.Rooms(Rooms)
__mk_files['saves/peace-population-300.json']=read('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json')
local session=assert(require('game.Persistence').ReadPeace300Review());P.Attach(session)
local Codec=require('platform.Codec');local Game=require('sim.Game');local Skin=require('scheme1.SkinnedActors')
local function authority()return Codec.Encode({world=Game.Snapshot(session.authority),actors=session.actors,cargo=session.cargo},7)end
local before=authority();P.Frame(0,false);local s=P.State();local total,ready,diners=0,0,0
local frame;local definitions={};for id,u in pairs(s.world.units)do if u.alive then total=total+1;definitions[id]=Skin.Definition(u.type,s.poses[id].buildingKind)end end
for tick=1,240 do
 local complete={};for _,r in ipairs(Far.ResourceRequests())do complete[#complete+1]=r.key end;Near.ResourcesReady(complete)
 Far.Begin(s);Near.Begin(s);ready=0
 for id,definition in pairs(definitions)do if Near.Probe(id,definition,s.poses[id])then ready=ready+1 end end
 frame=Near.Frame();if ready==total then break end
end
assert(ready==total,'Incomplete original real review near poses '..ready..'/'..total)
assert(before==authority(),'Original near readiness changed authority')
local model,animation,material=0,0,0
for _,row in pairs(frame.actors)do for _,r in ipairs(row.required)do if r.kind=='Model'then model=model+1 elseif r.kind=='Animation'then animation=animation+1 elseif r.kind=='Material'then material=material+1 else error('Unexpected source near resource kind '..r.kind)end end end
for id in pairs(definitions)do local p=s.poses[id];if p.mode=='dine'then diners=diners+1;assert(p.diningItem,'Original dining pose needs the real room seat');assert(not p.diningItem.distantSpoonOwner and not p.diningItem.distantCupOwner,'Readiness must not steal source seat ownership')end end
local report={schema='actor-readiness-live-1',actors=total,ready=ready,realDiningPoses=diners,requiredModelReferences=model,requiredAnimationReferences=animation,requiredMaterialReferences=material,sourceDependenciesOnly=true,authorityUnchanged=true,readinessDoesNotClaimDiningOwnership=true,resources=frame.resources,unityVerified=false,passed=true}
local f=assert(io.open('Docs/validation/delivery-actor-readiness-live.json','wb'));f:write(cjson.encode(report));f:close();print(cjson.encode(report))
