-- SPDX-License-Identifier: AGPL-3.0-only
-- Frozen CropEffects / ProductionEffects / WoodImpact run after Unity bones/tools.
-- All particles, capacities, contact tolerances and clocks belong to those modules.
local M={};local SDK;local scene,actorScene,crop,production,bound;local roots={};local woodActors={}
local Crop=require('scheme1.CropEffects');local Production=require('scheme1.ProductionEffects')
local Wood=require('scheme1.WoodImpact')
local function copy(t)local row={};for k,v in pairs(t or{})do row[k]=v end;return row end
local function vec(v)return Vector3(v[1],v[2],v[3])end
local function quat(q)return Quaternion(q[4],q[1],q[2],q[3])end
local function transform(node,frame)
 node.worldPosition=vec(frame.position);node.worldRotation=quat(frame.rotationXYZW);node.worldScale=vec(frame.scale)
end
local function bone(name,frame)
 if not frame then return end
 local p,q=vec(frame.position),quat(frame.rotationXYZW)
 return{name=name,GetFinalWorldTransform=function()return{Translation=function()return p end,Rotation=function()return q end}end}
end
function M.Configure(sdk,data)SDK=assert(sdk);if data then SDK.AddResources(data)end;M.Reset()end
function M.Reset()
 for _,a in pairs(woodActors)do Wood.Hide(a)end
 if scene then scene:RemoveAllChildren();scene:Remove()end
 if actorScene then actorScene:RemoveAllChildren();actorScene:Remove()end
 scene=nil;actorScene=nil;crop=nil;production=nil;bound=nil;roots={};woodActors={}
end
-- The room SDK owns the original hierarchy. Mirror only the source machine's
-- already evaluated local transforms into that hidden original hierarchy.
local function building(view)
 if not view then return end
 local room=view.roomView;if not room then return view end
 local result=copy(view);result.container=room.container;result.root=room.root;result.motion=room.motion
 for name,part in pairs(view.motion or{})do
  local target=room.motion and room.motion[name];local n=part.node
  if target and n then target.node.position=n.position;target.node.rotation=n.rotation;target.node.scale=n.scale;target.node.enabled=n.enabled~=false end
 end
 return result
end
function M.AfterBones(state,actors,finalFrames,waterY)
 return SDK.WithSDK(function()
  if bound~=state.world then
   M.Reset();bound=state.world;scene=SDK.CreateNode('OriginalCropAndProductionEffects');actorScene=SDK.CreateNode('EffectActorFrames',scene)
   crop=Crop.Create(scene);production=Production.Create(scene)
  end
  local s=copy(state);s.actors={};s.poses={};s.environment=copy(state.environment);s.environment.waterY=waterY
  s.lastDetailActors=state.lastDetailActors or(state.visualSelection and state.visualSelection.detailActors)or{}
  local live={}
  for key,final in pairs(finalFrames or{})do
   local id=tonumber(key)or key;local original=actors[id];local pose=state.poses and state.poses[id]
   if original and pose then
    local node=roots[id]or SDK.CreateNode('EffectActor-'..id,actorScene);roots[id]=node;live[id]=true;transform(node,assert(final.root))
    local a=copy(original);a.node=node;a.skinned=true;a.attachments={};a.visible=original.visible~=false and final.visible~=false
    -- Original Actors.CreateTown prepares the pool and Actors.Update runs the
    -- effect after SkinnedActors.Update. Retain its actor-local six-node pool;
    -- never attach it to the authoritative actor or duplicate its body model.
    local previous=woodActors[id];a.woodImpact=previous and previous.woodImpact
    woodActors[id]=a;Wood.Prepare(a)
    local p=copy(pose);p.buildingView=building(p.buildingView)
    if p.actorPixels==nil and state.visualSelection then p.actorPixels=state.visualSelection.actorPixels end
    s.poses[id]=p;s.actors[id]=a
    local bones=final.bones or{}
    a.model={skeleton={GetBone=function(_,name)return bone(name,bones[name])end}}
    for attachmentKey,frame in pairs(final.attachments or{})do
     local n=assert(original.objectAttachmentNodes and original.objectAttachmentNodes[attachmentKey],'Effect source attachment missing '..attachmentKey)
     transform(n,frame);n.enabled=frame.enabled~=false
     if frame.socket then
      a.attachments[#a.attachments+1]={key=attachmentKey,prop=frame.prop,node=n,bone={name=frame.socket}}
     else assert(not attachmentKey:match('^tool%d+$')and attachmentKey~='cargo','Effect attachment lost original bone '..attachmentKey)end
    end
    Wood.Update(a,p)
   end
  end
  for id,node in pairs(roots)do if not live[id]then
   local a=woodActors[id];if a then Wood.Hide(a)end
   if not actors[id]then node:Remove();roots[id]=nil;woodActors[id]=nil end
  end end
  Crop.Update(crop,s);Production.Update(production,s)
  local wood={active=0,pooled=0}
  for id,a in pairs(woodActors)do if a.woodImpact then
   wood.pooled=wood.pooled+#a.woodImpact.chips
   if a.woodImpact.active then wood.active=wood.active+#a.woodImpact.chips end
  end end
  return{nodeKey=scene.key,graph=SDK.ExportGraph({scene}),crop=crop.audit,production=production.audit,woodImpact=wood}
 end)
end
function M.States()return crop,production end
function M.WoodActors()return woodActors end
return M
