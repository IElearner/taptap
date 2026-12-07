-- Physical picking bays shared by the source carrier and the displayed stock.
-- Regular production buildings continue to use their own recipe-specific racks.
local Stations=require('scheme1.CastStations')
local A=require('scheme1.Assets')
local M={}
local layouts={}
local serviceProfiles
local counterClips
local boardSections
local function add(list,x,floor,z,yaw,height,wares,width,legacy)
 for i,ware in ipairs(wares)do
  list[#list+1]={ware=ware,x=x+(i-1)*width,z=z,floor=floor,yaw=yaw,height=height,width=width,existing=legacy}
 end
end
local function bays(kind)
 local list={}
 if kind=='htStore'then
  -- The near receiving shelf and the rear masonry-side rack already exist.
  add(list,-4.05,.09,2.96,0,.60,{'wtBread','wtCorn'},.73,true)
  add(list,-4.05,.09,2.96,0,1.12,{'wtSalt','wtFlour'},.73,true)
  add(list,.32,.09,-1.60,180,.42,{'wtStone','wtIronOre','wtGoldOre'},.68,true)
  add(list,.32,.09,-1.60,180,.94,{'wtCopper','wtGold','wtIron'},.68,true)
  add(list,-2.64,.09,-1.88,180,.29,{'wtTrunk','wtTimber'},1.56)
  add(list,-2.56,.09,-1.88,180,.97,{'wtCoal','wtLeather'},1.38)
  add(list,-4.14,2.97,-1.81,180,.35,{'wtBrine','wtWine','wtRawStone','wtRawMeat','wtGrapes','wtFish'},1.07)
  add(list,-4.14,2.97,-1.81,180,1.40,{'wtCuredMeat','wtSaltFish','wtSausage','wtSkin','wtAxe','wtSword'},1.07)
  add(list,-4.08,2.97,2.95,0,.40,{'wtWoodenShield','wtIronShield','wtLeatherArmor','wtIronArmor','wtCrossbow'},1.26)
  add(list,-4.08,2.97,2.95,0,1.24,{'wtLance','wtPike','wtBow'},1.46)
  -- Animals stand at the loading apron; their presentation remains at ground level.
  add(list,-5.95,0,4.79,180,0,{'wtHorse','wtPig'},1.62,true)
  -- Leave room for the upper food handoff while both lower barrels are stocked.
  for _,bay in ipairs(list)do
   if bay.ware=='wtBrine' then bay.z=bay.z-.30 elseif bay.ware=='wtWine' then bay.z=bay.z-.28 end
  end
 elseif kind=='htInn' then
  -- The four serving windows and their shaped stock supports are built into
  -- the inn facade. All contact heights are relative to the porch plank floor.
  add(list,-9.70,.065,1.72,180,.52,{'wtBread'},1.12)
  add(list,-7.99,.065,1.72,180,1.4,{'wtCuredMeat'},1.08)
  add(list,-6.28,.065,1.72,180,1.4,{'wtSaltFish'},1.08)
  add(list,-4.56,.065,1.72,180,.38,{'wtWine'},1.08)
 end
 return list
end
-- Stock, feet and both hands share the same Blender contact frame. Some mesh
-- origins are at the hilt or at one end. Centre the solid object over its bay.
local function transferSlot(kind,bay,pose)
 local yaw=bay.yaw
 local slot={ware=bay.ware,yawDeg=yaw,serviceBay=true,serviceKind=kind,surface=bay.floor+bay.height}
 if not pose then
  -- Live animals stand on the receiving apron.
  slot.prop=A.WareName(bay.ware)
  local def=A.PropDefinition(slot.prop)
  slot.scale=1;slot.rotation={0,0,0}
  slot.origin={bay.x,slot.surface-(def and def.bounds and def.bounds.min[2] or 0),bay.z}
  slot.feet={bay.x,bay.floor,bay.z+.56}
  return slot
 end
 local turn=math.rad(yaw)
 local cosine,sine=math.cos(turn),math.sin(turn)
 local function vector(x,z)return cosine*x+sine*z,-sine*x+cosine*z end
 local origin=pose.originLocal
 local angle=math.rad(yaw+pose.rotationY)
 local bounds=assert(A.PropDefinition(pose.prop).bounds)
 local midX=(bounds.min[1]+bounds.max[1])*.5*pose.scale[1]
 local midZ=(bounds.min[3]+bounds.max[3])*.5*pose.scale[3]
 local x=bay.x-(math.cos(angle)*midX+math.sin(angle)*midZ)
 local z=bay.z-(-math.sin(angle)*midX+math.cos(angle)*midZ)
 -- Bring the counted front piece forward on deep bulk shelves; the rest are
 -- packed behind that same piece along the mesh's short axis.
 local front={wtTimber=.39,wtAxe=.23,wtBow=-.36}
 z=z+(front[bay.ware]or 0)
 local dx,dz=vector(origin[1],origin[3])
 slot.feet={x-dx,bay.floor,z-dz}
 local function fromFeet(p)
  local px,pz=vector(p[1],p[3])
  return {slot.feet[1]+px,bay.floor+p[2],slot.feet[3]+pz}
 end
 slot.origin=fromFeet(origin);slot.handL=fromFeet(pose.handL);slot.handR=fromFeet(pose.handR)
 slot.prop=pose.prop;slot.scale=pose.scale;slot.rotation={0,yaw+pose.rotationY,0}
 slot.clip=pose.clip;slot.carryClip=pose.carry
 return slot
end
local function layout(kind)
 if layouts[kind]then return layouts[kind]end
 if not serviceProfiles then
  local file=assert(cache:GetFile('tripo-cast-v1/playtest-blender-v2/carrier/grips.json'))
  serviceProfiles=cjson.decode(file:ReadString()).service;file:Close()
  file=assert(cache:GetFile('tripo-cast-v1/playtest-blender-v2/inn-transfer/slots.json'))
  counterClips=cjson.decode(file:ReadString());file:Close()
 end
 local list=bays(kind);local byWare={}
 local data=Stations.Data()
 local best={}
 for _,bay in ipairs(list)do byWare[bay.ware]=bay end
 local keys=require('reborn.Catalog').Keys
 for _,src in ipairs(keys(data.buildings))do
  local bank=data.buildings[src].recipes
  for _,recipe in ipairs(keys(bank))do
   for _,group in ipairs({'output','input'})do
    for _,s in ipairs(bank[recipe].slots and bank[recipe].slots[group] or {})do
     local bay=byWare[s.ware]
     if bay and s.origin and s.transfer and s.supportY then
      local difference=math.abs(s.supportY-s.transfer.feet[2]-bay.height)
      local old=best[s.ware]
      if not old or difference<old.error then best[s.ware]={slot=s,kind=src,recipe=recipe,group=group,error=difference}end
     end
    end
   end
  end
 end
 for _,bay in ipairs(list)do
  local ref=best[bay.ware]
  local pose=serviceProfiles[kind][bay.ware]
  assert(pose or bay.ware=='wtHorse' or bay.ware=='wtPig','missing Blender service contact '..bay.ware)
  local slot=transferSlot(kind,bay,pose)
  if counterClips[bay.ware] then slot.clip=counterClips[bay.ware]end
  if ref then slot.sourceKind=ref.kind;slot.sourceRecipe=ref.recipe;slot.group=ref.group;slot.index=ref.slot.index end
  bay.slot=slot
  local widths={wtBread=.38,wtCuredMeat=.29,wtRawMeat=.29,wtSaltFish=.46,wtFish=.46,wtGrapes=.23,wtCopper=.16,wtGold=.30,wtIron=.32,wtSausage=.27}
  local width=widths[bay.ware]
  local capacity=width and math.min(3,math.max(1,math.floor((bay.width-.06)/width))) or 1
  -- These low bins need room for both forearms between adjacent pieces.
  local spacing=kind=='htStore' and ({wtRawMeat=.35,wtGrapes=.38})[bay.ware] or width
  bay.slots={}
  for i=1,capacity do
   local item={}
   for key,value in pairs(slot)do item[key]=value end
   local dx=(i-(capacity+1)*.5)*(spacing or 0)
   for _,key in ipairs({'feet','origin','handL','handR'})do
    local at=slot[key];if at then item[key]={at[1]+dx,at[2],at[3]}end
   end
   item.displayIndex=i;bay.slots[i]=item
  end
 end
 layouts[kind]={list=list,byWare=byWare};return layouts[kind]
end
function M.Handles(kind)return kind=='htStore'or kind=='htInn'end
function M.Slot(kind,ware,quantity)
 if not M.Handles(kind)then return end
 local bay=layout(kind).byWare[ware];return bay and bay.slots[math.max(1,math.min(#bay.slots,quantity or 1))]
end
function M.Bays(kind)return layout(kind).list end
local function farDiningSeat(scene,stock,i,setting,service,cupName)
 local seat=stock.farDining[i]
 if not seat then
  seat={setting=setting,occupied=true,detailVisible=true};stock.farDining[i]=seat
  seat.spoon=A.Prop(scene,service.spoon,stock.root);seat.spoon.position=A.V(setting.spoon)
  if setting.spoonRotation then seat.spoon.rotation=Quaternion(table.unpack(setting.spoonRotation))end
  require('scheme1.DiningRepairs').ParkSpoon(seat.spoon,setting)
 end
 if seat.cupName~=cupName then
  if seat.cup then seat.cup:Remove()end
  seat.cup=A.Prop(scene,cupName,stock.root);seat.cup.position=A.V(setting.cup);seat.cupName=cupName
  require('scheme1.DiningRepairs').ParkCup(seat.cup)
 end
 return seat
end
local function servedDishes(scene,b,view,stock,far,w)
 if b.type~='htInn' then return end
 local service=require('scheme1.Library').equipment.states.dining
 stock.dishes=stock.dishes or {};stock.diningPlaces=stock.diningPlaces or {};stock.farDining=stock.farDining or {}
 for i,setting in ipairs(view.definition.tableSettings or{})do
  local served=b.diningServed and b.diningServed[i]
  local ware=served and served.ware
  local occupied=(b.eaters and b.eaters[i])or(b.diners and b.diners[i])or served
  local prop
  if far and occupied then
   if ware=='wtBread'then prop=service.breadMeal
   elseif ware=='wtCuredMeat'or ware=='wtSausage'then prop=service.meal
   elseif ware=='wtFish'or ware=='wtSaltFish'then prop=service.fishMeal
   else prop=service.plate end
  end
  local item=stock.dishes[i]
  if item and item.prop~=prop then item.node:Remove();stock.dishes[i]=nil;item=nil end
  if prop and not item then
   local n=A.Prop(scene,prop,stock.root);n.position=A.V(setting.plate);item={node=n,prop=prop};stock.dishes[i]=item
  end
  if item then require('scheme1.DiningPortions').Apply(item.node,prop,served,w and w.tick)end
  local seat
  if far and occupied then
   seat=farDiningSeat(scene,stock,i,setting,service,ware=='wtWine'and service.wineCup or service.cup)
  else
   local old=stock.farDining[i]
   if old then old.spoon:Remove();old.cup:Remove();stock.farDining[i]=nil end
   if occupied and view.dining then seat=view.dining[i]end
  end
  if seat then
   local place=stock.diningPlaces[i]or{owners={}}
   place.seat=seat;place.wine=ware=='wtWine';seat.diningPlace=place;stock.diningPlaces[i]=place
  else stock.diningPlaces[i]=nil end
 end
end
function M.DiningSeat(view,i)
 local stock=view and view.serviceStock
 local place=stock and stock.diningPlaces and stock.diningPlaces[i]
 return place and place.seat
end
function M.WineSeat(view,i)
 local seat=M.DiningSeat(view,i)
 return seat and seat.diningPlace.wine and seat or nil
end
local function displayedUtensil(s,id,place,key)
 local actor=s.actors[id]
 if actor and actor.visible and actor.diningHeldKey==key and actor.diningSetting and actor.diningSetting.diningPlace==place then
  local n=actor.diningHeldNode
  if n and n.parent then return n,false end
 end
 local parts=s.distantProps and s.distantProps[id]
 local hand=parts and parts.dining
 if hand and hand.seatKey==key and hand.setting and hand.setting.diningPlace==place and s.distantGroups[hand.node] and hand.node.scale.x~=0 then
  return hand.node,true
 end
end
local utensils={'spoon','cup'}
function M.SyncDiningUtensils(s,view)
 local b=view.building
 for i,place in pairs(view.serviceStock.diningPlaces)do
  local id=(b.eaters and b.eaters[i])or(b.diners and b.diners[i])
  for _,key in ipairs(utensils)do
   local held=displayedUtensil(s,id,place,key)
   local current=held~=nil
   local owner=place.owners[key]
   -- A previous guest can still be visible in a retained cold pose at the same seat.
   if owner and owner~=id then
    local old,far=displayedUtensil(s,owner,place,key)
    if old and held and old~=held then
     if far then A.SetTransform(old,nil,nil,Vector3(0,0,0))else A.SetCompositeEnabled(old,false)end
    elseif old then held=old
    else place.owners[key]=nil end
   end
   if current then place.owners[key]=id end
   A.SetCompositeEnabled(place.seat[key],not held or held==place.seat[key])
  end
 end
end
M.SyncDiningCups=M.SyncDiningUtensils
-- The original UpperInventory drawable also contains the window walls. When
-- sectioned, retain its plank courses under the two picking galleries and
-- the actual visitor. The open middle gives a sight line to the lower bays.
-- Measurements are local metres from htStore/UpperInventory and UpperLanding.
local function loftSections(stock,block)
 local decks={}
 local function deck(key,x0,x1,first,last)
  local node=stock.root:CreateChild('Loft-'..key,LOCAL)
  block.BeginBlocks(node)
  for row=first,last do
   local z=-2.54+row*(6.68/27)
   local mid=(x0+x1)*.5+((row%3)-1)*.39
   for i,span in ipairs({{x0,mid-.006},{mid+.006,x1}})do
    block.Block(node,'Floorboard',{(span[1]+span[2])*.5,2.939,z+.119},
     {span[2]-span[1],.062,.238},(row+i)%4==0 and'wood'or'oak')
   end
  end
  block.EndBlocks(node)
  decks[#decks+1]={node=node,key=key,z0=-2.54+first*(6.68/27),z1=-2.54+last*(6.68/27)+.238}
 end
 deck('rear',-4.72,2.507,0,5)
 deck('front',-4.72,2.507,20,23)
 -- Stay connected to the staircase along the west edge of the opening.
 deck('side',-4.72,-3.85,6,19)
 for first=6,18,4 do deck(first,-3.85,2.507,first,math.min(first+3,19)) end
 stock.decks=decks
end
local function revealDecks(stock,view,w,b)
 if not stock.decks then return end
 for _,deck in ipairs(stock.decks)do
  local visible=view.cutaway and type(deck.key)=='string'
  if view.cutaway and not visible then
   for _,id in ipairs(w and w.carriers or{})do
    local u=w.units[id];local a=u and u.nativeActor;local p=a and a.point
    if a and a.house==b.id and u.inBuildingId==b.id and p and p[2]>2.8 and
       p[1]>-4.12 and p[3]>=deck.z0-.28 and p[3]<=deck.z1+.28 then visible=true;break end
   end
  end
  A.SetCompositeEnabled(deck.node,not not visible)
 end
end

-- Stock behind the handover position is shown at its authored scale. Each
-- list is confined to the same physical bay as the reachable front item.
local function reservePositions(bay)
 local result={}
 local function grid(xs,ys,zs)
  for _,y in ipairs(ys)do for _,z in ipairs(zs)do for _,x in ipairs(xs)do
   result[#result+1]={x,y,z}
  end end end
 end
 local ware=bay.ware
 if ware=='wtBread' then grid({0},{0,.146,.292},{bay.yaw==180 and -.205 or .205})
 elseif ware=='wtStone' then grid({0},{0},{-.30})
 elseif ware=='wtTimber' then grid({0},{0,.045,.09,.135,.18},{-.195,-.390,-.585,-.780})
 elseif ware=='wtCopper' then grid({-.24,-.16,-.08,0,.08,.16,.24},{0,.0326,.0652},{-.095,-.17})
 elseif ware=='wtCuredMeat' or ware=='wtRawMeat' then
  grid({-.29,0,.29},{0,.130,.260},{ware=='wtRawMeat' and -.255 or -.175})
 elseif ware=='wtSaltFish' or ware=='wtFish' then grid({-.225,.225},{0,.148},{-.16})
 elseif ware=='wtAxe' then grid({0},{0},{-.16,-.32,-.48,-.64})
 elseif ware=='wtLeatherArmor' or ware=='wtIronArmor' then grid({-.43,.43},{0},{0})
 elseif ware=='wtBow' then grid({0},{0},{.18,.36,.54,.72}) end
 return result
end
local function updateReserve(stock,bay,quantity,picked)
 if not bay.reserve then bay.reserve=reservePositions(bay)end
 -- A vacated pickup slot or a reserved receiving slot holds no stock.
 -- Count the remaining units behind the front pieces until the exchange ends.
 local front=math.min(quantity,#bay.slots)
 if picked and picked<=front then front=front-1 end
 local count=math.min(#bay.reserve,math.max(0,quantity-front))
 local entry=stock.reserves[bay.ware]
 if count==(entry and #entry.nodes or 0)then return end
 local s=bay.slot
 if not entry then
  local definition=assert(A.PropDefinition(s.prop))
  local root=stock.root:CreateChild('Bulk-'..bay.ware,LOCAL)
  local group=root:CreateComponent('StaticModelGroup')
  group.model=assert(cache:GetResource('Model',definition.model))
  for index,path in ipairs(definition.materials or{definition.material})do
   group:SetMaterial(index-1,assert(cache:GetResource('Material',path)))
  end
  group.castShadows=true;entry={root=root,group=group,nodes={}};stock.reserves[bay.ware]=entry
 end
 for i=#entry.nodes,count+1,-1 do
  local n=entry.nodes[i];entry.group:RemoveInstanceNode(n);n:Remove();entry.nodes[i]=nil
 end
 for i=#entry.nodes+1,count do
  local n=entry.root:CreateChild('Reserve-'..i,LOCAL)
  local delta=bay.reserve[i];n.position=Vector3(s.origin[1]+delta[1],s.origin[2]+delta[2],s.origin[3]+delta[3])
  n.rotation=Quaternion(table.unpack(s.rotation))
  local size=s.scale or 1;n.scale=type(size)=='table'and A.V(size)or Vector3(size,size,size)
  entry.group:AddInstanceNode(n);entry.nodes[i]=n
 end
end
function M.Update(view,scene,b,far,w)
 if not M.Handles(b.type)then return end
 -- Warehouse stock is kept inside and can be culled behind the closed shell.
 -- Both inn meshes include the counter and retain the visible stock in its windows.
 if not view.serviceStock and (not far or b.type=='htInn')then
  local root=view.container:CreateChild('StockBays',LOCAL)
  local block=require('scheme1.ConstructionView')
  block.BeginBlocks(root)
  if not boardSections then
   local file=assert(cache:GetFile('tripo-cast-v1/playtest-blender-v2/service-boards.json'))
   boardSections=cjson.decode(file:ReadString());file:Close()
  end
  local posts={}
  for _,bay in ipairs(M.Bays(b.type))do
   if b.type=='htStore' and not bay.existing then
    local s=bay.slot
    local boards=assert(boardSections[b.type][bay.ware])
    local facing=bay.yaw==0 and 1 or -1
    -- Back plank and its projecting stock supports. Each span is room X,
    -- depth from the bay centre, and height above the original stock surface.
    for _,span in ipairs(boards)do
     local x=bay.x+(span[1]+span[2])*.5
     local z=bay.z+facing*(span[3]+span[4])*.5
     block.Block(root,'PickingBoard',{x,s.surface+span[5]-span[6]*.5,z},
      {span[2]-span[1],span[6],span[4]-span[3]},'wood')
    end
    local back=boards[1]
    for _,side in ipairs({-1,1})do
     local h=s.surface-bay.floor-back[6]
     local x=bay.x+side*(bay.width*.5-.100)
     local z=bay.z+facing*(back[4]-.045)
     local key=('%.4f/%.4f/%.4f'):format(x,bay.floor,z)
     if not posts[key] or posts[key].height<h then posts[key]={x=x,z=z,bottom=bay.floor,height=h}end
    end
   end
  end
  for _,post in pairs(posts)do
   block.Block(root,'ShelfUpright',{post.x,post.bottom+post.height*.5,post.z},{.078,post.height,.078},'beam')
  end
  block.EndBlocks(root);view.serviceStock={root=root,goods={},reserves={}}
  if b.type=='htStore' then loftSections(view.serviceStock,block)end
 end
 local stock=view.serviceStock;if not stock then return end
 local show=not far or b.type=='htInn';A.SetCompositeEnabled(stock.root,show)
 if not show then return end
 revealDecks(stock,view,w,b)
 servedDishes(scene,b,view,stock,far,w)
 for _,bay in ipairs(M.Bays(b.type))do
  local ware=bay.ware;local qty=(b.inventory[ware]or 0)+(b.shelfAdded and b.shelfAdded[ware]or 0)
  local picked=b.nativePicked and b.nativePicked[ware]
  updateReserve(stock,bay,qty,picked)
  local goods=stock.goods[ware] or {};stock.goods[ware]=goods
  for i,s in ipairs(bay.slots)do
  local visible=i<=qty and picked~=i
  local node=goods[i]
  if not node and visible then
   node=A.Prop(scene,s.prop,stock.root)
   if node then node.position=A.V(s.origin);node.rotation=Quaternion(table.unpack(s.rotation))
    local size=s.scale or 1;node.scale=type(size)=='table'and A.V(size)or Vector3(size,size,size);goods[i]=node end
  end
  A.SetCompositeEnabled(node,visible)
  end
 end
end
return M
