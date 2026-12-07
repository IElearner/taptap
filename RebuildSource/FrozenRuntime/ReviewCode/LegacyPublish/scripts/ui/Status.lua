local Labels=require('ui.Labels');local S={}
function S.Unit(w,u)
 if not u.alive then return'已死亡'end
 if u.retraining then
  local t=u.retraining;local stages={pending='忙完当前工作后交接',exitHome='正在交接离岗',travel='步行前往工曹署',queue='在工曹署排队',enter='进入工曹署',pay='等待转职铜板',training='正在进修',exit='结业离开工曹署'}
  return(stages[t.stage]or'等待转职')..' → '..(Labels.units[t.unitType]or'新职业')
 end
 if u.hungerTask then
  local names={exitHome='离开工房就餐',travel='前往食肆',enterInn='进入食肆',select='选择餐食',eat='正在就餐',exitInn='离开食肆'}
  return names[u.hungerTask.phase]or'前往食肆'
 end
 if u.idleReturn then return u.idleReturn.arrived and'仓库旁分散候工'or'沿路返回仓库候工'end
 local delivery=u.deliveryId and w.deliveries and w.deliveries[u.deliveryId]
 if delivery and delivery.state=='active'then
  if u.waitReason then return'运输受阻：'..Labels.Translate(u.waitReason) end
  if delivery.phase=='putdown'then return'正在交货'end
  if u.carry then return(delivery.phase=='return'and'运回'or'运送')..(Labels.wares[u.carry.ware]or'物资')end
  return delivery.phase=='pickup'and'正在取货'or'前往取货'
 end
 if u.task then
  if u.waitReason then return Labels.Translate(u.waitReason)end
  if u.task.kind=='economyReturn'then return'返回工房'end
  if u.task.kind=='gather'then return u.task.stage=='outbound'and'前往采集点'or'正在采集作业'end
  if u.task.kind=='production'then return'正在生产'end
  return u.action=='dig'and'正在整地'or u.action=='build'and'正在施工'or'前往施工点'
 end
 local states={idle='待命',walking='行走',working='工作中',returning='返回工房',seekingFood='寻找食物',eating='正在就餐',barracks='等待装备',fighting='战斗中',dead='已死亡'}
 return states[u.state]or'已安排任务'
end
local function constructionStatus(w,b)
 if w.paused then return'已暂停，点击顶部继续'end
 if b.construction.phase=='prepare'then
  return b.builderId and'营造匠正在整地'or'等待工人整地'
 end
 local N=require('sim.Navigation');local entrance=N.Entrance(w,b)
 if not N.Passable(w,entrance.x,entrance.y,true)then return'等待道路连接到黄色入口'end
 local needs={};for ware,count in pairs(b.construction.required or{})do
  if count-(b.construction.consumed[ware]or 0)-(b.inventory[ware]or 0)>0 then needs[#needs+1]=ware end
 end
 table.sort(needs)
 for _,ware in ipairs(needs)do
  if(b.reservedIn[ware]or 0)>0 then return(Labels.wares[ware]or'材料')..'正在运来'end
  local stocked,connected=false,false
  for _,source in pairs(w.buildings)do if source.state=='complete'and(source.team or'player')==(b.team or'player')and((source.inventory[ware]or 0)-(source.reservedOut[ware]or 0))>0 then
   stocked=true;if N.Find(w,N.Entrance(w,source),entrance,true)then connected=true;break end
  end end
  if stocked and not connected then return'材料货源与入口道路未连通'end
  if not stocked then return'等待'..(Labels.wares[ware]or'施工材料')end
 end
 if b.builderId then
  local c=require('sim.Construction').Describe(b)
  return'施工中 '..math.floor((b.progress or 0)*100)..'% · '..c.assigned..'/'..c.maxWorkers..'名工人'
 end
 return #needs>0 and'等待空闲搬运工送材料'or'等待营造匠施工'
end
-- Production.Choose reports several possible blockers in one fallback string.
-- Present the actual current blocker instead of treating that string as a full store.
local function productionBlocker(b,d)
 local capacity=require('sim.economy.Runtime').Capacity
 local ordered,missing,blocked,ready=false,{},false,false
 for _,recipe in ipairs(d.recipes or{})do
  local active=not d.needsPlayerOrder
  for ware in pairs(recipe.outputs or{})do if(b.orders[ware]or 0)>0 then active=true end end
  if active then
   ordered=true;local enough=true
   for ware,n in pairs(recipe.inputs or{})do
    if(b.inventory[ware]or 0)-(b.reservedOut[ware]or 0)<n then enough=false;missing[ware]=true end
   end
   if enough then
    local full=false
    for ware,n in pairs(recipe.outputs or{})do if(b.inventory[ware]or 0)+(b.reservedIn[ware]or 0)+n>capacity(b,ware,'outputs')then full=true end end
    if full then blocked=true else ready=true end
   end
  end
 end
 if not ordered then return '等待下达生产订单'end
 if ready then return '等待开始工作'end
 if blocked then return '本建筑成品已满，等待运出'end
 local first,count=nil,0;for ware in pairs(missing)do first=ware;count=count+1 end
 if count==1 then return '等待'..(Labels.wares[first]or'原料')..'送达'end
 return '原料不足，等待补充'
end
function S.Building(w,b,d)
 if b.construction and(b.state=='planned'or b.state=='building')then return constructionStatus(w,b)end
 if w.paused then return '全村暂停，点击顶部继续'end
 if b.state=='destroyed'then return'已拆除'end
 if b.enabled==false then return '此处已停工，可恢复工作'end
 if b.upgrade then return'扩建施工中，暂歇生产'end
 if d.worker and d.worker~='utNone'and not b.workerId and not next(b.workerIds or{}) and b.type~='htBarracks'then return '缺少'..(Labels.units[d.worker]or'工人')..'，可在工曹署招募'end
 if b.type=='htStore'then return '接收与供应物资'end
 if b.type=='htInn'then return '开放就餐与备粮'end
 local why=b.waitReason
 if d.gather and d.gather.mode=='plant'then
  if why=='managed forest at tree limit'then return '林区树木充足，等待采伐后补种'end
  if why=='forester resting between planting jobs'then return '等待下一轮补种'end
  if why=='no available tree'then return '附近暂无合适的补种空地'end
 end
 if not why or why==''then return b.production and'正在生产'or'等待工作'end
 if why=='waiting for input, order or output space'then return productionBlocker(b,d)end
 if why:find('output full',1,true)or why:find('output space',1,true)then return '本建筑成品已满，等待运出'end
 if why:find('waiting for recruit',1,true)then return '等待新兵到达'end
 if why:lower():find('copper',1,true)or why:find('铜板',1,true)then return b.type=='htSchool'and'铜板不足（招工10、转职5）'or'等待铜板送达'end
 local ware=why:match('(wt[A-Za-z]+)');if ware then return '等待'..(Labels.wares[ware]or'物资')end
 if why:find('original',1,true)or why:find('unsupported',1,true)then return '此工序尚未开放'end
 if why:find('order',1,true)then return'等待下达生产订单'end
 if why:find('road',1,true)or why:find('path',1,true)then return'道路未连通或路线受阻'end
 if why:find('resource',1,true)or why:find('mineral',1,true)then return '附近暂无可用资源'end
 if why:find('waiting for input',1,true)then return '等待原料或生产订单'end
 if why:find('work',1,true)then return '等待开始工作'end
 if why:match('^[%w%s%p]+$')then return '等待材料或可通行路线'end
 return Labels.Translate(why)
end
return S
