-- SPDX-License-Identifier: AGPL-3.0-only
local nativeFloat32=rawget(_G,'__mk_float32');if type(nativeFloat32)~='function'then nativeFloat32=nil end
-- Run the original exchange-event presentation, including its exact route/ownership.
local M={};local SDK;local scene,bound;local views={}
local Visual=require('scheme1.MoneyHouseVisual')
local function f(n)return(string.unpack('<f',string.pack('<f',n)))end
if nativeFloat32 then f=nativeFloat32 end
local function copy(t)local v={};for k,x in pairs(t or{})do v[k]=x end;return v end
local function scope(fn)
 return SDK.WithSDK(function()
  local create=SDK.SDKNode.CreateComponent
  SDK.SDKNode.CreateComponent=function(node,kind)
   local part=create(node,kind)
   if kind=='AnimationController'then
    part.layers={}
    function part:PlayExclusive(file,layer,loop,fade)assert(fade==0,'MoneyHouse original does not crossfade');self.layers[layer]={file=file,layer=layer,loop=loop,fade=fade,time=0};return true end
    function part:SetSpeed(_,speed)assert(speed==0,'MoneyHouse source uses its event/route clock')end
    function part:SetTime(file,time)for _,layer in pairs(self.layers)do if layer.file==file then layer.time=f(math.max(0,math.min(SDK.Reference('Animation',file).length,time)));return true end end;error('Source cashier animation missing '..file)end
    function part:StopAll()self.layers={}end
   end
   return part
  end
  local r={pcall(fn)};SDK.SDKNode.CreateComponent=create;if not r[1]then error(r[2],0)end;return table.unpack(r,2)
 end)
end
function M.Configure(sdk,data)SDK=assert(sdk);if data then SDK.AddResources(data)end;M.Reset()end
function M.Reset()
 for _,view in pairs(views)do scope(function()Visual.Dispose(view.source)end)end
 if scene then scene:RemoveAllChildren();scene:Remove()end;scene=nil;bound=nil;views={}
end
function M.Update(state,rooms)
 return scope(function()
  if bound~=state.world then M.Reset();bound=state.world;scene=SDK.CreateNode('OriginalMoneyHouse')end
  local world=assert(state.native and state.native.authority,'Source exchange presentation requires its actual Native authority event list')
  local events=world.events;local live={}
  for id,room in pairs(rooms)do local b=world.buildings[id]
   if b and b.type=='htMoneyHouse'and b.state=='complete'then
    live[id]=true;local v=views[id]
    if not v and room.renderVisible~=false then
     -- Separate equal-position source container prevents Room.Frame duplicating
     -- this independently skinned clerk and the single physical tray payload.
     local container=SDK.CreateNode('MoneyHouse-'..id,scene);local projection=copy(room);projection.container=container
     v={container=container,room=projection,cargo={position=Vector3(),rotation=Quaternion()}}
     v.source=Visual.Create(scene,projection,b,events,state.time);views[id]=v
    end
    if v then
     v.container.worldPosition=room.container.worldPosition;v.container.worldRotation=room.container.worldRotation;v.container.worldScale=room.container.worldScale
     for _,key in ipairs({'building','definition','stocks','nearLoaded','renderVisible'})do v.room[key]=room[key]end
     Visual.Update(v.source,b,events,state.time,room.nearLoaded and room.renderVisible~=false)
     local actor=v.source.actor
     if actor then
      actor.model.skeleton={GetBone=function(_,name)
       assert(name=='CargoSocket','Unknown source cashier final socket '..name)
       return{GetFinalWorldTransform=function()local p,q=v.cargo.position,v.cargo.rotation;return{Translation=function()return p end,Rotation=function()return q end}end}
      end}
     end
    end
   end
  end
  for id,v in pairs(views)do if not live[id]then Visual.Dispose(v.source);v.container:Remove();views[id]=nil end end
  return M.Frame()
 end)
end
function M.Frame()
 local rows={}
 for id,v in pairs(views)do if v.source.group then
  local graph=SDK.ExportGraph({v.container});graph[v.container.key].parentKey=nil
  local function animations(node)
   local controller=node:GetComponent('AnimationController')
   if controller then local layers={};for _,layer in pairs(controller.layers)do layers[#layers+1]=layer end;table.sort(layers,function(a,b)return a.layer<b.layer end);graph[node.key].animations=layers;graph[node.key].animated=true end
   for _,child in ipairs(node.children)do animations(child)end
  end
  animations(v.container)
  rows[tostring(id)]={nodeKey=v.container.key,graph=graph,actorNodeKey=v.source.actor and v.source.actor.model.node.key,
   visible=v.source.visible~=false,held=v.source.held==true,phase=v.source.phase,physical=v.source.physical==true,sourceEvent=v.source.active and v.source.active.kind}
 end end
 return{houses=rows}
end
function M.AfterBones(frames)
 return scope(function()
  for key,frame in pairs(frames or{})do local v=views[tonumber(key)or key]
   if v and v.source.actor then local p,q=frame.position,frame.rotationXYZW;v.cargo.position=Vector3(p[1],p[2],p[3]);v.cargo.rotation=Quaternion(q[4],q[1],q[2],q[3]);Visual.Attach(v.source)end
  end
  return M.Frame()
 end)
end
function M.Views()return views end
return M
