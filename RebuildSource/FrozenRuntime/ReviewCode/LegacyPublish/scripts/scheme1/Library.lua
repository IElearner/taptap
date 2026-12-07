-- Every building carries its own matching model, stations and navigation.
-- V5 deliberately selects V3 or V4 geometry per profession at one metric scale.
local config=require('data.Scheme1AssetVersion')
local version=config.version
local architecture=require('data.Scheme1BuildingsV'..version)
local navigation=require('data.Scheme1NavigationV'..version)
local equipment=require('data.Scheme1ToolsV'..version)
local legacy=require('data.Scheme1Buildings')
local L={version=version,cellSize=config.cellSize,pixelsPerCell=40,
 buildings=architecture.buildings,navigation=navigation.buildings,
 equipment=equipment,wares=equipment.wares or{},props={}}
if version==5 then
 local sources=require('data.Scheme1SelectionV5')
 for kind,source in pairs(sources)do
  local model=assert(L.buildings[kind],'missing selected building '..kind)
  assert(model.sourceVersion==source,'wrong architectural source for '..kind)
  assert(architecture.sources and architecture.sources[kind]==source,'wrong model manifest for '..kind)
  assert(navigation.sources and navigation.sources[kind]==source,'wrong navigation manifest for '..kind)
  assert(L.navigation[kind],'missing selected navigation '..kind)
 end
 local roomPlans={}
 for kind,plan in pairs(L.navigation)do roomPlans[kind]=plan end
 roomPlans.htInn=require('scheme1.InnCounter').Navigation(roomPlans.htInn)
 L.navigation=roomPlans
 local buildings={}
 for kind,record in pairs(L.buildings)do buildings[kind]=record end
 local inn={}
 for key,value in pairs(buildings.htInn)do inn[key]=value end
 local placement=require('data.DiningSpoonV3')
 inn.tableSettings={}
 for i,setting in ipairs(buildings.htInn.tableSettings)do
  local adjusted={}
  for key,value in pairs(setting)do adjusted[key]=value end
  adjusted.spoon=placement[i].spoon
  adjusted.spoonRotation=placement[i].spoonRotation
  inn.tableSettings[i]=adjusted
 end
 buildings.htInn=inn
 -- The old anchor described the side stair apron, 4.6 m left of the real
 -- double-door opening. All grid/doorway transforms use the measured threshold.
 local store={};for key,value in pairs(buildings.htStore)do store[key]=value end
 store.anchors={};for key,value in pairs(buildings.htStore.anchors)do store.anchors[key]=value end
 store.anchors.door={table.unpack(store.anchors.entry)};buildings.htStore=store
 L.buildings=buildings
 L.sources=sources
end
for key,value in pairs(legacy.props)do L.props[key]=value end
for key,value in pairs(architecture.props or{})do L.props[key]=value end
for key,value in pairs(equipment.props or{})do L.props[key]=value end
-- The reviewed visual overlay keeps the original equipment records and all gameplay anchors.
if version>=5 then
 local function copy(value)
  local result={}
  for k,v in pairs(value)do result[k]=v end
  return result
 end
 local visual=copy(require('data.TripoPropsV1'))
 for name,record in pairs(require('data.DiningFoodV2'))do visual[name]=record end
 if next(visual)then
  L.equipment=copy(equipment)
  L.equipment.props=copy(equipment.props)
  L.equipment.tools=copy(equipment.tools)
  for name,replacement in pairs(visual)do
   for _,definitions in ipairs({L.equipment.props,L.equipment.tools,L.props})do
    if definitions[name]then
     local record=copy(definitions[name])
     record.model=replacement.model
     record.prefab=replacement.prefab
     record.material=replacement.material
     record.materials=replacement.materials
     record.equipmentBody=replacement.equipmentBody
     for field,value in pairs(replacement.metricOverride or {})do record[field]=value end
     definitions[name]=record
    end
   end
  end
 end
end
if version>=5 then
 for kind,roof in pairs(require('data.BuildingRoofsV1'))do
  local previous=assert(L.buildings[kind],'missing roof source '..kind)
  local record={}
  for key,value in pairs(previous)do record[key]=value end
  record.prefab=roof.basePrefab
  record.roofNodes=roof.roofNodes
  record.lodModel=roof.exterior.model
  record.lodMaterials=roof.exterior.materials
  L.buildings[kind]=record
 end
end
function L.PixelsPerMetre()return L.pixelsPerCell/L.cellSize end
function L.Prop(name)return L.props[name]or L.equipment.tools[name]end
function L.SaveName()return'reborn-scheme1-3d-v'..version..'.json'end
return L
