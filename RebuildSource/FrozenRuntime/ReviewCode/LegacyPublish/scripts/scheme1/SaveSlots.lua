-- A surface/layout selection must not hide the player's previous progress.
-- Keep old slots read-only, and never replace a corrupt current slot silently.
local Library=require('scheme1.Library')
local Save=require('reborn.Save')
local Slots={}
function Slots.Read(preferred)
 local target=preferred or Library.SaveName()
 local candidates={target}
 if not preferred and Library.version==5 then
  candidates[#candidates+1]='reborn-scheme1-3d-v4.json'
  candidates[#candidates+1]='reborn-scheme1-3d-v3.json'
 end
 local message
 for _,name in ipairs(candidates)do
  Save.filename=name
  local world,detail,reason=Save.Read()
  Save.filename=target;message=detail
  if world then return world,detail end
  if reason~='missing'then return nil,detail,reason end
 end
 return nil,message,'missing'
end
return Slots
