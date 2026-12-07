-- Shared by the live town and the native model inspection scene.
local Q={}
local filteredTextures={}
local nearWorld
local Orbit=require('scheme1.Orbit')
local profiles={
 high={renderLongEdge=2560,mapDetailLimit=4,buildingEnter=160,buildingExit=128,
  actorLimit=16,actorEnter=36,actorExit=28,environmentEnter=20,environmentExit=16,grassFull=40,grassEnd=58},
 balanced={renderLongEdge=1920,mapDetailLimit=2,buildingEnter=200,buildingExit=160,
  actorLimit=12,actorEnter=44,actorExit=36,environmentEnter=26,environmentExit=22,grassFull=34,grassEnd=48},
 low={renderLongEdge=1152,mapDetailLimit=2,buildingEnter=240,buildingExit=190,
  actorLimit=12,actorEnter=40,actorExit=40,logicalPixels=true,environmentEnter=24,environmentExit=24,grassFull=29,grassEnd=43},
}
function Q.Profile(s)return profiles[(s.options or{}).quality or'high']or profiles.high end
function Q.RenderHeight(s)
 return s.sceneSurface and s.sceneSurface.detailHeight or graphics:GetHeight()
end
local function samplingHeight(s)
 if Q.Profile(s).logicalPixels then return graphics:GetHeight()/math.max(.5,graphics:GetDPR())end
 return Q.RenderHeight(s)
end
function Q.EnvironmentDistant(s,wasDistant)
 local p=Q.Profile(s)
 local threshold=wasDistant==false and p.environmentExit or p.environmentEnter
 return samplingHeight(s)/s.span<threshold
end
function Q.ActorPixels(s)return 1.6*samplingHeight(s)/s.span end
function Q.GrassFade(s)
 local p=Q.Profile(s)
 return math.max(0,math.min(1,(p.grassEnd-s.span)/(p.grassEnd-p.grassFull)))
