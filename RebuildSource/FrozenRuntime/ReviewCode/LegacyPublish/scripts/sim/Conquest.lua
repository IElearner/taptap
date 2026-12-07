-- Version-five conquest: paid armies, irreversible surrender and local supply.
local D=require('data.Definitions')
local N=require('sim.Navigation')
local S=require('sim.Settlements')
local C={}
local function owned(o)return(o.team or'player')=='player'end
local function soldier(u)return(D.units[u.type]or{}).isSoldier==true end
local function message(w,text)w.messages[#w.messages+1]={tick=w.tick,text=text}end
local function bind(w,u)
 local id=u.enemyWorkplaceId;local b=id and w.buildings[id]
 u.enemyTask=nil;u.enemyDelivery=nil;u.annexedLegacy=nil;u.enemyWorkplaceId=nil
 if b and b.state=='complete'and D.houses[b.type].worker==u.type then
  u.workplaceId=b.id;b.workerId=u.id;b.workerIds={[u.id]=true}
 end
 u.path=nil;u.waitReason=nil
end
function C.FinishLegacy(w,c)
 local base=c.base;if not base then return end
 local B=require('sim.EnemyBases')
 for _,ids in ipairs({base.workerIds,base.carrierIds})do for _,id in ipairs(ids or{})do local u=w.units[id]
  if u and u.alive and u.annexedLegacy then
   if not u.hungerTask then B.AdvanceAnnexed(w,c,u)end
   if not u.enemyTask and not u.enemyDelivery and not u.deliveryId and not u.carry then bind(w,u)end
  end
 end end
end
function C.Capture(w,c)
 if c.owner=='player'then return false end
 local base=c.base;if not base then return false end
 c.owner='player';base.capturedTick=w.tick;base.defeated=true
 w.campaign.conqueredCampIds=w.campaign.conqueredCampIds or{}
 w.campaign.conqueredCampIds[c.id]=w.tick
 w.settlements[c.id]={id=c.id,anchorId=base.htStore,name=c.faction}
 local inventory={};local people,houses=0,0
 for _,b in pairs(w.buildings)do if b.campId==c.id and b.team=='enemy'then
  b.team='player';b.settlementId=c.id;b.enemyBase=nil;b.baseRole=nil
  if b.state~='destroyed'then
   houses=houses+1
   for ware,n in pairs(b.inventory)do inventory[ware]=(inventory[ware]or 0)+n end
   local h=D.houses[b.type]
   if h.needsPlayerOrder then for ware in pairs(h.outputs or{})do if not b.orders[ware]then b.orders[ware]=24 end end end
   if b.type=='htBakery'then b.orders.wtBread=999 end
  end
 end end
 for _,collection in ipairs({w.resources,w.fields,w.roads,w.groundCargo or{}})do
  for _,o in pairs(collection)do if type(o)=='table'and o.campId==c.id and o.team=='enemy'then
   o.team='player';o.settlementId=c.id
   if o.kind=='coal'or o.kind=='iron'or o.kind=='gold'or o.kind=='stone'or o.kind=='brine'then o.depositGeometryVersion=0 end
  end end
 end
 -- Older AI settlements extract real seams around their workshops. Preserve
 -- that land/mining entitlement instead of moving ore or silently disabling
 -- the acquired mine under the player's ordinary source work plan.
 local mining={htCoalMine='coal',htIronMine='iron',htGoldMine='gold'}
 for _,id in ipairs(base.buildingIds)do local b=w.buildings[id]
  if b and b.state~='destroyed'then
   local kind=mining[b.type]
   if kind and not b.boundDepositId then
    local area
    for _,rid in ipairs(base.resourceIds)do local r=w.resources[rid]
     if r and(r.kind or r.type)==kind then
      if not area then area={x1=r.x,x2=r.x,y1=r.y,y2=r.y,resourceKind=kind,source='inherited physical seam'}
      else area.x1=math.min(area.x1,r.x);area.x2=math.max(area.x2,r.x);area.y1=math.min(area.y1,r.y);area.y2=math.max(area.y2,r.y)end
     end
    end
    b.inheritedMiningArea=area
   elseif b.type=='htWoodcutters'or b.type=='htForesters'then
    local e=N.Entrance(w,b);local range=0
    for _,rid in ipairs(base.resourceIds)do local r=w.resources[rid]
     if r and r.kind=='tree'then range=math.max(range,math.ceil(math.sqrt((r.x-e.x)^2+(r.y-e.y)^2))+1)end
    end
    b.inheritedGatherRange=math.max(10,range)
   end
  end
 end
 for _,u in pairs(w.units)do
  if u.alive and u.campId==c.id and u.team=='enemy'then
   u.team='player';u.settlementId=c.id;u.raidId=nil;u.combatOrder=nil;u.defendTargetId=nil
   u.enemyGuardReturning=nil;u.enemyRecruitExit=nil;u.enemySupplyTask=nil
   people=people+1
   if u.enemyTask or u.enemyDelivery or u.deliveryId or u.carry then u.annexedLegacy=true
   else bind(w,u)end
  elseif u.alive and owned(u)and soldier(u)and math.abs(u.x-c.x)<=18 and math.abs(u.y-c.y)<=20 then
   -- The conquering army can draw actual local rations before the road home exists.
   u.settlementId=c.id
  end
 end
 if base.schoolJob then
  local school=w.buildings[base.htSchool];local job=base.schoolJob
  if school and school.state=='complete'then
   school.schoolJob={id='annex-school:'..c.id,unitType=job.unitType or'utRecruit',ticks=job.progress,
    feeWare='wtCopper',feeAmount=10,feeReceipt={id=job.receiptId or'annex-paid:'..c.id,status='consumed',amount=10}}
  end
  base.schoolJob=nil
 end
 base.recruitId=nil
 for _,plan in ipairs(w.campaign.attackPlans or{})do if plan.campId==c.id then plan.cancelled=true end end
 S.Touch(w);N.Invalidate(w)
 require('sim.Exploration').Reveal(w,c.x,c.y,25)
 w.events[#w.events+1]={tick=w.tick,kind='factionSurrendered',campId=c.id,factionId=c.factionId,
  units=people,buildings=houses,inventory=inventory}
 message(w,c.faction..'已投降。人员与物资留在当地，修通道路后可与本城往来。')
 return true
end
function C.Count(w)
 local n=0;for _ in pairs(w.campaign.conqueredCampIds or{})do n=n+1 end;return n
end
function C.Update(w)
 local state=w.campaign;if not state or not state.rules.annexation then return end
 local living={};local towerCrew={}
 for _,b in pairs(w.buildings)do if b.team=='enemy'and b.type=='htWatchTower'and b.workerId then towerCrew[b.workerId]=true end end
 for _,u in pairs(w.units)do if u.alive and u.team=='enemy'and(soldier(u)or towerCrew[u.id])then living[u.campId]=(living[u.campId]or 0)+1 end end
 state.conquestEventCursor=state.conquestEventCursor or 0
 for i=state.conquestEventCursor+1,#w.events do local e=w.events[i]
  if e.kind=='strike'or e.kind=='projectileHit'then
   local target=w.units[e.targetId or e.targetUnitId];local attacker=w.units[e.attackerId or e.unitId]
   if target and target.team=='enemy'and target.campId and attacker and owned(attacker)then
    for _,c in ipairs(w.exploration.camps)do if c.id==target.campId then c.contestedTick=w.tick end end
   end
  end
 end
 state.conquestEventCursor=#w.events
 for _,c in ipairs(w.exploration.camps)do
  if c.owner=='player'then C.FinishLegacy(w,c)
  elseif(living[c.id]or 0)==0 then
   local claim=c.contestedTick~=nil
   if not claim then for _,u in pairs(w.units)do if u.alive and owned(u)and soldier(u)and(u.x-c.x)^2+(u.y-c.y)^2<400 then claim=true;break end end end
   if claim then C.Capture(w,c)end
  end
 end
 local count=C.Count(w)
 if state.rules.enemyPolicy=='reactive'and count>=(state.rules.alertAfterConquests or 2)and not state.alertTick then
  state.alertTick=w.tick;state.attackAfterTick=w.tick+(state.rules.alertGraceTicks or 1800)
  local index=0
  for _,p in ipairs(state.attackPlans or{})do if not p.cancelled then
   p.nextTick=state.attackAfterTick+index*(state.rules.conquestAttack.stagger or 0);index=index+1
  end end
  w.events[#w.events+1]={tick=w.tick,kind='conquestAlert',capturedCount=count,attackAfterTick=state.attackAfterTick}
  message(w,'两处领地已经归附。远方势力开始集结军队，请整顿补给、准备迎敌。')
 end
end
function C.CanCommand(w,c)
 if not(c.x and c.y)or not(c.kind=='planBuilding'or c.kind=='planRoad'or c.kind=='planField')then return true end
 for _,camp in ipairs(w.exploration.camps)do local b=camp.base
  if b and camp.owner~='player'and c.x>=b.x-1 and c.x<=b.x+25 and c.y>=b.y-1 and c.y<=b.y+26 then return false,'此处仍属于敌方领地。'end
 end
 return true
end
return C
