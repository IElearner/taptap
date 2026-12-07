-- Read-only presentation of production ownership. Near-detail resources are
-- retained by the view until it unloads, including when a worker is replaced.
local M={}
local A=require('scheme1.Assets')
local plans=setmetatable({},{__mode='k'})
local function plan(bank)
 if not bank or not(bank.materialPour or bank.ingredientMotion or bank.packageMotion)then return end
 local p=plans[bank]
 if p then return p end
 p={refs={},incoming={}};plans[bank]=p
 local function visit(t)
  if type(t)~='table'then return end
  if t.model then p.refs[t.model]='Model' end
  for _,path in ipairs(t.materials or{})do p.refs[path]='Material' end
  for _,child in pairs(t)do if type(child)=='table'then visit(child)end end
 end
 for _,channel in ipairs({'materialPour','ingredientMotion','packageMotion','workSurfaceModels'})do visit(bank[channel])end
 for _,kind in ipairs({'materialPour','ingredientMotion'})do
  local spec=bank[kind]
  for _,name in ipairs(spec and spec.clips or{})do p.incoming[name]=spec end
 end
 return p
end
function M.Warm(view,resources,bank)
 local p=plan(bank)
 if not p then return true end
 local ref=view.detailWarmRefs.productionObjects or{}
 view.detailWarmRefs.productionObjects=ref
 local loader=require('scheme1.ViewResources')
 local ready=true
 for path,kind in pairs(p.refs)do
  ref[path]=ref[path] or loader.Request(resources,kind,path,-1)
  if not ref[path]then ready=false end
 end
 if ready then view.productionObjectResources=ref end
 return ready
end
function M.Key(keys,u)
 local row=keys[1]
 for i=2,#keys do if keys[i].phase>u then break end;row=keys[i]end
 return row
end
function M.Parked(bank,name,u,prop)
 local row=bank and bank.boundaryTools and bank.boundaryTools[name]
 if row and row.prop==prop then
  if row.transfer=='handToTable' and u>=row.phase or row.transfer=='tableToHand' and u<row.phase then return row end
  return nil,true
 end
 row=bank and bank.workToolParking and bank.workToolParking[name]
 if row and row.prop==prop then return row end
end
local function assign(part,model,materials)
 part.model=model
 for i,mat in ipairs(materials)do part:SetMaterial(i-1,mat)end
end
local function apply(ref,node,row)
 if not(node and row and ref[row.model])then return end
 local part=node:GetComponent('StaticModel')
 if not part then return end
 if part.model~=ref[row.model]then
  local mats={}
  for i,path in ipairs(row.materials or{})do mats[i]=assert(ref[path])end
  assign(part,ref[row.model],mats)
 end
end
local function transform(node,row,base,scale)
 local origin=row.origin or base and base.origin
 local rotation=row.rotation or base and base.rotation
 local size=scale or row.scaleXYZ or base and base.scaleXYZ
 if origin then node.position=A.V(origin)end
 if rotation then node.rotation=Quaternion(table.unpack(rotation))end
 if size then node.scale=A.V(size)end
end
local function surface(view,ref,id,row,base,size)
 local nodes=view.productionObjectNodes or{};view.productionObjectNodes=nodes
 local node=nodes[id]
 if not node then
  node=view.detail:CreateChild(id,LOCAL);nodes[id]=node
  local part=node:CreateComponent('StaticModel');part.castShadows=true
 end
 apply(ref,node,row);transform(node,row,base,size);A.SetCompositeEnabled(node,true)
end
local function hide(view,id)
 local node=view.productionObjectNodes and view.productionObjectNodes[id]
 if node then A.SetCompositeEnabled(node,false)end
