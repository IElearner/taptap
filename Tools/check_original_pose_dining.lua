-- SPDX-License-Identifier: AGPL-3.0-only
-- Isolated source actor: original SkinnedActors.Update emits every controller command.
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/presentation_adapter.lua'))();assert(loadfile('Tools/spatial_math.lua'))()
local function read(path)local f=assert(io.open(path,'rb'));local b=f:read('a');f:close();return b end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')));SDK.AddResources(cjson.decode(read('.local-fixtures/actor-readiness-data.json')))
local T=assert(loadfile('Tools/original_pose_transition.lua'))();T.Configure(SDK)
local Skin=require('scheme1.SkinnedActors')
local function make(role,building)
local d=assert(Skin.Definition(role,building))
local metadata=cjson.decode(read('UnityProject/Assets/Game/Imported/town-assets.json'));local bones
for _,row in ipairs(metadata.skeletons)do if row.model==d.model then bones=row.bones end end;assert(bones)
local scene=SDK.CreateNode('SourceDiningControllerTest');local a={skinned=true,role=role,definition=d,visualPath=d.model,node=scene:CreateChild('Person'),scene=scene,model={model=SDK.Reference('Model',d.model)},layers={},proxies={},tools={},attachments={}}
a.model.skeleton={numBones=#bones,GetBone=function(_,index)return{name=assert(bones[index+1])}end}
function a.model:GetAnimationState(file)for _,row in pairs(a.layers)do if row.file==file then return{SetBoneWeight=function(_,name,weight)assert(weight==0);row.excluded[name]=true end}end end end
local c={};a.controller=c
function c:PlayExclusive(file,layer,loop,fade)a.layers[layer]={file=file,layer=layer,loop=loop,fade=fade,excluded={}};return true end
function c:SetTime(file,time)for _,row in pairs(a.layers)do if row.file==file then row.time=time;return end end;error(file)end
function c:SetSpeed(_,speed)assert(speed==0)end
function c:Stop(file)for layer,row in pairs(a.layers)do if row.file==file then a.layers[layer]=nil end end end
function c:StopAll()a.layers={}end
T.Wrap(a);return a,d
end
local a,d=make('utSerf')
local serial=0;local observed={};local oldTime
local function update(options,dt)
 serial=serial+1;local p={visible=true,position={0,0,0},mode='dine',direction='S',time=10,dineSeat=1,buildingKind='htInn',dineWare='wtFish'}
 for k,v in pairs(options)do p[k]=v end
 SDK.WithSDK(function()Skin.Update(a,p)end);T.Update(a,dt or 0,serial)
 local rows=T.Layers(a);observed[#observed+1]={clip=a.clip,rows=rows};return rows
end
update({mode='idle',buildingKind='htWoodcutters'})
local entering=update({dineProgress=.4},.15);assert(d.clips[a.clip].seatTransition)
local entryFile=a.file;local entryTime=a.clipTime
local seated=update({dineAge=.5},.03);assert(d.clips[a.clip].seatedLoop)
local old,new
for _,row in ipairs(seated)do if row.file==entryFile then old=row else if row.layer==0 then new=row end end end
assert(old and new and old.time==string.unpack('<f',string.pack('<f',entryTime)) and old.weight>0 and new.weight>0,'Actual source seating transition requires retained old state and fractional weights')
-- Native bridge validates the current food/wine hashes; no invented course interpolation.
local bridge=update({dineWare='wtWine',dineSwitch=true,dineAge=.1},.03)
assert(d.clips[a.clip].courseBridge,'Actual source course bridge must be selected')
local bridgeFile=a.file;local base=0;for _,row in ipairs(bridge)do if row.layer==0 then base=base+1;assert(row.file==bridgeFile and row.weight==1)end end;assert(base==1)
update({dineWare='wtWine',dineSwitch=true,dineAge=20},.03);assert(d.clips[a.clip].seatedLoop)
local rising=update({dineWare='wtWine',dineProgress=.4,dineRising=true},.03);assert(d.clips[a.clip].seatTransition)
local partial=0;for _,row in ipairs(rising)do if row.layer==0 and row.weight>0 and row.weight<1 then partial=partial+1 end end;assert(partial>=1)
update({mode='idle',buildingKind='htWoodcutters'},.2)
-- The adopted fisher's real station supplies the cot; serfs do not have bed clips.
a,d=make('utFisher','htFishermans')
local rest=require('scheme1.CastStations').Data().buildings.htFishermans.recipes.wtFish
assert(rest.role=='utFisher'and rest.rest.clip=='rest_cot_doze')
-- Original bed get-in / doze / rise choose their own zero-fade transfers.
update({mode='restStart',buildingKind='htFishermans',stationProfile=rest,restProgress=.5},.03);assert(a.clip=='rest_cot_enter')
update({mode='rest',buildingKind='htFishermans',stationProfile=rest},.03);assert(a.clip=='rest_cot_doze')
update({mode='rise',buildingKind='htFishermans',stationProfile=rest,restProgress=.5},.03);assert(a.clip=='rest_cot_exit')
local names={};for _,row in ipairs(observed)do names[#names+1]=row.clip end
print('Original dining controller calls PASS: '..table.concat(names,' -> ')..'; real source .12 seating fades, zero bridge fades, cot transfers, retained old source time; isolated actor, not gameplay visual proof')
