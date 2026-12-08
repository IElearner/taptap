-- SPDX-License-Identifier: AGPL-3.0-only
-- Project the original work-phase selection and authored workpiece transforms.
local W=require('scheme1.World')
local Flow=require('reborn.Workflow43')
local Phases=require('scheme1.WorkPhases')
local Motion=require('scheme1.ProductionMotion')
local A=require('scheme1.Assets')
local Catalog=require('reborn.Catalog')
local Library=require('scheme1.Library')
local Machine=require('scheme1.ProductionMachineMotion')
local Deposits=require('data.DepositsV1')
local QuarryClearance=require('Tools.quarry_collection_clearance')
local P={};local serial=0;local transforms;local machines={};local buildingMotion;local distantMachines
function P.Configure(data)transforms=data.nodeTransforms end
function P.BuildingMotion(callback)buildingMotion=callback end
function P.DistantMachines(poses)distantMachines=poses end
local function vector(value)return Vector3(value[1],value[2],value[3])end
local function machineView(view)
 local spec=view.definition.machineMotion
 local prefab=view.definition.prefab
 if view.motionPrefab==prefab then return end
 local source=assert(transforms and transforms[prefab],'Missing original prefab transforms '..prefab)
 if view.root and view.root.Remove then view.root:Remove()end
 view.motion={};view.motionPrefab=prefab;view.machineOverrides=nil;view.machineBucket=nil;view.root={enabled=true};view.doors=nil
 for _,name in ipairs(view.definition.dynamicNodes or{})do
  local row=source[name]
  if row then
   local q=row.rotationXYZW;local item={position=vector(row.position),rotation=Quaternion(q[4],q[1],q[2],q[3]),scale=vector(row.scale)}
   item.node={parent=true,enabled=true,position=item.position,rotation=item.rotation,scale=item.scale,SetEnabled=function(self,value)self.enabled=value;self.explicitEnabled=value end};view.motion[name]=item
  end
 end
 for _,name in ipairs(spec and spec.nodes or{})do assert(view.motion[name],'Missing original machine node '..name)end
end
local function node(view,part)
 local old=view.recordedParts[part];if old then return old end
 if part.original then return view.originalPiece end
 local definition=assert(A.PropDefinition(part.prop),'Missing original workpiece '..tostring(part.prop))
 local size=part.scale or 1;size=type(size)=='number'and{size,size,size}or size
 serial=serial+1
 old={key=tostring(view.building.id)..':'..serial,parent=true,enabled=false,prop=part.prop,
  parentNode=part.parentNode,position=vector(QuarryClearance.PieceOrigin(view.building,part)),rotation=Quaternion(table.unpack(part.rotation or{0,0,0})),scale=vector(size)}
 view.recordedParts[part]=old;view.phaseNodes[part]={node=old,prop=part.prop};return old
end
function P.Prepare(state)
 machines={}
 for id,b in pairs(state.world.buildings)do
  local view=state.buildings[id];view.definition=W.Definition(b);view.building=b
  local geology=b.boundDepositId and Deposits[b.type]
  if geology then view.definition=setmetatable({prefab=geology.buildingPrefab},{__index=view.definition})end
  if view.recipeIndex~=(b.recipeIndex or 1)then view.originalPiece=nil;view.recordedParts={};view.phaseNodes=nil;view.recipeIndex=b.recipeIndex or 1 end
  machineView(view);view.nearLoaded=true;view.renderVisible=true;view.renderDistant=false
  view.recordedParts=view.recordedParts or{};view.workpiece=nil;view.workpieceProp=nil
  for _,item in pairs(view.recordedParts)do item.enabled=false end
  local m=view.definition;local plan=m.castRecipe and m.castRecipe.phaseStates
  if plan and not view.phaseNodes then view.phaseNodes={}end
  if not view.originalPiece and not b.boundDepositId then
   local spec=m.workpiece or m.workpieceSlot
   if spec then
    local definition=(Library.equipment.workpieces or{})[b.type]or{};local selected=spec.prop or definition.prop
    local recipe=Catalog.Recipe(b)
    for _,ware in ipairs(Catalog.Keys(recipe and recipe.outputs or{}))do
     if definition.workingByOutput and definition.workingByOutput[ware]then local variant=definition.workingByOutput[ware];selected=type(variant)=='table'and variant.prop or variant;break end
    end
    if spec.nativeCentered then selected=spec.prop end
    if selected then
     local prop=assert(A.PropDefinition(selected));local scale=spec.scale or 1;local at=spec.position
     serial=serial+1
     view.originalPiece={key=id..':'..serial,parent=true,enabled=false,prop=selected,position=Vector3(at[1],at[2]-(prop.bounds and prop.bounds.min[2]or 0)*scale,at[3]),rotation=Quaternion(table.unpack(spec.rotation or{0,0,0})),scale=Vector3(scale,scale,scale)}
     if spec.nativeCentered then view.originalPiece.position=vector(at);view.originalPiece.scale=vector(spec.nativeScale)end
    end
   end
  end
  if view.originalPiece then view.originalPiece.enabled=false end
  if b.state=='complete'then
   local flow=Flow.Resolve(state.world,b)
   if state.world.nativeFlow and b.presentationWorkerId then
    local u=state.world.units[b.presentationWorkerId];flow.person=u;flow.present=u and u.alive and u.inBuildingId==b.id and not u.inDoorway
    flow.active=flow.present and flow.actor and flow.actor.mode=='work'and b.enabled~=false
    flow.rest=flow.present and flow.actor and flow.actor.mode=='rest'
   end
   if buildingMotion then buildingMotion(view,state.world,flow,state.time)end
   if plan then for _,part in ipairs(Phases.Parts(b,flow,plan,state.world)or{})do
    if not(b.type=='htSwine'and(part.prop=='pigFeed'or part.prop=='troughFeed'))and Phases.Visible(part,flow.actor,b.boundDepositId)then
     local item=node(view,part);if item then item.enabled=true
     if not view.workpiece then view.workpiece=item;view.workpieceProp=item.prop end
     end
    end
   end
   elseif view.originalPiece then
    local account=state.world.book and state.world.book.accounts['work:'..b.id]
    local spec=m.workpiece or m.workpieceSlot
    local ore=({htCoalMine=true,htIronMine=true,htGoldMine=true})[b.type]
    local source=ore and state.world.resources[b.sourceId]
    local natural=source and not source.removed and not source.depleted and(source.quantity or 0)>0
    local ready=spec.display=='work'and flow.active or ore and natural and flow.active
     or not ore and flow.actor and flow.actor.materialPlaced and(b.nativeBench or b.workflowInputsConsumed or account and next(account.stock)~=nil)
    view.originalPiece.enabled=not not ready;view.workpiece=view.originalPiece;view.workpieceProp=view.originalPiece.prop
   end
  end
 end
