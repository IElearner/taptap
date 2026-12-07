-- Migrate obsolete service desks while keeping the ledger and carrier identities.
local C=require('reborn.Catalog')
local Space=require('reborn.Space')
local Book=require('reborn.StockBook')
local M={}
local function removeId(list,id)
 for i=#(list or{}),1,-1 do if list[i]==id then table.remove(list,i)end end
end
local function releaseResident(w,b)
 local id=b.designPersonId or b.workerId
 local u=w.units[id]
 if u then
  u.workplaceId=nil;u.inBuildingId=nil;u.inside=nil;u.hidden=nil;u.inDoorway=nil;u.doorHouseId=nil
  u.x,u.y=b.entrance.x,b.entrance.y;u.action='idle';u.state='idle';u.route=nil;u.scheme1DoorPose=nil
  u.role='carrier';u.type='utSerf'
  if not w.book.accounts['u:'..id]then assert(Book.Open(w.book,'u:'..id,'cargo'))end
  local found=false;for _,uid in ipairs(w.carriers)do if uid==id then found=true end end
  if not found then w.carriers[#w.carriers+1]=id end
 end
 b.designPersonId=nil;b.workerId=nil;b.workerJob=nil;b.workflowActor=nil;b.sceneActor=nil;b.production=nil
end
local function merge(book,from,to)
 local old=book.accounts[from];if not old or from==to then return end
 local target=assert(book.accounts[to])
 for _,field in ipairs({'stock','incoming','outgoing'})do
  for ware,n in pairs(old[field])do target[field][ware]=(target[field][ware]or 0)+n end
 end
 for _,claim in pairs(book.claims)do
  if claim.source==from then claim.source=to end
  if claim.destination==from then claim.destination=to end
 end
 book.accounts[from]=nil
end
local function depot(w,markets,id)
 local old=w.buildings[id]
 -- Use a depot on the same connected street. A second, disconnected town
 -- must keep its goods and live carriers on its own side of the map.
 local tree=Space.RoadTree(w.spatial,old.entrance)
 local first
 local choices=C.Keys(w.buildings)
 if w.warehouseId then table.insert(choices,1,w.warehouseId)end
 for _,bid in ipairs(choices)do
  local b=w.buildings[bid]
  if b and not markets[bid]and b.state=='complete'and tree and Space.TreeRoute(tree,b.entrance)then
   if b.type=='htStore'then return b end
   if not first or b.type=='htMoneyHouse'then first=b end
  end
 end
 if first then first.legacyFreightDepot=true;return first end
 -- An isolated custom settlement keeps a real warehouse with its original
 -- frontage. Prefer the standard warehouse footprint when the plot fits it.
 local original=markets[id].layout
 local layout=C.Layout({type='htStore',geometryVersion=old.geometryVersion})
 local x,y=old.entrance.x-layout.door.x,old.entrance.y-layout.door.y-1
 if not Space.CanPlace(w.spatial,layout,x,y)then
  local nearest,distance
  for _,r in pairs(w.roads)do
   if tree and tree.parents[Space.Key(r.x,r.y)]~=nil then
    local xx,yy=r.x-layout.door.x,r.y-layout.door.y-1
    local d=math.abs(xx-x)+math.abs(yy-y)
    if (not distance or d<distance or d==distance and (yy<nearest.y or yy==nearest.y and xx<nearest.x))
        and Space.CanPlace(w.spatial,layout,xx,yy)then
     nearest={x=xx,y=yy};distance=d
    end
   end
  end
  if nearest then x,y=nearest.x,nearest.y
  else layout=original;x,y=old.x,old.y;old.legacyWarehouseLayout=layout end
 end
 old.type='htStore';old.x,old.y=x,y;old.state='complete';old.required=nil;old.recipeIndex=1;old.phase='仓储收发'
 w.spatial.buildings[id]={id=id,x=x,y=y,layout=layout}
 old.entrance=Space.Street(w.spatial.buildings[id])
 if not w.warehouseId or markets[w.warehouseId]then w.warehouseId=id end
 return old
end
local function releaseDoor(u,b)
 u.x,u.y=b.entrance.x,b.entrance.y
 u.hidden=nil;u.inside=nil;u.inBuildingId=nil;u.inDoorway=nil;u.doorHouseId=nil;u.scheme1DoorPose=nil
end
function M.Apply(w)
 local markets={}
 for id,b in pairs(w.buildings)do
  if b.type=='htMarket'then markets[id]={entrance={x=b.entrance.x,y=b.entrance.y},layout=w.spatial.buildings[id].layout} end
  if (b.type=='htStore' or b.type=='htMarket')and(b.designPersonId or b.workerId)then releaseResident(w,b)end
 end
 if not next(markets)then return end
 local depots={}
 for _,id in ipairs(C.Keys(markets))do
  w.spatial.buildings[id]=nil
  local to=depot(w,markets,id);depots[id]=to.id;local destination='b:'..to.id
  for _,prefix in ipairs({'b:','work:','output:'})do merge(w.book,prefix..id,destination)end
  to.inventory=w.book.accounts[destination].stock
  if id~=to.id then w.buildings[id]=nil end
  for _,name in ipairs({'workflowTown','buildingAnimationReview','buildingTownReview','buildingDesignReview'})do
   local review=w[name]
   if review and id~=to.id then
    removeId(review.buildingIds,id)
    for _,group in ipairs(review.groups or{})do removeId(group.buildingIds,id)end
   end
  end
 end
 if w.mapPlan and w.mapPlan.buildings then
  for i=#w.mapPlan.buildings,1,-1 do
   if w.mapPlan.buildings[i].kind=='htMarket'then table.remove(w.mapPlan.buildings,i)end
  end
 end
 for _,u in pairs(w.units)do
  if markets[u.constructionId]then
   u.constructionId=nil;u.action='idle';u.state='idle';u.route=nil
  end
  local j=u.job
  if j and(markets[j.sourceId]or markets[j.destId])then
   local c=assert(w.book.claims[j.claim])
   local oldDoor=j.door and markets[j.door.buildingId]
   if oldDoor then releaseDoor(u,oldDoor);j.door=nil;j.task=nil end
   if markets[j.sourceId]then
    if j.phase=='pickup'then j.phase=c.state=='reserved'and'source'or'destination';j.task=nil end
    j.sourceId=depots[j.sourceId]
   end
   if markets[j.destId]then
    if j.phase=='putdown'and c.state=='carried'then j.phase='destination';j.task=nil end
    j.destId=depots[j.destId]
   end
   if oldDoor and c.state=='delivered'then w.book.claims[c.id]=nil;u.job=nil;u.route=nil;u.action='idle'
   else
    if oldDoor then j.phase=c.state=='reserved' and 'source' or 'destination' end
    j.replanFreight=true
   end
  end
 end
 w.navigationRevision=(w.navigationRevision or 0)+1
end
return M
