local Orbit=require('scheme1.Orbit')
local Q=require('scheme1.VisualQuality')
local M={}
local macroHouses={htArmorSmithy=true,htBakery=true,htBrewery=true,htIronSmithy=true,htMetallurgists=true,
 htMill=true,htSaltWell=true,htSaltWorks=true,htWeaponSmithy=true}

function M.Select(s,near)
 local result={}
 if not s.native or s.cutaway then return result end
 local macroOnly=Q.ActorPixels(s)<12
 if Q.ActorPixels(s)<4 then return result end
 local previous=s.productionOverviewSelection
 local bucket=math.floor(s.world.tick/4)
 if previous and previous.bucket==bucket and previous.x==s.focusX and previous.z==s.focusZ
  and previous.y==s.focusY and previous.yaw==s.yaw and previous.pitch==s.pitch and previous.span==s.span
  and previous.width==graphics:GetWidth() and previous.height==graphics:GetHeight() then return previous.ids end
 local candidates={}
 local aspect=graphics:GetWidth()/graphics:GetHeight()
 for id,view in pairs(s.buildings) do
  local b,m=view.building,view.definition
  if (not macroOnly or macroHouses[b.type]) and not near[id] and id~=s.selectedId and b.state=='complete' and m.castRecipe and m.castRecipe.phaseStates and
    (b.production or b.presentationWorkerId) then
   local p=view.container.position
   if Orbit.InView({p.x,p.y,p.z},s.cameraFrame,s.span,aspect,view.cameraRadius or 6) then
    local working=b.production and b.production.stage=='processing'
    candidates[#candidates+1]={id=id,working=not not working,d=(p.x-s.focusX)^2+(p.z-s.focusZ)^2}
   end
  end
 end
 table.sort(candidates,function(a,b)
  if a.working~=b.working then return a.working end
  return a.d<b.d or a.d==b.d and a.id<b.id
 end)
 local limit=s.options.quality=='low' and 2 or 4
 for i=1,math.min(limit,#candidates) do
  local id=candidates[i].id
  result[id]=true;s.buildings[id].overviewMacroOnly=macroOnly
 end
 s.productionOverviewSelection={bucket=bucket,x=s.focusX,y=s.focusY,z=s.focusZ,yaw=s.yaw,pitch=s.pitch,span=s.span,
  width=graphics:GetWidth(),height=graphics:GetHeight(),ids=result}
 return result
end
local A=require('scheme1.Assets')
local machinery
local variants=setmetatable({},{__mode='v'})
local function rig(house)
 if not machinery then
  local file=assert(cache:GetFile('production-feedback-v3/machinery.json'))
  machinery=cjson.decode(file:ReadString());file:Close()
 end
 return machinery[house]
end
-- Existing exterior buffers are shared. The offline triangle audit identified
-- at most three opaque runs once the real moving triangles are taken out.
function M.ApplyShell(view)
 local batch=view.batchPart
 if not batch then return end
 local ext=view.exterior
 local split=ext and ext.split
 local macro=view.overview and view.overview.macro
 local ranges=macro and macro.rig.ranges
 local draw=batch.draw
 if not ranges or #ranges==0 then
  local model=split and ext.shell or batch.source
  if draw.model~=model then
   draw.model=model
   for i,mat in ipairs(batch.materials) do assert(draw:SetMaterial(i-1,mat)) end
  end
  return
 end
 local source=batch.source
 local key=source.name..tostring(not not split)
 local model=variants[key]
 if not model then
  local opaque=source:GetGeometry(0,0)
  local stop=split and ext.shellIndices or opaque.indexCount
  local geos={}
  for _,r in ipairs(ranges) do
   local length=math.min(stop-r[1],r[2])
   if length>0 then
    local g=Geometry();assert(g:SetNumVertexBuffers(opaque.numVertexBuffers))
    for i=0,opaque.numVertexBuffers-1 do assert(g:SetVertexBuffer(i,opaque:GetVertexBuffer(i))) end
    g:SetIndexBuffer(opaque:GetIndexBuffer())
    assert(g:SetDrawRange(opaque.primitiveType,opaque.indexStart+r[1],length,opaque.vertexStart,opaque.vertexCount))
    geos[#geos+1]=g
   end
  end
  local n=#geos
  for i=1,source.numGeometries-1 do geos[#geos+1]=source:GetGeometry(i,0) end
  model=Model();model:SetBoundingBox(source.boundingBox);model:SetNumGeometries(#geos)
  for i,g in ipairs(geos) do
   assert(model:SetGeometry(i-1,0,g));assert(model:SetGeometryCenter(i-1,source:GetGeometryCenter(math.max(0,i-n))))
  end
  variants[key]=model
 end
 if draw.model~=model then
  draw.model=model
  local n=model.numGeometries-source.numGeometries+1
  for i=1,model.numGeometries do assert(draw:SetMaterial(i-1,batch.materials[math.max(1,i-n+1)])) end
 end
 view.batchFar=false
end
function M.Machinery(view,state)
 local o=view.overview
 local data=rig(view.building.type)
 if not data or not view.batchPart then return end
 local moving=state.active and (not view.definition.machine or state.actor and state.actor.machineOn)
 if not moving and not o.macro then return end
 if not o.macro then
  local nodes={}
  for name,part in pairs(data.pieces) do
   local node=o.detail:CreateChild(name,LOCAL);node.position=A.V(part.pivot)
   local draw=node:CreateComponent('StaticModel')
   draw.model=assert(cache:GetResource('Model',part.model))
   for i,path in ipairs(part.materials) do assert(draw:SetMaterial(i-1,assert(cache:GetResource('Material',path)))) end
   draw.castShadows=false;nodes[name]=node
  end
  o.macro={rig=data,nodes=nodes}
 end
 M.ApplyShell(view)
 local ticks=view.building.visualWorkTicks or 0
 for name,node in pairs(o.macro.nodes) do
  if name=='Embers' then A.SetEnabled(node,not not state.active)
  elseif moving then
   local motion=view.definition.motions[name]
   if motion then
    local clock=ticks*.1
    if motion.mode=='rotate' then node.rotation=Quaternion(clock*(motion.speed or 32),A.V(motion.axis))
    elseif motion.mode=='translate' then node.position=A.V(data.pieces[name].pivot)+A.V(motion.axis)*(math.sin(clock*2)*.30)
    elseif motion.mode=='scale' then
     local v=1-(.5+.5*math.sin(clock*5))*.22
     local axis=motion.axis;node.scale=Vector3(axis[1]~=0 and v or 1,axis[2]~=0 and v or 1,axis[3]~=0 and v or 1)
    end
   end
  end
 end
end
local catalog=require('reborn.Catalog')
-- Mouth centres were measured against the structure mesh, with a vertical
-- ray test against the remaining roof surfaces. Dimensions are in metres.
local flues={
 htIronSmithy={at={-2.905,6.32,-.10},size={.76,1.1,.76},output='wtIron'},
 htWeaponSmithy={at={-2.375,7.09,-1.205},size={.86,.79,.86}},
 htBakery={at={5.275,4.96,2.175},size={.51,.62,.51},output='wtBread'},
 htMetallurgists={at={1.08,8.43,1.58},size={.48,.98,.48},output='wtGold'},
}
function M.ClearFlue(view)
 if view.flue then view.flue:Remove();view.flue=nil;view.flueTick=nil end
end
function M.Flue(view,state,world,visible)
 local b=view.building
 local config=flues[b.type]
 if not config then return end
 if not visible or not state.active then M.ClearFlue(view);return end
 local recipe=catalog.Recipe(b)
 local outputs=recipe and recipe.outputs or {}
 local phase=b.kamWork
 local hot=config.output and outputs[config.output] or not config.output and (outputs.wtSword or outputs.wtPike)
 if b.type=='htBakery' and phase then hot=hot and phase.stageElapsedTicks>=phase.stageTicks*.55 end
 if b.type=='htWeaponSmithy' and phase then hot=hot and phase.action~='haWork1' and phase.action~='haWork5' end
 if not hot then M.ClearFlue(view);return end
 if not view.flue then
  local node=view.container:CreateChild('FlueDraft',LOCAL);node.position=A.V(config.at);node.scale=A.V(config.size)
  local draw=node:CreateComponent('StaticModel');draw.model=assert(cache:GetResource('Model','production-feedback-v3/FlueDraft.mdl'))
  draw.material=assert(cache:GetResource('Material','production-feedback-v3/FlueDraft.xml'));draw.castShadows=false
  view.flue=node
 end
 local interval=math.floor(world.tick/4)
 if view.flueTick~=interval then
  view.flue.rotation=Quaternion(0,32+12*math.sin(interval*.41+b.id),0)
  view.flueTick=interval
 end
end
return M
