-- Cosmetic fragments emitted only after a measured tool contact in an approved clip.
local A=require('scheme1.Assets')
local M={}
local kinds={wood_chip=true,stone_chip=true,chaff=true,flour=true,dust=true,spark=true,splash=true}
local zero=Vector3(0,0,0)
function M.Create(scene)
 return {scene=scene,groups={},history={},audit={active=0,emitted=0}}
end
local function pool(f,kind)
 local existing=f.groups[kind]
 if existing then return existing end
 local group=f.scene:CreateChild('ProductionFragments-'..kind,LOCAL):CreateComponent('StaticModelGroup')
 group.model=assert(cache:GetResource('Model','production-feedback-v3/'..kind..'.mdl'))
 group.material=assert(cache:GetResource('Material','production-feedback-v3/Fragments.xml'));group.castShadows=false
 local items={}
 for i=1,8 do
  local node=f.scene:CreateChild('Fragment-'..kind..i,LOCAL)
  node.scale=zero;group:AddInstanceNode(node);items[i]={node=node}
 end
 f.groups[kind]=items
 return items
end
local function contact(s,a,p,e,previous)
 if not e.expectedActor or not e.tip then return end
 local expected=a.node:LocalToWorld(A.V(e.expectedActor))
 if e.requiresRipeFieldStation then
  local plan=p.outdoorWork and p.outdoorPlan
  local field=plan and plan.resourceOrigin
  local cell=require('scheme1.World').cell
  local planted=field and s.world.fields[math.floor(field[1]/cell+.5)..','..math.floor(field[3]/cell+.5)]
  if not(plan and plan.fieldStation and planted and planted.stage=='ripe' and p.contact)
   or (A.V(p.contact)-expected).length>.065 then return end
 end
 local at
 for _,tool in ipairs(a.attachments or {}) do
  if (tool.key:match('^tool%d+$') or tool.key=='cargo'and e.socket=='CargoSocket')
   and tool.bone.name==e.socket and tool.node.enabled then
   at=tool.node:LocalToWorld(A.V(e.tip));break
  end
 end
 if not at and e.anchor=='saltPinch' and e.socket=='ToolSocketL' then
  local grip=a.model.skeleton:GetBone(e.socket)
  if grip then at=grip:GetFinalWorldTransform():Translation() end
 end
 -- At a material handoff the one real cargo moves to the bench at tick six.
 -- The authored contact can fall just after that ownership edge on screen.
 local cargo=previous and previous.cargo
 if not at and e.releaseContact and e.socket=='CargoSocket'and p.mode=='placeMaterial'
  and cargo and p.transferSlot and cargo.prop==p.transferSlot.prop
  and (a.clipTime or 0)>=cargo.clock and (a.clipTime or 0)-cargo.clock<=.25 then at=expected end
 if not at then return end
 local tolerance=e.kind=='wood_chip' and .105 or .065
 if (at-expected).length>tolerance then return end
 if e.stationLocalPosition and p.buildingOrigin then
  local view=p.buildingView
  local target=view and view.container and view.container:LocalToWorld(A.V(e.stationLocalPosition))
   or A.V(p.buildingOrigin)+A.V(e.stationLocalPosition)
  if (at-target).length>tolerance then return end
 end
 -- The contact phase may fall between two display frames. Emit sparks at
 -- the measured strike point after validating the live tool, rather than
 -- carrying their origin upward with the rebounding hammer.
 if e.kind=='spark'then at=a.node:LocalToWorld(A.V(e.contactActor or e.expectedActor))end
 if e.anchor=='floatContact' then
  local plan=p.outdoorWork and p.outdoorPlan
  if not plan or plan.action~='fish' or not plan.sourceId or not plan.contact then return end
  at=Vector3(plan.contact[1],s.environment.waterY or plan.contact[2],plan.contact[3])
 elseif e.positionNodeLocal then
  local view=p.buildingView
  local item=view and view.motion[e.anchor]
  if not item then return end
  at=item.node:LocalToWorld(A.V(e.positionNodeLocal))
 elseif e.clip=='pump_bellows' then
  local view=p.buildingView
  local building=view and view.building
  local worker=building and building.workflowActor
  if not worker or worker.mode~='work' or not worker.machineOn or not building.workflowInputsConsumed then return end
  local bed
  if view.nearLoaded then
   -- This prefab's glowing firebed is static. Only the bellows are required
   -- to be in the animated motion table.
   bed=view.root:GetChild('Embers',true)
  else
   local macro=view.overview and view.overview.macro
   bed=macro and macro.nodes.Embers
  end
  if not bed or not bed.enabled then return end
  at=bed.worldPosition
 end
 return at
end
local function strand(f,index)
 if not f.threads then
  local group=f.scene:CreateChild('Linen pull',LOCAL):CreateComponent('StaticModelGroup')
  group.model=assert(cache:GetResource('Model','production-feedback-v3/Linen.mdl'))
  group.material=assert(cache:GetResource('Material','production-feedback-v3/Linen.xml'));group.castShadows=false
  f.threads={}
  for i=1,4 do
   local node=f.scene:CreateChild('Linen-'..i,LOCAL);node.scale=zero
   group:AddInstanceNode(node);f.threads[i]=node
  end
 end
 return f.threads[index]
