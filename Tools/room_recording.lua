-- SPDX-License-Identifier: AGPL-3.0-only
-- The fixture/dining/nursery/pen projection owns independent SDK views; the
-- original architecture and production workpieces remain in their existing renderers.
local R={};local contacts;local SDK;local bound;local rooms={};local scene
local SwineContact=require('Tools.swine_worker_contact')
local A=require('scheme1.Assets');local W=require('scheme1.World');local Library=require('scheme1.Library')
local B=require('scheme1.Buildings');local ServiceStock=require('scheme1.ServiceStock')
local DiningPortions=require('scheme1.DiningPortions');local PenAnimals=require('scheme1.PenAnimals');local AnimalModels=require('scheme1.AnimalModels')
local function original(fn,wanted)
 for i=1,100 do local name,value=debug.getupvalue(fn,i);if name==wanted then return value end end
 error('Frozen room call chain changed: '..wanted)
end
local loadDetail=original(B.Update,'loadDetail');local unloadDetail=original(B.Update,'unloadDetail')
local groupWares=original(B.Update,'groupWares');local stock=original(B.Update,'stock')
function R.Configure(sdk)SDK=sdk end
function R.Contacts(recorder)contacts=recorder end
function R.Reset()rooms={};bound=nil;scene=nil end
function R.Bind(buildings)
 assert(SDK,'Configure room recorder with shared production SDK')
 if bound~=buildings then R.Reset();bound=buildings;scene=SDK.CreateNode('OriginalRooms')end
end
local function sourceLowAnimals(view,b,m)
 local container=view.container
-- BEGIN FROZEN B.Create low animals
 if b.beasts then
  local kind=b.type=='htStables' and 'horse' or 'pig'
  local definition=AnimalModels.Pen(kind)
  for i,at in ipairs(m.anchors.animals or {})do
   if b.beasts[i] then
    local low=container:CreateChild('Distant-'..kind..i,LOCAL);low.position=A.V(at)
    low.rotation=Quaternion(0,i%2==0 and 90 or -90,0)
    local model=low:CreateComponent('StaticModel');model.model=assert(cache:GetResource('Model',definition.lodModel))
    model.material=assert(cache:GetResource('Material',definition.lodMaterial));model.castShadows=false
    low:SetEnabled(false);view.distantAnimals[i]=low
   end
  end
 end
-- END FROZEN B.Create low animals
end
local function updateRoom(view,scene,w,time,far,s)
 local b,m=view.building,view.definition
-- BEGIN FROZEN B.Update tools/nursery/dining/vine
 for i,item in ipairs(view.tools)do
  A.SetEnabled(item.rack,not far)
  local held=s.actor and s.actor.toolsHeld and s.actor.toolsHeld[i]
  if not held then
   item.tool.position=item.park;item.tool.rotation=item.rotation;item.tool.scale=item.scale
  end
  A.SetEnabled(item.tool,not far and not held)
 end
 if view.nursery then
  local held=s.actor and s.actor.holdsNurseryCan
  local can=view.nursery.wateringCan
  if can and not held then can.position=view.nursery.park;can.rotation=view.nursery.rotation;can.scale=Vector3(1,1,1) end
  A.SetEnabled(can,not far and not held)
  for _,node in ipairs(view.nursery.seeds)do A.SetEnabled(node,not far)end
  for i,node in ipairs(view.nursery.saplings)do
   local slot=b.nursery and b.nursery.slots[i]
   local visible=slot and(slot.state=='ready'or slot.state=='growing')
   A.SetEnabled(node,not far and visible==true)
   if visible then local size=.18+.82*(slot.growth or 0);A.SetTransform(node,nil,nil,Vector3(size,size,size))end
  end
 end
 if view.dining then
  local food=0;for _,ware in ipairs({'wtBread','wtFish','wtSaltFish','wtCuredMeat','wtSausage'})do food=food+(b.inventory[ware]or 0)end
  local definitions=Library.equipment.states.dining
  for i,setting in ipairs(view.dining)do
   local occupied=not far and((b.eaters and b.eaters[i])or(b.diners and b.diners[i]))~=nil
   setting.occupied=not not occupied
   setting.detailVisible=not far
   if Library.version>=4 then
    -- The pantry is not a served meal. Game's real stock consumption records
    -- the seat, ware and tick in diningServed; show that meal while it is eaten.
    local serving=b.diningServed and b.diningServed[i]
    local age=serving and w.tick-serving.tick
    local ware=occupied and age and age>=0 and age<(definitions.mealVisibleTicks or 180)and serving.ware
    local wanted=definitions.plate
    if ware=='wtBread'then wanted=definitions.breadMeal
    elseif ware=='wtFish'or ware=='wtSaltFish'then wanted=definitions.fishMeal
    elseif ware=='wtCuredMeat'or ware=='wtSausage'then wanted=definitions.meal end
    if setting.plateName~=wanted then
     setting.plate:Remove();setting.plate=A.Prop(scene,wanted,view.detail)
     setting.plate.position=A.V(setting.setting.plate);setting.plateName=wanted
    end
    DiningPortions.Apply(setting.plate,wanted,serving,w.tick)
    local cupWanted=ware=='wtWine'and definitions.wineCup or definitions.cup
    if setting.cupName~=cupWanted then
     setting.cup:Remove();setting.cup=A.Prop(scene,cupWanted,view.detail)
     setting.cup.position=A.V(setting.setting.cup);setting.cupName=cupWanted
     require('scheme1.DiningRepairs').ParkCup(setting.cup)
    end
    A.SetEnabled(setting.plate,not far);A.SetEnabled(setting.spoon,occupied and not setting.distantSpoonOwner)
   else A.SetEnabled(setting.plate,occupied and food>0)end
   A.SetEnabled(setting.cup,not far and (Library.version>=4 or occupied)and not setting.distantCupOwner)
  end
 end
 if view.vineBunches then
  local source=w.resources[b.sourceId]
  local field=source and w.fields[source.x..','..source.y] or w.nativeFlow and w.fields[b.sourceId]
  local ripe=field and field.stage=='ripe'
  local output=w.book and w.book.accounts['output:'..b.id]
  local waiting=(b.inventory.wtGrapes or 0)+(output and output.stock.wtGrapes or 0)
  for i,node in ipairs(view.vineBunches)do A.SetEnabled(node,not far and(ripe or i<=waiting))end
 end
