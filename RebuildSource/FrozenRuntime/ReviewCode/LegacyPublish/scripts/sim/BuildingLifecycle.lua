-- Combat demolition never refunds building materials or teleports inventory.
-- Cancel all ownership and reservations before the destroyed footprint opens.
local L={}
local function owned(b,u)return(u.team or'player')==(b.team or'player')end
function L.Destroy(w,b,attacker)
 local E=require('sim.Economy');local N=require('sim.Navigation')
 while b.tradeOrders and #b.tradeOrders>0 do require('sim.Exchange').Cancel(w,b)end
 b.enabled=false
 -- A damaged school cannot refund tuition by being razed. These receipts
 -- represent actual paid money, rather than material-delivery reservations.
 local T=require('sim.Treasury')
 for _,q in ipairs(b.queue or{})do if type(q)=='table'and q.feeReceipt then T.Consume(w,q.feeReceipt)end end
 if b.schoolJob and b.schoolJob.feeReceipt then T.Consume(w,b.schoolJob.feeReceipt)end
 E.CancelBuilding(w,b)
 require('sim.Logistics').RemoveBuilding(require('sim.FactionWorld').Player(w),b,nil)
 require('sim.EnemyBases').OnBuildingDestroyed(w,b,attacker)
 local taskIds={}
 for id in pairs(b.economyReservations or{})do taskIds[id]=true end
 for _,collection in ipairs({w.resources,w.fields or{}})do for _,r in pairs(collection)do if taskIds[r.economyReservedBy]then r.economyReservedBy=nil end end end
 for k,id in pairs(w.economyPlantSites or{})do if taskIds[id]then w.economyPlantSites[k]=nil end end
 local exit=N.Entrance(w,b)
 for _,u in pairs(w.units)do
  local affected=u.workplaceId==b.id or u.enemyWorkplaceId==b.id or u.barracksId==b.id or u.inBuildingId==b.id or u.doorHouseId==b.id or u.task and u.task.buildingId==b.id
  if u.hungerTask and u.hungerTask.innId==b.id then require('sim.Hunger').OnDeath(w,u);affected=true end
  if u.retraining and u.retraining.schoolId==b.id then
   if u.retraining.feeReceipt then T.Consume(w,u.retraining.feeReceipt)end
   require('sim.Retraining').Cancel(w,u,'工曹署遭摧毁');affected=true
  end
  if affected then
   if u.inBuildingId==b.id or u.doorHouseId==b.id then u.x,u.y=exit.x,exit.y end
   if u.task and u.task.buildingId==b.id then u.task=nil end
   if u.workplaceId==b.id then u.workplaceId=nil end
   if u.barracksId==b.id then u.barracksId=nil end
   u.inBuildingId=nil;u.inDoorway=nil;u.doorHouseId=nil;u.path=nil;u.visualAnimation=nil
   u.state=u.alive and'idle'or'dead';u.action=u.alive and'idle'or'die'
  end
 end
 -- Keep a ledger of losses for inspection; no unearned player treasury credit.
 b.destroyedInventory=b.inventory;b.inventory={};b.reservedIn={};b.reservedOut={}
 -- Completed workshops reused progress for their current recipe. Preserve the
 -- construction ledger's own progress when the destroyed house is audited.
 if b.construction and b.construction.version==2 then
  local total=0;for _,n in pairs(b.construction.required or{})do total=total+n*require('data.ConstructionRules').reservePerMaterial end
  b.progress=total>0 and b.construction.progressEffort/total or 1
 end
 b.workerId=nil;b.workerIds={};b.builderId=nil;b.builderIds={};b.economyReservations={};b.economyOrphan=nil;b.economyOrphans=nil;b.production=nil;b.queue={};b.schoolJob=nil;b.upgrade=nil
end
return L
