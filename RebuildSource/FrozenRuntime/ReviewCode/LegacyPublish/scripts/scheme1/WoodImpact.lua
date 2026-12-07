-- A small pooled wood-chip burst at the authored axe contact. No simulation events.
local M={}
local modelPath='tripo-cast-v1/woodcutter-chop-v2/woodchip.mdl'
local materialPath='tripo-cast-v1/woodcutter-chop-v2/woodchip.xml'
local resources={}
local lifetime=.24
local function revised(a)
 local clip=a.definition and a.definition.clips and a.definition.clips.fell_tree
 return a.role=='utWoodcutter'and clip and clip.file and clip.file:find('woodcutter-chop-v',1,true)
end
function M.Prepare(a)
 if not revised(a)or resources.requested then return end
 resources.requested=true
 cache:GetResourceAsync('Model',modelPath,function(value)resources.model=value end)
 cache:GetResourceAsync('Material',materialPath,function(value)resources.material=value end)
end
function M.Hide(a)
 local fx=a.woodImpact
 if not fx or not fx.active then return end
 for _,node in ipairs(fx.chips)do node:SetEnabled(false)end
 fx.active=false
end
local function create(a)
 local root=a.node:CreateChild('AxeWoodChips',LOCAL)
 local fx={root=root,chips={},active=false}
 for i=1,6 do
  local n=root:CreateChild('WoodChip'..i,LOCAL)
  local draw=n:CreateComponent('StaticModel')
  draw.model=resources.model;draw.material=resources.material;draw.castShadows=false
  n:SetEnabled(false);fx.chips[i]=n
 end
 a.woodImpact=fx;return fx
end
function M.Update(a,s)
 if not revised(a)or not a.visible or s.visible==false or not s.inView
  or(s.actorPixels or 0)<80 or a.clip~='fell_tree'or s.mode~='work'
  or not s.outdoorPlan or s.outdoorPlan.action~='chop'or not s.contact then M.Hide(a);return end
 M.Prepare(a)
 if not resources.model or not resources.material then M.Hide(a);return end
 local clip=a.definition.clips.fell_tree
 local age=(a.clipTime or 0)-(clip.contact or clip.duration*.65)
 if age<0 or age>=lifetime then M.Hide(a);return end
 local fx=a.woodImpact or create(a)
 local cycle=math.floor((s.workElapsed or s.time or 0)/clip.duration)
 local contact=Vector3(s.contact[1],s.contact[2],s.contact[3])
 for i,n in ipairs(fx.chips)do
  -- Reuse the same six fragments; vary their directions without touching the world RNG.
  local spread=math.sin(i*2.31+cycle*.73)
  local velocity=Vector3(spread*.8,.60+(i%3)*.19,-.70-(i%2)*.23)
  local shift=velocity*age+Vector3(0,-2.5*age*age,-.015)
  n.worldPosition=contact+a.node.worldRotation*shift
  n.worldRotation=a.node.worldRotation*Quaternion(i*37+age*490,i*61+age*270,i*23-age*360)
  local scale=(.70+(i%3)*.19)*math.min(1,(lifetime-age)/.045)
  n.scale=Vector3(scale,scale,scale)
  if not n.enabled then n:SetEnabled(true)end
 end
 fx.active=true
end
return M
