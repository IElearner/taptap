local R=require('sim.economy.Runtime');local D=R.D;local N=require('sim.Navigation')
local Treasury=require('sim.Treasury')
local M={}
local function queued(b)local q=b.queue[1];return type(q)=='table'and(q.unitType or q.type)or q end
function M.Enqueue(w,b,kind)
 if not b or b.type~='htSchool'or b.state~='complete'or b.enabled==false then return false,'工曹署不可用'end
 local def=D.units[kind];if not def or not def.schoolTrainable then return false,'school cannot train queued unit'end
 b.queue[#b.queue+1]={unitType=kind};return true
end
function M.CancelQueued(w,b,index)
 if not b or b.type~='htSchool'or b.state~='complete'then return false,'工曹署不可用'end
 if index~=nil and(type(index)~='number'or index%1~=0)then return false,'无效队列位置'end
 index=index or #b.queue
 if index<1 or index>#b.queue then return false,'没有排队任务'end
 local q=table.remove(b.queue,index)
 if type(q)=='table'then Treasury.Refund(w,q.feeReceipt,'recruitment queue cancelled')end
 return true
end
function M.CancelAllQueued(w,b)
 if not b or b.type~='htSchool'then return end
 for _,q in ipairs(b.queue or{})do if type(q)=='table'then Treasury.Refund(w,q.feeReceipt,'school closed before training')end end
 b.queue={}
end
function M.School(w,b)
 Treasury.FlushRefunds(w)
 local job=b.schoolJob
 if not job and not b.retrainingUnitId and b.enabled~=false and #b.queue>0 then
  local kind=queued(b);local def=D.units[kind]
  if not def or not def.schoolTrainable then b.waitReason='school cannot train queued unit';return end
  local feeDef=D.chinese and D.chinese.schoolFee or {ware='wtCopper',amount=10};local ware,fee=feeDef.ware,feeDef.amount
  local entry=b.queue[1];local receipt=type(entry)=='table'and entry.feeReceipt
  -- Old queued entries had not paid yet. Charge directly when they first start.
  if not receipt then
   local err;receipt,err=Treasury.Pay(w,fee,'school recruitment',b.id)
   if not receipt then b.waitReason='waiting for wtCopper';return end
  end
  Treasury.Consume(w,receipt)
  b.economySchoolSerial=(b.economySchoolSerial or 0)+1
  job={id='school:'..b.id..':'..b.economySchoolSerial,unitType=kind,ticks=0,feeWare=ware,feeAmount=fee,feeReceipt=receipt}
  b.schoolJob=job;table.remove(b.queue,1);b.waitReason=nil
 end
 if not job or b.enabled==false then return end
 job.ticks=job.ticks+1
 local train=D.constants.schoolTrainTicks;local exit=D.constants.schoolExitDelay
 assert(train and exit,'missing original school timing')
 b.production={taskId=job.id,stage=job.ticks<=train and'training'or'exitWait',stageTicks=(job.ticks-1)%30+1,stageDuration=30,totalTicks=job.ticks,totalDuration=train+exit,action='haWork'..math.min(5,math.floor((job.ticks-1)/30)+1)}
 if job.ticks>train then b.production.action='haIdle'end
 local stage=math.min(5,math.floor((job.ticks-1)/30)+1)
 R.HouseVisual(b,{action=b.production.action,ticks=job.ticks>train and exit or 30},job.ticks>train and job.ticks-train or(job.ticks-1)%30+1,stage)
 b.progress=math.min(1,job.ticks/(train+exit))
 if job.ticks>=train+exit then
  local ware=job.feeWare;local fee=job.feeAmount
  if job.feeReserved and((b.inventory[ware]or 0)<fee or(b.reservedOut[ware]or 0)<fee)then b.waitReason='reserved school copper missing';return end
  local p=N.Door(w,b)
  local unit=require('sim.World').AddUnit(w,job.unitType,p.x,p.y)
  if job.feeReserved then b.inventory[ware]=b.inventory[ware]-fee;b.reservedOut[ware]=b.reservedOut[ware]-fee;job.feeReserved=false;R.Event(w,'consume',ware,fee,b.id,unit.id,unit,'legacy school fee')end
  unit.trainedAt=b.id;unit.inBuildingId=b.id;unit.task=R.Task(unit,'economyExit',b)
  b.schoolJob=nil;b.production=nil;b.progress=0
 end
end
local function barracksFor(w,u)
 local chosen,score
 for _,b in pairs(w.buildings)do if b.type=='htBarracks'and b.state=='complete'and b.enabled~=false then local p=N.Entrance(w,b);local d=(p.x-u.x)^2+(p.y-u.y)^2
  if(not score or d<score)and N.Find(w,u,p,false)then chosen,score=b,d end
 end end
 return chosen
end
function M.Recruits(w)
 for _,id in ipairs(R.Keys(w.units))do local u=w.units[id]
  if u.alive and u.type=='utRecruit'and not u.hungerTask and not u.workplaceId then
   local b=u.barracksId and w.buildings[u.barracksId]
   if b and b.state~='complete'then u.barracksId=nil;u.inBuildingId=nil;u.task=nil;b=nil end
   if not b and not u.task then b=barracksFor(w,u);if b then u.barracksId=b.id;u.task={kind='barracksEnter',buildingId=b.id}end end
   if b and(not u.task or u.task.kind=='barracksEnter')and u.inBuildingId~=b.id then
    if R.EnterHouse(w,u,u.task,b,'uaWalk')then u.task=nil;u.action='idle';u.state='barracks';b.recruits=b.recruits or{};b.recruits[u.id]=true end
   end
  end
 end
end
function M.Barracks(w,b)
 if b.enabled==false or #b.queue==0 then return end
 local kind=queued(b);local def=D.units[kind]
 if not def or not def.equipment or not def.isSoldier or not def.baseRecruit then b.waitReason='unsupported barracks equipment';return end
 for ware,n in pairs(def.equipment)do if(b.inventory[ware]or 0)-(b.reservedOut[ware]or 0)<n then b.waitReason='waiting for '..ware;return end end
 local recruit
 for _,id in ipairs(R.Keys(b.recruits))do local u=w.units[id]
  if u and u.alive and u.type==def.baseRecruit and not u.hungerTask and not u.task and u.inBuildingId==b.id then recruit=u;break end
 end
 if not recruit then b.waitReason='waiting for recruit';return end
 for _,ware in ipairs(R.Keys(def.equipment))do local n=def.equipment[ware];b.inventory[ware]=b.inventory[ware]-n;R.Event(w,'consume',ware,n,b.id,recruit.id,recruit,'original barracks equipment')end
 local old=recruit.type;recruit.type=kind;recruit.hp=def.hp;recruit.condition=R.Round((D.constants.TROOPS_TRAINED_CONDITION or .75)*D.constants.conditionMax)
 recruit.team=recruit.team or'player';recruit.barracksId=nil;recruit.task=R.Task(recruit,'economyExit',b);recruit.action='idle';recruit.state='idle';recruit.trainedAt=b.id;recruit.pendingMilitaryGroup=true
 b.recruits[recruit.id]=nil;table.remove(b.queue,1);b.waitReason=nil
 w.events[#w.events+1]={tick=w.tick,kind='equip',unitId=recruit.id,sourceId=b.id,fromType=old,unitType=kind}
end
function M.TownHall(w,b)
 if b.enabled==false or #b.queue==0 then return end
 local kind=queued(b);local def=D.units[kind];local original=def and def.mercenaryCost;local costs
 if original then costs={};for ware,n in pairs(original)do local actual=ware=='wtGold'and'wtCopper'or ware;costs[actual]=(costs[actual]or 0)+n*(ware=='wtGold'and(D.chinese and D.chinese.townHallCoinMultiplier or 10)or 1)end end
 if not costs then b.waitReason='town hall cannot hire queued unit';return end
 for ware,n in pairs(costs)do if(b.inventory[ware]or 0)-(b.reservedOut[ware]or 0)<n then b.waitReason='waiting for '..ware;return end end
 local p=N.Door(w,b);local u=require('sim.World').AddUnit(w,kind,p.x,p.y);u.inBuildingId=b.id;u.task=R.Task(u,'economyExit',b)
 for _,ware in ipairs(R.Keys(costs))do local n=costs[ware];b.inventory[ware]=b.inventory[ware]-n;R.Event(w,'consume',ware,n,b.id,u.id,u,'original town hall mercenary price')end
 u.hp=def.hp;u.team='player';u.condition=R.Round((D.constants.TROOPS_TRAINED_CONDITION or .75)*D.constants.conditionMax);u.trainedAt=b.id;u.pendingMilitaryGroup=true
 table.remove(b.queue,1);b.waitReason=nil
end
function M.CancelSchool(w,b)
 local job=b.schoolJob;if not job then return end
 if job.feeReserved then local ware=job.feeWare;local fee=job.feeAmount;assert((b.reservedOut[ware]or 0)>=fee,'school fee reservation underflow');b.reservedOut[ware]=b.reservedOut[ware]-fee end
 b.schoolJob=nil;b.production=nil;b.progress=0
 R.Event(w,'trainingCancelled',nil,0,b.id,nil,nil,'training cancelled; started tuition forfeited, legacy reservation released')
end
return M
