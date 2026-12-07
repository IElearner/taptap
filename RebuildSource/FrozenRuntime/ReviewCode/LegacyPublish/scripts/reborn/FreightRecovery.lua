-- A dead carrier drops the very same ledger item. A living porter must retrieve it.
local C=require('reborn.Catalog')
local Book=require('reborn.StockBook')
local Space=require('reborn.Space')
local F={}
function F.OnDeath(w,u)
 local home=w.buildings[u.workplaceId];local j=u.job or (home and home.workerJob)or u.recoveryJob
 local c=j and j.claim and w.book.claims[j.claim]
 local a=home and home.workflowActor
 if a then
  local instructions={};for _,id in ipairs(a.inputClaims or{})do instructions[id]=true end
  if a.outClaim then instructions[a.outClaim]=true end
  if a.carryClaim then instructions[a.carryClaim]=true end
  for id in pairs(instructions)do local owned=w.book.claims[id]
   if owned and owned.state=='reserved'then assert(Book.Cancel(w.book,id));w.book.claims[id]=nil
   elseif owned and owned.state=='carried'then c=owned end
  end
 end
 if c and w.book.claims[c.id]then
  local target=j and w.units[j.targetUnitId];if target and target.rationClaim==c.id then target.rationClaim=nil end
  if c.state=='reserved'then assert(Book.Cancel(w.book,c.id))
  elseif c.state=='carried'or c.state=='stranded'then
   local inside=w.buildings[u.inBuildingId or u.doorHouseId];local pos=inside and inside.entrance or u
   local key='ground:'..u.id..':'..c.id;assert(Book.Open(w.book,key,'ground'))
   assert(Book.Drop(w.book,c.id,key))
   w.droppedFreight=w.droppedFreight or{}
   w.droppedFreight[key]={x=math.floor(pos.x+.5),y=math.floor(pos.y+.5),ware=c.ware,count=c.count}
  end
  w.book.claims[c.id]=nil
 end
 if home then
  if home.workflowActor then
   home.workflowActor=nil;home.workflowPresentationVersion=nil
  end
  home.workerId=nil;home.workVersion=nil;home.workerJob=nil
 end
 u.job=nil;u.commute=nil;u.carry=nil;u.route=nil;u.workplaceId=nil;u.recoveryJob=nil;u.scheme1DoorPose=nil
end
function F.Update(w,api)
 if not w.droppedFreight or not next(w.droppedFreight)then return end
 local store=w.buildings[w.warehouseId];if not store then return end
 for _,id in ipairs(w.carriers)do local u=w.units[id];local j=u.recoveryJob
  if u.alive and not(u.job or u.meal or u.commute)then
   if not j then
    for _,key in ipairs(C.Keys(w.droppedFreight))do local d=w.droppedFreight[key]
     if Book.Available(w.book,key,d.ware)>0 and api.route(w,d,store.entrance,false)and api.setRoute(w,u,d,false)then
      j={claim=assert(Book.Reserve(w.book,key,'b:'..store.id,d.ware,d.count)),key=key,phase='toGround'};u.recoveryJob=j;break
     end
    end
   end
   if j then
    local d=w.droppedFreight[j.key]
    if j.phase=='toGround'and api.move(u)then
     assert(Book.Pickup(w.book,j.claim,'u:'..id));u.carry={ware=d.ware,quantity=d.count};j.phase='toStore';u.route=nil
    elseif j.phase=='toStore'then
     if u.route or api.setRoute(w,u,store.entrance,false)then
      if api.move(u)then
       -- The ordinary door task performs and records the final shelf handoff.
       u.recoveryJob=nil;u.job={phase='destination',claim=j.claim,destId=store.id};w.droppedFreight[j.key]=nil
      end
     end
    end
   end
  end
 end
end
return F