-- END FROZEN B.Update tools/nursery/dining/vine
-- BEGIN FROZEN B.Update animals
 if b.type~='htSwine'then for i,low in ipairs(view.distantAnimals)do
  local beast=b.beasts[i]
  local alive=beast and not beast.removed and not beast.empty and beast.alive~=false
  local scale=.50+(beast and beast.age or 0)*.125
  A.SetEnabled(low,far and alive);low.scale=Vector3(scale,scale,scale)
  local animal=view.animals[i]
  if animal then
   A.SetCompositeEnabled(animal.root,not not (not far and alive));animal.root.scale=low.scale;animal.root.rotation=low.rotation
   if animal.head then
    local grooming=s.actor and s.actor.mode=='work' and s.actor.animalPlan and s.actor.animalPlan.index==i
    animal.head.rotation=Quaternion(grooming and 0 or math.sin(time*1.2+i)*7,0,0)
   end
  end
 end
 end
 PenAnimals.Update(view,scene,b,time,far,w.paused)
-- END FROZEN B.Update animals
 SwineContact.Apply(view,b,time,far)
 if b.nativePlacement then ServiceStock.Update(view,scene,b,far,w)end
-- BEGIN FROZEN B.Update loose stocks
 if far then
  for _,entry in pairs(view.stocks)do for _,node in ipairs(entry.nodes)do A.SetEnabled(node,false)end;entry.count=-1 end
  return
 end
 local input,output=groupWares(b)
 local shown={};for _,ware in ipairs(input)do shown[ware]=true end;for _,ware in ipairs(output)do shown[ware]=true end
 for ware,entry in pairs(view.stocks)do
  if not shown[ware]then for _,node in ipairs(entry.nodes)do A.SetEnabled(node,false)end;entry.count=-1 end
 end
 for i,ware in ipairs(input)do stock(view,scene,b,ware,'input',i,#input)end
 for i,ware in ipairs(output)do stock(view,scene,b,ware,'output',i,#output)end
-- END FROZEN B.Update loose stocks
end
local function createView(state,b)
 local m=W.Definition(b);local geology=b.boundDepositId and require('data.DepositsV1')[b.type]
 if geology then m=setmetatable({prefab=geology.buildingPrefab},{__index=m})end
 local container=SDK.CreateNode('RoomBuilding-'..b.id,scene);container.key='room:'..b.id
 local detail=SDK.CreateNode('RoomDetails',container)
 local view={container=container,detail=detail,definition=m,building=b,stocks={},motion={},animals={},effects={},tools={},distantAnimals={}}
 view.root=SDK.CreateNode('NearUnloaded',detail);view.lod=SDK.CreateNode('UnrenderedExteriorState',container)
 sourceLowAnimals(view,b,m)
 return view
end
local function flowFor(state,b)
 local s=require('reborn.Workflow43').Resolve(state.world,b)
 if state.world.nativeFlow and b.presentationWorkerId then
  local u=state.world.units[b.presentationWorkerId];s.person=u;s.present=u and u.alive and u.inBuildingId==b.id and not u.inDoorway
  s.active=s.present and s.actor and s.actor.mode=='work'and b.enabled~=false;s.rest=s.present and s.actor and s.actor.mode=='rest'
 end
 return s
end
local shared={'tools','nursery','dining','serviceStock','animals','distantAnimals','nearLoaded','cutaway','renderVisible'}
function R.BeforeActors(state,selection)
 R.Bind(state.buildings);selection=selection or state.visualSelection
 if contacts then contacts.BeginFrame(state)end
 return SDK.WithSDK(function()
  local live={}
  for id,b in pairs(state.world.buildings)do if b.state=='complete'then
   live[id]=true;local view=rooms[id]
   if view and (view.recipeIndex~=(b.recipeIndex or 1)or view.building.type~=b.type)then view.container:Remove();view=nil end
   if not view then view=createView(state,b);view.recipeIndex=b.recipeIndex or 1;rooms[id]=view end
   view.building=b
   local x,z=W.Center(b);view.container.position=Vector3(x,W.BaseY(state.world,b),z)
   local row=selection and selection.buildings and selection.buildings[id]
   local far=row and row.far or false
   view.renderVisible=not row or row.visible;view.cutaway=not not(state.cutaway and id==state.selectedId)
   if far and view.nearLoaded and Library.version>=3 then unloadDetail(view)end
   if not far and not view.nearLoaded then loadDetail(scene,state.world,view)end
   A.SetEnabled(view.detail,not far);A.SetEnabled(view.root,not far)
   updateRoom(view,scene,state.world,state.time or 0,far,flowFor(state,b))
   if contacts then contacts.Doors(state,view)end
   local target=state.buildings[id]
   if target then for _,key in ipairs(shared)do target[key]=view[key]end;target.roomView=view end
  end end
  for id,view in pairs(rooms)do if not live[id]then view.container:Remove();rooms[id]=nil end end
 end)
end
function R.Seat(state,innId,seat)
 local view=rooms[innId]
 return ServiceStock.DiningSeat(view,seat)or(view and view.dining and view.dining[seat])
end
function R.AttachPose(state,id,p)
 local u=state.world.units[id]
 if p.mode=='dine'and u and u.meal then p.diningItem=R.Seat(state,u.meal.innId,u.meal.seat)end
 return p
end
function R.AfterActors(state,actors)
 return SDK.WithSDK(function()
  for id,a in pairs(actors or{})do local u=state.world.units[id]
   if not u or not u.alive then require('scheme1.SkinnedActors').ReleaseDining(a);a.visible=false end
  end
  local projected={actors=actors or{},distantProps=state.distantProps or{},distantGroups=state.distantGroups or{}}
  for _,view in pairs(rooms)do if view.serviceStock and view.serviceStock.diningPlaces then ServiceStock.SyncDiningUtensils(projected,view)end end
 end)
end
local function exclude(node,keys)
 if not node then return end;keys[node.key]=true;for _,child in ipairs(node.children or{})do exclude(child,keys)end
end
function R.Frame(state,actors)
 local rows={}
 for id,view in pairs(rooms)do
  local hidden={};exclude(view.root,hidden);exclude(view.lod,hidden)
  if view.originalPiece then exclude(view.originalPiece.node,hidden)end
  for _,item in pairs(view.phaseNodes or{})do exclude(item.node,hidden)end
  local graph=SDK.ExportGraph({view.container})
  for key in pairs(hidden)do graph[key]=nil end
  graph[view.container.key].parentKey=nil
  rows[tostring(id)]={building=id,nodeKey=view.container.key,graph=graph,space='world',visible=view.renderVisible~=false,nearLoaded=view.nearLoaded==true}
 end
 local held={}
 for id,a in pairs(actors or{})do if a.visible and a.diningHeldNode and a.diningHeldNode.parent then held[a.diningHeldNode.key]={unitId=id,key=a.diningHeldKey}end end
 return{rooms=rows,heldSourceNodes=held}
end
function R.Views()return rooms end
return R
