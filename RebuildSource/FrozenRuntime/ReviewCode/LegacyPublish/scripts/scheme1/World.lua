-- The original game owns every recipe, worker, cargo claim and resource node.
-- This module changes the floor plan used to display work, never the ledger.
local G=require('reborn.Game')
local C=require('reborn.Catalog')
local Flow=require('reborn.Workflow43')
local Codec=require('platform.Codec')
local D=require('data.WorkflowsV43')
local Library=require('scheme1.Library')
local CastStations=require('scheme1.CastStations')
local W={cell=Library.cellSize,pixelsPerCell=40,version=Library.version}
local toolNames={saw='框锯',plane='木刨',axe='伐木斧',pick='矿镐',shovel='铁铲',hoe='锄头',sickle='镰刀',fishingrod='鱼竿',
 mallet='木槌',hammer='锻锤',chisel='石凿',woodChisel='木凿',tongs='火钳',cleaver='切肉刀',drawknife='刮皮刀',
 needle='缝针',shuttle='梭子',ladle='长柄勺',saltLadle='盐勺',castingLadle='浇铸勺',grainScoop='谷物铲',feedScoop='饲料勺',
 brush='马刷',shears='剪刀',basket='采收篮',quill='羽毛笔',ledger='账册',tablet='清点板',weight='砝码',keyring='仓库钥匙',
 pitcher='酒壶',cup='杯子',doughScraper='刮面刀',whetstone='磨刀石',horn='号角',practiceSpear='训练长枪',practiceSword='训练剑',
 bellowsLever='风箱摇柄',crank='绞盘手柄',carpentersAxe='木工斧'}
local function xy(point)return{point[1]*40/W.cell,point[3]*40/W.cell,point[2]}end
local function layoutVersion(model)
 local raw=Codec.Encode({version=W.version,anchors=model.anchors,tools=model.toolStations,machine=model.machine,facing=model.facing,rest=model.restMode,nursery=model.nursery,animalWork=model.animalWork,diningOnly=model.diningOnly,entrance=model.entranceRoute,navigation=Library.navigation[model.kind]})
 local hash=2166136261
 for i=1,#raw do hash=((hash~raw:byte(i))*16777619)&0x7fffffff end
 return 100000+hash
end
local selected=setmetatable({},{__mode='k'})
local function selectedDefinition(b)
 local model=Library.buildings[b.type]
 if not model or not model.recipeStations then return model end
 local old=selected[b]
 if old and old.recipeIndex==b.recipeIndex and old.source==model then return old.definition end
 local recipe=C.Recipe(b);local station
 for _,ware in ipairs(C.Keys(recipe and recipe.outputs or{}))do
  if model.recipeStations[ware]then station=model.recipeStations[ware];break end
 end
 if not station then return model end
 local definition=setmetatable({anchors={}},{__index=model})
 for key,value in pairs(model.anchors)do definition.anchors[key]=value end
 for _,key in ipairs({'work','contact','input','output','rest','restContact'})do
  if station[key]then definition.anchors[key]=station[key]end
 end
 for _,key in ipairs({'facing','workKind','workpiece','slots','slotTransforms','toolStations','machine'})do
  if station[key]then definition[key]=station[key]end
 end
 if station.tool and not station.toolStations then
  definition.toolStations=Codec.Clone(model.toolStations)
  definition.toolStations[1].prop=station.tool
 end
 selected[b]={recipeIndex=b.recipeIndex,source=model,definition=definition}
 return definition
end
local resolved=setmetatable({},{__mode='k'})
function W.Definition(b)
 local model=selectedDefinition(b);local recipe=C.Recipe(b)
 local old=resolved[b]
 if old and old.model==model and old.recipe==recipe then return old.definition end
 local definition=CastStations.Definition(model,recipe)
 definition=require('scheme1.ProductionMotion').StationDefinition(definition,b.type)
 resolved[b]={model=model,recipe=recipe,definition=definition}
 return definition
end
function W.Center(b)
 if b.nativePlacement then return b.nativePlacement.origin[1],b.nativePlacement.origin[3] end
 local m=W.Definition(b)
 if b.legacyWarehouseLayout then
  local d=b.legacyWarehouseLayout.door
  return (b.x+d.x)*W.cell-m.anchors.door[1],(b.y+d.y)*W.cell-m.anchors.door[3]
 end
 return(b.x+(m.width-1)*.5)*W.cell,(b.y+(m.height-1)*.5)*W.cell
