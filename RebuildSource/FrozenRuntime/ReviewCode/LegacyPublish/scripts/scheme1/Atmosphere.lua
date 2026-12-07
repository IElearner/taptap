-- Town atmosphere uses the existing light group and terrain drawables. Weather
-- time is a pure function of the same persistent game clock as day and night.
local D=require('data.AtmosphereV1')
local W=require('scheme1.World')
local M={}
local dir='environment-atmosphere-v1/'
local function clamp(x)return math.max(0,math.min(1,x))end
local function mix(a,b,t)return a+(b-a)*t end
local function smooth(t)t=clamp(t);return t*t*(3-2*t)end
local function rgb(a,b,t)return {mix(a[1],b[1],t),mix(a[2],b[2],t),mix(a[3],b[3],t)}end
local function engineColor(c)return Color(c[1],c[2],c[3])end
function M.Sample(seconds,hourOverride)
 local hour=(hourOverride or 9+seconds*24/D.daySeconds)%24
 local stage=seconds/D.weatherSeconds;local front=math.floor(stage)
 local current=assert(D.fronts[front%#D.fronts+1]);local nextFront=assert(D.fronts[(front+1)%#D.fronts+1])
 local phase=smooth((stage-front-.58)/.42)
 local cloud=mix(current[1],nextFront[1],phase);local rain=mix(current[2],nextFront[2],phase)
 local mist=mix(current[3],nextFront[3],phase)
 local k=2;local b=assert(D.palette[k])
 while k<#D.palette and hour>b[1]do k=k+1;b=assert(D.palette[k])end
 local a=assert(D.palette[k-1]);local f=smooth((hour-a[1])/(b[1]-a[1]))
 local ambient=rgb(a[2],b[2],f);local key=rgb(a[3],b[3],f);local haze=rgb(a[5],b[5],f)
 local daylight=smooth((math.sin((hour-6)*math.pi/12)+.14)/.67)
 local cloudAmbient={mix(.165,.28,daylight),mix(.195,.31,daylight),mix(.25,.325,daylight)}
 local cloudFog={mix(.24,.52,daylight),mix(.275,.585,daylight),mix(.34,.615,daylight)}
 local dark=1-daylight*(1-.40*cloud)*(1-.44*mist)*(1-.31*rain)
 return {hour=hour,cloud=cloud,rain=rain,mist=mist,darkness=dark,daylight=daylight,ambient=rgb(ambient,cloudAmbient,cloud),
  sun=rgb(key,{.86,.90,.96},cloud*.72),power=mix(a[4],b[4],f)*(1-cloud*.35),
  fog=rgb(haze,cloudFog,math.max(cloud,mist))}
end
-- An isotropic, continuous density field in world metres. A stand rebuild
-- consults one cell and its neighbours and never advances the simulation RNG.
local function field(x,z,period,seed)
 local u,v=x/period,z/period
 local ix,iz=math.floor(u),math.floor(v)
 local function corner(i,j)
  local n=math.sin(i*127.1+j*311.7+seed)*43758.5453
  return n-math.floor(n)
 end
 u,v=smooth(u-ix),smooth(v-iz)
 return mix(mix(corner(ix,iz),corner(ix+1,iz),u),mix(corner(ix,iz+1),corner(ix+1,iz+1),u),v)
end
function M.MeadowCount(e,x,y,rng,grade)
 local trees=e.treeWork and e.treeWork.buckets
 local terrain=e.world and e.world.terrain
 local neighbours,bank=0,0
 local function inspect(xx,yy)
  local key=xx..','..yy
  if trees and trees[key]then neighbours=neighbours+1 end
  local kind=terrain and terrain[key]
  if kind=='water' or kind=='sand'then bank=bank+1 end
 end
 inspect(x-1,y);inspect(x+1,y);inspect(x,y-1);inspect(x,y+1)
 local wx,wz=x*W.cell,y*W.cell
 local density=.69*field(wx,wz,18.2,83)+.31*field(wx,wz,8.7,174)
 density=clamp((density-.24)*2.1+math.min(neighbours,2)*.085)
 if trees and trees[x..','..y]then density=density*.46 end
 density=density*smooth((grade or 1)/.89)*(1-math.min(3,bank)*.16)
 return math.min(3,math.floor(density*2.84+rng()*.94))
end
---@return number, boolean
local function lampTarget(dark,lit)
 if dark>=.245 then lit=true elseif dark<=.17 then lit=false end
 return lit and smooth((dark-.17)/.68)or 0,lit
end
-- The window emitting surface costs the same at either distance. The existing
-- light manager can apply its point-light limit independently of this value.
function M.LampLevel(s)
 local state=s.atmosphere
 return state and state.lampLevel or 0
end
local function stepLamps(state,v,time,hourOverride)
 if not state.lampTime or time<state.lampTime or time-state.lampTime>30 then
  -- Recreate the short response preceding a loaded tick. No save fields or
  -- RNG are required, including when loading in the middle of a clearing front.
  local start=math.max(0,time-100);local first=M.Sample(start,hourOverride)
  state.lampLevel,state.lampsOn=lampTarget(first.darkness,false);state.lampTime=start
  while state.lampTime+2<time do
   local t=state.lampTime+2;local past=M.Sample(t,hourOverride);local target
   target,state.lampsOn=lampTarget(past.darkness,state.lampsOn)
   state.lampLevel=mix(state.lampLevel,target,1-math.exp(-2/5));state.lampTime=t
  end
 end
 local target;target,state.lampsOn=lampTarget(v.darkness,state.lampsOn)
 state.lampLevel=mix(state.lampLevel,target,1-math.exp(-(time-state.lampTime)/5));state.lampTime=time
end
local function prepareTexture(name,mips)
 local path=dir..name..'.png';local t=cache:GetResource('Texture2D',path)
 if t and t:GetLevels()==1 then
  local image=cache:GetResource('Image',path)
  if image then t:SetNumLevels(mips);t:SetData(image,true);cache:ReleaseResource('Image',path,false)end
 end
 if t then t:SetFilterMode(FILTER_ANISOTROPIC);t:SetAnisotropy(4)end
end
-- HeightView invokes this before its first drawChunk. The first upload, dirty
-- rebuild and loaded world all use the same absolute world-space projection.
function M.PrepareTerrain(e)
 prepareTexture('ValleyGrass',0);prepareTexture('ValleyVergeAtlas',5)
 e.turfUvScale=1/64
 local turf=assert(cache:GetResource('Material',dir..'ValleyTurf.xml')):Clone('ValleyMeadowTurf')
 turf:SetVertexShaderDefines('VERTEXCOLOR');turf:SetPixelShaderDefines('VERTEXCOLOR')
 e.terrainMaterials.turf=turf
 e.tuftMaterial=assert(cache:GetResource('Material',dir..'ValleyTufts.xml')):Clone('ValleyMeadowTufts')
 if e.relief then
  e.terrainMaterials.water=assert(cache:GetResource('Material',dir..'ValleyWater.xml')):Clone('ValleyDepthWater')
 end
end
function M.Create(s)
 return {world=s.world}
end
local function noise(i,offset)
 local v=math.sin(i*127.13+offset*19.27)*4375.16
 return v-math.floor(v)
end
local function prepareRain(s,state,count)
 local frame=s.cameraFrame;if not frame then return end
 local cx,cz=math.floor(s.focusX/4),math.floor(s.focusZ/4)
 if state.rainCount==count and state.cx==cx and state.cz==cz and state.heightRevision==s.world.heightRevision then return true end
 -- Rain is presentation work. Waiting for its material must not interrupt the
 -- town update, which also owns actor poses and the resource streaming pump.
 if not state.rainMaterial then
  local path=dir..'ValleyRain.xml'
  local resource
  if s.viewResources then
   resource=require('scheme1.ViewResources').Request(s.viewResources,'Material',path,-2)
  else resource=cache:GetResource('Material',path)end
  if not resource then return false end
  state.rainMaterial=resource:Clone()
 end
 if not state.rainDraw then
  local node=s.scene:CreateChild('Near-field valley rain',LOCAL)
  state.rainDraw=node:CreateComponent('CustomGeometry');state.rainDraw.castShadows=false
 end
 local g=state.rainDraw;g:Clear();g:SetNumGeometries(1);g:BeginGeometry(0,TRIANGLE_LIST)
 local columns=count==40 and 8 or count==24 and 6 or 4
 local rows=count//columns
 for i=0,count-1 do
  local gx,gz=cx+i%columns-columns//2,cz+i//columns-rows//2
  local key=gx*97+gz*167
  local x,z=(gx+noise(key,3))*4,(gz+noise(key,5))*4
  local base=W.Ground(s.world,x,z);local col=Color(noise(key,7),noise(key,9),noise(key,11),1)
  for _,p in ipairs({{-1,0},{1,0},{0,1}})do
   g:DefineVertex(Vector3(x,base+.07+5.5*p[2],z));g:DefineColor(col);g:DefineTexCoord(Vector2(p[1],p[2]))
  end
 end
 g:Commit();g.material=state.rainMaterial
 state.rainCount=count;state.cx=cx;state.cz=cz;state.heightRevision=s.world.heightRevision
 return true
end
function M.Update(s)
 local state=s.atmosphere;if not state or not s.zone or not s.sun then return end
 local time=s.time or 0
 if s.world.paused and state.lastTick==s.world.tick and state.world==s.world then time=state.seconds or time end
 state.world=s.world;state.lastTick=s.world.tick;state.seconds=time
 local v=M.Sample(time,s.lightHour);state.sample=v;stepLamps(state,v,time,s.lightHour)
 s.zone.ambientColor=engineColor(v.ambient);s.zone.fogColor=engineColor(v.fog)
 s.sun.color=engineColor(v.sun);s.sun.brightness=v.power
 -- Shift the fog start with the existing orthographic camera distance so the
 -- town around the focus remains clear at every zoom.
 local radius=s.cameraFrame and s.cameraFrame.radius or 48
 s.zone.depthFogEnable=true
 s.zone.depthFogStart=radius+mix(22,2,math.max(v.cloud,v.mist))
 s.zone.depthFogEnd=radius+mix(146,43,math.max(v.cloud*.78,v.mist))
 local daylight=v.daylight;local wet=v.rain
 -- The road and transparent grass cards use existing unlit shaders. Their
 -- palette follows the same exposure, with a lift at night for route reading.
 local light=Vector3(mix(.31,1.0,daylight),mix(.35,.99,daylight)*mix(.89,1.01,v.sun[2]),mix(.45,.92,daylight)*mix(.79,1.03,v.sun[3]))*(1-.12*v.cloud)
 local e=s.environment
 if e then
  if e.terrainMaterials and e.relief then
   local damp=math.floor(wet*32+.5)/32
   if state.damp~=damp then
    e.terrainMaterials.turf:SetShaderParameter('MatDiffColor',Variant(Color(1.01-.105*damp,1.01-.092*damp,1.01-.052*damp,1)))
    e.terrainMaterials.water:SetShaderParameter('MatDiffColor',Variant(Color(.97-.05*damp,1-.04*damp,.98+.02*damp,1)))
    if e.riverMeadowV2 then e.terrainMaterials.bank:SetShaderParameter('MatDiffColor',Variant(Color(1-.19*damp,1-.17*damp,1-.12*damp,1)))end
    state.damp=damp
   end
  end
  if e.tuftMaterial then e.tuftMaterial:SetShaderParameter('grass_light',Variant(light))end
  if e.waterV2 then
   local water=e.terrainMaterials.water
   water:SetShaderParameter('river_time',Variant(time))
   water:SetShaderParameter('water_light',Variant(light))
   water:SetShaderParameter('cloud_cover',Variant(v.cloud))
  end
  if e.riverMaterials and e.riverMaterials[2]then e.riverMaterials[2]:SetShaderParameter('meadow_light',Variant(light))end
  if e.stoneRoads and e.stoneRoads.material then e.stoneRoads.material:SetShaderParameter('road_light',Variant(light))end
 end
 local exterior=not(s.cutaway and s.selectedId)
 local q=(s.options or{}).quality or'high';local count=D.rainBudget[q]or D.rainBudget.high
 local nearWet=wet*smooth((65-s.span)/12)
 local visible=nearWet>.012 and exterior and s.cameraFrame
 if visible then
  visible=prepareRain(s,state,count)
  if visible then
   state.rainMaterial:SetShaderParameter('fall_phase',Variant((time*.96)%1))
   state.rainMaterial:SetShaderParameter('wetness',Variant(nearWet))
   state.rainMaterial:SetShaderParameter('rain_focus',Variant(Vector2(s.focusX,s.focusZ)))
   local r=s.cameraFrame.right;state.rainMaterial:SetShaderParameter('camera_right',Variant(Vector3(r[1],r[2],r[3])))
  end
 end
 if state.rainDraw then state.rainDraw.enabled=not not visible end
end
return M
