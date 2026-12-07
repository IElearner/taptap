-- The worker stays authoritatively at their own interior door. The recliner is
-- a building scene, revealed only after a real ledger hand-in. No renderer timers.
local R={version=17,unloadTicks=6,hideBeforeExitTicks=4}
function R.Applies(b)return b.type=='htWoodcutters'end
function R.Begin(b)
 b.workerJob.phase='unload';b.workerJob.elapsed=0
end
function R.Update(w,b,u,deliver)
 if not R.Applies(b)then return false end
 local j=b.workerJob
 if j.phase=='unload'then
  j.elapsed=(j.elapsed or 0)+1;b.phase='屋内卸木'
  if j.elapsed>=R.unloadTicks then
   deliver(w,b,u)
   j.phase='rest';j.elapsed=0
   b.phase='躺椅小憩'
   j.restTicks=require('data.Definitions').houses[b.type].workerRestTicks or 50
   b.lastLogHandInTick=w.tick
  end
  return true
 elseif j.phase=='rest'then
  j.elapsed=(j.elapsed or 0)+1;b.phase='躺椅小憩'
  if j.elapsed>=j.restTicks then j.phase='restExit';j.elapsed=0 end
  return true
 elseif j.phase=='restExit'then
  j.elapsed=(j.elapsed or 0)+1;b.phase='屋内取斧'
  if j.elapsed>=R.hideBeforeExitTicks then b.workerJob={phase='idle'}end
  return true
 end
 return false
end
function R.Visible(w,b)
 local u=b.workerId and w.units[b.workerId];local j=b.workerJob
 if b.state~='complete'or not u or not u.alive or not j or u.inBuildingId~=b.id or u.carry then return false end
 return j.phase=='rest'or j.phase=='idle'
end
function R.AxeHanging(w,b)
 local u=b.workerId and w.units[b.workerId];local j=b.workerJob
 return u and u.alive and j and u.inBuildingId==b.id and not u.carry
  and(j.phase=='rest'or j.phase=='restExit'or j.phase=='idle')or false
end
function R.Outfit(w,u)
 if u.type~='utWoodcutter'then return nil end
 local b=w.buildings and w.buildings[u.workplaceId]
 if not b or not R.Applies(b)then return nil end
 if u.carry and u.carry.ware=='wtTrunk'then return'log'end
 local j=b.workerJob
 if j and(j.phase=='exit'or j.phase=='findSite'or j.phase=='outbound'or j.phase=='return')then return'axe'end
end
return R
