local D=require('data.Definitions')
local N=require('sim.Navigation')
local W=require('sim.World')
local Deposits=require('sim.DepositBinding')
local C={}
local buildable={};for _,kind in ipairs(require('data.KamCatalog').buildMenu) do buildable[kind]=true end
local function integer(x) return type(x)=='number' and x==math.floor(x) end
local function key(x,y)return x..','..y end
local function free(w,x,y,site,knownFarmPlot)
 if not knownFarmPlot and not require('sim.Exploration').IsExplored(w,x,y)then return false end
 if not N.Passable(w,x,y,false,nil,site) then return false end
 if w.fields[key(x,y)] or w.roads[key(x,y)] then return false end
 for _,r in pairs((rawget(w,'_navigationWorld')or w).resources) do if r.x==x and r.y==y and (r.quantity or 0)>0 and not(site and site.allows[r.id]) then return false end end
 return true
end
-- KM_HandLocks: a completed/activated house unlocks its dependants permanently.
function C.Unlocked(w,kind)
 local h=D.houses[kind];if not h then return false end
 local required=h.unlockedBy
 if kind=='htStore' or not required or required=='htNone' then return true end
 if w.unlockedHouses and w.unlockedHouses[kind] then return true end
 for _,b in pairs(w.buildings) do if b.type==required and(b.team or'player')=='player'and (b.state=='complete' or b.completedOnce) then return true end end
 for _,ev in ipairs(w.events or {}) do if ev.kind=='buildingComplete' then local b=w.buildings[ev.destId];if b and b.type==required and(b.team or'player')=='player'then return true end end end
 return false,required
end
function C.RecordUnlocks(w)
 local unlocked={}
 for kind in pairs(buildable) do if C.Unlocked(w,kind) then unlocked[kind]=true end end
 w.unlockedHouses=w.unlockedHouses or {}
 for kind in pairs(unlocked) do w.unlockedHouses[kind]=true end
end
local function miningPlacement(w,b,entrance)
 if not (D.houses[b.type].gather and D.houses[b.type].gather.resource=='brine') and b.type~='htCoalMine' and b.type~='htGoldMine' and b.type~='htIronMine' then return true end
 local area=require('sim.Economy').MiningArea(w,b)
 if not area then return false,'矿区数据不可用' end
 local available=false
 for _,r in pairs(w.resources) do if (r.kind or r.type)==area.resourceKind and (r.quantity or 0)>0 and
  r.x>=area.x1 and r.x<=area.x2 and r.y>=area.y1 and r.y<=area.y2 then available=true;break end end
 if not available then return false,'采矿范围内没有未耗尽的'..area.resourceKind end
 -- Miners work inside; only the public house entrance needs a walkable route.
 -- Do not invent a requirement to walk onto the ore tile itself.
 for _,u in pairs(w.units) do if u.alive and u.team~='enemy' and N.Find(w,u,entrance,false) then return true end end
 for _,other in pairs(w.buildings) do if other.state=='complete' and N.Find(w,N.Entrance(w,other),entrance,false) then return true end end
 return false,'矿房入口没有可达通路'
end
function C.CanPlan(w,kind,x,y)
 if not D.houses[kind] or not buildable[kind] or not integer(x) or not integer(y) then return false,'无效建筑或坐标' end
 if not D.houses[kind].cost then return false,'原版建材数据尚未核实' end
 local unlocked,required=C.Unlocked(w,kind);if not unlocked then return false,'需要先完成 '..required end
 local b={type=kind,x=x,y=y}
 local site,problem=Deposits.Site(w,b);if problem then return false,problem end
 local cells=site and Deposits.Footprint(b)or N.Footprint(b)
 local heightOkay,heightWhy=require('sim.Terrain').CanBuild(w,b,cells);if not heightOkay then return false,heightWhy end
 for _,p in ipairs(cells) do if not free(w,p.x,p.y,site) then return false,'占地不可建设' end end
 local e=N.Entrance(w,b)
 if not N.Passable(w,e.x,e.y,false) then return false,'出入口被阻挡' end
 -- New structures must not seal existing public entrances.
 for _,other in pairs(w.buildings) do if other.state~='destroyed' then local oe=N.Entrance(w,other)
  for _,p in ipairs(cells) do if p.x==oe.x and p.y==oe.y then return false,'占用既有建筑入口' end end
 end end
 if site then
  local real=rawget(w,'_navigationWorld')or w
  local houses={};for id,h in pairs(real.buildings)do houses[id]=h end
  houses[-1]={id=-1,type=kind,x=x,y=y}
  local blocked={};for _,cell in ipairs(cells)do blocked[key(cell.x,cell.y)]='blocked' end
  local proposed=setmetatable({buildings=houses,terrain=setmetatable(blocked,{__index=real.terrain})},{__index=real})
  for _,other in pairs(w.buildings)do if other.state=='complete'and N.Find(proposed,N.Entrance(w,other),e,false)then return true,nil,site end end
  for _,u in pairs(w.units)do if u.alive and not u.inBuildingId and N.Find(proposed,u,e,false)then return true,nil,site end end
  return false,'矿场施工入口没有可达通路'
 end
 return miningPlacement(w,b,e)
