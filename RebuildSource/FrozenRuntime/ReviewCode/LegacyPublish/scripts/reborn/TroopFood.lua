-- Field rations use the carrier ledger and the soldier's moving position.
local Book=require('reborn.StockBook')
local C=require('reborn.Catalog')
local Space=require('reborn.Space')
local F={}
local constants=C.definitions.constants
local full=constants.UNIT_MAX_CONDITION or 2700
local threshold=full*(constants.TROOPS_FEED_MAX or .55)
local pace=constants.UNIT_CONDITION_PACE or 10
local foods=C.definitions.chinese.foodWares
local function meter(w,key)
 w.metrics[key]=(w.metrics[key]or 0)+1
end
function F.Spend(w)
 if w.tick%pace~=0 then return end
 for _,g in pairs(w.squads)do for _,id in ipairs(g.unitIds)do
  local u=w.units[id]
  if u and u.alive then u.condition=math.max(0,(u.condition or full)-1)end
 end end
end
function F.Requests(w)
 local requests={}
 for _,gid in ipairs(C.Keys(w.squads))do
  for _,id in ipairs(w.squads[gid].unitIds)do
   local u=w.units[id]
   if u and u.alive and (u.condition or full)<threshold and not u.rationClaim then requests[#requests+1]=u end
  end
 end
 return requests
end
local function cell(u)return{x=math.floor(u.x+.5),y=math.floor(u.y+.5)}end
local function near(a,b)return (a.x-b.x)^2+(a.y-b.y)^2<=.35^2 end
function F.Route(w,from,to)
 local p=cell(to)
 local route=Space.Route(w.spatial,cell(from),p,false)
 if route and (to.x~=p.x or to.y~=p.y)then route[#route+1]={x=to.x,y=to.y}end
 return route
end
function F.Assign(w,serf,troops,supplies,sourceRoute)
 for i,target in ipairs(troops)do
  for _,ware in ipairs(foods)do
   for _,src in ipairs(supplies[ware]or{})do
    if Book.Available(w.book,'b:'..src.id,ware)>0 then
     local first=sourceRoute(w,serf,src.entrance)
     local final=first and F.Route(w,src.entrance,target)
     if final then
      local dest='ration:'..target.id
      if not w.book.accounts[dest]then assert(Book.Open(w.book,dest,'ration'))end
      local claim=assert(Book.Reserve(w.book,'b:'..src.id,dest,ware,1))
      target.rationClaim=claim
      serf.job={sourceId=src.id,claim=claim,targetUnitId=target.id,phase='source',deliveryRoute=final,rationCell=cell(target)}
      serf.route=Space.AlignRoute(serf,first);serf.routeIndex=1
      table.remove(troops,i);meter(w,'rationOrders')
      return true
     end
    end
   end
  end
 end
end
function F.Ready(w,serf)
 local j=serf.job;local target=w.units[j.targetUnitId]
 if not target or not target.alive then return false end
 return near(serf,target)
end
function F.Approach(w,serf,move)
 local j=serf.job;local target=w.units[j.targetUnitId]
 if not target or not target.alive then return false end
 if near(serf,target)then serf.route=nil;return true end
 local goal=cell(target)
 if not serf.route or not j.rationCell or j.rationCell.x~=goal.x or j.rationCell.y~=goal.y then
  if w.tick<(j.nextRationRoute or 0) then return false end
  j.nextRationRoute=w.tick+4
  local path=F.Route(w,serf,target)
  if not path then serf.route=nil;serf.action='idle';return false end
  j.rationCell=goal;serf.route=Space.AlignRoute(serf,path);serf.routeIndex=1
 end
 move(serf)
 return near(serf,target)
end
function F.Complete(w,serf)
 local j=serf.job;local t=w.units[j.targetUnitId];local c=w.book.claims[j.claim]
 assert(c.state=='delivered' and t.rationClaim==c.id)
 assert(Book.Consume(w.book,c.destination,c.ware,c.count,'搬运工向部队交付口粮'))
 t.condition=full;t.rationClaim=nil;t.lastRation={tick=w.tick,carrier=serf.id,ware=c.ware}
 meter(w,'troopMeals')
end
function F.Recover(w,serf)
 local j=serf.job;local t=w.units[j.targetUnitId];local c=w.book.claims[j.claim]
 if t and t.alive or c.state=='delivered'then return end
 if t then t.rationClaim=nil end
 if c.state=='reserved'then
  assert(Book.Cancel(w.book,c.id));w.book.claims[c.id]=nil;serf.job=nil;serf.route=nil
  local inside=j.door and w.buildings[j.door.buildingId]
  if inside then serf.x,serf.y=inside.entrance.x,inside.entrance.y end
  serf.hidden=nil;serf.inside=nil;serf.inBuildingId=nil;serf.inDoorway=nil;serf.doorHouseId=nil;serf.scheme1DoorPose=nil
 elseif c.state=='carried'then
  local b=w.buildings[w.warehouseId]or w.buildings[j.sourceId]
  local path=b and F.Route(w,serf,b.entrance)
  if not path then return end
  assert(Book.Retarget(w.book,c.id,'b:'..b.id))
  j.targetUnitId=nil;j.destId=b.id;j.deliveryRoute=path
  if not j.door then j.phase='destination';serf.route=Space.AlignRoute(serf,path);serf.routeIndex=1 end
 end
end
return F
