local A=require('scheme1.Assets')
local M={}
function M.Create(scene,parent,definition)
 local node=A.Prefab(scene,definition.prefab,parent,'Horse')
 local model=assert(node:GetComponent('AnimatedModel'))
 model.castShadows=true;model.updateInvisible=true;model.animationLodBias=0
 return {node=node,model=model,controller=node:CreateComponent('AnimationController'),definition=definition,phase=0}
end
function M.Update(horse,pose)
 local point=A.V(pose.position)
 local delta=horse.previous and (point-horse.previous).length or 0
 horse.previous=point
 if pose.mode~='walk' and pose.mode~='patrol' then
  if horse.playing then horse.controller:StopAll(0);horse.playing=false;horse.phase=0 end
  return
 end
 local file=horse.definition.gait
 if not horse.playing then
  assert(horse.controller:PlayExclusive(file,0,true,0));horse.controller:SetSpeed(file,0);horse.playing=true
 end
 if delta<1.6 then horse.phase=(horse.phase+delta/horse.definition.gaitDistanceM)%1 end
 horse.controller:SetTime(file,horse.phase)
end
function M.Destroy(horse)
 if horse and horse.node and horse.node.parent then horse.node:Remove() end
end
return M
