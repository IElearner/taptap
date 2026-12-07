-- SPDX-License-Identifier: AGPL-3.0-only
local D=require('data.Definitions');local N=require('sim.Navigation');local B=require('sim.logistics.Bids')
local R=require('sim.economy.Runtime')
local Reserves=require('sim.WarehouseReserves')
local M={}
-- KaM keeps bid heaps and route-cost work lists between dispatches. These
-- buffers are transient; no candidate or authoritative reference survives release.
local workspaces={}
local function clear(t)for k in pairs(t)do t[k]=nil end end
local function acquire(kind)
 local work=workspaces[kind]
 if not work or work.busy then
  work={ordered={},candidates={},paths={},sourceLeft={},demandLeft={},rows={}}
  if not workspaces[kind]then workspaces[kind]=work end
 end
 work.busy=true;return work
end
local function rowAt(work,index)
 local row=work.rows[index]
 if not row then row={};work.rows[index]=row end
 return row
end
local function release(work,used)
 clear(work.ordered);clear(work.candidates);clear(work.paths)
 clear(work.sourceLeft);clear(work.demandLeft)
 for i=1,used do clear(work.rows[i])end
 -- Ordinary crowds reuse their rows; unusually large bid matrices do not
 -- permanently retain one object for every pair ever considered.
 for i=#work.rows,513,-1 do work.rows[i]=nil end
 work.busy=false
end
local function bufferRow(buffer,name,index)
 if not buffer then return{}end
 local pool=buffer[name];if not pool then pool={};buffer[name]=pool end
 local row=pool[index];if not row then row={};pool[index]=row else clear(row)end
 return row
end
local function finishBuffer(buffer,name,count)
 if not buffer then return end
 local pool=buffer[name]or{}
 for i=count+1,#pool do clear(pool[i])end
 for i=#pool,513,-1 do pool[i]=nil end
