local AnimalModels=require('scheme1.AnimalModels')
local PenAnimals=require('scheme1.PenAnimals')
-- Architecture and stock are one physical scene; stock belongs to the ledger.
local A=require('scheme1.Assets')
local W=require('scheme1.World')
local Flow=require('reborn.Workflow43')
local C=require('reborn.Catalog')
local Library=require('scheme1.Library')
local WorkPhases=require('scheme1.WorkPhases')
local ConstructionView=require('scheme1.ConstructionView')
local ServiceStock=require('scheme1.ServiceStock')
local DiningPortions=require('scheme1.DiningPortions')
local Overview=require('scheme1.ProductionOverview')
local Portals=require('scheme1.ProductionPortals')
local B={}
local ExteriorBatch=require('scheme1.ExteriorBatch')
B.BatchExteriors=ExteriorBatch.Update
function B.CancelDetail(view)
 view.detailWarmRefs=nil
end
function B.Unbatch(view,remove)
 if remove then B.CancelDetail(view)end
 ExteriorBatch.Detach(view,remove)
end
local function groupWares(b)
 if b.nativePlacement and ServiceStock.Handles(b.type)then return {},{} end
 local r=C.Recipe(b);local input,output={},{}
 for _,ware in ipairs(C.Keys(r and r.inputs or{}))do input[#input+1]=ware end
 for _,ware in ipairs(C.Keys(r and r.outputs or{}))do output[#output+1]=ware end
 if b.type=='htStore'or b.type=='htMarket'then
  for _,ware in ipairs(C.Keys(b.inventory))do if #input<5 then input[#input+1]=ware end end
 end
 if b.nativePlacement then
  local listed={};for _,group in ipairs({input,output})do for _,ware in ipairs(group)do listed[ware]=true end end
  for _,ware in ipairs(C.Keys(b.inventory))do
   if b.inventory[ware]>0 and not listed[ware]then
    for _,group in ipairs({'output','input'})do
     if require('scheme1.CastStations').StockSlots(b.type,W.Definition(b).castRecipe,group,ware)then
      local dest=group=='output'and output or input;dest[#dest+1]=ware;break
     end
    end
   end
  end
 end
 return input,output
end
local detailRefs={}
local function collectDetailRefs(node,refs,seen)
 local component=node:GetChild('component')
 while component and component:NotNull()do
  if component:GetAttribute('type')=='StaticModel'then
   local attribute=component:GetChild('attribute')
   while attribute and attribute:NotNull()do
    local kind=attribute:GetAttribute('name')
    if kind=='Model' or kind=='Material' then
     local value=attribute:GetAttribute('value')
     for path in value:gmatch(';([^;]+)')do
      if not seen[path] then refs[#refs+1]={kind,path};seen[path]=true end
     end
    end
    attribute=attribute:GetNext('attribute')
   end
  end
  component=component:GetNext('component')
 end
 local child=node:GetChild('node')
 while child and child:NotNull()do collectDetailRefs(child,refs,seen);child=child:GetNext('node')end
end
function B.ReadyDetail(view,resources)
 if view.nearLoaded or not view.definition.prefab then return true end
 local loader=require('scheme1.ViewResources')
 local path=view.definition.prefab
 require('scheme1.ProductionMachineMotion').Warm(view.definition.machineMotion)
 -- Hold completed requests together until the prefab's drawables take
 -- ownership. A long city tour can otherwise evict one mesh while another
 -- dependency of the very same inspection is still loading.
 local held=view.detailWarmRefs
 if not held or held.path~=path then
  held={path=path,waited=0};view.detailWarmRefs=held
 end
 if held.frame~=resources.frame then
  held.frame=resources.frame;held.waited=held.waited+1
 end
 held.xml=held.xml or loader.Request(resources,'XMLFile',path,-2)
 if not held.xml then return false end
 local refs=detailRefs[path]
 if not refs then
  refs={};collectDetailRefs(held.xml:GetRoot(),refs,{});detailRefs[path]=refs
 end
 local bank=require('scheme1.ProductionMotion').Bank(view.building.type)
 local ready=require('scheme1.ProductionObjectMotion').Warm(view,resources,bank)
 for i,ref in ipairs(refs)do
  held[i]=held[i] or loader.Request(resources,ref[1],ref[2],-1)
  if not held[i] then ready=false end
 end
 return ready
end
local function createOriginal(view,scene,b,m,container)
 -- The bound geological core already exposes its ore at this exact pick contact.
 local workSpec=not b.boundDepositId and(m.workpiece or m.workpieceSlot)
 local definition=(Library.equipment.workpieces or{})[b.type]or{}
 if workSpec then
  local selected=workSpec.prop or definition.prop
  local recipe=C.Recipe(b)
  for _,ware in ipairs(C.Keys(recipe and recipe.outputs or{}))do
   if definition.workingByOutput and definition.workingByOutput[ware]then
    local variant=definition.workingByOutput[ware];selected=type(variant)=='table'and variant.prop or variant;break
   end
  end
  if workSpec.nativeCentered then selected=workSpec.prop end
  if selected then
   local prop=A.Prop(scene,selected,container);local at=workSpec.position
   local d=A.PropDefinition(selected);local scale=workSpec.scale or 1
   prop.position=Vector3(at[1],at[2]-(d.bounds and d.bounds.min[2]or 0)*scale,at[3])
   prop.rotation=Quaternion(table.unpack(workSpec.rotation or{0,0,0}));prop.scale=Vector3(scale,scale,scale)
   if workSpec.nativeCentered then prop.position=A.V(at);prop.scale=A.V(workSpec.nativeScale) end
   view.workpiece=prop;view.workpieceProp=selected
   view.originalPiece={node=prop,prop=selected}
  end
 end
end
local function loadDetail(scene,w,view)
 local m,b,container=view.definition,view.building,view.detail
 if view.root then view.root:Remove()end
 local root,template=A.Building(scene,m,container)
 require('scheme1.ProductionMotion').ApplyInterior(b.type,root)
 view.root,view.template=root,template
 local rest=m.castRecipe and m.castRecipe.rest
 local function fixture(f,name)
  if not f then return end
  local item=A.Prefab(scene,f.prefab,container,name)
  item.position=A.V(f.position);item.rotation=Quaternion(f.yawDeg or 0,Vector3.UP)
 end
 fixture(rest and rest.fixture,'RestFurniture')
 fixture(m.castRecipe and m.castRecipe.phaseStates and m.castRecipe.phaseStates.fixture,'ReceivingFixture')
 local definitions=require('scheme1.Library').equipment
 for i,station in ipairs(m.toolStations or{})do
  local d=assert(definitions.tools[station.prop]);local rack=assert(definitions.fixtures[d.rack])
  local holder=A.Prefab(scene,rack.prefab,container,'ToolRack-'..i)
  holder.position=A.V(station.grip);holder.rotation=Quaternion(table.unpack(station.rotation));holder.scale=Vector3(station.scale,station.scale,station.scale)
  local tool=station.nativeProp and A.Prop(scene,station.nativeProp,container) or A.Prefab(scene,d.prefab,container,'ParkedTool-'..i)
  tool.position=A.V(station.grip);tool.rotation=holder.rotation*Quaternion(table.unpack(d.parkRotation));tool.scale=holder.scale
  if station.nativeRotation then tool.rotation=holder.rotation*Quaternion(table.unpack(station.nativeRotation)) end
  if station.nativeScale then tool.scale=Vector3(station.nativeScale,station.nativeScale,station.nativeScale) end
  view.tools[i]={rack=holder,tool=tool,park=tool.position,rotation=tool.rotation,scale=tool.scale}
 end
 for _,name in ipairs(m.dynamicNodes or{})do local node=root:GetChild(name,true)
  if node then view.motion[name]={node=node,position=node.position,rotation=node.rotation,scale=node.scale}end
 end
 if view.motion.Embers then
  local node=view.motion.Embers.node;local model=node:GetComponent('StaticModel')
  if model and model.material then
   local material=model.material:Clone()
   material:SetShaderParameter('MatEmissiveColor',Variant(Vector3(1.3,.29,.035)))
   model.material=material;model.castShadows=false
  end
  local lamp=node:CreateChild('FurnaceLight',LOCAL);lamp.position=Vector3(0,.12,.15)
  view.fireLight=lamp:CreateComponent('Light');view.fireLight.lightType=LIGHT_POINT
  view.fireLight.range=3.2;view.fireLight.color=Color(1,.36,.09);view.fireLight.castShadows=false
 end
 if b.beasts then
  local animal=b.type=='htStables'and'horse'or'pig';local p=AnimalModels.Pen(animal)
  if p then for i,beast in ipairs(b.beasts)do
   local at=m.anchors.animals[i]
   if at then local node=A.Prefab(scene,p.prefab,container,animal..i);node.position=A.V(at)
    view.animals[i]={root=node,at=at,head=node:GetChild('Head',true)}
   end
  end end
 end
 if m.nursery and Library.equipment.states then
  local nurseryProps=Library.equipment.states.nursery
  view.nursery={seeds={},saplings={}}
  for i,at in ipairs(m.nursery.seedSlots or{})do
   local node=A.Prop(scene,nurseryProps.seed,container);node.position=A.V(at);view.nursery.seeds[i]=node
  end
  for i,at in ipairs(m.nursery.saplingSlots or{})do
   local node=A.Prop(scene,nurseryProps.ready,container);node.position=A.V(at);view.nursery.saplings[i]=node
  end
  local tool=Library.equipment.tools[nurseryProps.waterTool]
  if tool and m.nursery.toolGrip then
   local node=A.Prefab(scene,tool.prefab,container,'NurseryWateringCan')
   node.position=A.V(m.nursery.toolGrip);node.rotation=Quaternion(table.unpack(m.nursery.toolRotation or{0,0,0}));view.nursery.wateringCan=node;view.nursery.park=node.position;view.nursery.rotation=node.rotation
  end
 end
 if Library.version>=4 and m.grapeBunchAnchors then
  view.vineBunches={}
  for i,at in ipairs(m.grapeBunchAnchors)do
   local node=A.Prop(scene,'vineCluster',container);node.position=A.V(at);view.vineBunches[i]=node
  end
 end
 if m.diningOnly and m.tableSettings and Library.equipment.states then
  local diningProps=Library.equipment.states.dining;view.dining={}
  for i,setting in ipairs(m.tableSettings)do
   local plateName=Library.version>=4 and diningProps.plate or diningProps.meal
   local plate=A.Prop(scene,plateName,container);plate.position=A.V(setting.plate)
   local cup=A.Prop(scene,diningProps.cup,container);cup.position=A.V(setting.cup)
   require('scheme1.DiningRepairs').ParkCup(cup)
   local item={plate=plate,cup=cup,plateName=plateName,cupName=diningProps.cup,setting=setting}
   if Library.version>=4 then
    if setting.spoon and diningProps.spoon then
     item.spoon=A.Prop(scene,diningProps.spoon,container);item.spoon.position=A.V(setting.spoon)
     if setting.spoonRotation then item.spoon.rotation=Quaternion(table.unpack(setting.spoonRotation))end
     require('scheme1.DiningRepairs').ParkSpoon(item.spoon,setting)
    end
    if setting.candle and diningProps.candle then
     local candle=A.Prop(scene,diningProps.candle,container);candle.position=A.V(setting.candle)
     local spec=assert(A.PropDefinition(diningProps.candle))
     local config=assert(diningProps.candleLight,'dining candle lacks a light definition')
     local lightNode=candle:CreateChild('DiningCandleLight',LOCAL)
     lightNode.position=Vector3(0,(spec.bounds and spec.bounds.max[2]or .16)+.025,0)
     local light=lightNode:CreateComponent('Light');light.lightType=LIGHT_POINT;light.castShadows=false
     light.color=Color(table.unpack(config.color));light.range=config.range;light.brightness=0
     item.candle={node=candle,light=light,lightNode=lightNode,materials={},config=config,seats={i,i+1}}
     local off=assert(cache:GetResource('Material',config.offMaterial))
     for _,model in ipairs(candle:GetComponents('StaticModel',true))do
      for _,slot in ipairs(spec.flameSlots or diningProps.candleFlameSlots or{})do
       if slot<model.numGeometries then
        local original=assert(model:GetMaterial(slot)):Clone()
        original:SetShaderParameter('MatEmissiveColor',Variant(Vector3(0,0,0)))
        item.candle.materials[#item.candle.materials+1]={model=model,slot=slot,lit=original,off=off}
        assert(model:SetMaterial(slot,off))
       end
      end
     end
     assert(#item.candle.materials>0,'dining candle has no independent flame material')
    end
   end
   view.dining[i]=item
  end
 end
 createOriginal(view,scene,b,m,container)
 if m.castRecipe and m.castRecipe.phaseStates then
  view.phaseNodes={}
  if view.originalPiece then A.SetCompositeEnabled(view.originalPiece.node,false) end
 end
 view.nearLoaded=true
 B.CancelDetail(view)
end
local function unloadDetail(view)
 require('scheme1.ProductionMachineMotion').Reset(view)
 B.CancelDetail(view)
 view.productionObjectResources=nil;view.productionObjectNodes=nil;view.productionActivePieces=nil
 local resources={}
 for _,model in ipairs(view.detail:GetComponents('StaticModel',true))do
  if model.model then resources[model.model.name]=true end
 end
 view.detail:RemoveAllChildren()
 view.root=view.detail:CreateChild('NearUnloaded',LOCAL)
 view.stocks={};view.motion={};view.animals={};view.effects={};view.tools={}
 view.nursery=nil;view.dining=nil;view.vineBunches=nil;view.workpiece=nil;view.workpieceProp=nil;view.workpieceHeat=nil;view.fireLight=nil;view.template=nil
 view.phaseNodes=nil;view.originalPiece=nil;view.heatByNode=nil
 view.nearLoaded=false
 for name in pairs(resources)do cache:ReleaseResource('Model',name,false)end
end
-- Only the opaque index range changes when a hinge moves. Instances share
-- the closed mesh's vertex/index buffers, including its window passes.
local exteriorProfiles=require('data.BuildingExteriorsV3')
local shellModels=setmetatable({},{__mode='v'})
local function hingedShell(source,opaqueCount)
 local shell=shellModels[source.name]
 if shell then return shell end
 shell=Model();shell:SetBoundingBox(source.boundingBox);shell:SetNumGeometries(source.numGeometries)
 for i=0,source.numGeometries-1 do
  local part=source:GetGeometry(i,0)
  if i==0 then
   local range=Geometry()
   assert(range:SetNumVertexBuffers(part.numVertexBuffers))
   for stream=0,part.numVertexBuffers-1 do assert(range:SetVertexBuffer(stream,part:GetVertexBuffer(stream)))end
   range:SetIndexBuffer(part:GetIndexBuffer())
   assert(range:SetDrawRange(part.primitiveType,part.indexStart,opaqueCount,part.vertexStart,part.vertexCount))
   part=range
  end
  assert(shell:SetGeometry(i,0,part))
  assert(shell:SetGeometryCenter(i,source:GetGeometryCenter(i)))
 end
 shellModels[source.name]=shell
 return shell
end
local function makeExterior(view,profile,kind,bound,warm)
 local node=view.container:CreateChild('DistantBuilding',LOCAL)
 local draw=node:CreateComponent('StaticModel')
 local folder='building-exteriors-v3/'..kind..'/'
 local source=warm and warm.source or assert(cache:GetResource('Model',profile.model or folder..'Exterior.mdl'))
 draw.model=source;draw.castShadows=not not bound
 local materials={}
 for i,ref in ipairs(profile.materials)do
  materials[i]=warm and warm.materials[i] or assert(cache:GetResource('Material',ref));assert(draw:SetMaterial(i-1,materials[i]))
 end
 view.batchPart={source=source,draw=draw,materials=materials,initialMask=draw.viewMask,shadows=draw.castShadows}
 if profile.shellIndices then
  view.exterior={source=source,draw=draw,materials=materials,folder=folder,doorModels=profile.doorModels,shellIndices=profile.shellIndices}
 end
 view.lod=node
 A.SetCompositeEnabled(node,false)
end
function B.ReadyExterior(view,resources)
 local pending=view.pendingExterior
 if not pending then return true end
 local loader=require('scheme1.ViewResources')
 local profile=pending.profile
 pending.source=pending.source or loader.Request(resources,'Model',profile.model,-2)
 local ready=pending.source~=nil
 pending.materials=pending.materials or{}
 for i,path in ipairs(profile.materials)do
  pending.materials[i]=pending.materials[i]or loader.Request(resources,'Material',path,-2)
  if not pending.materials[i]then ready=false end
 end
 pending.doors=pending.doors or{}
 for name,path in pairs(profile.doorModels or{})do
  pending.doors[name]=pending.doors[name]or loader.Request(resources,'Model',path,-1)
  if not pending.doors[name]then ready=false end
 end
 if not ready then return false end
 view.lod:Remove()
 makeExterior(view,profile,pending.kind,pending.bound,pending)
 if view.exterior then view.exterior.warmDoors=pending.doors end
 view.pendingExterior=nil
 return true
end
function B.Create(scene,w,b,resources)
 local m=W.Definition(b)
 local geology=b.boundDepositId and require('data.DepositsV1')[b.type]
 if geology then m=setmetatable({prefab=geology.buildingPrefab},{__index=m})end
 local container=scene:CreateChild('Building-'..b.id,LOCAL)
 local x,z=W.Center(b);container.position=Vector3(x,W.BaseY(w,b),z)
 local detail=container:CreateChild('DetailedBuilding',LOCAL)
 local view={container=container,detail=detail,definition=m,building=b,stocks={},motion={},animals={},effects={},tools={}}
 view.root=detail:CreateChild('NearUnloaded',LOCAL)
 view.distantAnimals={}
 if b.beasts then
  local kind=b.type=='htStables' and 'horse' or 'pig'
  local definition=AnimalModels.Pen(kind)
  for i,at in ipairs(m.anchors.animals or {})do
   if b.beasts[i] then
    local low=container:CreateChild('Distant-'..kind..i,LOCAL);low.position=A.V(at)
    low.rotation=Quaternion(0,i%2==0 and 90 or -90,0)
    local model=low:CreateComponent('StaticModel');model.model=assert(cache:GetResource('Model',definition.lodModel))
    model.material=assert(cache:GetResource('Material',definition.lodMaterial));model.castShadows=false
    low:SetEnabled(false);view.distantAnimals[i]=low
   end
  end
 end
 local exteriorKind=b.type..(geology and 'Bound' or '')
 local profile=Library.version==5 and exteriorProfiles[exteriorKind]
 if profile then
  if resources then
   view.pendingExterior={profile=profile,kind=exteriorKind,bound=geology}
   view.lod=container:CreateChild('ExteriorLoading',LOCAL)
  else makeExterior(view,profile,exteriorKind,geology)end
 elseif geology then
  view.lod=A.Prefab(scene,geology.lodShellPrefab,container,'DistantBuilding')
  A.SetCompositeEnabled(view.lod,false)
 elseif m.lodModel then
  view.lod=container:CreateChild('DistantBuilding',LOCAL)
  local model=view.lod:CreateComponent('StaticModel');model.model=assert(cache:GetResource('Model',m.lodModel))
  for i,material in ipairs(m.lodMaterials)do model:SetMaterial(i-1,assert(cache:GetResource('Material',material)))end
  model.castShadows=false;view.lod:SetEnabled(false)
 end
 if Library.version<3 or not view.lod then loadDetail(scene,w,view)end
 return view
end
local function stock(view,scene,b,ware,group,index,wareCount)
 local m=view.definition;local allSlots=m.slots[group]or{};local slots,transforms={},{}
 -- Each commodity owns separate shelf positions. Several recipe inputs must
 -- never place coal, ingots and ore on top of the same physical point.
 for i=index,#allSlots,math.max(1,wareCount)do
  slots[#slots+1]=allSlots[i]
  local pose=m.castRecipe and m.castRecipe.slots and m.castRecipe.slots[group] and m.castRecipe.slots[group][i]
  transforms[#slots]=(pose and (not pose.ware or pose.ware==ware) and pose) or
   (m.slotTransforms and m.slotTransforms[group]and m.slotTransforms[group][i])or{}
 end
 if b.nativePlacement then
  local authored=require('scheme1.CastStations').StockSlots(b.type,m.castRecipe,group,ware)
  if authored then
   slots={};transforms=authored
   for _,s in ipairs(authored)do slots[#slots+1]=s.origin end
  end
 end
 if #slots==0 then return end
 local count=math.min(view.stockLimit or 6,math.max(0,(b.inventory[ware]or 0)+(b.shelfAdded and b.shelfAdded[ware]or 0)-(b.shelfAway and b.shelfAway[ware]or 0)))
 if ware=='wtHorse'or ware=='wtPig'then return end
 local entry=view.stocks[ware]
 if not entry then entry={nodes={},count=-1};view.stocks[ware]=entry end
 if count==entry.count then return end
 local propName=transforms[1].prop or A.WareName(ware);local propDef=A.PropDefinition(propName)
 local baseScale=type(m.slotScale)=='table'and m.slotScale[group]or m.slotScale or(propDef and propDef.stockScale)or .58
 if type(baseScale)~='number'then baseScale=.58 end
 for i=1,math.max(count,#entry.nodes)do
  local node=entry.nodes[i]
  if not node and i<=count then node=A.Prop(scene,propName,view.detail);entry.nodes[i]=node end
  if node then
   if view.stockLimit then A.SetCompositeEnabled(node,i<=count) else A.SetEnabled(node,i<=count) end
   if i<=count then
    local at=slots[(i-1)%#slots+1];local layer=math.floor((i-1)/#slots)
    local transform=transforms[(i-1)%#slots+1]
    local scale=type(transform.scale)=='number'and transform.scale or baseScale
    node.rotation=Quaternion(table.unpack(transform.rotation or{0,0,0}))
    local minY,maxY=0,propDef and propDef.size and propDef.size[2]or .25
    if propDef and propDef.bounds then
     minY,maxY=math.huge,-math.huge
     for _,x in ipairs({propDef.bounds.min[1],propDef.bounds.max[1]})do
      for _,y in ipairs({propDef.bounds.min[2],propDef.bounds.max[2]})do
       for _,z in ipairs({propDef.bounds.min[3],propDef.bounds.max[3]})do
        local corner=node.rotation*Vector3(x,y,z);minY=math.min(minY,corner.y);maxY=math.max(maxY,corner.y)
       end
      end
     end
    end
    local step=(propDef and propDef.stackStep)or(maxY-minY)
    node.position=Vector3(at[1],at[2]-minY*scale+layer*step*scale,at[3])
    node.scale=Vector3(scale,scale,scale)
    if transform.origin then
     local size=transform.scale or baseScale
     if type(size)=='number' then size={size,size,size} end
     node.position=A.V(transform.origin)+Vector3(0,layer*(propDef and propDef.size and propDef.size[2] or .25)*size[2],0)
     node.scale=A.V(size)
    end
   end
  end
 end
 entry.count=count
end
local function updateWorkpieceHeat(view,b,working)
 if Library.version<4 or not view.workpiece then return end
 local states=Library.equipment.states
 local settings=states and states.forge and states.forge.byBuilding[b.type]
 local definition=A.PropDefinition(view.workpieceProp)
 local slots=definition and definition.heatSlots
 if not settings or not slots or #slots==0 then return end
 view.heatByNode=view.heatByNode or {}
 local heat=view.heatByNode[view.workpiece]
 if not heat then
  heat={materials={}};view.heatByNode[view.workpiece]=heat
  for _,model in ipairs(view.workpiece:GetComponents('StaticModel',true))do
   for _,slot in ipairs(slots)do
    if slot<model.numGeometries then
     local original=assert(model:GetMaterial(slot),'missing heated workpiece material')
     local material=original:Clone();assert(model:SetMaterial(slot,material))
     heat.materials[#heat.materials+1]=material
    end
   end
  end
  assert(#heat.materials>0,'heated workpiece has no declared renderable material')
 end
 local matching=not settings.outputs
 local recipe=C.Recipe(b)
 for ware in pairs(recipe and recipe.outputs or{})do
  if settings.outputs and settings.outputs[ware]then matching=true end
 end
 local hot=not not(working and matching)
 if heat.active~=hot then
  local value=hot and settings.hot or settings.cold or{0,0,0}
  for _,material in ipairs(heat.materials)do material:SetShaderParameter('MatEmissiveColor',Variant(A.V(value)))end
  heat.active=hot
 end
end
-- Each placement owns its measured transform, even when several copies use
-- the same mesh. Create only reached phases and discard them with near LOD.
local function updatePhasePieces(view,scene,w,state,overview)
 local b=view.building
 local plan=view.definition.castRecipe.phaseStates
 local parts=WorkPhases.Parts(b,state,plan,w)
 local food=view.productionObjectResources and require('scheme1.ProductionObjectMotion')
 local bank=food and require('scheme1.ProductionMotion').Bank(b.type)
 local visible={}
 view.workpiece=nil;view.workpieceProp=nil
 for _,part in ipairs(parts or {}) do
  if not(overview and (part.parentNode or part.animalIndex or part.prop=='shavings')) and not(b.type=='htSwine'and(part.prop=='pigFeed'or part.prop=='troughFeed'))and WorkPhases.Visible(part,state.actor,b.boundDepositId) then
   local item=part.original and view.originalPiece or view.phaseNodes[part]
   if not item and not part.original then
    local parent=view.detail
    if part.parentNode then parent=assert(view.root:GetChild(part.parentNode,true),part.parentNode) end
    local node=A.Prop(scene,part.prop,parent)
    node.position=A.V(part.origin)
    node.rotation=Quaternion(table.unpack(part.rotation or {0,0,0}))
    local size=part.scale or 1
    node.scale=type(size)=='number' and Vector3(size,size,size) or A.V(size)
    item={node=node,prop=part.prop};view.phaseNodes[part]=item
   end
   if item then
    if food then food.Phase(view,bank,plan,parts,part,item)end
    visible[item.node]=true
    if not view.workpiece then view.workpiece=item.node;view.workpieceProp=item.prop end
   end
  end
 end
 for _,item in pairs(view.phaseNodes) do A.SetCompositeEnabled(item.node,visible[item.node] or false) end
 if view.originalPiece then A.SetCompositeEnabled(view.originalPiece.node,visible[view.originalPiece.node] or false) end
 if food then food.PhaseVisibility(view,bank,parts,visible)end
 if view.workpiece and not overview then updateWorkpieceHeat(view,b,state.active) end
end
local function clearOverview(view)
 if view.overview then view.overview.detail:Remove();view.overview=nil;Overview.ApplyShell(view) end
end
function B.ClearOverview(view)
 clearOverview(view);Overview.ClearFlue(view)
end
local function updateOverview(view,scene,w,state,far)
 local b,m=view.building,view.definition
 if not (far and view.overviewWanted and m.castRecipe and m.castRecipe.phaseStates) then
  clearOverview(view)
  return
 end
 local o=view.overview
 if not o or o.definition~=m or o.macroOnly~=view.overviewMacroOnly then
  clearOverview(view)
  local root=view.container:CreateChild('ExteriorWorkstation',LOCAL)
  o={detail=root,definition=m,building=b,phaseNodes={},tools={},stocks={},stockLimit=2,macroOnly=view.overviewMacroOnly}
  if not o.macroOnly then
   createOriginal(o,scene,b,m,root)
   for i,station in ipairs(m.toolStations or {}) do
    if station.nativeProp then
     local node=A.Prop(scene,station.nativeProp,root)
     node.position=A.V(station.grip)
     local tool=Library.equipment.tools[station.prop]
     node.rotation=Quaternion(table.unpack(station.rotation))*Quaternion(table.unpack(station.nativeRotation or tool.parkRotation))
     local scale=station.nativeScale or station.scale or 1
     node.scale=Vector3(scale,scale,scale)
     o.tools[i]=node
    end
   end
  end
  view.overview=o
 end
 Overview.Machinery(view,state)
 if o.macroOnly then return end
 updatePhasePieces(o,scene,w,state,true)
 local input,output=groupWares(b)
 local shown={}
 for i,ware in ipairs(input) do stock(o,scene,b,ware,'input',i,#input);shown[ware]=true end
 for i,ware in ipairs(output) do stock(o,scene,b,ware,'output',i,#output);shown[ware]=true end
 for ware,entry in pairs(o.stocks) do
  if not shown[ware] then
   for _,node in ipairs(entry.nodes) do node:Remove() end
   o.stocks[ware]=nil
  end
 end
 for i,node in pairs(o.tools) do
  A.SetCompositeEnabled(node,not(state.actor and state.actor.toolsHeld and state.actor.toolsHeld[i]))
 end
 for part,item in pairs(o.phaseNodes) do
  if not item.node.enabled then item.node:Remove();o.phaseNodes[part]=nil end
 end
end
local portalModes={insidePortal=true,insideReturn=true,restPortal=true,restReturn=true,
 workPortal=true,returnPortal=true}

local function nearDoor(point,door)
 if not point or not door or math.abs(point[2]-door[2])>.45 then return false end
 local dx,dz=point[1]-door[1],point[3]-door[3]
 return dx*dx+dz*dz<1.4*1.4
end

-- Build an index once per simulation tick. Most buildings have neither a
-- public crossing nor an interior walker near their entrance.
local occupants=setmetatable({},{__mode='k'})
local function crossingActors(w)
 local prior=occupants[w]
 if prior and prior.tick==w.tick and prior.units==w.units then return prior.byHouse end
 local byHouse={}
 for _,u in pairs(w.units)do
  if u.alive then
   local a=u.nativeActor
   local id=u.inDoorway and u.doorHouseId or a and a.house==u.inBuildingId and a.house
   if id then
    local list=byHouse[id] or {};byHouse[id]=list;list[#list+1]=u
   end
  end
 end
 occupants[w]={tick=w.tick,units=w.units,byHouse=byHouse}
 return byHouse
end
local entryPaths=setmetatable({},{__mode='k'})
local function confirmedEntryPath(u,b,m)
 if u.direction~='N' then return end
 local a=u.nativeActor
 local approach=a and a.entryApproach
 if approach and approach.house==b.id and approach.unit==u.id and approach.path then return approach.path end
 local lease=a and a.house==b.id and a.shelfAccess
 if not u.deliveryId or not lease or not lease.held or lease.unit~=u.id or lease.departing then return end
 local goal=lease.feet
 if not goal then return end
 local row=entryPaths[lease]
 if not row or row.kind~=b.type or row.x~=goal[1] or row.y~=goal[2] or row.z~=goal[3] then
  local path=require('scheme1.Navigation').Route(Library.navigation[b.type],m.anchors.door,goal)
  row={kind=b.type,x=goal[1],y=goal[2],z=goal[3],path=path};entryPaths[lease]=row
 end
 return row.path
end
local function doorwayOccupied(w,b,m,s,side,gate,wasOpen)
 if w.nativeFlow and gate then
  local people=crossingActors(w)[b.id]
  if people then
   for _,u in ipairs(people) do
    if u.inDoorway and u.doorHouseId==b.id then
     local x,z=W.Center(b)
     local point={u.x*W.cell-x,m.anchors.door[2],u.y*W.cell-z}
     if Portals.Public(point,m.anchors.door,W.cell,gate,confirmedEntryPath(u,b,m)) then return true end
    end
    local a=u.nativeActor
    if a and a.house==b.id and u.inBuildingId==b.id then
     if Portals.Interior(a,gate,w.tick) or (wasOpen and Portals.Occupies(a.point,gate)) then return true end
    end
   end
  end
  return false
 end
 if not side and (s.actor and portalModes[s.actor.mode] or s.person and s.person.inDoorway)then return true end
 if s.actor and s.actor.mode=='walk' then
  local a=s.actor
  local p={a.x*W.cell/40,a.floorY or 0,a.y*W.cell/40}
  if side then return nearDoor(p,side) end
  if nearDoor(p,m.anchors.door) or nearDoor(p,m.anchors.entry) then return true end
 end
 if not side then
  for _,id in ipairs(w.carriers)do
   local u=w.units[id];local door=u.job and u.job.door
   if door and door.buildingId==b.id then return true end
  end
 end
 return false
end
local function setExteriorSplit(view,split)
 local e=view.exterior
 if not e or (e.split or false)==split then return end
 if not e.shell then
  e.shell=hingedShell(e.source,e.shellIndices);e.leaves={}
  for name,motion in pairs(view.definition.motions)do
   if motion.drive=='door' then
    local node=view.lod:CreateChild(name,LOCAL);node.position=A.V(motion.pivot)
    local draw=node:CreateComponent('StaticModel')
    draw.model=e.warmDoors and e.warmDoors[name] or assert(cache:GetResource('Model',e.doorModels and e.doorModels[name]or e.folder..name..'.mdl'))
    draw.material=e.materials[1];draw.castShadows=false
    e.leaves[name]=node
   end
  end
 end
 e.draw.model=split and e.shell or e.source
 for i,mat in ipairs(e.materials)do assert(e.draw:SetMaterial(i-1,mat))end
 for _,node in pairs(e.leaves)do A.SetEnabled(node,split)end
 e.split=split
 if view.overview and view.overview.macro then Overview.ApplyShell(view)end
end
local function doorProgress(d,time)
 local elapsed=math.max(0,time-d.start)
 if d.target==1 then return math.min(1,d.from+elapsed/.16) end
 return math.max(0,d.from-math.max(0,elapsed-.18)/.24)
end
local function animateDoors(view,time)
 local doors=view.doors
 if not doors then return end
 local moving,split=false,false
 for _,d in pairs(doors)do
  local progress=doorProgress(d,time)
  d.progress=progress
  moving=moving or progress~=d.target
  split=split or d.target==1 or progress>0
 end
 if view.doorFar then setExteriorSplit(view,split)end
 for name,d in pairs(doors)do
  local node
  if view.doorFar then
   local e=view.exterior;node=e and e.split and e.leaves[name]
  else node=view.motion[name] and view.motion[name].node end
  if node then
   local progress=d.progress
   local angle=d.angle*progress*progress*(3-2*progress)
   node.rotation=(view.doorFar and Quaternion() or view.motion[name].rotation)*Quaternion(0,angle,0)
  end
 end
 view.doorsMoving=moving
end
local function updateDoors(view,w,b,m,s,far,time)
 view.doorFar=far
 if far and not view.exterior then return end
 local mainOpen,changed=nil,false
 for name,motion in pairs(m.motions or {})do
  if motion.drive=='door' then
   local open
   local profile=exteriorProfiles[b.type]
   local side=name=='SideDoor' and profile and profile.sideTrigger
   local gate=Portals.Get(b.type,name)
   local previous=view.doors and view.doors[name]
   local held=previous and (previous.target==1 or doorProgress(previous,time)>0)
   if name=='SideDoor' then open=doorwayOccupied(w,b,m,s,side,gate,held)
   else
    if mainOpen==nil then mainOpen=doorwayOccupied(w,b,m,s,nil,gate,held)end
    open=mainOpen
   end
   view.doors=view.doors or {}
   local d=view.doors[name]
   local target=open and 1 or 0
   if not d then
    d={angle=motion.speed,target=target,from=target,progress=target,start=time}
    view.doors[name]=d;changed=true
   elseif d.target~=target then
    d.from=doorProgress(d,time);d.start=time;d.target=target;changed=true
   end
  end
 end
 if changed or view.lastDoorRoot~=view.root or view.lastDoorFar~=far then
  animateDoors(view,time);view.lastDoorRoot=view.root;view.lastDoorFar=far
 end
end
function B.Update(view,scene,w,time,cutaway,distant)
 if view.pendingExterior then return end
 view.cutaway=not not cutaway
 local b=view.building;local m=view.definition;local s=Flow.Resolve(w,b)
 if w.nativeFlow and b.presentationWorkerId then
  local u=w.units[b.presentationWorkerId]
  s.person=u;s.present=u and u.alive and u.inBuildingId==b.id and not u.inDoorway
  s.active=s.present and s.actor and s.actor.mode=='work' and b.enabled~=false
  s.rest=s.present and s.actor and s.actor.mode=='rest'
 end
 if w.normalVersion and not ConstructionView.ShouldShowBuilding(b)then
  B.ClearOverview(view)
  if view.nearLoaded then unloadDetail(view)end
  if view.serviceStock then A.SetCompositeEnabled(view.serviceStock.root,false)end
  view.batchFar=false
  A.SetCompositeEnabled(view.lod,false)
  view.doorsMoving=false;view.lastDoorFar=nil
  if not view.construction then view.construction=ConstructionView.Create(scene,w,b,view.container)end
  ConstructionView.Update(view.construction,w,b,time,distant)
  return
 elseif view.construction then ConstructionView.Destroy(view.construction);view.construction=nil end
 if s.active and (not m.machine or s.actor and s.actor.machineOn) then view.machineTicks=b.visualWorkTicks or 0 end
 local far=distant and view.lod~=nil
 view.batchFar=not not far
 if far and view.nearLoaded and Library.version>=3 then unloadDetail(view)end
 if not far and not view.nearLoaded then loadDetail(scene,w,view)end
 A.SetEnabled(view.detail,not far)
 A.SetEnabled(view.root,not far);A.SetCompositeEnabled(view.lod,far)
 updateOverview(view,scene,w,s,far)
 Overview.Flue(view,s,w,not cutaway and (not far or view.overviewWanted))
 updateDoors(view,w,b,m,s,far,time)
 for i,item in ipairs(view.tools)do
  A.SetEnabled(item.rack,not far)
  local held=s.actor and s.actor.toolsHeld and s.actor.toolsHeld[i]
  if not held then
   item.tool.position=item.park;item.tool.rotation=item.rotation;item.tool.scale=item.scale
  end
  A.SetEnabled(item.tool,not far and not held)
 end
 if view.nursery then
  local held=s.actor and s.actor.holdsNurseryCan
  local can=view.nursery.wateringCan
  if can and not held then can.position=view.nursery.park;can.rotation=view.nursery.rotation;can.scale=Vector3(1,1,1) end
  A.SetEnabled(can,not far and not held)
  for _,node in ipairs(view.nursery.seeds)do A.SetEnabled(node,not far)end
  for i,node in ipairs(view.nursery.saplings)do
   local slot=b.nursery and b.nursery.slots[i]
   local visible=slot and(slot.state=='ready'or slot.state=='growing')
   A.SetEnabled(node,not far and visible==true)
   if visible then local size=.18+.82*(slot.growth or 0);A.SetTransform(node,nil,nil,Vector3(size,size,size))end
  end
 end
 if view.dining then
  local food=0;for _,ware in ipairs({'wtBread','wtFish','wtSaltFish','wtCuredMeat','wtSausage'})do food=food+(b.inventory[ware]or 0)end
  local definitions=Library.equipment.states.dining
  for i,setting in ipairs(view.dining)do
   local occupied=not far and((b.eaters and b.eaters[i])or(b.diners and b.diners[i]))~=nil
   setting.occupied=not not occupied
   setting.detailVisible=not far
   if Library.version>=4 then
    -- The pantry is not a served meal. Game's real stock consumption records
    -- the seat, ware and tick in diningServed; show that meal while it is eaten.
    local serving=b.diningServed and b.diningServed[i]
    local age=serving and w.tick-serving.tick
    local ware=occupied and age and age>=0 and age<(definitions.mealVisibleTicks or 180)and serving.ware
    local wanted=definitions.plate
    if ware=='wtBread'then wanted=definitions.breadMeal
    elseif ware=='wtFish'or ware=='wtSaltFish'then wanted=definitions.fishMeal
    elseif ware=='wtCuredMeat'or ware=='wtSausage'then wanted=definitions.meal end
    if setting.plateName~=wanted then
     setting.plate:Remove();setting.plate=A.Prop(scene,wanted,view.detail)
     setting.plate.position=A.V(setting.setting.plate);setting.plateName=wanted
    end
    DiningPortions.Apply(setting.plate,wanted,serving,w.tick)
    local cupWanted=ware=='wtWine'and definitions.wineCup or definitions.cup
    if setting.cupName~=cupWanted then
     setting.cup:Remove();setting.cup=A.Prop(scene,cupWanted,view.detail)
     setting.cup.position=A.V(setting.setting.cup);setting.cupName=cupWanted
     require('scheme1.DiningRepairs').ParkCup(setting.cup)
    end
    A.SetEnabled(setting.plate,not far);A.SetEnabled(setting.spoon,occupied and not setting.distantSpoonOwner)
   else A.SetEnabled(setting.plate,occupied and food>0)end
   A.SetEnabled(setting.cup,not far and (Library.version>=4 or occupied)and not setting.distantCupOwner)
  end
 end
 if view.vineBunches then
  local source=w.resources[b.sourceId]
  local field=source and w.fields[source.x..','..source.y] or w.nativeFlow and w.fields[b.sourceId]
  local ripe=field and field.stage=='ripe'
  local output=w.book and w.book.accounts['output:'..b.id]
  local waiting=(b.inventory.wtGrapes or 0)+(output and output.stock.wtGrapes or 0)
  for i,node in ipairs(view.vineBunches)do A.SetEnabled(node,not far and(ripe or i<=waiting))end
 end
 if view.phaseNodes then
  updatePhasePieces(view,scene,w,s)
 elseif view.workpiece then
  local account=w.book and w.book.accounts['work:'..b.id]
  local spec=m.workpiece or m.workpieceSlot
  local ore=({htCoalMine=true,htIronMine=true,htGoldMine=true})[b.type]
  local source=ore and w.resources[b.sourceId]
  local natural=source and not source.removed and not source.depleted and(source.quantity or 0)>0
  local ready=spec.display=='work'and s.active or ore and natural and s.active
   or not ore and s.actor and s.actor.materialPlaced and(b.nativeBench or b.workflowInputsConsumed or account and next(account.stock)~=nil)
  A.SetEnabled(view.workpiece,not far and ready)
  updateWorkpieceHeat(view,b,not far and ready and s.active)
 end
 if b.type~='htSwine'then for i,low in ipairs(view.distantAnimals)do
  local beast=b.beasts[i]
  local alive=beast and not beast.removed and not beast.empty and beast.alive~=false
  local scale=.50+(beast and beast.age or 0)*.125
  A.SetEnabled(low,far and alive);low.scale=Vector3(scale,scale,scale)
  local animal=view.animals[i]
  if animal then
   A.SetCompositeEnabled(animal.root,not not (not far and alive));animal.root.scale=low.scale;animal.root.rotation=low.rotation
   if animal.head then
    local grooming=s.actor and s.actor.mode=='work' and s.actor.animalPlan and s.actor.animalPlan.index==i
    animal.head.rotation=Quaternion(grooming and 0 or math.sin(time*1.2+i)*7,0,0)
   end
  end
 end
 end
 PenAnimals.Update(view,scene,b,time,far,w.paused)
 if b.nativePlacement then ServiceStock.Update(view,scene,b,far,w)end
 if far then
  for _,entry in pairs(view.stocks)do for _,node in ipairs(entry.nodes)do A.SetEnabled(node,false)end;entry.count=-1 end
  return
 end
 local input,output=groupWares(b)
 local shown={};for _,ware in ipairs(input)do shown[ware]=true end;for _,ware in ipairs(output)do shown[ware]=true end
 for ware,entry in pairs(view.stocks)do
  if not shown[ware]then for _,node in ipairs(entry.nodes)do A.SetEnabled(node,false)end;entry.count=-1 end
 end
 for i,ware in ipairs(input)do stock(view,scene,b,ware,'input',i,#input)end
 for i,ware in ipairs(output)do stock(view,scene,b,ware,'output',i,#output)end
 for _,name in ipairs(m.roofNodes or{})do
  local millWindow=b.type=='htMill' and s.rest and (name=='RoofGalleryRail' or name=='RoofMillWindow')
  local supports=m.castRecipe and m.castRecipe.rest and m.castRecipe.rest.supportNodes
  local support=false
  local high=s.actor and s.actor.floorY and s.actor.floorY>m.anchors.door[2]+.25
  if supports and s.present and (s.rest or high) then
   for _,supportName in ipairs(supports)do if supportName==name then support=true;break end end
  end
  A.SetEnabled(view.root:GetChild(name,true),not cutaway or millWindow or support)
 end
 for name,item in pairs(view.motion)do
  local motion=m.motions and m.motions[name]
  if motion and motion.drive=='door' then
   -- Both exterior and inspected leaves use updateDoors.
  elseif name=='Door' or name=='DoorRight' then
   local angle=name=='DoorRight' and 90 or -90
   item.node.rotation=item.rotation*Quaternion(0,doorwayOccupied(w,b,m,s) and angle or 0,0)
  elseif name=='PenGate'then item.node.rotation=item.rotation*Quaternion(0,s.actor and s.actor.mode=='walk'and-70 or 0,0)
  elseif m.machine and name==m.machine.node then
   local angle=s.actor and s.actor.machineOn and-8 or 0
   if s.actor and(s.actor.mode=='machineOn'or s.actor.mode=='machineOff')then
    local progress=math.max(0,math.min(1,((s.actor.timer or 0)-4)/4));progress=progress*progress*(3-2*progress)
    angle=-8*(s.actor.mode=='machineOn'and progress or 1-progress)
   end
   item.node.rotation=item.rotation*Quaternion(angle,Vector3(1,0,0))
  elseif name=='Workpiece'then
   local account=w.book and w.book.accounts['work:'..b.id]
   A.SetEnabled(item.node,not view.phaseNodes and s.actor and s.actor.materialPlaced and(b.nativeBench or b.workflowInputsConsumed or account and next(account.stock)~=nil))
  elseif name=='Embers'then
   A.SetEnabled(item.node,s.active)
   local flicker=.94+math.sin(time*11+b.id)*.04
   item.node.scale=Vector3(item.scale.x*flicker,item.scale.y,item.scale.z*flicker)
   if view.fireLight then view.fireLight.brightness=s.active and(2.0+math.sin(time*11)*.12)or 0 end
  else
   local drive=motion and motion.drive or(name=='Rotor'and'wind'or'work')
   local clock=(view.machineTicks or 0)*.1
   if drive=='clockHour'then clock=(time/1200*24+9)*30
   elseif drive=='clockMinute'then clock=(time/1200*24+9)*360 end
   if motion and motion.mode=='rotate'then
    local speed=motion.speed or(name=='Rotor'and 25 or 32)
    item.node.rotation=item.rotation*Quaternion(clock*((drive=='clockHour'or drive=='clockMinute')and 1 or speed),A.V(motion.axis))
   elseif motion and motion.mode=='translate'then
    item.node.position=item.position+A.V(motion.axis)*(math.sin(clock*2)*.30)
   elseif motion and motion.mode=='scale'then
    local axis=motion.axis;local v=1-(.5+.5*math.sin(clock*5))*.22
    item.node.scale=Vector3(item.scale.x*(axis[1]~=0 and v or 1),item.scale.y*(axis[2]~=0 and v or 1),item.scale.z*(axis[3]~=0 and v or 1))
   end
  end
 end
end
function B.Animate(view,time)
 if view.doorsMoving then animateDoors(view,time)end
 if not view.root.enabled then return end
 for name,item in pairs(view.motion)do
  local motion=view.definition.motions and view.definition.motions[name]
  local drive=motion and motion.drive
  if drive=='clockHour'or drive=='clockMinute'then
   local angle=(time/1200*24+9)*(drive=='clockHour'and 30 or 360)
   item.node.rotation=item.rotation*Quaternion(angle,A.V(motion.axis))
  end
 end
end
return B
