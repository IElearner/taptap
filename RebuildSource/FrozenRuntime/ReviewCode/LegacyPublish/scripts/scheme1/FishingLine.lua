-- The original rod folds its tackle against the shaft when parked or carried.
-- During a real shore job the line follows its animated eye and actual fish cell.
local A=require('scheme1.Assets')
local M={}
local prefix='fishing-line-v1/'
local original='tripo-props-models-v1/fishingrod/8ed199d1b184-lod1/fishingrod/fishingrod.mdl'
local eye={0,.0788,.8468}
-- Give the narrow scanned cork a four-centimetre cross section at the waterline.
local floatScale={8.5,2.5,2.5}
local function make(a,material)
 local line=A.Box(a.node,'FishingLine',{0,0,0},{1,1,1},A.Material({.19,.16,.12,1},true),false)
 local float=a.node:CreateChild('FishingFloat',LOCAL)
 local draw=float:CreateComponent('StaticModel')
 draw.model=assert(cache:GetResource('Model',prefix..'Float.mdl'))
 draw.material=material;draw.castShadows=false
 local parts={line=line,float=float,body=assert(cache:GetResource('Model',prefix..'Rod.mdl'))}
 a.fishingLine=parts
 return parts
end
function M.Hide(a)
 local f=a.fishingLine
 if not f then return end
 A.SetEnabled(f.line,false);A.SetEnabled(f.float,false)
 if f.draw and f.draw.node and f.draw.model==f.body then
  f.draw.model=f.original;f.draw.material=f.originalMaterial
 end
 f.draw=nil;f.rod=nil;f.original=nil;f.originalMaterial=nil
end
function M.Update(a,waterY)
 local pose=a.pose
 local plan=a.visible and pose and pose.mode=='work' and pose.outdoorWork and pose.outdoorPlan
 if not plan or plan.action~='fish' or not plan.sourceId or not plan.contact then M.Hide(a);return end
 local rod
 for _,item in ipairs(a.attachments or {}) do
  if item.prop=='fishingrod' and item.node.enabled then rod=item.node;break end
 end
 if not rod then M.Hide(a);return end
 local f=a.fishingLine
 if not f or f.rod~=rod then
  M.Hide(a)
  local draw=rod:GetComponent('StaticModel',true)
  if not draw or not draw.model or draw.model.name~=original then return end
  f=f or make(a,draw.material)
  f.rod=rod;f.draw=draw;f.original=draw.model;f.originalMaterial=draw.material
  draw.model=f.body;draw.material=f.originalMaterial
 end
 local start=rod:LocalToWorld(A.V(eye))
 local target=Vector3(plan.contact[1],waterY or plan.contact[2],plan.contact[3])
 local top=target+Vector3(0,.031,0)
 local span=top-start
 if span.length<.001 then M.Hide(a);return end
 f.line.worldPosition=(start+top)*.5
 f.line.worldRotation=Quaternion(Vector3(0,1,0),span.normalized)
 f.line.worldScale=Vector3(.012,span.length,.012)
 f.float.worldPosition=target
 f.float.worldRotation=Quaternion()
 f.float.worldScale=A.V(floatScale)
 A.SetEnabled(f.line,true);A.SetEnabled(f.float,true)
end
return M
