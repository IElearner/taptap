-- SPDX-License-Identifier: AGPL-3.0-only
-- Evaluate the frozen selection logic instead of guessing versions from directories.
local root,adapter,output=assert(arg[1]),assert(arg[2]),assert(arg[3])
package.path=root..'/scripts/?.lua;'..root..'/scripts/?/init.lua;'..package.path
cjson=dofile(adapter)
cache={
 Exists=function(_,name)local f=io.open(root..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
 GetFile=function(_,name)local f=io.open(root..'/assets/'..name,'rb');if not f then return end;return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}end
}
local library=require('scheme1.Library')
local stations=require('scheme1.CastStations').Data()
local actors=require('scheme1.SkinnedActors')
local roles=cjson.decode(assert(io.open(root..'/assets/tripo-cast-v1/actors.json','rb')):read('*a')).roles
local catalog={version=library.version,cellSize=library.cellSize,
 buildings=library.buildings,navigation=library.navigation,props=library.props,equipment=library.equipment,
 stations=stations,actors={mobile={},byBuilding={}},production={},roofs=require('data.BuildingRoofsV1'),
 exteriors=require('data.BuildingExteriorsV3'),deposits=require('data.DepositsV1'),construction=require('data.ConstructionV2')}
-- Environment.Create's exact override order for the shared far instance nodes.
local _,cropFar=require('scheme1.CropGrowth').Definitions()
catalog.environmentLOD={}
for kind,d in pairs(cropFar)do catalog.environmentLOD[kind]=d end
for kind,d in pairs(require('data.Scheme1TerrainLOD'))do catalog.environmentLOD[kind]=d end
if library.version>=4 then for kind,d in pairs(library.equipment.environmentLOD or{})do catalog.environmentLOD[kind]=d end end
for role in pairs(roles)do catalog.actors.mobile[role]=assert(actors.Definition(role))end
for kind,profile in pairs(stations.buildings)do
 if profile.role then catalog.actors.byBuilding[kind]=assert(actors.Definition(profile.role,kind),kind)end
 local bank=require('scheme1.ProductionMotion').Bank(kind)
 if bank then catalog.production[kind]=bank end
end
-- These records are pure data. Reject an unexpected native object or cycle.
local visiting={}
local function check(value,path)
 if type(value)=='table'then
  assert(not visiting[value],'cyclic catalog at '..path);visiting[value]=true
  for key,child in pairs(value)do check(child,path..'/'..tostring(key))end
  visiting[value]=nil
 else assert(type(value)=='string'or type(value)=='number'or type(value)=='boolean'or value==nil,'non-data catalog at '..path)end
end
-- Resolve the same facade→interior→production selection used by live buildings.
local World=require('scheme1.World');local Catalog=require('reborn.Catalog')
catalog.resolvedBuildings={}
for kind in pairs(library.buildings)do
 local variants={};catalog.resolvedBuildings[kind]=variants
 local recipes=(Catalog.definitions.houses[kind]or{}).recipes or{}
 for index=1,math.max(1,#recipes)do
  local definition=Catalog.buildings[kind]and World.Definition{type=kind,recipeIndex=index}or library.buildings[kind]
  variants[#variants+1]={recipeIndex=index,prefab=definition.prefab,roofNodes=definition.roofNodes,bounds=definition.bounds}
 end
end
catalog.actorInteractions=assert(loadfile('Tools/delivery_actor_contexts.lua'))().Collect(actors,stations,library)
check(catalog,'catalog')
local f=assert(io.open(output,'wb'));f:write(cjson.encode(catalog));f:close()
print('Frozen catalog exported: architecture '..library.version..', selected actors and production banks.')
