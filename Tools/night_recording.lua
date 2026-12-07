-- SPDX-License-Identifier: AGPL-3.0-only
-- Execute actual VisualQuality.Create -> Atmosphere.Update -> Lighting.Update.
-- Shared room SDK nodes retain original lamp/candle ownership; no budget is invented.
local M={};local SDK,data,Buffers,Quality;local bound,roomsBound,s,scene,controls;local views={};local roster={}
local Lighting=require('scheme1.Lighting');local Atmosphere=require('scheme1.Atmosphere')
local function copy(t)local r={};for k,v in pairs(t or{})do r[k]=v end;return r end
local function rgb(c)return{c.r,c.g,c.b}end
local function xyz(v)return{v.x,v.y,v.z}end
local function descriptor(m)return{path=m.path,parameters=m.parameters,technique=m.technique,vertexColor=m.vertexColor,cullMode=m.cullMode}end
function M.Configure(sdk,metadata,bufferRecorder,qualityRecorder)
 SDK=assert(sdk);data=assert(metadata);Buffers=assert(bufferRecorder);Quality=assert(qualityRecorder);SDK.AddResources({materials=data.materials});M.Reset()
end
function M.Reset()
 if s then for _,item in ipairs(s.lamps or{})do if item.node.parent then item.node:Remove()end end end
 if scene then scene:RemoveAllChildren();scene:Remove()end;if controls then controls:RemoveAllChildren();controls:Remove()end
 bound=nil;roomsBound=nil;s=nil;scene=nil;controls=nil;views={};roster={}
