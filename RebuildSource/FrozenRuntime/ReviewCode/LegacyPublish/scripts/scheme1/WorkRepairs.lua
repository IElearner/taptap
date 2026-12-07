-- Reviewed Blender work banks overlay two occupations; dining and original V4 remain separate.
local M={};local bank;local watering
function M.Definition(d)
 if not d or(d.role~='utStonecutter'and d.role~='utForester')or d.earlyWorkRepairs then return d end
 if not bank then local f=assert(cache:GetFile('tripo-cast-v1/early-work-blender-v1/actions.json'));bank=cjson.decode(f:ReadString());f:Close()end
 local entry=assert(bank.roles[d.role],'missing reviewed work bank '..d.role)
 assert(entry.model==d.model and entry.sourceSHA256==d.sourceSHA256,'work motion differs from original actor '..d.role)
 d.blenderActions=d.blenderActions or{}
 for name,motion in pairs(entry.clips)do
  local clip=d.clips[name]or{}
  for key,value in pairs(motion)do clip[key]=value end
  clip.stanceAdjustmentLocalNative=nil;clip.fullBody=true
  d.clips[name]=clip;d.blenderActions[name]=motion
 end
 if d.role=='utForester'then
  if not watering then local f=assert(cache:GetFile('crop-care-v1/watering/utForester/actions.json'));watering=cjson.decode(f:ReadString());f:Close()end
  assert(watering.model==d.model and watering.sourceSHA256==d.sourceSHA256,'watering source differs')
  for name,motion in pairs(watering.clips)do
   local clip=d.clips[name]or{};for k,v in pairs(motion)do clip[k]=v end;clip.fullBody=true;clip.stanceAdjustmentLocalNative=nil;d.clips[name]=clip;d.blenderActions[name]=motion
  end
 end
 d.earlyWorkRepairs=true;return d
end
return M