end
function W.Ground(w,x,z)
 if not w.heightMap then return 0 end
 local terrain=require('sim.Terrain')
 local tx,ty=x/W.cell+.5,z/W.cell+.5
 if w.mapStyle=='river-valley-relief-v1' then
  local bridge=terrain.Bridge(w,math.floor(tx),math.floor(ty))
  if bridge then return bridge.elevation end
  local kind=w.terrain[math.floor(tx)..','..math.floor(ty)]
  if kind=='water' or kind=='sand' then return math.max(terrain.riverLevel,terrain.Sample(w,tx,ty))end
 end
 return terrain.Sample(w,tx,ty)
end
function W.BaseY(w,b)
 if b.foundationHeight then return b.foundationHeight*require('sim.Terrain').metresPerHeight end
 local x,z=W.Center(b);return W.Ground(w,x,z)
end
function W.PresentationProfile(b)
  local m=assert(W.Definition(b),'missing 3D building '..b.type)
  local p=Codec.Clone(D.buildings[b.type]);local a=m.anchors
  p.presentationVersion=layoutVersion(m)
  p.door=xy(a.door);p.workFeet=xy(a.work);p.restFeet=xy(a.rest)
  p.inputPoint=xy(a.input);p.outputPoint=xy(a.output)
  p.contact=xy(a.contact);p.laneY=a.lane*40/W.cell
  p.walkToWindow=xy(m.restMode=='inside' and a.rest or a.door);p.facing=m.facing;p.restFacing=m.restFacing or'S'
  p.rest=m.restMode or p.rest;p.work=m.workKind or p.work
  p.seatedRest=not not (m.castRecipe and m.castRecipe.rest and m.castRecipe.rest.seatTopY)
  p.flowVersion=2;p.navigationId=b.type;p.restAperture=nil;p.workViaDoor=false
  p.diningOnly=m.diningOnly or false
  p.animalWork=m.animalWork and Codec.Clone(m.animalWork)or nil
  if m.nursery then
   p.nursery=Codec.Clone(m.nursery)
   for _,key in ipairs({'work','plantPickup','plantExit','wateringCanFeet'})do
    if m.nursery[key]then p.nursery[key]=xy(m.nursery[key])end
   end
  end
  p.tools={}
  for _,station in ipairs(m.toolStations or{})do
   local tool=Codec.Clone(station);tool.feet=xy(station.feet)
   tool.name=toolNames[tool.prop]or'工具'
   p.tools[#p.tools+1]=tool
  end
  if m.machine then p.machine=Codec.Clone(m.machine);p.machine.feet=xy(m.machine.feet)end
  p.routes={}
  for after,key in pairs({take='input',put='output',work='work',restStart='rest'})do
   if m.routes and m.routes[key]then
    local list={};for _,point in ipairs(m.routes[key])do list[#list+1]=xy(point)end
    p.routes[after]=list
   end
  end
  return p
end
function W.PrepareBuilding(w,b)
  b.workflow3dProfile=W.PresentationProfile(b)
  Flow.Ensure(w,b)
end
function W.Prepare(w)
 G.RetireServices(w)
 if w.scheme1 and w.scheme1.version~=W.version then
  -- An entrance index and local pose belong to the old building's aisle.
  for _,u in pairs(w.units)do
   local door=u.job and u.job.door
   if door then door.physicalEntry=nil end
   u.scheme1DoorPose=nil
  end
 end
 w.scheme1={version=W.version,name='像素3D全城',source='original Lua game simulation'}
 if not w.normalVersion then w.name='商人与骑士 · 像素3D全城';w.scenario='scheme1-world-3d' end;w.speed=1
 for _,b in pairs(w.buildings)do W.PrepareBuilding(w,b)
 end
 G.Rebind(w);assert(G.Check(w));return w
end
function W.Create(snapshot)
 if snapshot then return W.Prepare(Codec.Decode(snapshot))end
 return W.Prepare(G.CreateWorkflowTown())
end
function W.Check(w)
 local ok,why=G.Check(w);if not ok then return false,why end
 for _,b in pairs(w.buildings)do
  local m=W.Definition(b);local p=b.workflow3dProfile
  if not m or not p then return false,'missing physical work plan'end
  local width,height=C.Size(b)
  if not b.legacyWarehouseLayout and (width~=m.width or height~=m.height) then return false,'3D footprint differs from game occupancy'end
  local source=w.spatial.buildings[b.id];local door=require('reborn.Space').Door(source)
  local cx,cz=W.Center(b)
  if math.abs(cx+m.anchors.door[1]-door.x*W.cell)>1e-5 or math.abs(cz+m.anchors.door[3]-door.y*W.cell)>1e-5 then return false,'physical door differs from game door'end
 end
 return true
end
return W
