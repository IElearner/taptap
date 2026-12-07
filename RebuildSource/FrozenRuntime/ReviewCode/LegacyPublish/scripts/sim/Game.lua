-- SPDX-License-Identifier: AGPL-3.0-only
local World=require('sim.World');local Codec=require('platform.Codec');local G={version=2,upstream='c24539fd4a992850c83cf1d0c78ea0fb5a532bb5'}
local FactionWorld=require('sim.FactionWorld')
local Settlements=require('sim.Settlements')
local Roads=require('sim.Roads')
require('sim.BuildingCombat').OnDestroy=require('sim.BuildingLifecycle').Destroy
local function count(t,fn)local n=0;for _,v in pairs(t or{})do if not fn or fn(v)then n=n+1 end end;return n end
function G.New(options)local w=World.New(options);w.upstream=G.upstream;w.saveVersion=G.version;w.messages=w.messages or{};w.stats=w.stats or{};w.stats.peakPopulation=count(w.units,function(u)return u.alive and(u.team or'player')~='enemy'end);Roads.Normalize(w);require('sim.Navigation').SetTraffic(w,true);return w end
-- Optional client-side timing probe. `now` returns monotonic milliseconds and
-- `record(stage, elapsedMs)` aggregates outside the saved world.
-- Resolve tick services once after module initialization, so cyclic command
-- dependencies retain their existing lazy loading order. Requiring inside the
-- per-person loop is costly on the sandboxed mobile runtime.
local services
local function tickServices()
 if not services then
  services={}
  for _,name in ipairs({'Upgrades','Hunger','Construction','Economy','Logistics','EnemyBases','Exchange','Combat','Exploration','Difficulty','Idle','UnitVisuals','Campaign'})do
   services[name]=require('sim.'..name)
  end
 end
 return services
