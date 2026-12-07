-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/spatial_math.lua'))()
local function read(p)local f=assert(io.open(p,'rb'));local b=f:read('a');f:close();return cjson.decode(b)end
local metadata=read('.local-fixtures/production-object-data.json');local data=read('.local-fixtures/night-data.json')
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(metadata);SDK.AddResources({materials=data.materials})
local Buffers=assert(loadfile('Tools/night_model_recording.lua'))();local BA=require('scheme1.AtmosphereBuildings');local fn
for i=1,100 do local name,value=debug.getupvalue(BA.Bind,i);if name=='innLantern'then fn=value;break end end;assert(fn)
local material
local function inspect(node)
 for _,c in ipairs(node.children or{})do
  if c.tag=='component'and c.attributes.type=='StaticModel'then
   local model,mats
   for _,a in ipairs(c.children)do if a.tag=='attribute'then if a.attributes.name=='Model'then model=a.attributes.value:match('^[^;]+;(.+)$')elseif a.attributes.name=='Material'then mats=a.attributes.value:match('^[^;]+;([^;]+)')end end end
   if model==Buffers.SourcePath then material=mats;return end
  end
  inspect(c);if material then return end
 end
end
for _,xml in pairs(metadata.prefabs)do inspect(xml);if material then break end end;assert(material)
SDK.WithSDK(function()Buffers.WithBuffers(SDK,data,function()
 local draw=SDK.CreateNode('OriginalInnVariant'):CreateComponent('StaticModel');draw.model=SDK.Reference('Model',Buffers.SourcePath);draw:SetMaterial(0,SDK.Reference('Material',material))
 local state={level=.5,materials={}};assert(fn(state,draw));local variant=state.innLantern;local ranges={}
 for _,geometry in ipairs(variant.geometries)do ranges[#ranges+1]={first=geometry.first,count=geometry.count,vertexStart=geometry.vertexStart,vertexCount=geometry.vertexCount}end
 print(cjson.encode({indices=variant.geometries[1].indices.indices,ranges=ranges,source=Buffers.SourcePath,modelKey=Buffers.ModelKey,sourceMaterial=material,originalFunction='AtmosphereBuildings.innLantern'}))
end)end)
