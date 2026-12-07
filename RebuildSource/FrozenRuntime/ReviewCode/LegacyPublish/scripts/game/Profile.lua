local Store=require('game.Storage')
local M={};local profile
local defaults={quality='high',music=true,sound=true,autosave=true,compact=false,showObjectives=true}
function M.Get()
 if profile then return profile end
 local old=Store.Read('profile')
 if type(old)~='table'then old=nil end
 profile={version=1,settings={},medals={},tutorial=false}
 if old and old.version==1 then
  if type(old.medals)=='table'then profile.medals=old.medals end
  profile.tutorial=old.tutorial==true
 end
 for k,v in pairs(defaults)do
  local value=old and type(old.settings)=='table'and old.settings[k]
  if k=='quality'then profile.settings[k]=({high=true,balanced=true,low=true})[value]and value or v
  else profile.settings[k]=type(value)=='boolean'and value or v end
 end
 return profile
end
function M.Set(key,value)
 if defaults[key]==nil then return false end
 if key=='quality'and not({high=true,balanced=true,low=true})[value]then return false end
 if key~='quality'and type(value)~='boolean'then return false end
 M.Get().settings[key]=value;return Store.Write('profile',profile)
end
---@param mode string
---@param difficulty string
---@param missionVersion number|nil
---@return string
function M.MedalKey(mode,difficulty,missionVersion)
 local key=mode..':'..difficulty
 if missionVersion and missionVersion>=3 then return key..':v'..missionVersion end
 return key
end
function M.Record(world)
 local s=world.campaign;if not s or s.result~='victory'then return false end
 local p=M.Get();local key=M.MedalKey(s.mode,s.difficulty,s.missionProfileVersion)
 local old=p.medals[key]
 if not old or s.finishedTick<old.ticks then p.medals[key]={ticks=s.finishedTick,seed=world.seed,mode=s.mode,difficulty=s.difficulty,missionProfileVersion=s.missionProfileVersion}end
 if s.mode=='tutorial'then p.tutorial=true end
 return Store.Write('profile',p)
end
function M.ResetCache()profile=nil end
return M
