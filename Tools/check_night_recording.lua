-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/presentation_adapter.lua'))();assert(loadfile('Tools/spatial_math.lua'))()
local function read(p)local f=assert(io.open(p,'rb'));local b=f:read('a');f:close();return b end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local Rooms=assert(loadfile('Tools/room_recording.lua'))();Rooms.Configure(SDK)
local models=assert(loadfile('Tools/night_model_recording.lua'))();local quality=assert(loadfile('Tools/night_quality_recording.lua'))();local Night=assert(loadfile('Tools/night_recording.lua'))();local data=cjson.decode(read('.local-fixtures/night-data.json'));Night.Configure(SDK,data,models,quality)
graphics={GetHeight=function()return 960 end,GetWidth=function()return 1280 end,GetDPR=function()return 1 end}
__mk_files['saves/peace-population-300.json']=read('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json');local n=assert(require('game.Persistence').ReadPeace300Review())
local W=require('scheme1.World');local Codec=require('platform.Codec');local Game=require('sim.Game');local Atmosphere=require('scheme1.Atmosphere')
local before=Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},1)
local inn;for id,b in pairs(n.view.buildings)do if b.type=='htInn'and b.state=='complete'then inn=id;break end end;assert(inn)
local x,z=W.Center(n.view.buildings[inn]);local state={world=n.view,native=n,time=1200,lightHour=23,span=14,focusX=x,focusZ=z,options={releaseGame=true,quality='high'},cameraFrame={radius=48,right={1,0,0}},buildings={}}
for id,b in pairs(n.view.buildings)do state.buildings[id]={building=b,definition=W.Definition(b)}end
Rooms.BeforeActors(state);local frame=Night.Update(state,Rooms.Views());local source=Night.State()
assert(frame.pipeline.renderer.hdrRendering==true and frame.pipeline.tonemapMode=='TONEMAP_MODE_ACES')
assert(frame.pipeline.bloomWeight==.035 and frame.pipeline.bloomThreshold==2.5 and frame.pipeline.envSpecIntensity==.45 and frame.pipeline.envDiffIntensity==.3)
assert(frame.lighting.lampLevel>0 and frame.lighting.selectedLamps<=8)
assert(frame.lighting.fogStart>=48+2 and frame.lighting.fogEnd>=48+43)
local indoor=0;for _,row in ipairs(source.buildingAtmosphere.selected)do if row.interior then indoor=indoor+1 end end;assert(indoor<=6)
local variants=0;for _,target in pairs(frame.materials)do for _,part in ipairs(target.near)do if part.model==models.ModelKey then
 variants=variants+1;assert(#part.materials==2 and part.materials[2].parameters.MatEmissiveColor)
end end end;assert(variants>0,'Actual adopted inns must use original split lantern geometry')
local split=source.buildingAtmosphere.innLantern;assert(split and split.numGeometries==2)
local runs={};for i,g in ipairs(split.geometries)do runs[i]={};for n=g.first+1,g.first+g.count do runs[i][#runs[i]+1]=g.indices.indices[n]end end
local expected={};for _,run in ipairs({{0,48},{72,72},{48,24},{144,36}})do for i=run[1]+1,run[1]+run[2]do expected[#expected+1]=data.inn.indices[i]end end
for i,index in ipairs(expected)do assert(split.geometries[1].indices.indices[i]==index)end
assert(#runs[1]==120 and#runs[2]==60)
state.span=100;local far=Night.Update(state,Rooms.Views());assert(far.lighting.selectedLamps==0,'Original far threshold disables local points while window emission remains')
state.span=14
local wet
for t=0,10000,60 do if Atmosphere.Sample(t).rain>.2 then wet=t;break end end;assert(wet)
state.time=wet;local rainy=Night.Update(state,Rooms.Views());local rainNode
for _,row in pairs(rainy.rain.graph)do if row.name=='Near-field valley rain'then rainNode=row end end
assert(rainNode and#rainNode.geometryKeys==1 and rainy.rain.parameters.wetness>0)
assert(SDK.Geometry():sub(1,4)=='MKG2')
state.cutaway=true;state.selectedId=inn;assert(Night.Update(state,Rooms.Views()).rain.parameters.wetness>0);assert(not source.atmosphere.rainDraw.enabled)
assert(before==Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},1),'Source lighting changed authority')
print('Original night recording PASS: actual VisualQuality.Create preset/HDR/ACES/bloom values; Atmosphere response/fog/rain; original 8/6 lamp budget; original inn 120/60 index ranges; far/cutaway behavior; real 300 rooms authority exact. Shader/IBL final GPU parity not claimed.')
