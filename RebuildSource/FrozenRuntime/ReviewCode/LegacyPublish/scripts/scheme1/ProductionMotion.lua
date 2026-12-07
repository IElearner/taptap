-- Building-specific Blender work banks. The approved registry and explicit
-- local QA selection keep unfinished authoring outputs out of normal games.
local M={}
local registry,banks={},{ }
local interactionBanks={}
local loaded=false
local definitions=setmetatable({},{__mode='k'})
local stations=setmetatable({},{__mode='k'})
local function read(path)
 if not cache:Exists(path)then return end
 local file=assert(cache:GetFile(path));local value=cjson.decode(file:ReadString());file:Close();return value
end
function M.Bank(kind)
 if not kind then return end
 if not loaded then
  local index=read('production-motion-v3/index.json');registry=index and index.buildings or{};loaded=true
 end
 local reviewed=registry[kind]
 local qa=rawget(_G,'ProductionMotionReviewKinds')
 if not(reviewed and reviewed.nativeReviewed==true or qa and qa[kind]==true)then return end
 if not banks[kind]then
  local reviewPaths=rawget(_G,'ProductionMotionReviewManifests')
  local path=qa and qa[kind]and reviewPaths and reviewPaths[kind]
   or reviewed and reviewed.manifest or'production-motion-v3/'..kind..'/manifest.json'
  assert(path:sub(1,21)=='production-motion-v3/'and not path:find('..',1,true),'invalid production manifest path')
  local bank=read(path)
  assert(bank and bank.buildingKind==kind and type(bank.clips)=='table','missing production bank '..kind)
  banks[kind]=bank
 end
 return banks[kind]
end
-- Furniture deltas are authored in Blender with the actor and workpiece.
-- Keep the original resources and materials; replace only the selected bank's
-- explicit model paths before the building detail is displayed.
function M.ApplyInterior(kind,root)
 local bank=M.Bank(kind);local replacements=bank and bank.interiorReplacements
 if not replacements then return end
 for _,part in ipairs(root:GetComponents('StaticModel',true))do
  local source=part.model;local path=source and replacements[source.name]
  if path then
   local materials={}
   for i=0,source.numGeometries-1 do materials[i+1]=part:GetMaterial(i)end
   local model=assert(cache:GetResource('Model',path),'missing reviewed furniture '..path)
   assert(model.numGeometries==source.numGeometries,'furniture material slots changed')
   part.model=model
   for i,material in ipairs(materials)do assert(part:SetMaterial(i-1,material))end
  end
 end
end
function M.InteractionBank(kind)
 local bank=M.Bank(kind);local path=bank and bank.interactionBank
 if not path then return bank end
 assert(type(path)=='string'and path:sub(1,21)=='production-motion-v3/'and not path:find('..',1,true),'invalid interaction bank path')
 if not interactionBanks[path]then
  local value=read(path)
  assert(value and value.buildingKind==kind and value.clips,'missing interaction bank '..kind)
  interactionBanks[path]=value
 end
 return interactionBanks[path]
end
function M.ResetWorkpiece(a)
 local item=a.workpieceMotionItem
 if item and item.node.parent then
  require('scheme1.Assets').SetTransform(item.node,item.position,nil,item.scale)
 end
 a.workpieceMotionItem=nil
