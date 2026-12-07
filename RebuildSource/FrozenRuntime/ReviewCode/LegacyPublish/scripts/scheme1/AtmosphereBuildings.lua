-- Keep the existing glass textures, alpha technique, shadows and draw ranges.
-- One material per source resource drives every matching window in this scene.
local A=require('scheme1.Assets')
local Atmosphere=require('scheme1.Atmosphere')
local M={}
local tones={AmberGlazing={1.18,.52,.15},LeadedGlass={1.02,.64,.30}}
local function glazing(state,original)
 if not original then return end
 local path=original.name
 if not path then return end
 local shared=state.materials[path]
 if shared then return shared.material end
 local finish=path:match('([%a]+)%.xml$')
 local tone=tones[finish]
 if not tone then return end
 local material=original:Clone()
 -- V3 amber declares EMISSIVEMAP without an emissive texture. Its diffuse,
 -- normals and alpha stay on the clone; uniform emission uses the alpha PBR pass.
 if path:find('scheme1-v3',1,true) and finish=='AmberGlazing' then
  state.glassTechnique=state.glassTechnique or assert(cache:GetResource('Technique','Techniques/PBR/PBRDiffNormalAlpha.xml'))
  material:SetTechnique(0,state.glassTechnique)
 end
 local color=A.V(tone)
 material:SetShaderParameter('MatEmissiveColor',Variant(color*state.level))
 state.materials[path]={material=material,color=color}
 return material
end
-- The inn's rebuilt serving counter removed the western two wall sconces
-- from its exterior. Separate their existing near glass from the surviving
-- eastern sconce. Both ranges share the original vertex stream and pose.
local function innLantern(state,draw)
 local source=draw.model
 if not source or source.name~='scheme1-v5/buildings/htInn/Meshes/FlameLantern.mdl' then return false end
 local original=draw:GetMaterial(0)
 local lit=glazing(state,original)
 if not lit then return false end
 if not state.innLantern then
  local whole=source:GetGeometry(0,0)
  assert(whole.indexCount==180 and whole:GetIndexBuffer().indexSize==2)
  local indices=whole:GetIndexBuffer():GetData()
  local sorted=VectorBuffer()
  for _,run in ipairs({{0,48},{72,72},{48,24},{144,36}})do
   indices:Seek((whole.indexStart+run[1])*2)
   for _=1,run[2]do sorted:WriteUShort(indices:ReadUShort())end
  end
  local ib=IndexBuffer();ib.shadowed=true
  assert(ib:SetSize(180,false,false));assert(ib:SetData(sorted))
  local model=Model();model:SetNumGeometries(2);model:SetBoundingBox(source.boundingBox)
  for i,run in ipairs({{0,120},{120,60}})do
   local geo=Geometry();assert(geo:SetNumVertexBuffers(whole.numVertexBuffers))
   for stream=0,whole.numVertexBuffers-1 do assert(geo:SetVertexBuffer(stream,whole:GetVertexBuffer(stream)))end
   geo:SetIndexBuffer(ib)
   assert(geo:SetDrawRange(whole.primitiveType,run[1],run[2],whole.vertexStart,whole.vertexCount))
   assert(model:SetGeometry(i-1,0,geo));assert(model:SetGeometryCenter(i-1,source:GetGeometryCenter(0)))
  end
  state.innLantern=model
 end
 draw.model=state.innLantern
 assert(draw:SetMaterial(0,original));assert(draw:SetMaterial(1,lit))
 return true
end
local function working(s,view)
 local b=view.building
 local worker=b.workflowActor
 return b.enabled~=false and worker and worker.mode=='work' and (not s.world.nativeFlow or b.workflowInputsConsumed)
end
local function staticFire(s,view)
 local node=view.weatherFire
 if node then A.SetEnabled(node,not not working(s,view))end
end
function M.Bind(s,view)
 local state=s.buildingAtmosphere
 if not state then return end
 -- Buildings sets its separate furnace point on work updates. The prototype
 -- uses the budgeted, colocated furnace lamp and the original glowing embers.
 if view.fireLight then view.fireLight.brightness=0 end
 if view.nearLoaded and view.dining then state.dining[view]=true else state.dining[view]=nil end
 if s.world.normalVersion and view.building.state~='complete' then return end
 local part=view.batchPart
 if part and part~=view.weatherBatch then
  view.weatherBatch=part
  local offset=part.draw.numGeometries-part.source.numGeometries
  for i=2,#part.materials do
   local material=glazing(state,part.materials[i])
   if material then
    part.materials[i]=material
    assert(part.draw:SetMaterial(i-1+offset,material))
    if part.glass then assert(part.glass:SetMaterial(i-2,material))end
   end
  end
 end
 if not view.nearLoaded then view.weatherRoot=nil;view.weatherFire=nil;return end
 if view.weatherRoot==view.root then staticFire(s,view);return end
 view.weatherFire=nil
 view.weatherRoot=view.root
 for _,model in ipairs(view.root:GetComponents('StaticModel',true)) do
  if model.node.name=='Embers' and not (view.motion and view.motion.Embers) then
   -- Some furnaces export an actual fixed glowing bed without registering
   -- an animated Embers channel. It belongs to paid work, never to weather.
   view.weatherFire=model.node
   local original=model.material
   if original then
    local hot=original:Clone()
    if (original.name or ''):find('scheme1-v3/shared/Materials/AmberGlazing.xml',1,true) then
     state.glassTechnique=state.glassTechnique or assert(cache:GetResource('Technique','Techniques/PBR/PBRDiffNormalAlpha.xml'))
     hot:SetTechnique(0,state.glassTechnique)
    end
    hot:SetShaderParameter('MatEmissiveColor',Variant(Vector3(1.3,.29,.035)))
    model.material=hot
   end
  end
  local innGlass=view.building.type=='htInn' and model.node.name=='FlameLantern' and innLantern(state,model)
  if not innGlass and model.node.name~='Embers' and model.node.name~='Workpiece' then
   for slot=0,model.numGeometries-1 do
    local material=glazing(state,model:GetMaterial(slot))
    if material then assert(model:SetMaterial(slot,material))end
   end
  end
 end
 staticFire(s,view)
