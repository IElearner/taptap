-- One moving sun/moon and a capped set of local, shadow-free medieval lamps.
local A=require('scheme1.Assets')
local Library=require('scheme1.Library')
local BuildingAtmosphere=require('scheme1.AtmosphereBuildings')
local L={}
function L.BindView(s,view)
 if s.options and s.options.environmentAtmosphere==true then BuildingAtmosphere.Bind(s,view)end
end
local function blend(a,b,t)return a+(b-a)*t end
local function colour(a,b,t)return Color(blend(a[1],b[1],t),blend(a[2],b[2],t),blend(a[3],b[3],t))end
function L.Create(s,zone)
 for _,old in ipairs(s.lamps or{})do if old.node and old.node.parent then old.node:Remove()end end
 s.zone=zone;s.lamps={}
 for _,view in pairs(s.buildings)do
  for _,d in ipairs(view.definition.lights or{})do
   local n=view.container:CreateChild('WorkingLantern',LOCAL);n.position=A.V(d.position)
   local light=n:CreateComponent('Light');light.lightType=LIGHT_POINT;light.castShadows=false
   light.range=d.range or 3.5;light.color=Color(table.unpack(d.color));light.brightness=0
   local item={node=n,light=light,definition=d,view=view}
   local glow=not (s.options and s.options.environmentAtmosphere==true) and d.node and view.root:GetChild(d.node,true)
   local model=glow and glow:GetComponent('StaticModel')
   if model and model.material then item.glow=model.material:Clone();model.material=item.glow end
   s.lamps[#s.lamps+1]=item
  end
 end
 if s.options and s.options.environmentAtmosphere==true then BuildingAtmosphere.Create(s)end
end
function L.Update(s)
 local hour=s.lightHour or(9+s.time/1200*24)%24
 local altitude=math.sin((hour-6)/24*math.pi*2)
 local day=math.max(0,math.min(1,altitude*2.5))
 local dusk=math.max(0,1-math.abs(altitude)*5)
 s.hour=hour;s.daylight=day
 local angle=(hour-6)/12*math.pi
 s.sun.node.direction=Vector3(math.cos(angle)*.6,-math.max(.28,math.abs(altitude)),math.sin(angle)*-.55)
 if s.options and s.options.environmentAtmosphere==true then BuildingAtmosphere.Update(s);return end
 local dayAmbient=Library.version>=4 and{.16,.18,.17}or Library.version>=3 and{.22,.23,.21}or{.13,.16,.19}
 s.zone.ambientColor=colour({.035,.055,.095},dayAmbient,day)
 s.zone.fogColor=colour({.055,.075,.14},{.32,.41,.25},day)
 local sunColour=colour({.48,.61,1},{1,.94,.82},day)
 if altitude>-.05 then sunColour=colour({1,.48,.24},{1,.94,.82},1-dusk*.7)end
 s.sun.color=sunColour;s.sun.brightness=blend(.32,Library.version>=4 and 1.45 or 2.15,day)
 local roads=s.environment and s.environment.stoneRoads
 if roads and roads.material and roads.daylight~=day then
  roads.daylight=day
  roads.material:SetShaderParameter('road_light',Variant(Vector3(blend(.12,1.02,day),blend(.16,.99,day),blend(.23,.91,day))))
 end
 local far=graphics:GetHeight()/math.max(.5,graphics:GetDPR())/s.span<24
 local lamps={}
 for _,item in ipairs(s.lamps)do
  local d=item.definition;local actor=item.view.building.workflowActor
  if item.boundRoot~=item.view.root then
   item.boundRoot=item.view.root;item.glow=nil
   local node=d.node and item.view.root:GetChild(d.node,true)
   local model=node and node:GetComponent('StaticModel')
   if model and model.material then item.glow=model.material:Clone();model.material=item.glow end
  end
  local occupied=item.view.definition.diningOnly or actor and actor.mode~='hidden'and actor.mode~='offDuty'
  local daytimeLantern=not d.nightOnly and Library.version>=3 and d.when~='work'and occupied and item.view.nearLoaded
  local active=d.when=='work'and actor and actor.mode=='work'or d.when~='work'and(day<.7 or daytimeLantern)
  if d.interiorOnly and(not item.view.nearLoaded or not item.view.cutaway)then active=false end
  if d.nightOnly and day>=.7 or s.world.normalVersion and item.view.building.state~='complete' then active=false end
  local strength=d.when=='work'and 1 or math.max(daytimeLantern and .55 or 0,1-day/.7)
  if item.glow then
   local c=d.color;item.glow:SetShaderParameter('MatEmissiveColor',Variant(Vector3(c[1],c[2],c[3])*(active and strength*2.2 or 0)))
  end
  item.light.brightness=0
  if active and not far then
   local p=item.node.worldPosition;item.distance=(p.x-s.focusX)^2+(p.z-s.focusZ)^2
   if item.distance<100 then item.strength=strength;lamps[#lamps+1]=item end
  end
 end
 if Library.version>=4 then
  local night=math.max(0,1-day/.7)
  for _,view in pairs(s.buildings)do
   for _,setting in ipairs(view.dining or{})do
    local candle=setting.candle
    if candle then
     local config=candle.config;local occupied=false
     for _,seat in ipairs(candle.seats)do
      local diner=view.dining[seat];if diner and diner.occupied then occupied=true end
     end
     local level=occupied and not far and view.nearLoaded and night or 0
     local lit=level>0
     for _,slot in ipairs(candle.materials)do
      if candle.lit~=lit then assert(slot.model:SetMaterial(slot.slot,lit and slot.lit or slot.off))end
      if lit then slot.lit:SetShaderParameter('MatEmissiveColor',Variant(A.V(config.hot)*level))end
     end
     candle.lit=lit;candle.light.brightness=0
     if lit then
      local p=candle.lightNode.worldPosition
      local brightness=(config.nightBrightness or .68)*level
      candle.distance=(p.x-s.focusX)^2+(p.z-s.focusZ)^2
      candle.definition={intensity=1};candle.strength=brightness
      if candle.distance<100 then lamps[#lamps+1]=candle end
     end
    end
   end
  end
 end
 table.sort(lamps,function(a,b)return a.distance<b.distance end)
 local enabled,interiorCount=0,0
 for _,lamp in ipairs(lamps)do
  local interior=lamp.definition.interiorOnly
  if not interior or interiorCount<6 then
   lamp.light.brightness=(lamp.definition.intensity or 1)*lamp.strength
   enabled=enabled+1
   if interior then interiorCount=interiorCount+1 end
   if enabled>=8 then break end
  end
 end
end
return L
