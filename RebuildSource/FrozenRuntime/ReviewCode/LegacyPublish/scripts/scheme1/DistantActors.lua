-- Animated low-detail people share static pose meshes. Only visible instance
-- transforms change; the town does not need a complete skin rig per resident.
local A=require('scheme1.Assets')
local Skinned=require('scheme1.SkinnedActors')
local Animals=require('scheme1.AnimalModels')
local Stations=require('scheme1.CastStations')
local Resources=require('scheme1.ViewResources')
local M={}
local ZERO=Vector3(0,0,0)
local ONE=Vector3(1,1,1)
local function quaternion(q)return Quaternion(q[4],q[1],q[2],q[3])end
local function group(s,key,model,materials,material)
 local g=s.actorLodGroups[key]
 if not g then
  local node=s.scene:CreateChild('Distant-'..key,LOCAL)
  g=node:CreateComponent('StaticModelGroup');g.model=assert(cache:GetResource('Model',model))
  if materials then
   for i,path in ipairs(materials)do g:SetMaterial(i-1,assert(cache:GetResource('Material',path)))end
  else g.material=assert(cache:GetResource('Material',material))end
  g.castShadows=true;g.enabled=false;s.actorLodGroups[key]=g
  s.actorLodUsage=s.actorLodUsage or{}
  s.actorLodUsage[g]={key=key,model=model,count=0,last=s.viewClock or 0}
 end
 return g
end
local function instance(s,node,key,model,materials,material,id)
 local g=group(s,key,model,materials,material)
 if not node then node=s.scene:CreateChild('DistantUnit-'..id,LOCAL)end
 local old=s.distantGroups[node]
 if old~=g then
  if old then
   old:RemoveInstanceNode(node)
   local usage=s.actorLodUsage[old];usage.count=usage.count-1;usage.last=s.viewClock or 0;old.enabled=usage.count>0
  end
  g:AddInstanceNode(node);s.distantGroups[node]=g
  local usage=s.actorLodUsage[g];usage.count=usage.count+1;usage.last=s.viewClock or 0;g.enabled=true
 end
 return node
end
local function remove(s,node)
 if not node then return end
 local g=s.distantGroups[node]
 if g then
  g:RemoveInstanceNode(node);s.distantGroups[node]=nil
  local usage=s.actorLodUsage[g];usage.count=usage.count-1;usage.last=s.viewClock or 0;g.enabled=usage.count>0
 end
 node:Remove()
end
local diningOwners={spoon='distantSpoonOwner',cup='distantCupOwner'}
local function diningSeat(s,id,setting,key)
 local parts=s.distantProps and s.distantProps[id]
 local held=parts and parts.dining
 key=setting and(key or 'spoon')
 local parked=setting and setting[key]
 if not held or held.setting==setting and held.seatKey==key and held.parked==parked then return end
 local old,oldKey,oldNode=held.setting,held.seatKey,held.parked
 if old and old[diningOwners[oldKey]]==id then
  old[diningOwners[oldKey]]=nil
  local visible=oldKey=='cup' and old.detailVisible~=false or oldKey=='spoon' and old.occupied
  if oldNode and oldNode.parent then A.SetCompositeEnabled(oldNode,visible or false)end
 end
 held.setting,held.seatKey,held.parked=setting,key,parked
 if setting then
  setting[diningOwners[key]]=id
  A.SetCompositeEnabled(parked,false)
 end
end
function M.Remove(s,id)
 if s.distantHeldForReady then s.distantHeldForReady[id]=nil end
 diningSeat(s,id,nil)
 remove(s,s.distantActors[id]);s.distantActors[id]=nil
 remove(s,s.distantHorses[id]);s.distantHorses[id]=nil
 for _,part in pairs((s.distantProps or{})[id]or{})do remove(s,part.node)end
 if s.distantProps then s.distantProps[id]=nil end
 if s.motionDistances then s.motionDistances[id]=nil end
 if s.distantPoses then s.distantPoses[id]=nil end
