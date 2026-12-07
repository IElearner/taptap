-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
assert(loadfile('Tools/spatial_math.lua'))()
local function read(path)local f=assert(io.open(path,'rb'));local value=f:read('a');f:close();return value end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local Motion=require('scheme1.ProductionMotion');local Objects=require('scheme1.ProductionObjectMotion');local W=require('scheme1.World')
local function nodeModel(node)local part=node:GetComponent('StaticModel');assert(part);return part.model.name end
local function warm(view,bank)
 return SDK.WithSDK(function()local Resources=require('scheme1.ViewResources');local old=Resources.Request;Resources.Request=function(_,kind,path)return SDK.Reference(kind,path)end
 local okay,value=pcall(Objects.Warm,view,{},bank);Resources.Request=old;assert(okay,value);assert(value)end)
end
local bakery=Motion.Bank('htBakery');local mill=Motion.Bank('htMill');local vineyard=Motion.Bank('htVineyard')
local view={definition={castRecipe={outputs={wtBread=1}}},detail=SDK.CreateNode('BakeryDetail'),detailWarmRefs={},nearLoaded=true,productionActivePieces={}}
warm(view,bakery)
local cargo=SDK.CreateProp('flour');local clip=bakery.materialPour.clips[1]
local actor={definition={productionBank=bakery},visible=true,clip=clip,clipTime=bakery.clips[clip].duration*.4,pose={inView=true,carry='wtFlour',buildingView=view},attachments={{key='cargo',prop='flour',node=cargo}}}
SDK.WithSDK(function()Objects.Update(actor)end)
assert(nodeModel(cargo)==Objects.Key(bakery.materialPour.keys,.4).model,'Original open flour sack must replace carried model')
assert(view.productionObjectNodes.ReceivingFlour.enabled,'Original receiving flour must appear during pour')
actor.pose.carry=nil;actor.clipTime=bakery.clips[clip].duration*.8
SDK.WithSDK(function()Objects.Update(actor)end)
assert(nodeModel(view.productionObjectNodes.SpentFlourCloth)==Objects.Key(bakery.materialPour.keys,.8).model)
assert(not view.productionObjectNodes.ReceivingFlour.enabled)
local package=mill.packageMotion;local flour=SDK.CreateProp(package.prop)
local millView={definition={castRecipe={outputs={wtFlour=1}}},detail=SDK.CreateNode('MillDetail'),detailWarmRefs={},nearLoaded=true,productionActivePieces={[flour]=true},phaseNodes={{node=flour,prop=package.prop}}}
warm(millView,mill)
local packer={definition={productionBank=mill},visible=true,clip=package.clip,clipTime=mill.clips[package.clip].duration*.25,pose={inView=true,buildingView=millView},attachments={}}
SDK.WithSDK(function()Objects.Update(packer)end)
assert(nodeModel(flour)==Objects.Key(package.models,.25).model,'Original cuff model must follow packaging phase')
packer.clipTime=mill.clips[package.clip].duration*.6;SDK.WithSDK(function()Objects.Update(packer)end);assert(nodeModel(flour)==package.closedModel)
local blade=vineyard.toolModelMotion;local shears=SDK.CreateProp(blade.prop)
local cutter={definition={productionBank=vineyard},visible=true,clip=blade.clip,clipTime=vineyard.clips[blade.clip].duration*.5,pose={mode='work'},attachments={{prop=blade.prop,socket=blade.socket,node=shears}}}
SDK.WithSDK(function()Motion.UpdateTools(cutter)end)
local expected=blade.keys[1];for _,key in ipairs(blade.keys)do if key.phase>.5 then break end;expected=key end
for _,part in ipairs(shears:GetComponents('StaticModel',true))do assert(part.model.name==expected.model)end
cutter.pose.mode='walk';SDK.WithSDK(function()Motion.UpdateTools(cutter)end)
for _,part in ipairs(shears:GetComponents('StaticModel',true))do assert(part.model.name==blade.restoreModel)end
local report={schema='production-object-recording-1',bakeryPour=true,millPackaging=true,vineyardBladeModel=true,originalRestore=true,unityVerified=false}
print('Original Bakery pour, Mill packaging, Vineyard blade/restore PASS')
-- Reusable room SDK operations retain the source-created construction geometry.
local fixture=SDK.CreateNode('SourceFixture')
SDK.WithSDK(function()
 local C=require('scheme1.ConstructionView');C.BeginBlocks(fixture);C.Block(fixture,'SourceBoard',{0,.5,0},{1,.1,.5},'wood');C.EndBlocks(fixture)
 local lamp=fixture:CreateChild('SourceLamp'):CreateComponent('Light');lamp.lightType=LIGHT_POINT;lamp.range=3.2;lamp.color=Color(1,.36,.09);lamp.brightness=0
end)
local graph=SDK.ExportGraph({fixture});local bytes=SDK.Geometry();assert(bytes:sub(1,4)=='MKG2'and #bytes>8)
SDK.ExportGraph({fixture});assert(#SDK.Geometry()==8,'Unchanged shared SDK geometry must stay incremental')
SDK.ResetGeometry();SDK.ExportGraph({fixture});assert(#SDK.Geometry()>8,'Replacement renderer must get SDK geometry again')
local lights=0;for _,row in pairs(graph)do lights=lights+#row.lights;for _,l in ipairs(row.lights)do assert(l.brightness==0)end end;assert(lights==1)
print('Original shared SDK construction/Light/incremental reset PASS')

local toolBanks,toolSamples=0,0
for kind in pairs(require('scheme1.Library').buildings)do
 local bank=Motion.Bank(kind);local spec=bank and bank.toolModelMotion
 if spec then
  toolBanks=toolBanks+1
  local item=SDK.CreateProp(spec.prop)
  local a={definition={productionBank=bank},visible=true,clip=spec.clip,pose={mode='work'},attachments={{prop=spec.prop,socket=spec.socket,node=item}}}
  for index,key in ipairs(spec.keys)do
   local nextKey=spec.keys[index+1];local phase=nextKey and(key.phase+nextKey.phase)*.5 or key.phase
   a.clipTime=bank.clips[spec.clip].duration*phase;SDK.WithSDK(function()Motion.UpdateTools(a)end)
   local selected=Objects.Key(spec.keys,a.clipTime/bank.clips[spec.clip].duration)
   for _,part in ipairs(item:GetComponents('StaticModel',true))do assert(part.model.name==selected.model)end
   toolSamples=toolSamples+1
  end
  a.pose.mode='rest';SDK.WithSDK(function()Motion.UpdateTools(a)end)
  for _,part in ipairs(item:GetComponents('StaticModel',true))do assert(part.model.name==spec.restoreModel)end
 end
end
print('All original tool model banks PASS',toolBanks,'banks',toolSamples,'key phases')

local room=SDK.CreateNode('SharedSourceRoom');local spec=vineyard.toolModelMotion;local shared=SDK.CreateProp(spec.prop,room);local sourceKey=shared.key
local sharedActor={definition={productionBank=vineyard},clip=spec.clip,clipTime=vineyard.clips[spec.clip].duration*.5};local sharedPose={visible=true,mode='work'}
SDK.Actor(sharedActor,sharedPose,{tool1={prop=spec.prop,socket=spec.socket,SourceNodeKey=sourceKey}},17)
assert(sharedActor.objectAttachmentNodes.tool1==shared and shared.key==sourceKey)
sharedPose.mode='rest';SDK.Actor(sharedActor,sharedPose,{},17);assert(SDK.FindNode(sourceKey)==shared and shared.parent==room and not shared.removed)
SDK.ReleaseActor(sharedActor);assert(SDK.FindNode(sourceKey)==shared and shared.parent==room)
report.sharedSourceNodePreserved=true;report.originalActorRelease=true
report.toolBanks=toolBanks;report.toolKeySamples=toolSamples;report.sharedSdkGeometryAndLight=true;report.geometryReset=true;report.passed=true
local f=assert(io.open('Docs/validation/production-object-recording.json','wb'));f:write(cjson.encode(report));f:close()