end
local function pullThread(f,index,a,p,e,phase,previous)
 if not p.buildingOrigin or not e.holeBuilding or phase<e.phase or phase>e.releasePhase then return end
 local hole=A.V(p.buildingOrigin)+A.V(e.holeBuilding)
 local tip
 for _,item in ipairs(a.attachments or {}) do
  if item.key:match('^tool%d+$') and item.bone.name==e.socket and item.node.enabled then
   tip=item.node:LocalToWorld(A.V(e.tip));break
  end
 end
 if not tip or not previous or previous.file~=a.file then return end
 local delta=tip-hole
 local newlyPierced=previous.phase<=e.phase and phase-e.phase<=.03 and delta.length<=.025
 if not newlyPierced and previous.thread~=e then return end
 if delta.length>e.maxLengthM then return end
 if delta.length>.001 then
  A.SetTransform(strand(f,index),hole,Quaternion(Vector3.UP,delta.normalized),Vector3(1,delta.length,1))
 elseif f.threads then A.SetTransform(f.threads[index],nil,nil,zero)
 end
 return e
end
local function emit(f,s,id,a,p,e,previous)
 local pos=contact(s,a,p,e,previous)
 if not pos then return end
 local added=0
 for index,item in ipairs(pool(f,e.kind)) do
  if not item.born then
   local angle=index*2.39996+s.world.tick*.38
   item.born=f.clock;item.id=id;item.origin=pos
   item.velocity=Vector3(math.cos(angle)*.29,.37+.07*(index%3),math.sin(angle)*.29)
   item.life=.20+.025*(index%4);item.spin=angle*47
   added=added+1
   if added==3 then break end
  end
 end
 f.audit.emitted=f.audit.emitted+added
 if added>0 then f.audit.last={kind=e.kind,clip=a.clip,id=id,x=pos.x,y=pos.y,z=pos.z} end
end
function M.Update(f,s)
 if not f then return end
 local dt=s.time-(f.lastTime or s.time)
 f.lastTime=s.time
 f.clock=(f.clock or 0)+(not s.world.paused and math.max(0,dt) or 0)
 local candidates={}
 for id in pairs(s.lastDetailActors or {}) do
  local a,p=s.actors[id],s.poses and s.poses[id]
  local bank=a and a.definition and a.definition.productionBank
  local clip=bank and bank.clips[a.clip]
  if clip and clip.file==a.file and ((bank.effects and #bank.effects>0) or (bank.processContacts and #bank.processContacts>0)) and a.skinned and a.visible and p and p.visible and p.inView and
    (p.mode=='work' or p.mode=='placeMaterial')and a.mode==p.mode and (p.actorPixels or 0)>=32 then
   candidates[#candidates+1]={id=id,a=a,p=p,bank=bank,d=(p.position[1]-s.focusX)^2+(p.position[3]-s.focusZ)^2}
  end
 end
 table.sort(candidates,function(a,b)return a.d<b.d or a.d==b.d and a.id<b.id end)
 local eligible,threadSlots={},{}
 for i=1,math.min(#candidates,s.options.quality=='low' and 1 or 4) do
  local r=candidates[i];local a=r.a;local id=r.id
  eligible[id]=true
  local duration=r.bank.clips[a.clip].duration
  local phase=(a.clipTime or 0)/duration
  local previous=f.history[id]
  if previous and previous.file==a.file and not s.world.paused and s.time>previous.time and s.time-previous.time<.25 then
   local progress=(phase-previous.phase)%1
   for _,e in ipairs(r.bank.effects or {}) do
    if e.clip==a.clip and kinds[e.kind] and progress>0 and progress*duration<.25 then
     local delta=(e.phase-previous.phase)%1
     if delta>0 and delta<=progress and (progress-delta)*duration<=.12 then emit(f,s,id,a,r.p,e,previous) end
    end
   end
  end
  local thread
  for _,e in ipairs(r.bank.processContacts or {}) do
   if e.kind=='thread_pull' and e.clip==a.clip then
    thread=pullThread(f,i,a,r.p,e,phase,previous)
    if thread then threadSlots[i]=true;break end
   end
  end
  local cargo
  for _,item in ipairs(a.attachments or{})do
   if item.key=='cargo'and item.node.enabled then cargo={prop=item.prop,clock=a.clipTime};break end
  end
  if not cargo and previous and previous.file==a.file and previous.cargo
   and (a.clipTime or 0)>=previous.cargo.clock and (a.clipTime or 0)-previous.cargo.clock<=.25 then cargo=previous.cargo end
  f.history[id]={file=a.file,phase=phase,time=s.time,thread=thread,cargo=cargo}
 end
 for i,node in ipairs(f.threads or {}) do if not threadSlots[i] then A.SetTransform(node,nil,nil,zero) end end
 for id in pairs(f.history) do if not eligible[id] then f.history[id]=nil end end
 local count=0
 for _,items in pairs(f.groups) do
  for _,item in ipairs(items) do
   if item.born then
    local t=f.clock-item.born
    if t>=item.life or t<0 or not (s.lastDetailActors and s.lastDetailActors[item.id]) then
     A.SetTransform(item.node,nil,nil,zero);item.born=nil
    else
     local size=math.min(1,(item.life-t)*16)
     A.SetTransform(item.node,item.origin+item.velocity*t-Vector3(0,2.6*t*t,0),
      Quaternion(item.spin+t*310,Vector3.RIGHT),Vector3(size,size,size))
     count=count+1
    end
   end
  end
 end
 f.audit.active=count
end
return M
