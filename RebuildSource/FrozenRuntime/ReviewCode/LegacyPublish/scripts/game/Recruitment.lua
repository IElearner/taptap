-- Read-only quotes and progress for the real school queue. Training and fees
-- remain owned by sim.economy.People and the physical treasury deliveries.
local D=require('data.Definitions')
local Labels=require('ui.Labels')
local M={}
function M.Fee()return((D.chinese or{}).schoolFee or{}).amount or 10 end
local function eligible(b)
 return b and b.type=='htSchool'and b.state=='complete'and(b.team or'player')=='player'
end
function M.Choose(w,preferred)
 if preferred then local b=w.buildings[preferred];return eligible(b)and b or nil end
 local best
 for _,b in pairs(w.buildings)do
  if eligible(b)and b.enabled~=false then
   local pending=#(b.queue or{})+(b.schoolJob and 1 or 0)
   if not best or pending<#best.queue+(best.schoolJob and 1 or 0)
      or pending==#best.queue+(best.schoolJob and 1 or 0)and b.id<best.id then best=b end
  end
 end
 return best
end
function M.Budget(w)
 local coins=require('sim.Treasury').Available(w)
 for _,b in pairs(w.buildings)do if eligible(b)then
  for _,q in ipairs(b.queue or{})do
   if type(q)~='table'or not q.feeReceipt then coins=coins-M.Fee()end
  end
 end end
 return math.max(0,coins)
end
function M.Quote(w,role,preferred,count)
 local b=M.Choose(w,preferred);local d=D.units[role]
 if not b then return nil,'需要已建成的工曹署'end
 if b.enabled==false then return nil,'工曹署已停工'end
 if not d or not d.schoolTrainable then return nil,'无法培训该职业'end
 local free=(D.constants.schoolQueueMax or 5)-#b.queue-(b.schoolJob and 1 or 0)
 local budget=M.Budget(w);local maximum=math.min(free,math.floor(budget/math.max(1,M.Fee())))
 if maximum<1 then return nil,free<1 and'训练队列已满'or'铜板不足'end
 count=count or 1
 if count%1~=0 or count<1 or count>maximum then return nil,'招募人数超过可用名额或铜板'end
 return {unitType=role,buildingId=b.id,count=count,cost=count*M.Fee(),maximum=maximum}
end
function M.Status(w)
 local pending,queued,first=0,0,nil
 for _,b in pairs(w.buildings)do if eligible(b)then
  local n=#b.queue+(b.schoolJob and 1 or 0);pending=pending+n;queued=queued+#b.queue
  if n>0 and(not first or b.schoolJob and not first.schoolJob or
     not not b.schoolJob==not not first.schoolJob and b.id<first.id)then first=b end
 end end
 if not first then return {pending=0,queued=0}end
 local job=first.schoolJob;local q=first.queue[1]
 local role=job and job.unitType or type(q)=='table'and q.unitType or q
 local fee=M.Fee()
 local received=math.min(fee,(first.inventory.wtCopper or 0)-(first.reservedOut.wtCopper or 0))
 local incoming=(first.reservedIn or{}).wtCopper or 0
 local fraction=job and math.min(1,job.ticks/(D.constants.schoolTrainTicks+D.constants.schoolExitDelay))or math.max(0,received/fee)
 local state=first.enabled==false and'已暂停'or job and('培训 '..math.floor(fraction*100)..'%')or('备款 '..received..'/'..fee)
 return {pending=pending,queued=queued,role=role,buildingId=first.id,progress=fraction,stage=job and'training'or'funding',
  received=received,required=fee,incoming=incoming,
  text=(Labels.units[role]or'学员')..' '..state..(queued>0 and' · 待训'..queued or'')}
end
return M