end
local function keys(t)local a={}for k in pairs(t or{})do a[#a+1]=k end table.sort(a);return a end
local foodWares=(D.chinese or{}).foodWares or (D.houses.htInn or{}).inputTypes or{}
local function actual(w,u)if u.inBuildingId and w.buildings[u.inBuildingId]then return N.Entrance(w,w.buildings[u.inBuildingId])end;return u end
local function key(d)return d.destKind and(d.destKind..':'..tostring(d.destKey or d.targetUnitId))or('house:'..d.d.id)end
function M.Demands(w,bs,sites,api,existing,buffer)
 local work=acquire('demands')
 local out=buffer and buffer.demands or{}
 if buffer then buffer.demands=out;clear(out)end
 local stocked=work.sourceLeft
 local goals
 for _,s in ipairs(bs)do if s.state=='complete'then
  for ware,n in pairs(s.inventory or{})do
   if n>0 and R.OffersWare(s,ware)then stocked[ware]=true end
  end
 end end
 if existing then stocked[existing.ware]=true end
 for _,d in ipairs(bs)do
  local needed=work.demandLeft;clear(needed);for ware in pairs((D.houses[d.type]or{}).inputs or{})do needed[ware]=true end
  for ware in pairs(d.stockTargets or{})do needed[ware]=true end
  for ware in pairs(d.construction and d.construction.required or{})do needed[ware]=true end
  if d.type=='htSchool'then needed.wtCopper=true end
  if d.type=='htMoneyHouse'then for ware in pairs(require('sim.Exchange').Inputs(d))do needed[ware]=true end end
  local spec=((D.houses[d.type]or{}).inventory or{})
  if d.state=='complete'and(d.type=='htStore'or d.type=='htBarracks')then for _,ware in ipairs(spec.acceptedWares or{})do if stocked[ware]then needed[ware]=true end end end
  local neededKeys=work.ordered;clear(neededKeys);for ware in pairs(needed)do neededKeys[#neededKeys+1]=ware end;table.sort(neededKeys)
  for _,ware in ipairs(neededKeys)do
   local storage=d.state=='complete'and d.type=='htStore'
   local warfare=d.state=='complete'and d.type=='htBarracks'
   local manual=d.stockTargets and d.stockTargets[ware]
   local cap=warfare and manual==nil and api.capacity(d,ware)or api.target(d,ware)
   local supplied=(d.inventory[ware]or 0)+(d.reservedIn[ware]or 0)
   if existing and existing.destReserved and existing.destId==d.id and existing.ware==ware and not existing.destKind then supplied=supplied-(existing.quantity or 1) end
   local amount=cap-supplied
   if d.state~='destroyed'and d.enabled~=false and amount>0 then
    local row=bufferRow(buffer,'demandRows',#out+1)
    row.d,row.ware,row.amount,row.importance,row.storage,row.warfare=d,ware,amount,api.importance(d,ware),storage,warfare
    if storage and manual==nil then
     goals=goals or Reserves.Snapshot(w)
     local goal=goals[d.id]and goals[d.id][ware]or 0
     row.reserveDeficit=math.max(0,goal-supplied)
    end
    out[#out+1]=row
   end
  end
 end
 for _,p in ipairs(sites)do
  local worker=api.workerTarget(w,p)
  if worker then for _,ware in ipairs(keys(p.construction and p.construction.required))do
   local amount=api.target(p,ware)-(p.inventory[ware]or 0)-(p.reservedIn[ware]or 0)
   if existing and existing.destReserved and existing.destKind==p.logisticsKind and existing.destKey==p.logisticsKey and existing.ware==ware then amount=amount+(existing.quantity or 1) end
   if amount>0 then
    local row=bufferRow(buffer,'demandRows',#out+1)
    row.d,row.ware,row.amount,row.importance,row.worker=p,ware,amount,1,true
    row.destKind,row.destKey,row.targetUnitId,row.workerTaskKey=p.logisticsKind,p.logisticsKey,worker.unitId,worker.taskKey
    out[#out+1]=row
   end
  end end
 end
 local ids=work.candidates;for id in pairs(w.units)do ids[#ids+1]=id end;table.sort(ids)
 for _,id in ipairs(ids)do local u=w.units[id]
  local own=existing and existing.destKind=='unit'and existing.targetUnitId==u.id
  local campId=rawget(w,'_settlementCampId')
  local friendly=campId and u.team=='enemy'and u.campId==campId or not campId and(u.team or'player')=='player'
  if u.alive and(D.units[u.type]or{}).isSoldier and friendly and(not u.foodDeliveryId or own)and(u.condition<(D.constants.UNIT_MAX_CONDITION or 2700)*(D.constants.TROOPS_FEED_MAX or .55)or own)then
   for _,ware in ipairs(foodWares)do
    local row=bufferRow(buffer,'demandRows',#out+1)
    row.d,row.ware,row.amount,row.importance,row.soldier,row.destKind,row.targetUnitId=u,ware,1,3,true,'unit',u.id
    out[#out+1]=row
   end
  end
 end
 for _,d in ipairs(out)do d.key=key(d)..':'..d.ware;d.group=(d.soldier and('food:'..d.targetUnitId)or d.key)end
 table.sort(out,function(a,b)return a.key<b.key end)
 finishBuffer(buffer,'demandRows',#out);release(work,0);return out
end
function M.Endpoint(w,d)
 if d.soldier or d.worker then local u=w.units[d.targetUnitId];return u and{x=u.x,y=u.y}end
 return N.Entrance(w,d.d)
end
function M.Build(w,bs,demands,api,held,reservedOffer,buffer)
 local work=acquire('build')
 local warfareWares=work.sourceLeft
 for _,d in ipairs(demands)do if d.warfare then
  local component=N.RoadComponent(w,N.Entrance(w,d.d))
  if component then
   local networks=warfareWares[d.ware]or{};warfareWares[d.ware]=networks;networks[component]=true
  end
 end end
 local goals,regions
 local bids=buffer and buffer.bids or{};local offers=buffer and buffer.offers or{}
 if buffer then buffer.bids=bids;buffer.offers=offers;clear(bids);for _,rows in pairs(offers)do clear(rows)end end
 local offerCount=0
 local tuitionBudget=require('sim.Exchange').UncommittedCash(w)
 if reservedOffer and reservedOffer.sourceReserved and reservedOffer.ware=='wtCopper'then
  local prior=w.buildings[reservedOffer.destId]
  if prior and prior.type=='htSchool'then tuitionBudget=tuitionBudget+(reservedOffer.quantity or 1) end
 end
 if held then
  local s={id=held.sourceId,type='htNone',state='complete',inventory={[held.ware]=held.quantity or 1},reservedOut={}}
  offerCount=1;local row=bufferRow(buffer,'offerRows',1);row.s,row.count,row.from=s,held.quantity or 1,held.position
  local rows=offers[held.ware]or{};offers[held.ware]=rows;rows[1]=row
 else
  -- Only stocked output wares can form an offer. Build this once per dispatch
  -- rather than scanning every building again for every destination/ware.
  for _,s in ipairs(bs)do if s.state=='complete'then
   for ware,n in pairs(s.inventory or{})do
    if n>0 and R.OffersWare(s,ware)then
     local count=api.free(s,ware)
     if reservedOffer and reservedOffer.sourceReserved and reservedOffer.sourceId==s.id and reservedOffer.ware==ware then count=count+(reservedOffer.quantity or 1)end
     if count>0 then
      offerCount=offerCount+1;local row=bufferRow(buffer,'offerRows',offerCount)
      row.s,row.count,row.from=s,count,N.Entrance(w,s)
      local rows=offers[ware]or{};offers[ware]=rows;rows[#rows+1]=row
     end
    end
   end
  end end
 end
 for _,d in ipairs(demands)do
  local endpoint=M.Endpoint(w,d)
  for _,offer in ipairs(offers[d.ware]or{})do local s,count=offer.s,offer.count
   if not held and d.ware=='wtCopper'and d.d.type=='htSchool'then count=math.min(count,tuitionBudget)end
   -- Explicit imports arrive at the money house and join ordinary real hauling.
   -- Tuition and trade inputs use the same physical routes and reservations.
   -- A configured warehouse keeps its requested stock when supplying another
   -- warehouse. Use free stock so parallel reservations cannot spend it twice.
   if not held and s.type=='htStore'and d.storage then
    local sourceLimit=s.stockTargets and s.stockTargets[d.ware]
    if d.reserveDeficit~=nil then
     if d.reserveDeficit==0 or s.enabled==false then count=0
     else
      if not goals then goals,regions=Reserves.Snapshot(w)end
      local sourceGoal=goals[s.id]and goals[s.id][d.ware]or 0
      if not regions[s.id]or regions[s.id]~=regions[d.d.id]then count=0
      else count=math.min(d.reserveDeficit,math.max(0,count-(sourceLimit or sourceGoal)))end
     end
    else
     count=math.max(0,count-(sourceLimit or 0))
    end
   end
   local compatible=count>0 and(not held or d.amount>=(held.quantity or 1))and(held or s.id~=d.d.id or d.worker or d.soldier)
   local militaryDemand=d.storage and warfareWares[d.ware]
   if militaryDemand and militaryDemand[N.RoadComponent(w,offer.from)]then compatible=false end
   if compatible then
    local from=offer.from;local road=not(d.worker or d.soldier)
    local path,connected
    if endpoint then
     if road then connected=N.RoadConnected(w,from,endpoint)
     else path=N.ApproachRoute(w,from,endpoint)end
    end
    if not path and not connected and held and road and endpoint then
     if held.transportMode=='groundRecovery'then path=N.SourceRoute(w,from,endpoint)
     elseif held.transportMode=='mobileRecovery'then path=N.SourceRoute(w,from,endpoint,true)end
    end
    if path or connected then
     local c=bufferRow(buffer,'bidRows',#bids+1)
     c.basic,c.s,c.d,c.ware=held~=nil,s,d.d,d.ware
     c.offerCount,c.availableCount,c.importance=held and 1 or(s.inventory[d.ware]or 0),count,d.importance
     c.key,c.demand,c.from,c.to=d.key..':source:'..tostring(s.id),d,from,endpoint
     c.path,c.pathDeferred,c.roadOnly=path,connected and not path,road
     c.storage,c.warfare,c.soldier,c.worker=d.storage,d.warfare,d.soldier,d.worker
     c.doesOrders=(D.houses[d.d.type]or{}).needsPlayerOrder
     c.emergencyFood=d.emergencyFood
     c.reserveDeficit=d.reserveDeficit
     c.reserveTransfer=not held and s.type=='htStore'and d.storage and d.reserveDeficit~=nil
     c.addition,c.replacement=B.Addition(w,c)
     -- Scarce ordered-ware bids use their original distribution ratio instead
     -- of route cost; preserve that ratio while aging ordinary routes.
     if not c.replacement then c.addition=c.addition-(d.waitCostCredit or 0)end
     c.baseCost=(c.replacement or B.Distance(from,endpoint))+c.addition;bids[#bids+1]=c
    end
   end
  end
 end
 finishBuffer(buffer,'bidRows',#bids);finishBuffer(buffer,'offerRows',offerCount);release(work,0)
 return bids
end
function M.Count(bids)
 local work=acquire('count')
 local sourceLeft,demandLeft,ordered=work.sourceLeft,work.demandLeft,work.ordered
 local n=0
 for _,c in ipairs(bids)do
  local sk=tostring(c.s.id)..':'..c.ware
  sourceLeft[sk]=c.availableCount;demandLeft[c.demand.group]=c.demand.amount
  ordered[#ordered+1]=c
 end
 table.sort(ordered,function(a,b)return a.importance>b.importance or a.importance==b.importance and a.key<b.key end)
 for _,c in ipairs(ordered)do local sk=tostring(c.s.id)..':'..c.ware;local dk=c.demand.group
  local take=math.min(sourceLeft[sk]or 0,demandLeft[dk]or 0)
  n=n+take;sourceLeft[sk]=(sourceLeft[sk]or 0)-take;demandLeft[dk]=(demandLeft[dk]or 0)-take
 end
 release(work,0);return n
end
local function accuratePath(w,c)
 if c.pathDeferred then
  c.path=N.FindShared(w,c.from,c.to,true);c.pathDeferred=nil
  assert(c.path,'connected road bid lost its route during synchronous dispatch')
 end
 return c.path
end
function M.Choose(w,bids,u,api)
 local work=acquire('bid')
 local ordered,candidates,sourcePaths=work.ordered,work.candidates,work.paths
 local origin=u and actual(w,u)
 for i,c in ipairs(bids)do
  local v=rowAt(work,i)
  v.candidate=c;v.importance=c.importance;v.key=c.key
  v.cost=c.baseCost+(u and B.Distance(origin,c.from)or 0)
  ordered[#ordered+1]=v
 end
 table.sort(ordered,B.Less)
 -- Resolve supplier access only until the original first five reachable bids
 -- are known. Lower coarse candidates cannot enter that comparison.
 for _,v in ipairs(ordered)do
  local c=v.candidate;local path
  if u then
   local cached=sourcePaths[c.s.id]
   if cached==nil then cached=api.sourcePath(w,u,c.s)or false;sourcePaths[c.s.id]=cached end
   path=cached~=false and cached or nil
  end
  if not u or path then
   v.serfPath=path;candidates[#candidates+1]=v
   if #candidates==5 then break end
  end
 end
 if #candidates==1 then
  local v=candidates[1];local candidate,cost=v.candidate,v.cost
  release(work,#bids);return candidate,cost
 end
 local best
 for _,v in ipairs(candidates)do local c=v.candidate
  if v.importance==candidates[1].importance then
   v.cost=(c.replacement or B.RouteCost(c.from,c.to,accuratePath(w,c),true))+c.addition+(u and B.RouteCost(origin,c.from,v.serfPath,true)or 0)
   if not best or B.Less(v,best)then best=v end
  end
 end
 local candidate,cost=best and best.candidate,best and best.cost
 release(work,#bids);return candidate,cost
end
function M.ChooseSerf(w,c,serfs,api)
 local work=acquire('serf')
 local ordered,candidates=work.ordered,work.candidates
 for i,u in ipairs(serfs)do
  local v=rowAt(work,i);v.unit=u;v.importance=0;v.key=tostring(u.id);v.cost=B.Distance(actual(w,u),c.from)
  ordered[#ordered+1]=v
 end
 table.sort(ordered,B.Less)
 for _,v in ipairs(ordered)do
  local path=api.sourcePath(w,v.unit,c.s)
  if path then
   v.path=path;candidates[#candidates+1]=v
   if #candidates==5 then break end
  end
 end
 local best
 for _,v in ipairs(candidates)do
  if #candidates>1 then v.cost=B.RouteCost(actual(w,v.unit),c.from,v.path,true)end
  if not best or B.Less(v,best)then best=v end
 end
 local unit=best and best.unit;release(work,#serfs);return unit
end

return M
