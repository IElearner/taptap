-- A resident changes profession only after finishing their real work and visiting school.
local R=require('sim.economy.Runtime');local D=R.D;local N=require('sim.Navigation')
local Treasury=require('sim.Treasury')
local T={}
local function civilian(kind)local d=D.units[kind];return d and d.schoolTrainable and not d.isSoldier and d.kind~='animal'and kind~='utRecruit'end
function T.Request(w,u,b,kind)
 if not u or not u.alive or not civilian(u.type)or not civilian(kind)then return false,'仅平民职业可转职'end
 if u.type==kind then return false,'已经是该职业'end
 if u.retraining then return false,'已有转职安排'end
 if not b or b.type~='htSchool'or b.state~='complete'or b.enabled==false then return false,'学堂不可用'end
 local from=u.inBuildingId and w.buildings[u.inBuildingId];local p=from and N.Entrance(w,from)or u
 if not N.Find(w,p,N.Entrance(w,b),false)then return false,'无法步行到学堂'end
 local fee=D.chinese and D.chinese.retrainFee or {amount=5}
 local receipt=nil -- Pay only after arrival and physical coin delivery.
 u.retraining={feeReceipt=receipt,schoolId=b.id,unitType=kind,fromType=u.type,stage='pending',requestedAt=w.tick,ticks=0}
 return true
end
local function unlock(w,u,t)
 local b=w.buildings[t.schoolId];if b and b.retrainingUnitId==u.id then b.retrainingUnitId=nil;b.production=nil;b.progress=0 end
end
function T.Cancel(w,u,reason)
 local t=u and u.retraining;if not t then return false,'没有转职安排'end
 Treasury.Refund(w,t.feeReceipt,reason or'retraining cancelled')
 unlock(w,u,t);u.retraining=nil
 if u.task and u.task.kind=='retraining'then
  local b=u.inBuildingId and w.buildings[u.inBuildingId]or u.doorHouseId and w.buildings[u.doorHouseId]
  u.task=b and b.state=='complete'and R.Task(u,'economyExit',b)or nil
  if not u.task then u.inBuildingId=nil;u.inDoorway=nil;u.doorHouseId=nil end
  u.path=nil;u._pathTarget=nil
 end
 R.Event(w,'retrainingCancelled',nil,0,t.schoolId,nil,u,reason or'cancelled')
 return true
end
function T.OnDeath(w,u)if u.retraining then T.Cancel(w,u,'resident died')end end
function T.Update(w)
 Treasury.FlushRefunds(w)
 if w.paused then return end
 for _,id in ipairs(R.Keys(w.units))do local u=w.units[id];local t=u.retraining
  if t then
   local b=w.buildings[t.schoolId]
   if not u.alive then T.OnDeath(w,u)
   elseif not b or b.state~='complete'then T.Cancel(w,u,'school closed')
   elseif not u.hungerTask then
    if t.stage=='pending'then
     if not u.task and not u.deliveryId and not u.carry then
      require('sim.Hunger').TryBeginIdle(w,u)
      if not u.hungerTask then
       local home=u.workplaceId and w.buildings[u.workplaceId]
       if home then
        if home.workerIds then home.workerIds[u.id]=nil end
        if home.workerId==u.id then home.workerId=R.Keys(home.workerIds or{})[1]end
       end
       u.workplaceId=nil;t.homeId=u.inBuildingId;t.stage=t.homeId and'exitHome'or'travel'
       u.task=R.Task(u,'retraining',b);u.path=nil;u._pathTarget=nil
      end
     end
    elseif t.stage=='exitHome'then
     local home=w.buildings[t.homeId]
     if not home or home.state~='complete'then u.inBuildingId=nil;t.stage='travel'
     elseif R.DoorVisual(w,u,u.task,home,false,'uaWalk')then t.stage='travel'end
    elseif t.stage=='travel'then
     if R.WalkVisual(w,u,u.task,N.Entrance(w,b),'uaWalk','schoolTravel')then t.stage='queue'end
    elseif t.stage=='queue'then
     if b.enabled~=false and not b.schoolJob and(not b.retrainingUnitId or b.retrainingUnitId==u.id)then
      b.retrainingUnitId=u.id;t.stage='enter'
     end
    elseif t.stage=='enter'then
     if R.EnterHouse(w,u,u.task,b,'uaWalk')then t.stage='pay'end
    elseif t.stage=='pay'then
     if b.enabled~=false then
      -- Existing paid jobs are grandfathered; never charge a second time.
      if not t.feeReceipt and not t.paid then
       local fee=D.chinese and D.chinese.retrainFee or {amount=5}
       t.feeReceipt=Treasury.Pay(w,fee.amount,'resident retraining',b.id,u.id)
      end
      if t.feeReceipt or t.paid then
       Treasury.Consume(w,t.feeReceipt);t.stage='training';b.waitReason=nil
      else b.waitReason='等待转职铜板'end
     end
    elseif t.stage=='training'then
     if b.enabled~=false then
      t.ticks=t.ticks+1;u.state='training';u.action='idle'
      b.production={taskId=u.task.id,unitId=u.id,stage='retraining',totalTicks=t.ticks,totalDuration=(D.constants.schoolTrainTicks+D.constants.schoolExitDelay),action='haWork1'};b.progress=math.min(1,t.ticks/(D.constants.schoolTrainTicks+D.constants.schoolExitDelay))
      if t.ticks>=D.constants.schoolTrainTicks+D.constants.schoolExitDelay then
       u.type=t.unitType;u.trainedAt=b.id;t.stage='exit';unlock(w,u,t)
       R.Event(w,'retrained',nil,0,b.id,u.id,u,t.fromType..' -> '..t.unitType)
      end
     end
    elseif t.stage=='exit'then
     if R.DoorVisual(w,u,u.task,b,false,'uaWalk')then u.task=nil;u.retraining=nil;u.state='idle';u.action='idle'end
    end
   end
  end
 end
end
return T