end
local function detach(s,node)
 if not node then return end
 local g=s.distantGroups[node]
 if not g then return end
 g:RemoveInstanceNode(node);s.distantGroups[node]=nil
 local usage=s.actorLodUsage[g];usage.count=usage.count-1;usage.last=s.viewClock or 0;g.enabled=usage.count>0
 A.SetTransform(node,nil,nil,ZERO)
end
function M.Hide(s,id)
 if s.distantMachinePoses then s.distantMachinePoses[id]=nil end
 if s.distantHeldForReady then s.distantHeldForReady[id]=nil end
 diningSeat(s,id,nil)
 detach(s,s.distantActors[id]);detach(s,s.distantHorses[id])
 for _,part in pairs((s.distantProps or{})[id]or{})do detach(s,part.node)end
end
function M.Trim(s)
 local removed=0
 for g,usage in pairs(s.actorLodUsage or{})do
  if usage.count==0 and (s.viewClock or 0)-usage.last>8 and removed<4 then
   s.actorLodGroups[usage.key]=nil;s.actorLodUsage[g]=nil
   local node=g.node;g.model=nil;node:Remove()
   cache:ReleaseResource('Model',usage.model,false);removed=removed+1
  end
 end
 return removed
end
function M.Distance(s,id,p,strideM)
 s.motionDistances=s.motionDistances or{}
 local old=s.motionDistances[id]
 if not old then old={distance=0};s.motionDistances[id]=old end
 if strideM and strideM>0 and not old.walkPhase then old.walkPhase=0 end
 if old.x and p.mode=='walk'then
  local dx,dy,dz=p.position[1]-old.x,p.position[2]-old.y,p.position[3]-old.z
  local distance=math.sqrt(dx*dx+dy*dy+dz*dz)
  if distance<3 then
   old.distance=old.distance+distance
   -- A change of stride affects just the new step. Preserve the foot in
   -- contact when crossing a landing, picking up cargo or changing LOD.
   if strideM and strideM>0 then old.walkPhase=(old.walkPhase+distance/strideM)%1 end
  end
 end
 old.x,old.y,old.z=p.position[1],p.position[2],p.position[3]
 -- Use the rendered arc length for both rig and overview. The indoor task
 -- counter advances in whole ticks and resets when a new route begins.
 p.distance=old.distance
 p.walkPhase=old.walkPhase
end
local function attachment(s,id,parts,used,key,name,bone,grip,size,orientation,d,sockets,pos,rot,visible,pose,authored,workModel)
 local at=sockets and sockets[bone]
 local prop=name and A.PropDefinition(name)
 if not at or not prop or not prop.model then return end
 local path=workModel or prop.model
 local item=parts[key]
 if item and (item.name~=name or item.path~=path) then remove(s,item.node);item=nil end
 if not item then
  item={name=name,path=path,node=instance(s,nil,'prop:'..path,path,prop.materials,prop.material,id)}
  parts[key]=item
 elseif not s.distantGroups[item.node]then
  instance(s,item.node,'prop:'..path,path,prop.materials,prop.material,id)
 end
 used[key]=true
 local scale=type(size)=='table'and A.V(size)or Vector3(size or 1,size or 1,size or 1)
 local config=(d.sockets or{})[bone]or{}
 local correction=quaternion(config.nativeCorrectionXYZW or{0,0,0,1})
 local localRotation=quaternion(at.rotationXYZW)*correction
 local turn=rot*localRotation
 if pose then turn=Skinned.CargoRotation(pose,rot,turn,orientation,authored)
 elseif orientation then turn=turn*orientation end
 local localGrip=A.V(grip or{0,0,0})
 local scaled=Vector3(localGrip.x*scale.x,localGrip.y*scale.y,localGrip.z*scale.z)
 local point=pos+rot*A.V(at.position)-turn*scaled
 A.SetTransform(item.node,point,turn,visible and scale or ZERO)