end
function P.Actor(actor,pose)
 actor.pose=pose;actor.visible=pose.visible~=false
 local previous=pose.inView;pose.inView=true
 Motion.UpdateWorkpiece(actor)
 local view=pose.buildingView
 if actor.visible and view and view.definition.machineMotion and(not machines[view]or pose.mode=='work')then machines[view]=actor end
 pose.inView=previous
end
function P.Frame(state)
 local result={}
 for _,actor in pairs(distantMachines or{})do local view=actor.pose and actor.pose.buildingView;if view and(not machines[view]or machines[view].pose.mode~='work')then machines[view]=actor end end
 for id,view in pairs(state.buildings)do
  if view.definition.machineMotion then
   local actor=machines[view];local p=actor and actor.pose;local previous=p and p.inView
   if p then p.inView=true end
   Machine.Apply(view,actor)
   if p then p.inView=previous end
  end
  local parts={};for _,item in pairs(view.recordedParts or{})do parts[#parts+1]=item end
  if view.originalPiece then parts[#parts+1]=view.originalPiece end
  for _,item in ipairs(parts)do if item.enabled then
   local p,q,s=item.position,item.rotation,item.scale
   result[item.key]={building=id,prop=item.prop,parentNode=item.parentNode,position={p.x,p.y,p.z},rotation={q.x,q.y,q.z,q.w},scale={s.x,s.y,s.z}}
  end end
 end
 return result
end
function P.Nodes(view)
 local result={}
 for name,item in pairs(view.motion or{})do local node=item.node;local p,q,s=node.position,node.rotation,node.scale
  result[name]={enabled=node.explicitEnabled,position={p.x,p.y,p.z},rotation={q.x,q.y,q.z,q.w},scale={s.x,s.y,s.z}}
 end
 return result
end
function P.Roofs(state,b)
 local view=state.buildings[b.id];local m=view.definition;local flow=Flow.Resolve(state.world,b)
 if state.world.nativeFlow and b.presentationWorkerId then
  local u=state.world.units[b.presentationWorkerId];flow.present=u and u.alive and u.inBuildingId==b.id and not u.inDoorway
  flow.rest=flow.present and flow.actor and flow.actor.mode=='rest'
 end
 local cutaway=state.cutaway and state.selectedId==b.id;local visible={}
 -- Exact visibility conditions from Buildings.Update, not a new cutaway design.
 for _,name in ipairs(m.roofNodes or{})do
  local millWindow=b.type=='htMill'and flow.rest and(name=='RoofGalleryRail'or name=='RoofMillWindow')
  local supports=m.castRecipe and m.castRecipe.rest and m.castRecipe.rest.supportNodes
  local support=false;local high=flow.actor and flow.actor.floorY and flow.actor.floorY>m.anchors.door[2]+.25
  if supports and flow.present and(flow.rest or high)then for _,supportName in ipairs(supports)do if supportName==name then support=true;break end end end
  visible[name]=not cutaway or millWindow or support or false
 end
 return visible
end
return P