end
function C.CanRoadEdit(w,c)
 if not integer(c.x)or not integer(c.y)then return false,'无效道路坐标'end
 local p=w.roads[key(c.x,c.y)];if not p then return false,'这里没有道路'end
 if not require('sim.Exploration').IsExplored(w,c.x,c.y)then return false,'需要先探索这里'end
 if type(p)=='table'and p.roadType=='bridge'then return false,'公共桥梁不使用普通道路拆除工具'end
 if c.kind=='upgradeRoad'then
  return false,'道路已统一为石砖路，无需升级'
 elseif c.kind~='demolishRoad'then return false,'无效道路操作'end
 return true
end
function C.CanPlanTile(w,c)
  if not integer(c.x) or not integer(c.y)then return false,'地块不可规划'end
  local knownFarmPlot=c.kind=='planField'and require('sim.FactionWorld').KnowsFarmPlot(w,c.buildingId,c.x,c.y,c.fieldKind)
  if not free(w,c.x,c.y,nil,knownFarmPlot) then return false,'地块不可规划' end
  local fieldKind
  if c.kind=='planField' then
   fieldKind=c.fieldKind=='wheat' and'corn' or c.fieldKind
   -- Older scripts selected the crop by its building. Keep that input working
   -- while new placement records the player's explicit crop choice.
   if not fieldKind and c.buildingId then
    local b=w.buildings[c.buildingId]
    fieldKind=b and b.type=='htFarm'and'corn'or b and b.type=='htVineyard'and'wine'or nil
   end
   if fieldKind~='corn'and fieldKind~='wine'then return false,'请选择麦田或葡萄田'end
  end
  local wine=fieldKind=='wine'
  local owner=c.kind=='planField'and w.buildings[c.buildingId]or nil
  local ownerId=owner and owner.state=='complete'and owner.type==(wine and'htVineyard'or'htFarm')and owner.id or nil
  if c.kind=='planRoad'and c.roadType and c.roadType~='stone'then return false,'只能修建石砖路'end
  local roadType=c.kind=='planRoad'and'stone'or nil
  return true,nil,fieldKind,ownerId,roadType
end
function C.CanFieldEdit(w,c)
 if c.kind~='demolishField'or not integer(c.x)or not integer(c.y)then return false,'无效农田操作'end
 if not w.fields[key(c.x,c.y)]then return false,'这里没有农田'end
 if not require('sim.Exploration').IsExplored(w,c.x,c.y)then return false,'需要先探索这里'end
 return true
end
-- Salvage is based on material actually hammered into this building, never promises.
function C.DemolitionRefund(b)
 local paid={}
 local function include(amounts)for ware,n in pairs(amounts or{})do paid[ware]=(paid[ware]or 0)+n end end
 if b.construction then include(b.construction.consumed)
 elseif b.state=='complete'or b.completedOnce then include((D.houses[b.type]or{}).cost)end
 include(b.demolitionInvestment)
 include(b.lastUpgradeConstruction and b.lastUpgradeConstruction.consumed)
 include(b.upgrade and b.upgrade.construction and b.upgrade.construction.consumed)
 local refund={};for ware,n in pairs(paid)do local amount=math.floor(n/2);if amount>0 then refund[ware]=amount end end
 return refund
end
local function demolitionStore(w,b)
 local chosen
 for id,s in pairs(w.buildings)do if s.id~=b.id and s.state=='complete'and(s.team or'player')=='player'and(s.type=='htStore'or s.type=='htMoneyHouse')and(not chosen or id<chosen.id)then chosen=s end end
 return chosen