end
function M.Create(s)
 -- Lighting.Create also runs on roster changes. Existing windows must keep
 -- their shared clone; the previous point-light nodes have just been removed.
 local state=s.buildingAtmosphere or {level=0,materials={}}
 for _,old in ipairs(state.selected or {})do
  if old.item.light.node then old.item.light.brightness=0 end
 end
 s.buildingAtmosphere=state;state.selected={};state.dining={};state.lastScan=nil
 for _,view in pairs(s.buildings)do M.Bind(s,view)end
end
local function includeCandidate(list,item,view,intensity,interior,work,s)
 local p=(item.lightNode or item.node).worldPosition
 local distance=(p.x-s.focusX)^2+(p.z-s.focusZ)^2
 if distance<100 then
  list[#list+1]={item=item,view=view,interior=interior,intensity=intensity,work=work,distance=distance}
 end
end
local function candidates(s,state,far)
 local list={}
 if not far then
  for _,item in ipairs(s.lamps)do
   local view=item.view;local d=item.definition;local b=view.building
   if view.renderVisible~=false and (not s.world.normalVersion or b.state=='complete') then
    local work=d.when=='work'
    local indoors=d.interiorOnly or work
    local removed=b.type=='htInn' and d.node=='FlameLantern' and d.position[1]<-3.58
    if not removed and (not d.interiorOnly or view.nearLoaded and view.cutaway)
      and (not work or working(s,view))
      and (work or state.level>0) then
     includeCandidate(list,item,view,d.intensity or 1,indoors,work,s)
    end
   end
  end
 end
 return list
end
local function candles(s,state,far,list)
 for view in pairs(state.dining)do
  for _,setting in ipairs(view.dining or {})do
   local candle=setting.candle
   if candle then
    local occupied=false
    for _,seat in ipairs(candle.seats)do
     local place=view.dining[seat];if place and place.occupied then occupied=true;break end
    end
    local lit=view.renderVisible~=false and not far and view.nearLoaded and occupied and state.level>0
    for _,slot in ipairs(candle.materials)do
     if candle.lit~=lit then assert(slot.model:SetMaterial(slot.slot,lit and slot.lit or slot.off))end
     if lit then slot.lit:SetShaderParameter('MatEmissiveColor',Variant(A.V(candle.config.hot)*state.level))end
    end
    candle.lit=lit
    if list and lit then includeCandidate(list,candle,view,candle.config.nightBrightness or .68,true,false,s)end
   end
  end
 end
end
function M.Update(s)
 local state=s.buildingAtmosphere;if not state then return end
 local level=Atmosphere.LampLevel(s)
 local changed=(level>0)~=(state.level>0)
 if level~=state.level then
  state.level=level
  for _,g in pairs(state.materials)do g.material:SetShaderParameter('MatEmissiveColor',Variant(g.color*level))end
 end
 local far=graphics:GetHeight()/math.max(.5,graphics:GetDPR())/s.span<24
 local clock=s.inputClock or s.time
 local scan=not state.lastScan or changed or state.far~=far or clock<state.lastScan or clock-state.lastScan>=.20
 local list=scan and candidates(s,state,far) or nil
 candles(s,state,far,list)
 if scan then
  for _,old in ipairs(state.selected)do
   if old.item.light.node then old.item.light.brightness=0 end
  end
  state.selected={};state.lastScan=clock;state.far=far
  table.sort(list,function(a,b)return a.distance<b.distance end)
  local interiors=0
  for _,row in ipairs(list)do
   if not row.interior or interiors<6 then
    state.selected[#state.selected+1]=row
    if row.interior then interiors=interiors+1 end
    if #state.selected>=8 then break end
   end
  end
 end
 for _,row in ipairs(state.selected)do
  local item=row.item
  if item.light.node then
   local visible=row.view.renderVisible~=false and (not item.config or item.lit)
   local on=visible and (not row.work or working(s,row.view))
   item.light.brightness=on and row.intensity*(row.work and 1 or level)or 0
  end
 end
end
return M
