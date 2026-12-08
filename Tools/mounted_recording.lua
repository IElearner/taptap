-- SPDX-License-Identifier: AGPL-3.0-only
-- Original mounted/led animation decisions; no simulation or alternate gait clock.
local M={};local contacts;local SDK;local scene;local mounts,followers,seen={},{},{}
local Skin=require('scheme1.SkinnedActors');local Animals=require('scheme1.AnimalModels')
local Mount=require('scheme1.MountMotion');local Lead=require('scheme1.LeadingMotion')
local A=require('scheme1.Assets')
local function scope(fn)
 return SDK.WithSDK(function()
  local create=SDK.SDKNode.CreateComponent
  SDK.SDKNode.CreateComponent=function(node,kind)
   local part=create(node,kind)
   if kind=='AnimationController'then
    part.layers={}
    function part:PlayExclusive(file,layer,loop,fade)
     self.layers[layer]={file=file,layer=layer,loop=loop,fade=fade,time=0};return true
    end
    function part:SetSpeed(file,speed)assert(speed==0,'Original animal gait must use its distance clock');self.speed=speed end
    function part:SetTime(file,time)
     for _,row in pairs(self.layers)do if row.file==file then row.time=time;return end end
     error('Animal gait time without original PlayExclusive: '..file)
    end
    function part:StopAll(fade)assert(fade==0);self.layers={}end
   end
   return part
  end
  local result={pcall(fn)};SDK.SDKNode.CreateComponent=create
  if not result[1]then error(result[2],0)end;return table.unpack(result,2)
 end)
end
local function graph(root)
 local rows=SDK.ExportGraph({root})
 local function visit(node)
  local controller=node:GetComponent('AnimationController')
  if controller then
   local layers={};for _,row in pairs(controller.layers)do layers[#layers+1]=row end
   table.sort(layers,function(a,b)return a.layer<b.layer end)
   rows[node.key].animations=layers
   rows[node.key].animated=true -- empty layers means original StopAll/bind pose
  end
  for _,child in ipairs(node.children)do visit(child)end
 end
 visit(root);return rows
end
function M.Configure(sdk)SDK=assert(sdk);M.Reset()end
function M.Reset()
 if scene then scene:RemoveAllChildren()end
 scene=SDK.CreateNode('MountedSource');mounts={};followers={};seen={}
end
function M.Contacts(recorder)contacts=recorder end
function M.BeginFrame()seen={}end
-- Call before original person animation/attachment selection, just as Scene.renderActors.
function M.AttachPose(id,p)
 local kind=p.carry=='wtPig'and'pig'or p.carry=='wtHorse'and'horse'
 p.livestockKind=kind
 if kind then p.carry=nil;p.leading=true end
 return p
end
-- close/inView must be the actual ready near/far selection, not a newly invented threshold.
-- The parent rider root remains separate: place the body at riderRootOffsetNative under
-- the actor root, with horse graph attached as its sibling under that same root.
function M.UpdateActor(id,definition,p,close,inView)
 seen[id]=true;inView=inView~=false;close=close~=false
 local mounted=Skin.Mounted(definition)
 -- Retain all original hide/release work when a prior mount/follower exists.
 -- This branch has no original node, controller or resource operation.
 if not mounted and not mounts[id]and not p.livestockKind and not followers[id]then return nil end
 return scope(function()
  local view=mounts[id]
  if view and view.definition~=definition then view.root:Remove();mounts[id]=nil;view=nil end
  if mounted and close and inView then
   if not view then
    local root=scene:CreateChild('Mount-'..id)
    local data=Animals.Mount(definition)
    if data then view={root=root,horse=Mount.Create(scene,root,data),definition=definition}
    else
     local d=require('data.Scheme1Characters').animals.horse;local node=A.Prefab(scene,d.prefab,root,'Horse')
     view={root=root,horse={node=node,legs={}},definition=definition}
     for _,name in ipairs({'LegFrontL','LegFrontR','LegHindL','LegHindR'})do view.horse.legs[#view.horse.legs+1]=assert(node:GetChild(name,true))end
    end
    mounts[id]=view
   end
   A.SetCompositeEnabled(view.root,p.visible~=false)
   if p.visible~=false then
    if view.horse.controller then Mount.Update(view.horse,p)
    else
     local stride=p.mode=='walk'and math.sin((p.distance or p.time)*6.5)*23 or 0
     for i,leg in ipairs(view.horse.legs)do leg.rotation=Quaternion(((i==1 or i==4)and 1 or -1)*stride,Vector3.RIGHT)end
    end
   end
  elseif view then A.SetCompositeEnabled(view.root,false)end
  local kind=p.livestockKind;local follower=followers[id]
  if kind and inView then
   if not follower or follower.kind~=kind then
    if follower then follower.node:Remove()end
    local data=Animals.Led(kind)
    if data then follower=Lead.Create(scene,kind,data,id)
    else follower={node=A.Prefab(scene,require('data.Scheme1Characters').animals[kind].prefab,nil,'Livestock-'..id),kind=kind}end
    followers[id]=follower
   end
   if follower.d then local wasActive=follower.active;Lead.Update(follower,p,not close);if contacts then contacts.Apply(id,follower,p,close,inView,wasActive)end
   else
    A.SetCompositeEnabled(follower.node,p.visible)
    local heading=({S=0,E=90,N=180,W=270})[p.direction]or 0
    local rotation=Quaternion(0,heading,0)
    follower.node.position=A.V(p.position)+rotation*Vector3(0,0,-.95);follower.node.rotation=rotation
    for i,name in ipairs({'LegFrontL','LegFrontR','LegHindL','LegHindR'})do
     local leg=follower.node:GetChild(name,true)
     if leg then leg.rotation=Quaternion(p.mode=='walk'and math.sin(p.time*9+i%2*math.pi)*22 or 0,0,0)end
    end
   end
  elseif follower then if follower.d then Lead.Hide(follower)else A.SetCompositeEnabled(follower.node,false)end;if contacts then contacts.Release(id,'source-hidden-or-released')end end
  return mounted and definition.mount.riderRootOffsetNative or nil
 end)
end
function M.Frame()
 local frame={mounts={},followers={}}
 for id,view in pairs(mounts)do
  if not seen[id]then view.root:Remove();mounts[id]=nil
  else frame.mounts[tostring(id)]={nodeKey=view.root.key,graph=graph(view.root),riderRootOffsetNative=view.definition.mount.riderRootOffsetNative}end
 end
 for id,view in pairs(followers)do
  if not seen[id]then view.node:Remove();followers[id]=nil
  else frame.followers[tostring(id)]={nodeKey=view.node.key,graph=graph(view.node),kind=view.kind}end
 end
 return frame
end
function M.Views()return mounts,followers end
return M