end
function C.CanDemolish(w,b)
 if type(b)~='table'then b=w.buildings[b]end
 if not b or b.state=='destroyed'then return false,'建筑不存在'end
 if(b.team or'player')~='player'then return false,'只能拆除己方建筑'end
 for _,u in pairs(w.units)do
  if u.hungerTask and u.hungerTask.innId==b.id then return false,'仍有就餐者'end
  if u.retraining and(u.retraining.schoolId==b.id or b.retrainingUnitId==u.id)then return false,'请先取消转职'end
  local t=u.deliveryId and(w.deliveries or{})[u.deliveryId]
  if t and(t.sourceId==b.id or t.destId==b.id)and(u.inDoorway or u.inBuildingId or t.phase=='pickup'or t.phase=='putdown'or t.phase=='handoverWait'or t.phase=='enterSource'or t.phase=='exitSource'or t.phase=='enterDest'or t.phase=='exitDest')then return false,'请等待搬运工完成进出门和交接'end
  if u.inDoorway and u.doorHouseId==b.id then return false,'请等待入口人员离开'end
 end
 -- A real destination must exist even for an empty final store: refundable queues
 -- and incoming carried stock must also retain a home.
 if not demolitionStore(w,b)then return false,'需要保留另一座已建成仓库或钱庄接收库存与拆除返还'end
 return true