end
local function farPart(view)
 local e=data.exteriors[view.building.type]
 if not e or view.building.boundDepositId then return end
 if view.sourceFarModel==e.model then return end
 local materials={};for _,path in ipairs(e.materials)do materials[#materials+1]=SDK.Reference('Material',path)end
 local draw={numGeometries=#materials,SetMaterial=function(self,index,material)self.materials=self.materials or{};self.materials[index+1]=material;return true end}
 view.batchPart={draw=draw,source={numGeometries=#materials},materials=materials};view.sourceFarModel=e.model
end
function M.Update(state,roomViews,terrainEnvironment)
 return SDK.WithSDK(function()return Buffers.WithBuffers(SDK,data,function()
  if bound~=state.world or roomsBound~=roomViews then
   M.Reset();bound=state.world;roomsBound=roomViews;scene=SDK.CreateNode('OriginalNightAndRain');controls=SDK.CreateNode('OriginalLightingControls')
   local zone,sun,renderer=Quality.Create(SDK,data,controls)
   s={world=state.world,scene=scene,zone=zone,sun=sun,rendererSettings=renderer,buildings=views,options=copy(state.options)}
   if s.options.releaseGame and s.options.environmentAtmosphere==nil then s.options.environmentAtmosphere=true end
   if s.options.environmentAtmosphere then s.atmosphere=Atmosphere.Create(s)end
  end
  for _,key in ipairs({'time','span','focusX','focusZ','pitch','yaw','cameraFrame','cutaway','selectedId','lightHour','inputClock','viewResources'})do s[key]=state[key]end
  s.inputClock=s.inputClock or(state.cameraInput and state.cameraInput.viewClock)
  s.environment=copy(terrainEnvironment or state.environment);s.environment.stoneRoads=s.environment.stoneRoads or s.environment.roads
  s.options=copy(state.options);if s.options.releaseGame and s.options.environmentAtmosphere==nil then s.options.environmentAtmosphere=true end
  local dirty=false;local live={}
  for id,room in pairs(roomViews)do
   live[id]=true;local v=views[id]
   if not v or roster[id]~=room then v=copy(room);views[id]=v;roster[id]=room;dirty=true end
   for _,key in ipairs({'building','definition','container','root','nearLoaded','dining','cutaway','renderVisible','fireLight','motion'})do v[key]=room[key]end
   farPart(v)
   local source=state.buildings[id]
   if source then for name,part in pairs(source.motion or{})do local target=v.motion and v.motion[name];if target then
    target.node.position=part.node.position;target.node.rotation=part.node.rotation;target.node.scale=part.node.scale;target.node.enabled=part.node.enabled~=false
   end end end
  end
  for id in pairs(views)do if not live[id]then views[id]=nil;roster[id]=nil;dirty=true end end
  if dirty or not s.lamps then Lighting.Create(s,s.zone)end
  for _,view in pairs(views)do Lighting.BindView(s,view)end
  if s.atmosphere then Atmosphere.Update(s)end
  Lighting.Update(s)
  local owned={}
  if s.buildingAtmosphere then for _,g in pairs(s.buildingAtmosphere.materials)do owned[g.material]=true end end
  for _,lamp in ipairs(s.lamps or{})do if lamp.glow then owned[lamp.glow]=true end end
  local targets={}
  for id,view in pairs(views)do
   local rows={}
   local function visit(node,path)
    for _,model in ipairs(node.components or{})do if model.kind=='StaticModel'and model.model then
     local mats={};for slot=0,model.numGeometries-1 do mats[#mats+1]=descriptor(assert(model:GetMaterial(slot)))end
     local relevant=false;for index,material in ipairs(mats)do if owned[model:GetMaterial(index-1)]or node==view.weatherFire then relevant=true end end
     if relevant or model.model.name==Buffers.ModelKey then rows[#rows+1]={path=path,model=model.model.name,materials=mats}end
    end end
    for _,child in ipairs(node.children)do visit(child,path==''and child.name or path..'/'..child.name)end
   end
   if view.nearLoaded then visit(view.root,'')end
   local far={};if view.batchPart then for _,mat in ipairs(view.batchPart.materials)do far[#far+1]=descriptor(mat)end end
   local fire
   if view.weatherFire then
    local node=view.weatherFire;local names={};while node and node~=view.root do table.insert(names,1,node.name);node=node.parent end
    fire={path=table.concat(names,'/'),enabled=view.weatherFire.enabled}
   end
   targets[tostring(id)]={near=rows,far=far,fire=fire}
  end
  local terrain={}
  local function material(m)if m and m.path then terrain[m.path]=descriptor(m)end end
  local e=s.environment
  for _,m in pairs(e.terrainMaterials or{})do material(m)end
  material(e.tuftMaterial);if e.stoneRoads then material(e.stoneRoads.material)end
  for _,m in ipairs(e.riverMaterials or{})do material(m)end
  local sun=s.sun;local zone=s.zone
  return{materials=targets,terrainMaterials=terrain,rain={nodeKey=scene.key,graph=SDK.ExportGraph({scene}),parameters=s.atmosphere and s.atmosphere.rainMaterial and s.atmosphere.rainMaterial.parameters or{}},
   lighting={colorContract='original public Color properties, not precomputed shader-linear uniforms',sunDirection=xyz(sun.node.direction),sunColor=rgb(sun.color),sunBrightness=sun.brightness,
    ambient=rgb(zone.ambientColor),fog=rgb(zone.fogColor),fogEnabled=zone.depthFogEnable,fogStart=zone.depthFogStart,fogEnd=zone.depthFogEnd,
    hour=s.hour,daylight=s.daylight,lampLevel=Atmosphere.LampLevel(s),selectedLamps=s.buildingAtmosphere and#s.buildingAtmosphere.selected or 0},
   pipeline={renderer=s.rendererSettings,tonemapMode=zone.tonemapMode,bloomWeight=zone.bloomWeight,bloomThreshold=zone.bloomThreshold,fxaa=zone.fxaaEnabled,
    envSpecTexture=zone.envSpecTexture,envSpecIntensity=zone.envTextureSpecIntensity,envDiffIntensity=zone.envTextureDiffIntensity,envCubeAngle=zone.envCubeAngle,zoneOriginalPreset=data.preset.zone,sunOriginalPreset=data.preset.sun,sunShadowBias=sun.shadowBias,originalPreset=data.preset.extraction}}
 end)end)
end
function M.State()return s end
return M