end
function G.Step(w,profile)
 if w.paused then return false end
 local tick=tickServices()
 tick.Upgrades.Normalize(w)
 Roads.Normalize(w)
 if profile then assert(type(profile.now)=='function'and type(profile.record)=='function','invalid step profiler')end
 local started=profile and profile.now()
 w.tick=w.tick+1
 local player=FactionWorld.Player(w)
 local domains=Settlements.Domains(w)or{player}
 local idleMs=0
 local baseCamps={}
 for _,camp in ipairs((w.exploration or{}).camps or{})do if camp.base and camp.id~=nil then baseCamps[camp.id]=true end end
 local ids={}for id in pairs(w.units)do ids[#ids+1]=id end;table.sort(ids)
 for _,id in ipairs(ids)do local u=w.units[id];u.previousX=u.x;u.previousY=u.y;if u.team=='enemy' and u.campId then
  if not baseCamps[u.campId]then u.condition=2700 end
 else
  if profile and not profile.coarse then local began=profile.now();tick.Hunger.TryBeginIdle(w.settlementVersion and Settlements.For(w,u)or player,u);idleMs=idleMs+profile.now()-began
  else tick.Hunger.TryBeginIdle(w.settlementVersion and Settlements.For(w,u)or player,u)end
 end end
 if profile then local finished=profile.now();local total=finished-started;profile.record('prepareUnits',total);if not profile.coarse then profile.record('prepareHungerIdle',idleMs);profile.record('prepareBookkeeping',math.max(0,total-idleMs))end;started=finished end
 -- Builders can walk to owned worksites before a supply road exists. Local
 -- logistics must not also forbid building that very road (a conquered town
 -- may have lost every builder and all its tuition money). Construction pays
 -- only from the site's delivered inventory; transport and the other economic
 -- services below still enumerate their separate physical supply domains.
 tick.Construction.Update(player)
 if profile then profile.record('construction',profile.now()-started);started=profile.now()end
 for _,scope in ipairs(domains)do tick.Economy.Assign(scope)end
 if profile then profile.record('economyAssign',profile.now()-started);started=profile.now()end
 for _,scope in ipairs(domains)do tick.Hunger.Update(scope)end
 if profile then profile.record('hunger',profile.now()-started);started=profile.now()end
 for _,scope in ipairs(domains)do tick.Logistics.Update(scope)end
 if profile then profile.record('logistics',profile.now()-started);started=profile.now()end
 for _,scope in ipairs(domains)do tick.Exchange.Update(scope);tick.Economy.Update(scope,profile)end
 if profile then profile.record('economy',profile.now()-started);started=profile.now()end
 tick.EnemyBases.Update(w)
 if profile then profile.record('enemyEconomy',profile.now()-started);started=profile.now()end
 tick.Combat.Update(w)
 if w.settlementVersion then require('sim.Conquest').Update(w)end
 if profile then profile.record('combat',profile.now()-started);started=profile.now()end
 tick.Exploration.Update(w)
 tick.Difficulty.Update(w)
 if profile then profile.record('exploration',profile.now()-started);started=profile.now()end
 tick.Construction.Cleanup(player)
 if profile then profile.record('constructionCleanup',profile.now()-started);started=profile.now()end
 for _,scope in ipairs(domains)do tick.Idle.Update(scope)end
 if profile then profile.record('idle',profile.now()-started);started=profile.now()end
 tick.UnitVisuals.Update(w)
 if profile then profile.record('unitVisuals',profile.now()-started);started=profile.now()end
 local living=count(w.units,function(u)return u.alive and(u.team or'player')~='enemy'end)
 w.stats.peakPopulation=math.max(w.stats.peakPopulation or 0,living)
 if living==0 and not w.result then w.result='defeat';w.messages[#w.messages+1]={tick=w.tick,text='村落已无人幸存。可读取存档或重新开始。'}end
 tick.Campaign.Update(w)
 if profile then profile.record('finalize',profile.now()-started)end
 return true
end
function G.Command(w,c)
 if type(c)~='table'then return false,'无效命令'end
 c.kind=c.kind or c.type
 if c.kind=='readyForWave'then
  local s=w.campaign
  if not s or s.mode~='invasion'or s.result or s.wave>=#s.waves then return false,'当前没有待出发的敌军。'end
  for _,wave in ipairs(s.waves)do if wave.state=='marching'then return false,'请先击退当前来敌。'end end
  s.nextWaveTick=math.min(s.nextWaveTick or w.tick+300,w.tick+300)
  w.messages[#w.messages+1]={tick=w.tick,text='前线已接令，下一支敌军即将出发。'}
  return true
 end
 if c.kind=='attack'or c.kind=='attackBuilding'or c.kind=='moveTroops'or c.kind=='formation'or c.kind=='attackMove'or c.kind=='stop'or c.kind=='hold'or c.kind=='splitSquad'or c.kind=='mergeSquads'then return require('sim.Combat').Command(w,c)end
 if c.buildingId and w.buildings[c.buildingId]and(w.buildings[c.buildingId].team or'player')~='player'then return false,'不能管理敌方建筑'end
 if c.unitId and w.units[c.unitId]and(w.units[c.unitId].team or'player')~='player'then return false,'不能指挥敌方人员'end
 if c.x and c.y and(c.kind=='demolishRoad'or c.kind=='upgradeRoad'or c.kind=='demolishField')then
  local tile=(c.kind=='demolishField'and w.fields or w.roads)[c.x..','..c.y]
  if type(tile)=='table'and tile.team=='enemy'then return false,'需先击败该势力才能改建此处'end
 end
 if w.settlementVersion then
  local allowed,why=require('sim.Conquest').CanCommand(w,c);if not allowed then return false,why end
 end
 return require('sim.Commands').Apply(w.settlementVersion and Settlements.ForCommand(w,c)or FactionWorld.Player(w),c)
end
local function checkReservations(w,check)
 local expected={};local entities={}
 local function remember(entity)if type(entity)=='table'then expected[entity]={reservedIn={},reservedOut={}};entities[#entities+1]=entity end end
 for _,collection in ipairs({w.buildings,w.roads,w.fields or{},w.units})do for _,entity in pairs(collection)do remember(entity)end end
 local function add(entity,field,ware,n)
  check(entity and expected[entity],'预约所指实体不存在')
  if entity and expected[entity]then local row=expected[entity][field];row[ware]=(row[ware]or 0)+n end
 end
 for _,t in pairs(w.deliveries or{})do
  if t.sourceReserved then add(w.buildings[t.sourceId],'reservedOut',t.ware,t.quantity or 1)end
  if t.destReserved then local dest=t.destKind=='road'and w.roads[t.destKey]or t.destKind=='field'and w.fields[t.destKey]or t.destKind=='unit'and w.units[t.targetUnitId]or w.buildings[t.destId];add(dest,'reservedIn',t.ware,t.quantity or 1)end
  if t.state=='complete'or t.state=='cancelled'then check(not t.sourceReserved and not t.destReserved,'已结束运单仍占用预约')end
 end
 for _,u in pairs(w.units)do local t=u.enemyDelivery
  if t then
   if t.phase=='source'then add(w.buildings[t.sourceId],'reservedOut',t.ware,1)end
   if t.destId then add(w.buildings[t.destId],'reservedIn',t.ware,1)end
  end
 end
 for _,b in pairs(w.buildings)do
  for _,r in pairs(b.economyReservations or{})do
   if not r.inputCommitted then for ware,n in pairs(r.inputs or{})do add(b,'reservedOut',ware,n)end end
   for ware,n in pairs(r.outputs or{})do add(b,'reservedIn',ware,n)end
  end
  if b.schoolJob and b.schoolJob.feeReserved then add(b,'reservedOut',b.schoolJob.feeWare,b.schoolJob.feeAmount)end
 end
 for _,entity in ipairs(entities)do for _,field in ipairs({'reservedIn','reservedOut'})do
  local want=expected[entity][field];local actual=entity[field]or{}
  for ware,n in pairs(want)do check(n==(actual[ware]or 0),'预约明细与合计不符 '..field..':'..ware)end
  for ware,n in pairs(actual)do check(n==(want[ware]or 0),'无任务归属的预约 '..field..':'..ware)end
 end end
end
local function checkMilitary(w,check)
 if w.squads==nil then return end
 if type(w.squads)~='table'then check(false,'队伍数据无效');return end
 local Formation=require('sim.Formation');local assigned={}
 local function point(p)
  return type(p)=='table'and type(p.x)=='number'and type(p.y)=='number'and p.x==p.x and p.y==p.y and p.x>=1 and p.x<=w.width and p.y>=1 and p.y<=w.height
 end
 for id,g in pairs(w.squads)do
  if type(id)~='number'or id<1 or id%1~=0 or type(g)~='table'or g.id~=id or type(g.unitIds)~='table'then check(false,'队伍身份或成员表无效 '..tostring(id))
  else
   check(type(g.width)=='number'and g.width==g.width and g.width>=1 and g.width%1==0,'队伍列数无效 '..tostring(id))
   check(g.facing==nil or Formation.ValidFacing(g.facing),'队伍朝向无效 '..tostring(id))
   local team
   for _,uid in ipairs(g.unitIds)do local u=w.units[uid]
    -- Old saves can retain stale members in superseded groups. The unit's
    -- actual owner is authoritative; new operations prune these old entries.
    if u and u.alive and u.squadId==id then
     check(not assigned[uid],'队伍成员重复 '..tostring(uid));assigned[uid]=id
     check(Formation.Class(u)~=nil,'非士兵加入队伍 '..tostring(uid))
     check(g.class==nil or g.class==Formation.Class(u),'队伍兵类不兼容 '..tostring(id))
     if team then check(team==(u.team or'player'),'队伍阵营不一致 '..tostring(id))else team=u.team or'player'end
    end
   end
   for _,field in ipairs({'slots','marchTargets','route'})do
    if g[field]~=nil then
     if type(g[field])~='table'then check(false,'队伍阵位无效 '..tostring(id))
     else for _,p in pairs(g[field])do check(point(p),'队伍阵位超出地图 '..tostring(id))end end
    end
   end
  end
 end
 for uid,u in pairs(w.units)do if u.alive and u.squadId then check(assigned[uid]==u.squadId,'队伍成员反向绑定丢失 '..tostring(uid))end end
end
function G.Check(w)
 local errors={};local function check(ok,msg)if not ok and #errors<30 then errors[#errors+1]=msg end end
 if type(w)~='table'then return false,{'存档不是世界数据'}end
 check(w.saveVersion==G.version and w.upstream==G.upstream,'存档版本或原版基准不兼容')
 check(type(w.tick)=='number'and w.tick>=0 and w.tick%1==0,'模拟时间无效')
 for _,key in ipairs({'buildings','units','resources','roads'})do check(type(w[key])=='table','缺少世界表 '..key)end
 if #errors>0 then return false,errors end
 check(type(w.width)=='number'and w.width>=1 and w.width%1==0 and type(w.height)=='number'and w.height>=1 and w.height%1==0,'地图边界无效')
 for _,key in ipairs({'fields','groundCargo'})do check(w[key]==nil or type(w[key])=='table','世界表无效 '..key)end
 if w.exploration then
  check(type(w.exploration)=='table'and w.exploration.version==1,'探索版本无效')
  if type(w.exploration)=='table'then
   check(type(w.exploration.explored)=='table'and type(w.exploration.camps)=='table','探索数据无效')
  end
 end
 if #errors>0 then return false,errors end
 local D=require('data.Definitions')
 for id,b in pairs(w.buildings)do
  if type(b)~='table'then check(false,'建筑记录无效 '..tostring(id));return false,errors end
  for _,key in ipairs({'inventory','reservedIn','reservedOut','queue','orders','stockTargets','economyReservations'})do check(b[key]==nil or type(b[key])=='table','建筑明细无效 '..tostring(id)..':'..key)end
  if #errors>0 then return false,errors end
  check(id==b.id and D.houses[b.type]~=nil,'建筑身份无效 '..tostring(id));check(type(b.x)=='number'and type(b.y)=='number','建筑坐标无效')
  for ware,n in pairs(b.inventory or{})do check(D.wares[ware]~=nil and type(n)=='number'and n>=0 and n%1==0,'建筑库存无效 '..tostring(id)..':'..tostring(ware))end
  for _,field in ipairs({'reservedIn','reservedOut'})do for ware,n in pairs(b[field]or{})do check(type(n)=='number'and n>=0 and n%1==0,'无效物资预约 '..tostring(id)..':'..field..':'..ware);if field=='reservedOut'then check(n<=((b.inventory or{})[ware]or 0),'提货预约超过现货 '..tostring(id)..':'..ware)end end end
  if b.workerId then local u=w.units[b.workerId];check(u and u.alive and(u.workplaceId==id or u.homeId==id),'建筑岗位反向绑定丢失 '..tostring(id))end
  local employees=0
  for uid in pairs(b.workerIds or{})do local u=w.units[uid];employees=employees+1;check(u and u.alive and u.workplaceId==id,'建筑岗位反向绑定丢失 '..tostring(id)..':'..tostring(uid))end
  local worker=D.houses[b.type].worker
  if w.singleWorkerVersion==1 and worker and worker~='utNone' and b.type~='htBarracks'then
   check(employees<=1,'同一建筑绑定了多个工人 '..tostring(id))
  end
 end
 for id,u in pairs(w.units)do
  if type(u)~='table'then check(false,'单位记录无效 '..tostring(id));return false,errors end
  check(id==u.id and type(u.x)=='number'and type(u.y)=='number'and u.x==u.x and u.y==u.y,'单位身份或坐标无效 '..tostring(id))
  check(D.units[u.type]~=nil,'未知单位类型 '..tostring(u.type));if u.carry then check(D.wares[u.carry.ware]~=nil and (u.carry.quantity==1 or u.carry.fieldHarvestBundle and(u.carry.ware=='wtCorn'or u.carry.ware=='wtGrapes')and type(u.carry.quantity)=='number'and u.carry.quantity>=1 and u.carry.quantity<=3 and u.carry.quantity%1==0 or u.carry.ware=='wtCopper'and u.carry.schoolFeeBundle and type(u.carry.quantity)=='number'and u.carry.quantity>=1 and u.carry.quantity<=10 and u.carry.quantity%1==0),'携货数量或钱袋无效 '..tostring(id))end
  if u.workplaceId then local b=w.buildings[u.workplaceId];check(b and b.state~='destroyed'and(b.workerId==id or b.workerIds and b.workerIds[id]),'单位岗位反向绑定丢失 '..tostring(id))end
 end
 require('sim.economy.Nursery').Check(w,check)
 require('sim.Exchange').Check(w,check)
 require('sim.Terrain').Check(w,check)
 require('sim.Difficulty').Check(w,check)
 require('sim.BuildingCombat').Check(w,check)
 require('sim.EnemyBases').Check(w,check)
 Settlements.Check(w,check)
 checkReservations(w,check);checkMilitary(w,check)
 local checked,valid,constructionErrors=pcall(require('sim.Construction').Check,w)
 if not checked then check(false,'施工状态无法验证：'..tostring(valid))
 elseif not valid then for _,message in ipairs(constructionErrors)do check(false,message)end end
 require('sim.DepositBinding').Check(w,check)
 return #errors==0,errors
end
function G.Snapshot(w)return Codec.Clone(w)end
function G.Restore(raw)
 if type(raw)=='table'and raw.saveVersion==1 and raw.upstream==G.upstream then raw=require('sim.Migration').Upgrade(raw)end
 local restored=Codec.Clone(raw)
 local roadOkay,roadError=pcall(Roads.Normalize,restored)
 if not roadOkay then return nil,'存档道路迁移失败：'..tostring(roadError)end
 local migrated,err=pcall(require('sim.Upgrades').Normalize,restored)
 if not migrated then return nil,'存档岗位迁移失败：'..tostring(err)end
 local checked,okay,why=pcall(G.Check,restored)
 if not checked then return nil,'存档结构无法验证：'..tostring(okay)end
 if not okay then return nil,table.concat(why,'；')end
 require('sim.Terrain').RestoreBankRoads(restored)
 require('sim.Exploration').Restore(restored);require('sim.Navigation').SetTraffic(restored,true);return restored
end
return G
