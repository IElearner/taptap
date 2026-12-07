-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/spatial_math.lua'))()
local function read(path)local f=assert(io.open(path,'rb'));local s=f:read('a');f:close();return s end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local Far=assert(loadfile('Tools/distant_actor_recording.lua'))();local Near=assert(loadfile('Tools/actor_readiness_recording.lua'))()
local high=cjson.decode(read('.local-fixtures/actor-readiness-data.json'));local low=cjson.decode(read('.local-fixtures/distant-actor-data.json'))
local Skin=require('scheme1.SkinnedActors');local Codec=require('platform.Codec');local binding={world={},time=0};local u={id=17,type='utSerf'};local d=Skin.Definition(u.type)
local pose={mode='walk',visible=true,inView=true,position={0,0,0},direction='S',time=0,distance=0,walkPhase=.31,carry='wtTimber'}
local function configure()Far.Configure(SDK,low,{readyResources={}});Near.Configure(SDK,high,{stream=Far})end
local function complete(predicate)local paths={};for _,r in ipairs(Far.ResourceRequests())do if not predicate or predicate(r)then paths[#paths+1]=r.key end end;Near.ResourcesReady(paths)end
configure()
Far.Begin(binding);Near.Begin(binding);assert(not Near.Probe(u.id,d,pose));binding.cameraMoving=true
for i=1,4 do Far.Begin(binding);Near.Begin(binding);Near.Probe(u.id,d,pose);assert(#Far.ResourceRequests()==0,'Original moving-camera pump must not start new requests')end
binding.cameraMoving=false;configure()
-- First establish a complete real far body+carry. Near probes must not mutate it.
for i=1,10 do complete();Far.Begin(binding);Far.Actor(u,pose,d,true);Far.Frame()end
local body=assert(Far.State().distantActors[u.id]);assert(Far.State().distantGroups[body]);assert(Far.State().distantProps[u.id].cargo)
local previous=Codec.Encode({groups=Far.Frame().groups},1);local ready,info;local required={}
for i=1,70 do
 complete(function(r)return r.kind~='Animation'end);Far.Begin(binding);Near.Begin(binding);ready,info=Near.Probe(u.id,d,pose);assert(not ready,'Near must wait for actual Animation completion')
 Far.Actor(u,pose,d,true);assert(previous==Codec.Encode({groups=Far.Frame().groups},1),'Blocked ReadyPose changed displayed far body/socket/props')
 for _,r in ipairs(info.required)do required[r.key]=true end
end
for i=1,60 do complete();Far.Begin(binding);Near.Begin(binding);ready,info=Near.Probe(u.id,d,pose);Far.Actor(u,pose,d,not ready);Far.Frame();if ready then break end end
assert(ready,'Actual Model+Animation+Material completion must unlock original near pose');assert(not Far.State().distantGroups[body],'Only completed near pose may detach far')
-- Independent material barrier: source Pump normally loads descriptions on the
-- main thread. Unity must report its actual async material+textures completion.
configure()
for i=1,80 do complete(function(r)return r.kind~='Material'end);Far.Begin(binding);Near.Begin(binding);ready,info=Near.Probe(u.id,d,pose);assert(not ready,'Unready Unity material must block the complete near pose')end
local materialRequest=false;for _,r in ipairs(Far.ResourceRequests())do if r.kind=='Material'then materialRequest=true end end;assert(materialRequest,'Export the actual source material request')
for i=1,70 do complete();Far.Begin(binding);Near.Begin(binding);ready,info=Near.Probe(u.id,d,pose);if ready then break end end;assert(ready)
-- Source optional prefetches cannot become invented hard dependencies.
configure();Far.Begin(binding);Near.Begin(binding);ready,info=Near.Probe(u.id,d,pose);required={};for _,r in ipairs(info.required)do required[r.key]=true end
for i=1,80 do complete(function(r)return required[r.key]end);Far.Begin(binding);Near.Begin(binding);ready,info=Near.Probe(u.id,d,pose);if ready then break end end
assert(ready and #info.optional>0,'Original optional warm clips must not block current complete pose')
local optionalPending=#Far.ResourceRequests();assert(optionalPending>0,'Exercise pending optional warm resources')
local report={schema='actor-readiness-recording-1',originalReadyPose=true,sharedOriginalRequestPump=true,originalMovingCameraBudget=true,externalAnimationBarrier=true,externalMaterialAndTextureBarrier=true,farBodySocketsPropsRetained=true,farRemovedOnlyAfterNearReady=true,optionalWarmDoesNotBlock=true,optionalRequestsStillPending=optionalPending,unityVerified=false,passed=true}
local f=assert(io.open('Docs/validation/delivery-actor-readiness.json','wb'));f:write(cjson.encode(report));f:close();print(cjson.encode(report))