end
-- The object's authored squash/push keys share the evaluated actor phase.
-- This is a visual transform of one existing prop, independent of its stock.
function M.UpdateWorkpiece(a)
 local p=a.pose;local bank=a.definition and a.definition.productionBank
 local motion=bank and bank.workpieceMotion
 local view=p and p.buildingView
 local node=view and view.workpiece
 if not(motion and a.visible and p and p.inView and p.mode=='work'and a.clip==motion.clip
  and node and node.enabled and view.workpieceProp==motion.prop)then M.ResetWorkpiece(a);return end
 assert(motion.space=='house','workpiece keys require building-local coordinates')
 local clip=assert(bank.clips[a.clip]);local phase=(a.clipTime or 0)/clip.duration
 local keys=motion.keys;assert(keys and #keys>=2,'missing authored workpiece keys')
 local left,right=keys[1],keys[#keys]
 for i=2,#keys do if phase<=keys[i].phase then left,right=keys[i-1],keys[i];break end end
 local u=math.max(0,math.min(1,(phase-left.phase)/math.max(.000001,right.phase-left.phase)))
 local item=a.workpieceMotionItem
 if not item or item.node~=node then
  M.ResetWorkpiece(a);item={node=node,position=node.position,scale=node.scale};a.workpieceMotionItem=item
 end
 local pos,size={},{}
 for i=1,3 do
  pos[i]=left.origin[i]+u*(right.origin[i]-left.origin[i])
  size[i]=left.scaleXYZ[i]+u*(right.scaleXYZ[i]-left.scaleXYZ[i])
 end
 local base=item.scale
 require('scheme1.Assets').SetTransform(node,Vector3(pos[1],pos[2],pos[3]),nil,
  Vector3(base.x*size[1],base.y*size[2],base.z*size[3]))
end
local function toolModel(part,path)
 if part.model and part.model.name==path then return end
 local source=part.model;local materials={}
 for i=0,source.numGeometries-1 do materials[i+1]=part:GetMaterial(i)end
 local model=assert(cache:GetResource('Model',path),'missing authored tool model '..path)
 assert(model.numGeometries==source.numGeometries,'tool material slots changed')
 part.model=model
 for i,material in ipairs(materials)do assert(part:SetMaterial(i-1,material))end
end
function M.ResetTools(a)
 for _,item in ipairs(a.toolModelMotionItems or{})do
  if item.node.parent then toolModel(item.part,item.original)end
 end
 a.toolModelMotionItems=nil
end
local lodToolModels=setmetatable({},{__mode='k'})
-- Select the tool for the body frame actually displayed, including when a
-- distant worker holds a downloaded frame while the next one is loading.
function M.LodToolModel(d,s,frame,prop,socket)
 local bank=d and d.productionBank;local motion=bank and bank.toolModelMotion
 if not(motion and s.mode=='work'and frame and motion.prop==prop and motion.socket==socket)then return end
 local models=lodToolModels[bank]
 if not models then
  models={};lodToolModels[bank]=models
  for name,clip in pairs(bank.clips)do
   if name==motion.clip or motion.boundaryClips and motion.boundaryClips[name]then
    for i,row in ipairs(clip.frames or{})do
     local phase=clip.phases[i];local key=motion.keys[1]
     for _,item in ipairs(motion.keys)do if item.phase>phase then break end;key=item end
     models[row.model]=key.model
    end
   end
  end
 end
 return models[frame.model]
end
-- Blade openings are exported around the original pivots. They share the
-- hand clip's evaluated phase and restore the original prop outside work.
function M.UpdateTools(a)
 local s=a.pose;local bank=a.definition and a.definition.productionBank
 local motion=bank and bank.toolModelMotion
 if not(motion and a.visible and s and s.mode=='work'and (a.clip==motion.clip or motion.boundaryClips and motion.boundaryClips[a.clip]))then M.ResetTools(a);return end
 assert(motion.interpolation=='hold','unsupported authored tool interpolation')
 local phase=(a.clipTime or 0)/bank.clips[a.clip].duration
 local key=assert(motion.keys[1])
 for _,row in ipairs(motion.keys)do if row.phase>phase then break end;key=row end
 local node
 for _,attachment in ipairs(a.attachments or{})do
  if attachment.prop==motion.prop and attachment.socket==motion.socket then node=attachment.node;break end
 end
 if not node then M.ResetTools(a);return end
 local saved=a.toolModelMotionItems
 if not saved or saved[1].node~=node then
  M.ResetTools(a);saved={}
  for _,part in ipairs(node:GetComponents('StaticModel',true))do
   assert(part.model.name==motion.restoreModel,'tool source differs from authored blade model')
   saved[#saved+1]={node=node,part=part,original=part.model.name}
  end
  assert(#saved>0,'authored tool has no model');a.toolModelMotionItems=saved
 end
 for _,item in ipairs(saved)do toolModel(item.part,key.model)end
end
local function copy(t)local r={};for k,v in pairs(t or{})do r[k]=v end;return r end
function M.StationDefinition(base,kind)
 if not base or not base.castRecipe then return base end
 local bank=M.Bank(kind);local keys={}
 for ware in pairs(base.castRecipe.outputs or{})do keys[#keys+1]=ware end;table.sort(keys)
 local mark
 for _,ware in ipairs(keys)do mark=bank and bank.stationBindings and bank.stationBindings[ware];if mark then break end end
 if not mark then return base end
 if stations[base]then return stations[base]end
 assert(mark.feet and #mark.feet==3,'missing reachable workstation '..kind)
 local model=setmetatable({anchors=copy(base.anchors),castRecipe=copy(base.castRecipe)},{__index=base})
 if bank.machineMotion then
  model.prefab=assert(bank.prefabOverride);model.machineMotion=bank.machineMotion
  local seen={};model.dynamicNodes={}
  for _,list in ipairs({base.dynamicNodes or{},bank.machineMotion.nodes})do
   for _,key in ipairs(list)do if not seen[key]then seen[key]=true;model.dynamicNodes[#model.dynamicNodes+1]=key end end
  end
 end
 model.castRecipe.productionBase=base.castRecipe
 model.anchors.work={table.unpack(mark.feet)};model.castRecipe.feet=model.anchors.work
 if mark.yawDeg then
  model.castRecipe.yawDeg=mark.yawDeg;model.facing=({'S','E','N','W'})[math.floor(mark.yawDeg/90+.5)%4+1]
 end
 if base.benchTransfer then
  model.benchTransfer=copy(base.benchTransfer);model.benchTransfer.feet=model.anchors.work
  model.benchTransfer.yawDeg=mark.yawDeg or model.benchTransfer.yawDeg;model.benchTransfer.facing=model.facing
 end
 stations[base]=model;return model
end
function M.Definition(base,kind)
 if not base then return end
 local bank=M.Bank(kind)
 if not bank then return base end
 -- Sawmill work and its general cargo actor intentionally have different rigs.
 if bank.model~=base.model then
  bank=M.InteractionBank(kind)
  if bank.model~=base.model then return base end
 end
 assert(bank.sourceSHA256==base.sourceSHA256,'production motion actor differs: '..kind)
 local byHouse=definitions[base];if not byHouse then byHouse={};definitions[base]=byHouse end
 if byHouse[kind]then return byHouse[kind]end
 local d=copy(base);d.clips=copy(base.clips);d.blenderActions=copy(base.blenderActions);d.clipAliases=copy(base.clipAliases)
 for name,motion in pairs(bank.clips)do
  -- The replacement owns its baked timing and contact marks. Inheriting a
  -- former clip's attach/detach events would move a new handoff off its grip.
  local clip=copy(motion)
  local file=clip.file
  local production=type(file)=='string'and(file:sub(1,21)=='production-motion-v3/'
   or file:sub(1,31)=='production-motion-amplitude-v1/')
  assert(production,'invalid production animation '..name)
  clip.fullBody=true;clip.productionForward=true;clip.stanceAdjustmentLocalNative=nil;d.clips[name]=clip;d.blenderActions[name]=clip
 end
 for old,name in pairs(bank.clipAliases or{})do assert(d.clips[name],'missing work alias '..name);d.clipAliases[old]=name end
 for old,name in pairs(bank.recipeBindings or{})do
  if type(name)=='string'then assert(d.clips[name],'missing recipe alias '..name);d.clipAliases[old]=name end
 end
 d.productionBank=bank;d.productionBase=base;d.productionBuildingKind=kind;byHouse[kind]=d;return d
end
function M.SlotClip(d,s)
 local bank=d and d.productionBank;local slot=s.transferSlot
 if not bank or not slot or(s.mode~='take'and s.mode~='put'and s.mode~='placeMaterial'and s.mode~='collectOutput')then return end
 local name=slot.clip
 local incoming=s.transferSourceVisual or s.cargoVisual
 if s.mode=='placeMaterial' and slot.placeFromInput and incoming and incoming.group=='input'then
  name=slot.placeFromInput[tostring(incoming.index)] or name
 end
 if not(name and bank.clips[name])then
  local bindings=bank.slotBindings or{}
  local recipe=slot.sourceRecipe
  if not recipe and s.stationProfile then recipe=next(s.stationProfile.outputs or{})end
  local slots=bindings[recipe]or bindings
  local group=slots[slot.group]
  local row=slots[(slot.group or'')..'_'..tostring(slot.index)]or group and(group[tostring(slot.index)]or group[slot.index])
  name=type(row)=='table'and(row[s.mode=='take'and'take'or'put']or row.clip)or row
  local source=s.transferSourceVisual or s.cargoVisual
  if s.mode=='put'and type(row)=='table'and row.putFromBench and source and source.group=='bench'then
   name=row.putFromBench[tostring(source.index)]or row.putFromBench[source.index]or name
  end
 end
 return name and d.clips[name]and name or nil
end
function M.GroomClip(d,s)
 local bank=d and d.productionBank
 if not bank or s.mode~='work'or not s.groomSlot then return end
 local slots=(bank.groomBindings or{})[tostring(s.groomSlot)]
 local name=slots and slots[tostring(s.groomAge)]
 return name and d.clips[name]and name or nil
end
function M.CarryClip(d,s)
 local bank=d and d.productionBank;local slot=s.cargoVisual
 if not bank or not slot or not s.carry or(s.mode~='walk'and s.mode~='idle')then return end
 local bindings=bank.carryBindings or{}
 local recipe=slot.sourceRecipe or s.cargoSourceRecipe
 local slots=bindings[recipe]or bindings
 local group=slots[slot.group]
 local row=slots[(slot.group or'')..'_'..tostring(slot.index)]or group and(group[tostring(slot.index)]or group[slot.index])
 local name=type(row)=='table'and(s.mode=='idle'and row.idle or row.carry or row.clip)or row
 return name and d.clips[name]and name or nil
end
function M.Choose(d,s)
 local clip=s.mode=='work'and s.productionWorkClip
 if clip then assert(d.productionBank and d.clips[clip],'unbound production segment '..clip);return clip end
 return M.SlotClip(d,s)or M.CarryClip(d,s)or M.GroomClip(d,s)
end
-- Authored preparation and recovery share the real processing window. They
-- never extend a job, commit output or create a second simulation timer.
function M.WorkBoundary(d,s,name)
 local bank=d and d.productionBank
 if not(bank and s.mode=='work'and name)then return end
 local row=bank.workBoundaries and bank.workBoundaries[name]
 if not row and s.groomSlot then
  local slots=bank.animalStations and bank.animalStations[tostring(s.groomSlot)]
  row=slots and slots[tostring(s.groomAge)]
 end
 return row
end
-- Gather publishes the displayed phase before it advances its task to the next
-- stage. Sample the displayed tick interval, including its final endpoint.
function M.FieldPlayback(d,s)
 local bank=d and d.productionBank
 local script=bank and bank.fieldStageBindings and bank.fieldStageBindings[s.fieldScript]
 local visual=s.fieldVisual
 local row=script and visual and script[visual.phase]
 if not(row and s.outdoorWork and s.mode=='work' and visual.durationTicks>0)then return end
 local clip=assert(d.clips[row.clip],'missing field stage clip '..row.clip)
 local fraction=visual.paused and 1 or s.fieldTickAlpha
 local ticks=math.max(0,math.min(visual.durationTicks,visual.elapsedTicks-1+fraction))
 if row.oneShot then return row.clip,clip.duration*ticks/visual.durationTicks end
 if row.loop then return row.clip,(ticks*s.fieldTickSeconds)%clip.duration end
end
function M.WorkPlayback(d,s,name)
 if not(s.workDuration and s.workElapsed)then return end
 local row=M.WorkBoundary(d,s,name)
 local enterName=row and(row.enter or row.enterClip)
 local exitName=row and(row.exit or row.leaveClip)
 if not(enterName or exitName)then return end
 local enter,exit,loop=enterName and d.clips[enterName],exitName and d.clips[exitName],d.clips[name]
 assert((not enterName or enter)and(not exitName or exit)and loop,'missing authored work boundary '..name)
 local enterTime,exitTime=enter and enter.duration or 0,exit and exit.duration or 0
 local total=s.workDuration;local middle=total-enterTime-exitTime
 -- A shorter authoritative stage cannot contain these full transitions.
 -- Keep its original playback rather than delaying production to fit art.
 if middle<loop.duration*.5 then return end
 local elapsed=math.max(0,math.min(total,s.workElapsed))
 local cycles=math.max(1,math.floor(middle/loop.duration+.5))
 if enter and elapsed<enterTime then return enterName,elapsed,0,cycles end
 if exit and elapsed>=total-exitTime then return exitName,elapsed-(total-exitTime),cycles,cycles end
 local time=(elapsed-enterTime)*cycles*loop.duration/middle
 return name,time%loop.duration,math.floor(time/loop.duration),cycles
end
local transfers={take=true,put=true,placeMaterial=true,collectOutput=true,takeTool=true,returnTool=true,machineOn=true,machineOff=true}
function M.StageTime(clip,s)
 if not clip.productionForward or not transfers[s.mode]then return end
 local ticks=math.max(1,s.actionDuration or clip.transferTicks or 12)
 local age=math.max(0,math.min(ticks,s.timer or 0));local at=math.min(6,ticks)
 local event=(s.mode=='take'or s.mode=='collectOutput'or s.mode=='takeTool')and'attach'or'detach'
 local contact=math.max(0,math.min(clip.duration,(clip.events or{})[event]or clip.contact or clip.duration*.5))
 if age<=at then return age/at*contact end
 return contact+(age-at)/math.max(.001,ticks-at)*(clip.duration-contact)
end
function M.Bench(kind,recipe,mode,ware,ordinal,animalIndex,animalAge)
 local bank=M.InteractionBank(kind);local all=bank and bank.benchBindings
 if not all then return end
 local rows=(all[recipe]or all)[mode]
 local best,specificity
 for _,row in ipairs(rows or{})do
  if row.ware==ware and(row.ordinal or 1)==(ordinal or 1)
   and(not row.animalIndex or row.animalIndex==animalIndex)
   and(not row.animalAge or row.animalAge==animalAge)then
   assert(bank.clips[row.clip]and row.feet and #row.feet==3,'invalid bench transfer '..kind)
   local score=(row.animalIndex and 1 or 0)+(row.animalAge and 1 or 0)
   if not best or score>specificity then best,specificity=row,score end
  end
 end
 return best
end
return M
