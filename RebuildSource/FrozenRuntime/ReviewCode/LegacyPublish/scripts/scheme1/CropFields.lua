local C=require('scheme1.CropGrowth');local W=require('scheme1.World');local A=require('scheme1.Assets')
local M={}
function M.Update(e,key,f)
 local stage,progress=C.Stage(f);if e.world.explored and not e.world.explored[key]then stage='bare'end
 local view=e.fields[key]
 if view and(view.kind~=f.kind or view.stageName~=stage)then
  for _,node in ipairs(view.crops or{view.crop})do e.removeInstance(node)end;e.removeInstance(view.soil);view=nil;e.fields[key]=nil
 end
 if not view then
  view={kind=f.kind,stageName=stage,crops={}};e.fields[key]=view
  if stage~='bare'then view.crop=e.instance('wheat_'..stage,f.x*W.cell,.014,f.y*W.cell,1,require('scheme1.FarmerMotion').CropYaw(f.x,f.y));view.crops[1]=view.crop end
 end
 if view.crop then
  local h=C.Data().stages[stage].near.heightM
  local sy=stage=='stubble'and 1 or C.Height(progress)/math.max(.01,h)
  A.SetTransform(view.crop,nil,nil,Vector3(1,sy,1));view.progress=progress
 end
 return view
end
return M
