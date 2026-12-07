-- Presentation of a meal already consumed by sim.Hunger. Never changes stock.
local M={}
local manifest
local resources={}
local pending={}
local states=setmetatable({},{__mode='k'})
function M.Data()
 if not manifest then
  local f=assert(cache:GetFile('dining-portions-v1/manifest.json'))
  manifest=cjson.decode(f:ReadString());f:Close()
 end
 return manifest
end
function M.Progress(serving,tick)
 if not serving then return 0 end
 local elapsed=serving.elapsedTicks
 if elapsed==nil then elapsed=math.max(0,(tick or serving.tick or 0)-(serving.tick or tick or 0))end
 local duration=serving.durationTicks or 116
 if duration<=0 then return 0 end
 return math.max(0,math.min(1,elapsed/duration))
end
function M.Stage(prop,serving,tick)
 local meal=M.Data().meals[prop]
 if not meal then return end
 local progress=M.Progress(serving,tick);local removed=0
 for _,portion in ipairs(meal.portions)do
  if progress+1e-9>=portion.removeAt then removed=removed+1 else break end
 end
 local stage=assert(meal.stages[removed+1],'missing served-food stage')
 assert(stage.removed==removed,'served-food stage order differs')
 return stage,removed,#meal.portions,progress
end
function M.Resources()
 local rows,seen={},{}
 local function add(kind,path)
  local key=kind..':'..path
  if not seen[key]then rows[#rows+1]={kind,path};seen[key]=true end
 end
 for _,meal in pairs(M.Data().meals)do
  for _,stage in ipairs(meal.stages)do
   add('Model',stage.model)
   for _,path in ipairs(stage.materials)do add('Material',path)end
  end
 end
 return rows
end
local function resource(kind,path)
 local key=kind..':'..path
 local ready=resources[key]or cache:GetExistingResource(kind,path)
 if ready then resources[key]=ready;return ready end
 -- A later inspection can recover an evicted model without blocking simulation.
 if not pending[key]then
  pending[key]=true
  cache:GetResourceAsync(kind,path,function(value)
   pending[key]=nil;if value then resources[key]=value end
  end)
 end
end
function M.Apply(node,prop,serving,tick)
 local stage,removed,total,progress=M.Stage(prop,serving,tick)
 if not stage then return end
 local old=states[node]
 if old and old.prop==prop and old.removed==removed then return true end
 local model=resource('Model',stage.model)
 if not model then return false end
 local materials={}
 for i,path in ipairs(stage.materials)do
  materials[i]=resource('Material',path);if not materials[i]then return false end
 end
 local drawable=node:GetComponent('StaticModel')or node:GetComponents('StaticModel',true)[1]
 assert(drawable,'served plate has no StaticModel')
 drawable.model=model
 for i,material in ipairs(materials)do assert(drawable:SetMaterial(i-1,material))end
 states[node]={prop=prop,removed=removed,total=total,progress=progress,model=stage.model}
 return true
end
function M.Status(node)return states[node]end
return M
