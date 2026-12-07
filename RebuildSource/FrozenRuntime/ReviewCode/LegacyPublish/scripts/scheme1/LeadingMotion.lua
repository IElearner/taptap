-- Render one live cargo claim behind the worker along the route actually travelled.
local A=require('scheme1.Assets')
local M={}
local length=.95
local yaw={S=0,E=90,N=180,W=270}
function M.Create(scene,kind,definition,id)
 local node=scene:CreateChild('Livestock-'..id,LOCAL)
 return {root=node,node=node,kind=kind,d=definition,scene=scene,trail={},phase=0}
end
function M.Hide(f)
 A.SetCompositeEnabled(f.root,false)
 f.active=false
end
function M.Destroy(f)
 if f.root and f.root.parent then f.root:Remove()end
end
local function trailing(f,point,direction)
 local trail=f.trail
 if not f.active or not trail[1] or (point-trail[#trail]).length>1.6 then
  local forward=Quaternion(0,yaw[direction]or 0,0)*Vector3.FORWARD
  f.trail={point-forward*length,point};return f.trail[1],forward
 end
 if (point-trail[#trail]).length>.00001 then trail[#trail+1]=point end
 local left=length
 for i=#trail,2,-1 do
  local delta=trail[i]-trail[i-1];local dist=delta.length
  if dist>=left-.000001 then
   local normal=delta/dist
   local at=trail[i]-normal*left
   if i>2 then
    local tail={at}
    for ix=i,#trail do tail[#tail+1]=trail[ix]end
    f.trail=tail
   end
   return at,normal
  end
  left=left-dist
 end
 local forward=(trail[2]-trail[1]).normalized
 return trail[1]-forward*left,forward
end
function M.Update(f,pose,distant)
 if not pose.visible then M.Hide(f);return end
 local point=A.V(pose.position);local at,forward=trailing(f,point,pose.direction)
 local step=f.active and (f.root.worldPosition-at).length or 0
 if not f.active then A.SetCompositeEnabled(f.root,true)end
 f.active=true;f.root.position=at;f.root.rotation=Quaternion(Vector3.FORWARD,Vector3(forward.x,0,forward.z).normalized)
 if step<1.6 then f.phase=(f.phase+step/f.d.gaitDistanceM)%1 end
 if distant and not f.far then
  f.far=f.root:CreateChild('District animal',LOCAL);local model=f.far:CreateComponent('StaticModel')
  model.model=assert(cache:GetResource('Model',f.d.lodModel));model.material=assert(cache:GetResource('Material',f.d.lodMaterial))
 elseif not distant and not f.near then
  f.near=A.Prefab(f.scene,f.d.prefab,f.root,'Working animal');f.model=assert(f.near:GetComponent('AnimatedModel'))
  f.model.updateInvisible=true;f.model.animationLodBias=0;f.controller=f.near:CreateComponent('AnimationController')
 end
 if f.near then A.SetCompositeEnabled(f.near,not distant)end
 if f.far then A.SetCompositeEnabled(f.far,distant)end
 if distant or (step<.000001 and pose.mode~='walk') then
  if f.playing then f.controller:StopAll(0);f.playing=false end
 elseif f.controller then
  if not f.playing then assert(f.controller:PlayExclusive(f.d.gait,0,true,0));f.controller:SetSpeed(f.d.gait,0);f.playing=true end
  f.controller:SetTime(f.d.gait,f.phase)
 end
end
return M