end
function M.Update(s,u,p,original)
 if not original or not original.lodModel then return false end
 original=Skinned.InteractionDefinition(original,p)
 local d=Animals.RiderLOD(original)
 local motion,frames=Skinned.LodPose(original,p,p.distance)
 if motion and s.viewResources then
  local ready=s.actorLodGroups[motion.model] or Resources.Request(s.viewResources,'Model',motion.model,0)
  if not ready then
   -- Select only a frame from the same authored clip; sockets always belong
   -- to the mesh actually displayed, including carry and tool grip poses.
   motion=Skinned.LodPose(original,p,p.distance,s.actorLodGroups)
   if not motion and frames and frames[1]then
    local first=frames[1]
    if Resources.Request(s.viewResources,'Model',first.model,-2)then motion=first end
   end
   if not motion then
    local previous=s.distantActors[u.id]
    if p.visible and previous and s.distantGroups[previous]then
     -- Keep the displayed body, sockets, props and seat ownership together
     -- until a frame of the new action is available.
     s.distantHeldForReady=s.distantHeldForReady or{}
     s.distantHeldForReady[u.id]=true
     return true
    end
    -- A bind mesh has no carry socket and can put a downloaded prop at the
    -- feet. Await a compatible baked frame instead of showing mismatched parts.
    local equipped=false;for _,held in pairs(p.toolsHeld or{})do if held then equipped=true;break end end
    if p.carry or p.nurseryCarry or equipped or p.mode=='dine' then M.Hide(s,u.id);return true end
    motion={model=d.lodModel,sockets=d.lodSockets}
   end
  end
  s.distantPoses=s.distantPoses or{};s.distantPoses[u.id]=motion
 end
 if s.distantHeldForReady then s.distantHeldForReady[u.id]=nil end
 local machine=require('scheme1.ProductionMachineMotion').Distant(original.productionBank,p,motion)
 if machine then s.distantMachinePoses=s.distantMachinePoses or{} end
 if s.distantMachinePoses then s.distantMachinePoses[u.id]=machine end
 local model=motion and motion.model or d.lodModel
 local item=instance(s,s.distantActors[u.id],model,model,d.lodMaterials,d.lodMaterial,u.id)
 s.distantActors[u.id]=item
 local pos=A.V(p.position)
 local rot=Quaternion(0,p.nativeYaw or({S=0,E=90,N=180,W=270})[p.direction]or 0,0)
 local visible=p.visible==true
 local scale=visible and ONE or ZERO
 if Skinned.Mounted(d)then
  local mount=Animals.Mount(d)or require('data.Scheme1Characters').animals.horse
  local horse=instance(s,s.distantHorses[u.id],mount.lodModel,mount.lodModel,mount.lodMaterials,mount.lodMaterial,u.id)
  s.distantHorses[u.id]=horse;A.SetTransform(horse,pos,rot,scale)
  pos=pos+rot*A.V(d.mount.riderRootOffsetNative)
 end
 A.SetTransform(item,pos,rot,scale)
 s.distantProps=s.distantProps or{}
 local parts=s.distantProps[u.id]or{};s.distantProps[u.id]=parts
 local sockets=motion and motion.sockets or d.lodSockets
 local used={}
 for i,spec in ipairs(d.equipment or{})do
  attachment(s,u.id,parts,used,'equipment'..i,spec.prop,'ToolSocket'..spec.side,spec.grip,spec.scale,nil,d,sockets,pos,rot,visible)
 end
 if p.carry or p.nurseryCarry then
  local name=p.nurseryCarry and'rootedSapling'or A.WareName(p.carry)
  local visual=(Stations.Data().cargoVisuals or{})[p.carry]
  local source=p.mode=='put'and p.transferSlot or p.cargoVisual
  if source and source.prop then name=source.prop elseif visual then name=visual.prop end
  local prop=A.PropDefinition(name)or{}
  local grip=visual and visual.grip
  if not grip and visual and visual.palmsInScaledMesh then
   grip={};for i=1,3 do grip[i]=(visual.palmsInScaledMesh.L[i]+visual.palmsInScaledMesh.R[i])*.5/visual.scale[i]end
  end
  local size=source and source.scale or visual and visual.scale or prop.stockScale or 1
  local orientation
  if source and source.handL and source.handR and source.origin then
   local q=Quaternion(table.unpack(source.rotation or{0,0,0}))
   local delta=q:Inverse()*((A.V(source.handL)+A.V(source.handR))*.5-A.V(source.origin))
   local st=type(size)=='table'and size or{size,size,size}
   grip={delta.x/st[1],delta.y/st[2],delta.z/st[3]}
   orientation=Quaternion(source.yawDeg or 0,Vector3.UP):Inverse()*q
  end
  grip=Skinned.CargoGrip(d.role,p,grip,visual)
  local authored=Skinned.CargoSpec(original,p)
  if authored then name,grip,size,orientation=authored.prop,authored.grip,authored.scale,nil end
  local bone=(d.sockets or{}).CargoSocket and'CargoSocket'or'SawSocket'
  attachment(s,u.id,parts,used,'cargo',name,bone,grip,size,orientation,d,sockets,pos,rot,visible,p,authored and authored.authored)
  if d.role=='utWoodcutter' and p.carry=='wtTrunk' then
   for i,tool in ipairs(p.tools or{})do
    if (tool.nativeProp or tool.prop)=='axe' and p.toolsHeld and p.toolsHeld[i] then
     attachment(s,u.id,parts,used,'tool'..i,'axe','ToolSocketR',tool.primaryGrip,tool.nativeScale or tool.scale,nil,d,sockets,pos,rot,visible)
    end
   end
  end
 else
  if p.farmParkedSheaf then
   local name='grainSheaf'
   local def=assert(A.PropDefinition(name));local sheaf=parts.cargo
   if sheaf and sheaf.name~=name then remove(s,sheaf.node);sheaf=nil end
   if not sheaf then sheaf={name=name};parts.cargo=sheaf end
   sheaf.node=instance(s,sheaf.node,'prop:'..def.model,def.model,def.materials,def.material,u.id)
   used.cargo=true;A.SetTransform(sheaf.node,A.V(p.farmParkedSheaf),Quaternion(),scale)
  end
  local field=p.fieldAction or(p.outdoorWork and p.outdoorPlan and p.outdoorPlan.action)
  local bareHands=p.mode=='work'and(field=='sow'or field=='plantVine'or field=='cultivate'and u.type~='utBuilder')
  for i,spec in ipairs(p.tools or{})do if p.toolsHeld and p.toolsHeld[i]and not bareHands then
   local name=spec.nativeProp or spec.prop
   local prop=A.PropDefinition(name)or{}
   local side=spec.hand or spec.side or'R'
   local bone=(d.sockets or{}).SawSocket and name=='tripoSaw'and'SawSocket'or'ToolSocket'..(side=='L'and'L'or'R')
   local workModel=require('scheme1.ProductionMotion').LodToolModel(original,p,motion,name,bone)
   if workModel and not s.actorLodGroups['prop:'..workModel]and not Resources.Request(s.viewResources,'Model',workModel,0)then workModel=nil end
   attachment(s,u.id,parts,used,'tool'..i,name,bone,bone=='SawSocket'and{0,0,0}or spec.primaryGrip or prop.grip,spec.nativeScale or spec.scale,nil,d,sockets,pos,rot,visible,nil,nil,workModel)
  end end
  local anyHeld=false
  for _,held in pairs(p.toolsHeld or{})do if held then anyHeld=true;break end end
  local rest=p.stationProfile and p.stationProfile.rest
  if rest and rest.prop and not anyHeld and(p.mode=='rest'or p.mode=='restStart')then
   local spec=Stations.Prop(rest.prop)or{}
   attachment(s,u.id,parts,used,'rest',rest.prop,'ToolSocketR',spec.grip,1,nil,d,sockets,pos,rot,visible)
  end
 end
 local utensil=motion and p.mode=='dine' and Skinned.DiningUtensil(original,p,motion)
 if utensil then
  if parts.dining and parts.dining.name~=utensil.prop then diningSeat(s,u.id,nil)end
  attachment(s,u.id,parts,used,'dining',utensil.prop,utensil.bone,utensil.grip,utensil.scale,nil,d,sockets,pos,rot,visible)
 end
 diningSeat(s,u.id,visible and used.dining and p.diningItem or nil,utensil and utensil.seatKey)
 for key,part in pairs(parts)do if not used[key]then detach(s,part.node)end end
 return true
end
return M
