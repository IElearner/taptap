-- SPDX-License-Identifier: AGPL-3.0-only
-- Record the frozen static-pose renderer. Original code owns selection, sockets,
-- tool variants, resource queues, mount offsets and dining utensil ownership.
local M={};local SDK;local bound;local state;local seen={};local decisions={};local readyPaths;local callbacks={}
local D=require('scheme1.DistantActors');local Resources=require('scheme1.ViewResources');local Skin=require('scheme1.SkinnedActors')
local function up(fn,key)
 for i=1,100 do local name,value=debug.getupvalue(fn,i);if name==key then return value end;if not name then break end end
 error('Frozen DistantActors dependency changed: '..key)
end
function M.Dependencies(catalog)
 local refs,selected,definitions={},{},{}
 local function add(kind,path)if path then refs[kind..':'..path]={kind=kind,path=path}end end
 local A=require('scheme1.Assets');local Animals=require('scheme1.AnimalModels')
 local function prop(name)local d=A.PropDefinition(name);if d then add('Model',d.model);for _,path in ipairs(d.materials or{d.material})do add('Material',path)end end end
 for role in pairs(catalog.actors.mobile)do definitions['role:'..role]=assert(Skin.Definition(role),'Missing selected original mobile '..role)end
 for building,row in pairs(catalog.actors.byBuilding)do definitions['building:'..building]=assert(Skin.Definition(row.role,building),'Missing selected original occupation '..building)end
 for _,row in ipairs(catalog.interactions or{})do local base=assert(Skin.Definition(row.role,row.buildingKind));definitions['interaction:'..row.key]=assert(Skin.InteractionDefinition(base,row.selectionPose))end
 -- Call the original loader before reading its closed-over, verified manifests.
 local motionSet=up(Skin.LodPose,'motionSet');local gripPose=up(Skin.LodPose,'gripPose')
 for key,d in pairs(definitions)do
  Skin.LodPose(d,{mode='walk',time=0},0)
  local set,id=motionSet(d);local banks=up(Skin.LodPose,'overviewMotion');local wood=up(Skin.LodPose,'woodActions')
  local lod=Animals.RiderLOD(d);add('Model',lod.lodModel)
  for _,path in ipairs(lod.lodMaterials or{lod.lodMaterial})do add('Material',path)end
  local mount=Skin.Mounted(d)and(Animals.Mount(d)or require('data.Scheme1Characters').animals.horse)
  if mount then add('Model',mount.lodModel);for _,path in ipairs(mount.lodMaterials or{mount.lodMaterial})do add('Material',path)end end
  for _,item in ipairs(d.equipment or{})do prop(item.prop)end
  if set and banks[id]then
   for name in pairs(d.clips)do
    local entry=(d.blenderActions and d.blenderActions[name])or(d.role=='utWoodcutter'and wood and wood[name])or gripPose(id,name)or banks[id][name]
    if entry then
     assert(type(entry.frames)=='table'and type(entry.phases)=='table','Missing authored static frame table '..key..'/'..name)
     selected[key..'/'..name]={frames=#entry.frames,source=(d.blenderActions and d.blenderActions[name])and'authoredDefinition'or(d.role=='utWoodcutter'and wood and wood[name])and'woodActions'or gripPose(id,name)and'gripPose'or'overview'}
     for _,frame in ipairs(entry.frames)do add('Model',assert(frame.model,'Missing original static pose model '..key..'/'..name))end
    end
   end
  end
 end
 -- Tools/rest/cargo/utensils come from the same PropDefinition resolver used by D.Update.
 for name in pairs(catalog.props)do prop(name)end
 for name in pairs(catalog.stations.props or{})do prop(name)end
 local equipment=require('scheme1.Library').equipment
 local function props(value)if type(value)=='table'then for _,child in pairs(value)do props(child)end elseif type(value)=='string'then prop(value)end end
 props(equipment.states)
 for _,bank in pairs(catalog.production)do local spec=bank.toolModelMotion;if spec then prop(spec.prop);add('Model',spec.restoreModel);for _,key in ipairs(spec.keys or{})do add('Model',key.model)end end end
 for _,path in ipairs({'tripo-cast-v1/body-motion/windows.json','tripo-cast-v1/body-motion/overview.json','tripo-cast-v1/playtest-motion/poses.json','tripo-animals-v1/active.json'})do add('Manifest',path)end
 local rows={};for _,row in pairs(refs)do rows[#rows+1]=row end;table.sort(rows,function(a,b)return a.path<b.path end)
 return{references=rows,selected=selected}
end
function M.Configure(sdk,data,options)
 SDK=assert(sdk);if data then SDK.AddResources(data)end;M.Reset();readyPaths=options and options.readyResources
end
function M.ResourcesReady(paths)
 assert(readyPaths,'Configure readyResources={} to use the external readiness barrier')
 for _,key in ipairs(paths)do readyPaths[key]=true;local item=callbacks[key];if item then callbacks[key]=nil;if item.callback then item.callback(SDK.Reference(item.kind,item.path))end end end
end
function M.ResourceRequests()
 local rows={};for key,item in pairs(callbacks)do rows[#rows+1]={key=key,kind=item.kind,path=item.path}end
 table.sort(rows,function(a,b)return a.key<b.key end);return rows
end
function M.Reset()
 if state then for id in pairs(state.distantActors)do D.Remove(state,id)end;state.scene:Remove()end
 bound=nil;state=nil;seen={};decisions={};callbacks={}
end
local function scoped(fn,pumping)
 return SDK.WithSDK(function()
  local old,oldAsync=cache.GetNumBackgroundLoadResources,cache.GetResourceAsync
  local oldResource,oldFile=cache.GetResource,cache.GetFile;local loadedUnityMaterials={}
  cache.GetNumBackgroundLoadResources=function()local n=0;for _ in pairs(callbacks)do n=n+1 end;return n end
  if readyPaths and pumping then
   cache.GetResource=function(_,kind,path,...)
    if kind=='Material'then
     local key=kind..':'..path;local reference=SDK.Reference(kind,path)
     if not readyPaths[key]then callbacks[key]={kind=kind,path=path};return nil end
     loadedUnityMaterials[path]=true;return reference
    end
    return SDK.Reference(kind,path)
   end
   -- Unity material completion includes its texture dependencies. Return an
   -- empty source texture list only AFTER that actual completion, so the
   -- original Pump does not start duplicate bare-path texture requests.
   cache.GetFile=function(self,path)if loadedUnityMaterials[path]then return{ReadString=function()return'<material />'end,Close=function()end}end;return oldFile(self,path)end
  end
  if readyPaths then cache.GetResourceAsync=function(_,kind,path,callback)
   local key=kind..':'..path
   if readyPaths[key]then callback(SDK.Reference(kind,path))else callbacks[key]={kind=kind,path=path,callback=callback}end;return true
  end end
  local okay,result=pcall(fn);cache.GetNumBackgroundLoadResources,cache.GetResourceAsync=old,oldAsync;cache.GetResource,cache.GetFile=oldResource,oldFile;assert(okay,result);return result
 end)
end
local function carrierEntryModels()
 local definition=assert(Skin.Definition('utSerf'))
 local paths,seen={},{}
 -- ViewResources.BeginEntry warms every authored Serf walking frame before
 -- play, both hands-empty and with the common timber load.
 for _,carry in ipairs({false,'wtTimber'})do
  local _,frames=Skin.LodPose(definition,{mode='walk',carry=carry or nil},0)
  for _,frame in ipairs(assert(frames))do
   if not seen[frame.model]then paths[#paths+1]=frame.model;seen[frame.model]=true end
  end
 end
 return paths
end
function M.Begin(s)
 assert(SDK,'Configure original distant recorder first')
 if bound~=s.world then
  M.Reset();bound=s.world;state={scene=SDK.CreateNode('OriginalDistantActors'),actorLodGroups={},actorLodUsage={},distantGroups={},distantActors={},distantHorses={},distantProps={},distantPoses={},viewResources=Resources.New()}
  if readyPaths then state.carrierEntryModels=carrierEntryModels() end
 end
 s.distantProps=state.distantProps;s.distantGroups=state.distantGroups
 -- Scene.viewClock uses unscaled engine time, including while simulation is paused.
 state.viewClock=s.viewClock or s.time or 0;seen={};decisions={}
 -- The source pump starts at most two queued jobs. Offline SDK callbacks finish
 -- synchronously; readiness is claimed by the next original Request call.
 scoped(function()
  Resources.Pump(state.viewResources,s.cameraMoving==true)
  if state.carrierEntryModels then
   local settled=true
   for _,path in ipairs(state.carrierEntryModels)do
    if not Resources.Request(state.viewResources,'Model',path,-3)then settled=false end
   end
   if settled then state.carrierEntryModels=nil end
  end
 end,true)
end
function M.Actor(u,p,definition,wantsDistant)
 assert(state,'Begin original distant frame first');seen[u.id]=true
 local decision={handled=false,ready=false,heldForReady=false}
 if not wantsDistant or p.inView==false then
  -- Original Hide only releases existing nodes/groups/utensil ownership. It
  -- performs no resource load and needs none of the scoped SDK cache hooks.
  D.Hide(state,u.id);decisions[u.id]=decision;return decision
 end
 scoped(function()
  local projected={};for key,value in pairs(p)do projected[key]=value end
  -- Same livestock projection as Scene.Update: led animals remain the separate
  -- LeadingMotion renderer, never become a ware model attached to the person.
  if projected.carry=='wtPig'or projected.carry=='wtHorse'then projected.carry=nil;projected.leading=true end
  decision.handled=D.Update(state,u,projected,definition)==true
  local body=state.distantActors[u.id]
  decision.ready=body~=nil and state.distantGroups[body]~=nil
  decision.heldForReady=state.distantHeldForReady and state.distantHeldForReady[u.id]==true or false
 end)
 decisions[u.id]=decision;return decision
end
function M.Frame()
 assert(state);local groups={}
 scoped(function()
  local removed={};for id in pairs(state.distantActors)do if not seen[id]then removed[#removed+1]=id end end;for _,id in ipairs(removed)do D.Remove(state,id)end
  D.Trim(state)
  for key,draw in pairs(state.actorLodGroups)do
   if draw.enabled~=false then
    local mats={};for i=0,draw.numGeometries-1 do local material=assert(draw:GetMaterial(i));mats[#mats+1]={path=material.path,parameters=material.parameters}end
    groups[key]={model=assert(draw.model).name,materials=mats,castShadows=draw.castShadows==true,instances={}}
   end
  end
  for node,draw in pairs(state.distantGroups)do local usage=assert(state.actorLodUsage[draw]);local row=groups[usage.key]
   if row then local exported=SDK.Export(node);row.instances[node.key]={position=exported.position,rotationXYZW=exported.rotationXYZW,scale=exported.scale,enabled=exported.enabled}end
  end
 end)
 local machines={};for id,actor in pairs(state.distantMachinePoses or{})do machines[id]={visible=actor.visible,clip=actor.clip,clipTime=actor.clipTime,workCompletedLoops=actor.workCompletedLoops,workTotalLoops=actor.workTotalLoops}end
 return{groups=groups,actors=decisions,machinePoses=machines,resources={queued=#state.viewResources.queue,started=state.viewResources.started,completed=state.viewResources.completed,active=state.viewResources.active},requests=M.ResourceRequests(),synchronousLocalResources=readyPaths==nil,carrierEntryReady=state.carrierEntryModels==nil}
end
function M.WithResources(fn)return scoped(fn)end
function M.ResourceState()return assert(state,'Begin the shared original resource stream first').viewResources end
function M.State()return state end
return M
