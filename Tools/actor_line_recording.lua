-- SPDX-License-Identifier: AGPL-3.0-only
-- Run original Skinned.Attach after Unity supplies already attached world frames.
-- Bone/grip math has already run in TownAttachments; identity adapter frames carry
-- its final node transform into the original bow-string and FishingLine calls.
local M={};local SDK;local views={}
local A=require('scheme1.Assets');local Skin=require('scheme1.SkinnedActors')
local Stations=require('scheme1.CastStations')
local function vector(t)return Vector3(t[1],t[2],t[3])end
local function rotation(t)return Quaternion(t[4],t[1],t[2],t[3])end
local function bone()
 local b={position=Vector3(),rotation=Quaternion()}
 function b:GetFinalWorldTransform()
  local p,q=self.position,self.rotation
  return{Translation=function()return p end,Rotation=function()return q end}
 end
 return b
end
function M.Configure(sdk)SDK=assert(sdk);M.Reset()end
function M.Reset()for _,view in pairs(views)do require('scheme1.FishingLine').Hide(view);view.node:Remove()end;views={}end
function M.Frame(actors,finalFrames,waterY)
 return SDK.WithSDK(function()
  local result={extras={},attachments={}};local live={}
  for key,final in pairs(finalFrames or{})do
   local id=tonumber(key)or key;local actor=actors[id]
   if actor then
    live[id]=true;local a=views[id]
    if not a or a.definition~=actor.definition then
     if a then a.node:Remove()end
     local anchor=bone()
     a={node=SDK.CreateNode('ActorLines-'..id),definition=actor.definition,attachments={},proxies={},model={skeleton={GetBone=function(_,name)assert(name=='ToolSocketR');return anchor end}},anchor=anchor}
     views[id]=a
    end
    a.pose=actor.pose;a.mode=actor.mode;a.visible=actor.visible
    A.SetCompositeEnabled(a.node,a.visible~=false);a.attachments={};a.proxies={}
    local anchor=final.ToolSocketR
    if anchor then a.anchor.position=vector(anchor.position);a.anchor.rotation=rotation(anchor.rotationXYZW)end
    for attachmentKey,frame in pairs(final.attachments or{})do
     local node=assert(actor.objectAttachmentNodes and actor.objectAttachmentNodes[attachmentKey],'Final original attachment node missing '..attachmentKey)
     local p=assert(frame.prop)
     assert(p=='bow'or p=='fishingrod','Actor lines only consume bow or fishingrod')
     local b=bone();b.position=vector(frame.position);b.rotation=rotation(frame.rotationXYZW)
     a.attachments[#a.attachments+1]={key=attachmentKey,prop=p,node=node,bone=b,correction=Quaternion(),grip=Vector3(),scale=vector(frame.scale)}
     A.SetCompositeEnabled(node,frame.enabled~=false)
     a.proxies[attachmentKey]={node=node}
    end
    local d=a.definition
    for index,weapon in ipairs(d.equipment or{})do
     if a.proxies['weapon'..index]then
      assert(anchor,'Original bow draw requires actual final ToolSocketR')
-- BEGIN FROZEN bow setup
                if weapon.prop=='bow' and not a.bowString then
                    local n=a.proxies['weapon'..index].node
                    local mesh=assert(n:GetComponent('StaticModel',true))
                    local spec=A.PropDefinition('bow').equipmentBody
                    mesh.model=assert(cache:GetResource('Model',spec and spec.model or 'tripo-cast-v1/equipment/bow-body.mdl'))
                    for j,mat in ipairs(spec and spec.materials or Stations.Prop('bow').materials)do mesh:SetMaterial(j-1,assert(cache:GetResource('Material',mat)))end
                    local material=A.Material({.34,.27,.17,1})
                    a.bowString={anchor=a.model.skeleton:GetBone('ToolSocketR'),ends=spec and spec.stringEnds or {{-.576,.011,0},{.576,.011,0}}}
                    for j=1,2 do a.bowString[j]=A.Box(a.node,'BowString'..j,{0,0,0},{.005,.005,1},material,false) end
                end
-- END FROZEN bow setup
     end
    end
    Skin.Attach(a,waterY)
    result.extras[tostring(id)]={nodeKey=a.node.key,graph=SDK.ExportGraph({a.node})}
    local changes={}
    for _,item in ipairs(a.attachments)do
     changes[item.key]={nodeKey=item.node.key,graph=SDK.ExportGraph({item.node})}
    end
    result.attachments[tostring(id)]=changes
   end
  end
  for id,a in pairs(views)do if not live[id]then
   require('scheme1.FishingLine').Hide(a)
   local changes={};for _,item in ipairs(a.attachments)do if not item.node.removed then changes[item.key]={nodeKey=item.node.key,graph=SDK.ExportGraph({item.node})}end end
   result.attachments[tostring(id)]=changes;a.node:Remove();views[id]=nil
  end end
  return result
 end)
end
return M
