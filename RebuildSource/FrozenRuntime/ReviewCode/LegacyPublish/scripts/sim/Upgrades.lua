-- Compatibility boundary for saves made before building expansion was removed.
-- Occupations have one permanent employee; construction crews and visitors are
-- separate systems. Never refund completed work or discard delivered materials.
local R=require('sim.economy.Runtime')
local U={Technologies={},Houses={}}
local removed='建筑升级已取消，每座生产建筑只有一个岗位'
function U.Technology(_)return nil end
function U.CanResearch(...)return false,removed end
function U.Research(...)return false,removed end
function U.CanUpgrade(...)return false,removed end
function U.Request(...)return false,removed end
function U.Describe(...)return nil end
function U.Cancel(w,b)
 if not b or not b.upgrade then return false,'没有升级施工'end
 local c=b.upgrade.construction or{}
 -- Pieces already hammered stay part of the house's demolition investment.
 -- Unconsumed deliveries remain in its ordinary inventory and keep their bids.
 b.demolitionInvestment=b.demolitionInvestment or{}
 for ware,n in pairs(c.consumed or{})do
  b.demolitionInvestment[ware]=(b.demolitionInvestment[ware]or 0)+n
 end
 for _,u in pairs(w.units)do
  if u.task and u.task.kind=='construction'and u.task.buildingId==b.id then
   u.task=nil;u.path=nil;u._constructionAccessId=nil
   u.state=u.alive and'idle'or'dead';u.action=u.alive and'idle'or'die'
   if u.visualAnimation and u.visualAnimation.owner=='construction'then u.visualAnimation=nil end
  end
 end
 b.upgrade=nil;b._upgradeConstruction=nil;b.builderId=nil;b.builderIds={}
 return true
end
function U.Normalize(w)
 if w.singleWorkerVersion==1 then return end
 local Economy=require('sim.Economy')
 for _,id in ipairs(R.Keys(w.buildings))do local b=w.buildings[id]
  if b.upgrade then U.Cancel(w,b)end
  b.level=nil;b.lastUpgradeConstruction=nil
  b.workerIds=b.workerIds or{}
  if b.workerId then b.workerIds[b.workerId]=true end
  for uid,u in pairs(w.units)do
   if u.alive and u.workplaceId==id then b.workerIds[uid]=true end
  end
  for uid in pairs(b.workerIds)do
   local u=w.units[uid]
   if not u or not u.alive or u.workplaceId~=id then b.workerIds[uid]=nil end
  end
  Economy.TrimWorkers(w,b)
 end
 w.singleWorkerVersion=1
end
return U
