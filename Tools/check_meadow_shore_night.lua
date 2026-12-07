-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/presentation_adapter.lua'))()
local G=assert(loadfile('Tools/graphics_recording.lua'))();assert(loadfile('Tools/spatial_math.lua'))()
local function read(p)local f=assert(io.open(p,'rb'));local text=f:read('a');f:close();return text end
local function write(p,text)local f=assert(io.open(p,'wb'));f:write(text);f:close()end
graphics={GetHeight=function()return 960 end,GetWidth=function()return 1280 end,GetDPR=function()return 1 end}
local M=assert(loadfile('Tools/meadow_recording.lua'))();M.Configure(cjson.decode(read('.local-fixtures/meadow-data.json')))
__mk_files['saves/peace-population-300.json']=read('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json')
local n=assert(require('game.Persistence').ReadPeace300Review());local w=n.view;G.Terrain(w);G.Instances(w)
local function foliage()if G.FoliageEnvironment then return assert(G.FoliageEnvironment(w))end;for i=1,30 do local k,v=debug.getupvalue(G.Instances,i);if k=='foliage'then return v.state end;if not k then break end end;error('Original Environment state unavailable')end
local E=foliage();local W=require('scheme1.World');local Codec=require('platform.Codec');local Game=require('sim.Game');local before=Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},7)
local shore={};local Plan=require('scheme1.RiverMeadowPlan')
for key,kind in pairs(w.terrain)do if kind=='water'and(not w.explored or w.explored[key])then
 local x,z=key:match('^(%d+),(%d+)$');x,z=tonumber(x),tonumber(z)
 if #Plan.Shore(w,x,z,G.WaterY(w))>0 then shore[#shore+1]={x=x,z=z,key=key}end
end end
table.sort(shore,function(a,b)return a.z==b.z and a.x<b.x or a.z<b.z end);assert(#shore>0,'Original review contains no explored shoreline')
local at=shore[math.ceil(#shore/2)];local s={world=w,native=n,focusX=at.x*W.cell,focusZ=at.z*W.cell,span=14,time=1200,daylight=1,options={quality='high',releaseGame=true},cameraFrame={radius=48,right={1,0,0}},buildings={},lightHour=23}
local last
for i=1,16 do last=M.Frame(s,G.Environment(w),E,G);M.Geometry()end
assert(last.audit.river.objects.stone>0 and last.audit.river.objects.reed>0,'Actual explored shoreline did not emit original authored stones/reeds')
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local Night=assert(loadfile('Tools/night_recording.lua'))();Night.Configure(SDK,cjson.decode(read('.local-fixtures/night-data.json')),assert(loadfile('Tools/night_model_recording.lua'))(),assert(loadfile('Tools/night_quality_recording.lua'))())
local frame=Night.Update(s,{},M.State());local e=M.State()
assert(frame.terrainMaterials['scheme1/environment/MeadowTufts.xml'],'Original Atmosphere lost actual tuft material')
assert(frame.terrainMaterials['river-meadow-v2/MeadowPlants.xml'],'Original Atmosphere lost actual authored meadow material')
local grass=e.tuftMaterial.parameters.grass_light;local plants=e.riverMaterials[2].parameters.meadow_light
for i=1,3 do assert(math.abs(grass[i]-plants[i])<.000001,'Source grass and opaque plants diverged in actual Atmosphere.Update')end
assert(grass[1]<.8 and grass[3]>grass[1],'Actual source night light was not applied')
assert(before==Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},7),'Shore/night rendering changed authority')
local result={schema='original-meadow-shore-night-1',passed=true,originalReview=true,controlledPresentationTimeAndNightOverride=true,focus=at.key,exploredShoreCells=#shore,river=last.audit.river,tuft=last.audit,nightGrassLight=grass,nightMeadowLight=plants,originalAtmosphereUpdateMutatesActualDecorMaterials=true,authorityUnchanged=true,roomsShown=false,sourceNightRoomIntegrationClaimed=false,GPU=false,Unity=false}
write('Docs/validation/delivery-meadow-shore-night.json',cjson.encode(result));print('Original shoreline/night PASS:',last.audit.river.objects.stone,'stones,',last.audit.river.objects.reed,'reeds,',last.audit.river.objects.flower,'flowers; actual source Atmosphere material uniforms, authority unchanged')
