-- SPDX-License-Identifier: AGPL-3.0-only
-- Integration of the actual frozen pose, scene selection and all presentation adapters.
local resources='UnityProject/Assets/Game/Resources/'
local function source(name)return dofile(resources..name)end
local function jsonfile(path)local file=assert(io.open(path,'rb'));local value=cjson.decode(file:read('*a'));file:close();return value end
source('LegacyAuthority.lua.txt')
__mk_frontend=source('LegacyFrontend.lua.txt');source('LegacyInterface.lua.txt')(__mk_frontend)
local p=source('LegacyPresentation.lua.txt');p.Configure(jsonfile('UnityProject/Assets/Game/Imported/town-assets.json'))
__mk_graphics=source('LegacyGraphics.lua.txt');source('LegacySpatial.lua.txt');p.Attachments(source('LegacyAttachments.lua.txt'))
local prod=source('LegacyProduction.lua.txt');prod.BuildingMotion(source('LegacyBuildingMotion.lua.txt'));p.Production(prod)
local sdk=source('LegacyProductionObjects.lua.txt');sdk.Configure(jsonfile(resources..'LegacyProductionObjectsData.json'));p.ProductionObjects(sdk)
local rooms=source('LegacyRooms.lua.txt');rooms.Configure(sdk);p.Rooms(rooms)
local mount=source('LegacyMounted.lua.txt');mount.Configure(sdk);p.Mounted(mount)
local far=source('LegacyDistantActors.lua.txt');far.Configure(sdk,jsonfile(resources..'LegacyDistantActorsData.json'),{readyResources={}});p.DistantActors(far)
local near=source('LegacyActorReadiness.lua.txt');near.Configure(sdk,jsonfile(resources..'LegacyActorReadinessData.json'),{stream=far});p.Readiness(near)
local fade=source('LegacyPoseTransitions.lua.txt');fade.Configure(sdk);p.Transitions(fade)
local night=source('LegacyNight.lua.txt');night.Configure(sdk,jsonfile(resources..'LegacyNightData.json'),source('LegacyNightModels.lua.txt'),source('LegacyNightQuality.lua.txt'));p.Night(night)
local money=source('LegacyMoneyHouse.lua.txt');money.Configure(sdk,jsonfile(resources..'LegacyMoneyHouseData.json'));p.MoneyHouse(money)
local file=assert(io.open('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json','rb'));__mk_files['saves/peace-population-300.json']=file:read('*a');file:close()
local session=assert(require('game.Persistence').ReadPeace300Review());__mk_graphics.Terrain(session.view);p.Attach(session);__mk_frontend.StartTown(p.State(),1280,720,1)
p.Camera{focusX=100,focusY=.7,focusZ=100,span=36,yaw=30,pitch=40,cameraMoving=false}
local Codec=require('platform.Codec')
local function snapshot()return Codec.Encode({world=require('sim.Game').Snapshot(session.authority),actors=session.actors,cargo=session.cargo},1)end
local before=snapshot();local frame,settled;local count=0
for attempt=1,512 do
 count=attempt;frame=Codec.Decode(p.Frame(0,false,1/60,attempt));local keys={}
 for _,row in pairs(frame.actorReadiness.requests)do keys[#keys+1]=row.key end
 if #keys>0 then near.ResourcesReady(keys)end
 settled=true
 for _,row in pairs(frame.actorReadiness.actors)do if not row.ready then settled=false end end
 for _,row in pairs(frame.distantActors.actors)do if row.handled and not row.ready then settled=false end end
 if settled then break end
end
assert(settled,'Original resource queue did not settle');assert(snapshot()==before,'Presentation changed the authoritative world, actors or cargo')
local selected=next(frame.units);local at=frame.units[selected].position
p.Camera{focusX=at[1],focusY=at[2]+.7,focusZ=at[3],span=6,yaw=30,pitch=40,cameraMoving=false}
for attempt=1,512 do
 frame=Codec.Decode(p.Frame(0,false,1/60,512+attempt));local keys={};for _,row in pairs(frame.actorReadiness.requests)do keys[#keys+1]=row.key end;if #keys>0 then near.ResourcesReady(keys)end
 settled=true;for _,row in pairs(frame.actorReadiness.actors)do if not row.ready then settled=false end end
 for _,row in pairs(frame.distantActors.actors)do if row.handled and not row.ready then settled=false end end
 if settled then break end
end
assert(settled,'Original near replacement did not become ready');assert(snapshot()==before,'Near/far handoff changed authority')
local close,other,groups,roomsCount=0,0,0,0
for _,row in pairs(frame.units)do if row.nearVisible then close=close+1 else other=other+1 end end
for _ in pairs(frame.distantActors.groups)do groups=groups+1 end;for _ in pairs(frame.rooms.rooms)do roomsCount=roomsCount+1 end
print('FULL_RENDER_PIPELINE_PASS warmFrames='..count..' near='..close..' other='..other..' groups='..groups..' rooms='..roomsCount)
local report={passed=true,scope='Integrated original Lua selection and animation chain; SDK completion acknowledgments only, not Unity/GPU verification',warmFrames=count,nearActors=close,otherActors=other,staticGroups=groups,rooms=roomsCount,authorityExact=true}
file=assert(io.open('Docs/validation/full-actor-pipeline.json','wb'));file:write(cjson.encode(report));file:close()