end
-- Discard unfinished recipe promises, but retain every already acquired real piece.
local function settleDemolitionWork(w,b,store)
 local R=require('sim.economy.Runtime');local owned={};local tasks={}
 local function remember(t)if t and t.id then owned[t.id]=true;tasks[t.id]=t end end
 remember(b.economyOrphan);for _,t in ipairs(b.economyOrphans or{})do remember(t)end
 for id in pairs(b.economyReservations or{})do owned[id]=true end
 local function deposit(carry,source,u)
  store.inventory[carry.ware]=(store.inventory[carry.ware]or 0)+1
  R.Event(w,'transfer',carry.ware,1,source,store.id,u,'demolition acquired raw cargo returned instantly')
  w.events[#w.events].instanceId=carry.instanceId
 end
 for _,u in pairs(w.units)do
  if u.task and u.task.buildingId==b.id then remember(u.task)end
  if(u.workplaceId==b.id or u.task and u.task.buildingId==b.id)and u.carry and u.carry.raw then deposit(u.carry,u.id,u);u.carry=nil end
 end
 for _,t in pairs(tasks)do local drop=t.dropId and(w.economyDrops or{})[t.dropId]
  if drop and drop.state=='ground'and drop.carry then deposit(drop.carry,drop.id);drop.carry=nil;drop.state='recovered' end
 end
 for _,collection in ipairs({w.resources,w.fields})do for _,r in pairs(collection or{})do if owned[r.economyReservedBy]then r.economyReservedBy=nil end end end
 for k,id in pairs(w.economyPlantSites or{})do if owned[id]then w.economyPlantSites[k]=nil end end
end
function C.Apply(w,c)
 if type(c)~='table' or type(c.kind)~='string' then return false,'无效命令' end
 if c.kind=='demolishField'then
  local okay,why=C.CanFieldEdit(w,c);if not okay then return false,why end
  local k=key(c.x,c.y);local p=w.fields[k]
  require('sim.Logistics').RemoveSite(w,'field',k)
  for _,u in pairs(w.units)do local t=u.task
   if t and t.kind=='field'and t.key==k then
    u.task=nil;u.path=nil;u._pathTarget=nil;u.waitReason=nil;u._constructionAccessId=nil;u.state='idle';u.action='idle'
    if u.visualAnimation and u.visualAnimation.owner=='construction'then u.visualAnimation=nil end
   elseif t and t.kind=='gather'and t.resourceId==k and not t.acquired then
    require('sim.Economy').CancelUnit(w,u,'农田已拆除');u.waitReason=nil;u.state='idle';u.action='idle';u.visualAnimation=nil
   end
  end
  for ware,n in pairs(p.inventory or{})do for _=1,n do
   local id=w.nextId;w.nextId=id+1;w.groundCargo=w.groundCargo or{}
   w.groundCargo[id]={id=id,x=c.x,y=c.y,state='ground',carry={ware=ware,quantity=1,instanceId='field-demolition:'..id}}
  end end
  w.fields[k]=nil;N.Invalidate(w)
  w.events[#w.events+1]={tick=w.tick,kind='fieldDemolished',x=c.x,y=c.y};return true
 end
 if c.kind=='cancelTrade'and w.buildings[c.buildingId]and(w.buildings[c.buildingId].team or'player')~='player'then return false,'只能操作己方钱庄'end
 if c.kind=='cancelTrade'then return require('sim.Exchange').Cancel(w,w.buildings[c.buildingId],c.orderId)end
 if c.kind=='buyResource'then return require('sim.Exchange').Buy(w,w.buildings[c.buildingId],c.ware,c.count)end
 if c.kind=='sellResource'then return require('sim.Exchange').Sell(w,w.buildings[c.buildingId],c.ware,c.count)end
 if c.kind=='researchTechnology'then return require('sim.Upgrades').Research(w,w.buildings[c.buildingId],c.technologyId or c.id)end
 if c.kind=='upgradeBuilding'then return require('sim.Upgrades').Request(w,w.buildings[c.buildingId])end
 if c.kind=='cancelBuildingUpgrade'then return require('sim.Upgrades').Cancel(w,w.buildings[c.buildingId])end
 if c.kind=='cancelQueuedUnit'then return require('sim.economy.People').CancelQueued(w,w.buildings[c.buildingId],c.index)end
 if c.kind=='retrainUnit'then return require('sim.Retraining').Request(w,w.units[c.unitId],w.buildings[c.buildingId],c.unitType)end
 if c.kind=='cancelRetraining'then return require('sim.Retraining').Cancel(w,w.units[c.unitId],'主动取消转职')end
 if c.kind=='upgradeRoad'or c.kind=='demolishRoad'then
  local okay,why=C.CanRoadEdit(w,c);if not okay then return false,why end
  local k=key(c.x,c.y);local p=w.roads[k]
  require('sim.Logistics').RemoveSite(w,'road',k,true)
  for _,u in pairs(w.units)do if u.task and u.task.kind=='road'and u.task.key==k then
   u.task=nil;u.path=nil;u.waitReason=nil;u._constructionAccessId=nil;u.state='idle';u.action='idle'
   if u.visualAnimation and u.visualAnimation.owner=='construction'then u.visualAnimation=nil end
  end end
  w.roads[k]=nil;N.Invalidate(w)
  w.events[#w.events+1]={tick=w.tick,kind='roadDemolished',x=c.x,y=c.y};return true
 elseif c.kind=='planBuilding' then
  local ok,why,site=C.CanPlan(w,c.houseType,c.x,c.y);if not ok then return false,why end
  local b=W.AddBuilding(w,c.houseType,c.x,c.y,false);if site then Deposits.Claim(w,b,site)end
  return true,b.id
 elseif c.kind=='planRoad' or c.kind=='planField' then
  local valid,why,fieldKind,ownerId,roadType=C.CanPlanTile(w,c)
  if not valid then return false,why end
  local collection=c.kind=='planRoad' and w.roads or w.fields
  local wine=fieldKind=='wine'
  local required=c.kind=='planRoad'and{}or(wine and{wtTimber=1}or{})
  collection[key(c.x,c.y)]={x=c.x,y=c.y,state='planned',roadType=roadType,buildingId=ownerId,kind=fieldKind,inventory={},reservedIn={},reservedOut={},construction={required=required,delivered={},consumed={}}};N.Invalidate(w);return true
 end
 local b=w.buildings[c.buildingId]
 if not b or b.state=='destroyed' then return false,'建筑不存在' end
 if c.kind=='setEnabled' then
  if type(c.enabled)~='boolean' then return false,'无效开关' end
  b.enabled=c.enabled
  if b.type=='htStore'or b.type=='htBarracks'then require('sim.WarehouseReserves').Invalidate(w)end
  return true
 elseif c.kind=='setStockTarget' then
  if not D.wares[c.ware] or c.auto~=nil and type(c.auto)~='boolean' then return false,'无效数量或货物' end
  if c.auto then
   if b.stockTargets then b.stockTargets[c.ware]=nil end
   if b.type=='htStore'then require('sim.WarehouseReserves').Invalidate(w)end
   return true
  end
  if not integer(c.count) or c.count<0 or c.count>(D.constants.MAX_WARES_ORDER or 999) then return false,'无效数量或货物' end
  b.stockTargets=b.stockTargets or {};b.stockTargets[c.ware]=c.count
  if b.type=='htStore'then require('sim.WarehouseReserves').Invalidate(w)end
  return true
 elseif c.kind=='setOrder' then
  if not D.wares[c.ware] or not integer(c.count) or c.count<0 or c.count>(D.constants.MAX_WARES_ORDER or 999) then return false,'无效数量或货物' end
  if not (D.houses[b.type].outputs or {})[c.ware] then return false,'建筑不生产该货物' end
  b.orders[c.ware]=c.count
  return true
 elseif c.kind=='queueUnit' then
  if b.state~='complete' or not D.units[c.unitType] then return false,'无效招募' end
  local d=D.units[c.unitType]
  if b.type~='htSchool' and b.type~='htBarracks' and b.type~='htTownHall' then return false,'建筑不能招募' end
  if b.type=='htSchool' and not d.schoolTrainable then return false,'学校不能训练士兵' end
  if b.type=='htSchool' and #b.queue+(b.schoolJob and 1 or 0)>=D.constants.schoolQueueMax then return false,'训练队列已满' end
  if b.type=='htBarracks' and not d.equipment then return false,'兵营不能装备该职业' end
  if b.type=='htSchool'then return require('sim.economy.People').Enqueue(w,b,c.unitType)end
  b.queue[#b.queue+1]=c.unitType
  if b.type=='htBarracks'then require('sim.WarehouseReserves').Invalidate(w)end
  return true
 elseif c.kind=='demolish' then
  local okay,why=C.CanDemolish(w,b);if not okay then return false,why end
  local refund=C.DemolitionRefund(b);local store=demolitionStore(w,b)
  while b.tradeOrders and #b.tradeOrders>0 do require('sim.Exchange').Cancel(w,b)end
  C.RecordUnlocks(w)
  local workers={};for id,u in pairs(w.units)do if u.workplaceId==b.id then workers[id]=true end end
  settleDemolitionWork(w,b,store)
  require('sim.Economy').CancelBuilding(w,b)
  Deposits.Release(w,b)
  b.state='destroyed'
  -- Production reused the completed house's progress display. Once closed,
  -- retain its material history with the construction progress it represents.
  if b.construction and b.construction.version==2 then
   local total=0;for _,n in pairs(b.construction.required)do total=total+n*require('data.ConstructionRules').reservePerMaterial end
   b.progress=total>0 and b.construction.progressEffort/total or 1
  end
  require('sim.Logistics').RemoveBuilding(w,b,store)
  local R=require('sim.economy.Runtime')
  for ware,n in pairs(b.inventory or{})do if n>0 then store.inventory[ware]=(store.inventory[ware]or 0)+n;R.Event(w,'transfer',ware,n,b.id,store.id,nil,'demolition inventory returned instantly')end end
  for ware,n in pairs(refund)do store.inventory[ware]=(store.inventory[ware]or 0)+n;R.Event(w,'refund',ware,n,b.id,store.id,nil,'demolition material salvage 50%')end
  b.inventory={};b.reservedIn={};b.reservedOut={};b.workerId=nil;b.workerIds={};b.builderId=nil;b.builderIds={};b.upgrade=nil
  b.economyReservations={};b.economyOrphan=nil;b.economyOrphans=nil;b.production=nil
  N.Invalidate(w)
  for _,u in pairs(w.units)do
   if u.workplaceId==b.id then u.workplaceId=nil end
   if u.inBuildingId==b.id then u.inBuildingId=nil end
   if u.barracksId==b.id then u.barracksId=nil end
   if workers[u.id]or u.task and u.task.buildingId==b.id then u.task=nil;u.path=nil;u._pathTarget=nil;u._constructionAccessId=nil;u.waitReason=nil;u.state=u.alive and'idle'or'dead';u.action=u.alive and'idle'or'die';u.visualAnimation=nil end
  end
  w.events[#w.events+1]={tick=w.tick,kind='buildingDemolished',sourceId=b.id,destId=store.id,refund=refund}
  return true
 end
 return false,'未知命令'
end
return C
