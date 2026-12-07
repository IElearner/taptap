-- Read-only visual state: production and indoor ownership stay in the simulation.
local Data=require('data.BuildingInteractionsV34')
local S={}
function S.Resolve(w,b)
 local d=Data.buildings[b.type];if not d then return nil end
 if w.buildingAnimationReview and w.buildingAnimationReview.captureBackground then
  return{active=false,present=false,workTicks=0,clock=0,rest=false,phase='background',definition=d}
 end
 local u=w.units[b.workerId or b.designPersonId]
 local present=u and u.alive and u.inBuildingId==b.id and not u.inDoorway
 local p=b.production
 local active=present and b.enabled~=false and p and p.action=='work'and p.stage=='processing'
 local ticks=b.visualWorkTicks or(p and p.stageTicks)or 0
 local phase=w.buildingAnimationReview and w.buildingAnimationReview.phase
 local transition=phase=='leave'or phase=='enter'
 local holdWork=present and b.enabled~=false and b.phase=='生产中'and not p
 local elapsed=w.tick or 0
 return{active=not not active,present=not not present,person=u,workTicks=ticks,clock=elapsed,
  frame=math.floor(ticks/2)%4,contact=active and ticks%8==4,phase=phase or(active and'work'or'rest'),
  rest=present and not active and not holdWork and not transition and not u.hungerTask,
  transition=transition,holdWork=not not holdWork,definition=d}
end
return S