end
-- Static phase geometry uses the exact table already selected by WorkPhases.
-- Keep this geometry with the fixture, including when no actor is rendered.
function M.Phase(view,bank,phasePlan,parts,part,item)
 if not view.productionObjectResources then return end
 local p=plan(bank);if not p or bank.materialPour and not view.definition.castRecipe.outputs.wtBread then return end
 local row
 if parts==phasePlan.start then
  row=(bank.workSurfaceModels.start or{})[item.prop]
  if not row and bank.ingredientMotion and item.prop==bank.ingredientMotion.prop then
   row=bank.ingredientMotion.keys[#bank.ingredientMotion.keys]
   transform(item.node,row,bank.ingredientMotion)
  end
 end
 for label,models in pairs(bank.workSurfaceModels or{})do
  if parts==(phasePlan.phases or{})[label] or parts==phasePlan.finished and bank.packageMotion and label==bank.packageMotion.workPhase then
   row=models[item.prop] or row
  end
 end
 if row then
  apply(view.productionObjectResources,item.node,row)
  transform(item.node,row)
  -- Phase models were exported in house axes; a grain-sieve donor can face 180 degrees.
  if row.origin and not row.rotation then item.node.rotation=Quaternion(0,0,0)end
 end
end
function M.PhaseVisibility(view,bank,parts,visible)
 if not view.productionObjectResources then return end
 view.productionActivePieces=visible
 local pour=bank and bank.materialPour
 if pour and view.definition.castRecipe.outputs.wtBread and parts and next(visible)then
  surface(view,view.productionObjectResources,'SpentFlourCloth',pour.emptyWrapper)
 else hide(view,'SpentFlourCloth')end
end
local function active(view,prop)
 if view.originalPiece and view.originalPiece.prop==prop and view.productionActivePieces[view.originalPiece.node]then return view.originalPiece.node end
 for _,item in pairs(view.phaseNodes or{})do
  if item.prop==prop and view.productionActivePieces[item.node]then return item.node end
 end
end
local function backup(a,node)
 local old=a.objectMotionSaved
 if old and old.node==node then return end
 M.Restore(a)
 local part=node:GetComponent('StaticModel');local mats={}
 for i=0,part.model.numGeometries-1 do mats[#mats+1]=part:GetMaterial(i)end
 a.objectMotionSaved={node=node,part=part,model=part.model,mats=mats,pos=node.position,rot=node.rotation,size=node.scale}
end
function M.Restore(a)
 local saved=a.objectMotionSaved
 if saved and saved.node.parent then
  assign(saved.part,saved.model,saved.mats)
  if saved.spatial then saved.node.position=saved.pos;saved.node.rotation=saved.rot;saved.node.scale=saved.size end
 end
 a.objectMotionSaved=nil
 local view=a.objectMotionView
 if view then
  hide(view,'ReceivingFlour')
  if view.productionObjectResources and a.objectPourBank then
   M.PhaseVisibility(view,a.objectPourBank,true,view.productionActivePieces or{})
  end
 end
 a.objectMotionView=nil;a.objectPourBank=nil
end
local function growth(keys,u)
 local left=keys[1]
 for i=2,#keys do
  local right=keys[i]
  if u<=right.phase then
   local t=math.max(0,(u-left.phase)/(right.phase-left.phase));local v={}
   for j=1,3 do v[j]=left.scaleXYZ[j]+(right.scaleXYZ[j]-left.scaleXYZ[j])*t end
   return v
  end
  left=right
 end
 return left.scaleXYZ
end
function M.Update(a)
 local s=a.pose;local bank=a.definition and a.definition.productionBank
 local p=plan(bank);local view=s and s.buildingView
 local ref=view and view.productionObjectResources
 local clip=p and bank.clips[a.clip]
 local incoming=p and p.incoming[a.clip]
 local packing=bank and bank.packageMotion
 if not(a.visible and s and s.inView and view and view.nearLoaded and ref and view.productionActivePieces and clip and a.clipTime
  and(incoming or packing and packing.clip==a.clip))then M.Restore(a);return end
 if a.objectMotionView and a.objectMotionView~=view then M.Restore(a)end
 local u=math.max(0,math.min(1,a.clipTime/clip.duration))
 -- The simulation's carry flag changes at tick six, independently of drawable interpolation.
 local held=not not s.carry
 local node
 if held then
  for _,att in ipairs(a.attachments or{})do if att.key=='cargo'then node=att.node;break end end
 else
  node=active(view,incoming and incoming.prop or packing and packing.prop)
 end
 if a.objectMotionSaved and a.objectMotionSaved.node~=node then M.Restore(a)end
 if incoming==bank.materialPour and incoming then
  local pile=incoming.receivingMaterial
  if held then
   if node then backup(a,node)end
   a.objectMotionView=view
   local size=growth(pile.keys,u)
   if size[1]>.001 and not active(view,'mealSieve')then surface(view,ref,'ReceivingFlour',pile,nil,size)else hide(view,'ReceivingFlour')end
   if node then apply(ref,node,M.Key(incoming.keys,math.min(u,incoming.ownershipTick/incoming.durationTicks-.000001)))end
  else
   a.objectMotionView=view;a.objectPourBank=bank
   hide(view,'ReceivingFlour')
   surface(view,ref,'SpentFlourCloth',M.Key(incoming.keys,math.max(u,incoming.ownershipTick/incoming.durationTicks)))
  end
 elseif node then
  local spec=incoming or packing
  local keys=spec.keys or spec.models
  if held and not incoming then M.Restore(a);return end
  local phase=incoming and (held and math.min(u,.6) or math.max(u,.6)) or u
  backup(a,node);apply(ref,node,M.Key(keys,phase))
  if not held then a.objectMotionSaved.spatial=true;transform(node,spec)end
 end
end
return M