end
local maps={
 {'scheme1/environment/cliff-v1/MeadowTurf-v2.png',0},
 {'scheme1/environment/cliff-v1/Limestone.png',0},
 {'scheme1/environment/alluvium-v1/MineralSoil.png',0},
 -- Stop before the independent grass varieties share a mip texel.
 {'scheme1/environment/MeadowVergeAtlas.png',5},
 {'scheme1/environment/kam-road/WeatheredSetts.png',0},
 -- Exterior swatches have four source texels of padding. Limit their mip
 -- chain to 1/8 size so filtering cannot bleed adjacent material colours.
 {'building-exteriors-v3/diffuse.png',4},
 {'building-exteriors-v3/normal.png',4},
}
function Q.FilteringState()return filteredTextures end
local function prepareFiltering()
 filteredTextures={}
 for _,entry in ipairs(maps)do
  local path,levels=entry[1],entry[2]
  local texture=cache:GetResource('Texture2D',path)
  if texture then
   -- Imported PNG textures can expose only level zero despite their sidecar.
   -- Upload the image into the same shared texture with explicit mip levels;
   -- every existing material retains its original texture and UV coordinates.
   if texture:GetLevels()==1 then
    local image=cache:GetResource('Image',path)
    if image then
     texture:SetNumLevels(levels)
     local ok=texture:SetData(image,true)
     if not ok then print('QUALITY_MIPS_UNAVAILABLE',path)end
     image=nil;cache:ReleaseResource('Image',path,false)
    else print('QUALITY_MIPS_UNAVAILABLE',path)end
   end
   texture:SetFilterMode(FILTER_ANISOTROPIC);texture:SetAnisotropy(8)
   filteredTextures[#filteredTextures+1]={path=path,levels=texture:GetLevels(),filter=texture:GetFilterMode()}
  end
 end
end
-- Fine roof tiles and timber joints become useful once a house occupies
-- enough render pixels. Keep this bounded so panning cannot load the town's
-- entire collection of interior furniture and work props.
function Q.NearBuildings(s)
 local result={}
 local profile=Q.Profile(s)
 local limit=s.options.mapDetailLimit or profile.mapDetailLimit
 if not s.native or s.cutaway and s.selectedId~=nil or limit<=0 then return result end
 limit=s.selectedId and math.max(0,limit-1)or limit
 local displayWidth,displayHeight=graphics:GetWidth(),graphics:GetHeight()
 local aspect=displayWidth/displayHeight
 local density=Q.RenderHeight(s)/s.span
 local candidates={};local retained={};local count=0
 local previous=s.mapDetailSelection or{}
 nearWorld=nearWorld or require('scheme1.World')
 local W=nearWorld
 for id,view in pairs(s.buildings)do
  local b=view.building;local bounds=view.definition.bounds
  if id~=s.selectedId and b.state=='complete'and bounds then
   local extent=math.max(bounds.max[1]-bounds.min[1],bounds.max[3]-bounds.min[3])*density
   local x,z=W.Center(b)
   if not view.cameraCenter then
    local lo,hi=bounds.min,bounds.max
    view.cameraCenter={(lo[1]+hi[1])*.5,(lo[2]+hi[2])*.5,(lo[3]+hi[3])*.5}
    view.cameraRadius=math.sqrt((hi[1]-lo[1])^2+(hi[2]-lo[2])^2+(hi[3]-lo[3])^2)*.5
   end
   local center=view.cameraCenter
   -- Keep incumbents through a substantial zoom band and until the entire
   -- building leaves the view. Tiny pans must not reshuffle the detail budget.
   if previous[id]and extent>=profile.buildingExit and Orbit.InView({x+center[1],center[2],z+center[3]},s.cameraFrame,s.span,aspect,view.cameraRadius+1.6)then
    retained[#retained+1]={id=id,distance=(x-s.focusX)^2+(z-s.focusZ)^2}
   elseif extent>=profile.buildingEnter and Orbit.InView({x,0,z},s.cameraFrame,s.span,aspect,0)then
    candidates[#candidates+1]={id=id,distance=(x-s.focusX)^2+(z-s.focusZ)^2}
   end
  end
 end
 local function closer(a,b)return a.distance<b.distance or a.distance==b.distance and a.id<b.id end
 table.sort(retained,closer)
 for i=1,math.min(limit,#retained)do result[retained[i].id]=true;count=count+1 end
 if not s.cameraMoving then
  table.sort(candidates,closer)
  for i=1,math.min(limit-count,#candidates)do result[candidates[i].id]=true end
 end
 s.mapDetailSelection=result
 return result
end
function Q.Create(scene)
 renderer.hdrRendering=true
 renderer.textureQuality=QUALITY_HIGH
 prepareFiltering()
 renderer.textureFilterMode=FILTER_ANISOTROPIC;renderer.textureAnisotropy=8
 -- One orthographic cascade is enough for the inspected district. Four PCF
 -- taps retain soft contact shadows without the desktop 16-tap cost.
 renderer.shadowMapSize=2048;renderer.shadowQuality=SHADOWQUALITY_PCF_24BIT
 renderer.shadowPCFSamples=4
 local group=scene:CreateChild('LightGroup',LOCAL)
 local preset=assert(cache:GetResource('XMLFile','LightGroup/Daytime.xml'))
 -- The bundled editor vignette is optional and is absent from standalone
 -- game runtimes. Keep the light/IBL preset, without that unused editor asset.
 local xml=XMLFile()
 local source=preset:ToString(' '):gsub('<attribute[^>]-Editor/Textures/Engine/Vignetting%.png[^>]-/>','')
 assert(xml:FromString(source));assert(group:LoadXML(xml:GetRoot()))
 local zone=assert(group:GetComponent('Zone',true))
 zone.boundingBox=BoundingBox(Vector3(-1500,-500,-1500),Vector3(1500,1500,1500))
 zone.ambientSource=AMBIENT_COLOR;zone.ambientColor=Color(.13,.16,.19)
 zone.envTextureSpecIntensity=.45
 -- Forward/mobile rendering has no deferred TAA. Use the supported edge
 -- antialiasing pass without adding temporal ghosting or changing the palette.
 zone.fxaaEnabled=true
 zone.bloomWeight=.035;zone.bloomThreshold=2.5
 zone.tonemapMode=TONEMAP_MODE_ACES
 zone.fogColor=Color(.36,.40,.30);zone.depthFogStart=500;zone.depthFogEnd=1000
 local sun=assert(group:GetComponent('Light',true))
 sun.node.direction=Vector3(.35,-1,-.45);sun.color=Color(1,.94,.82)
 sun.brightness=2.15;sun.castShadows=true
 sun.shadowBias=BiasParameters(.00015,.35)
 return zone,sun
end
return Q
