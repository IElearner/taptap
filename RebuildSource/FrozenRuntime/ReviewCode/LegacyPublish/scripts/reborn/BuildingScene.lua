-- Indoor local floor coordinates are independent of the outside map doorway.
-- This module gates real Work.Update while an indoor actor walks to a station.
local D=require('data.BuildingScenesV35')
local C=require('reborn.Catalog')
local M={speed=require('reborn.Movement').PixelsPerSecond()*.1}
function M.Applies(b)return b.type~='htStore' and b.geometryVersion==34 and D.scenes[b.type]~=nil end
local function supplied(w,b,r)
 for ware,n in pairs(r and r.inputs or{})do if require('reborn.StockBook').Available(w.book,'b:'..b.id,ware)<n then return false end end
 for ware in pairs(r and r.outputs or{})do if(b.inventory[ware]or 0)>=12 then return false end end
 return true
end
function M.BeforeWork(w,b,u,r)
 if not M.Applies(b)then return false end
 if not u or not u.alive or u.inBuildingId~=b.id or u.inDoorway then b.sceneActor=nil;return false end
 local d=D.scenes[b.type];local a=b.sceneActor
 if not a then a={x=d.door[1],y=d.door[2],direction='S',mode='walk',seenCycles=b.cycles or 0};b.sceneActor=a
  if b.type=='htWatchTower'then a.x,a.y=d.workFeet[1],d.workFeet[2]end
 end
 local review=w.buildingAnimationReview or w.buildingSceneReviewContext;local forced=review and review.forcedPhase
 if(b.cycles or 0)>a.seenCycles then
  a.seenCycles=b.cycles;a.restUntil=w.tick+70
 end
 local working=b.enabled~=false and supplied(w,b,r)
 if b.type=='htInn'and not next(b.inventory or{})then working=false end
 if forced=='rest'or(review and review.completeOnce and(b.cycles or 0)>0)then working=false
 elseif a.restUntil and w.tick<a.restUntil and forced~='work'then working=false end
 if not r and not review then working=b.enabled~=false end
 local goal=working and d.workFeet or d.restFeet
 local target=working and'work'or'rest'
 if a.target~=target then
  a.target=target;a.routeIndex=1
  if b.type=='htWatchTower'then a.route={{goal[1],goal[2]}}
  else local lane=math.max(d.workFeet[2],d.restFeet[2],d.door[2])+8
   a.route={{a.x,lane},{goal[1],lane},{goal[1],goal[2]}}
  end
 end
 local remaining=M.speed
 while a.route and remaining>0 do
  local p=a.route[a.routeIndex]
  if not p then a.route=nil;break end
  local dx,dy=p[1]-a.x,p[2]-a.y;local length=math.abs(dx)+math.abs(dy)
  if length>0 then a.direction=dx~=0 and(dx>0 and'E'or'W')or(dy>0 and'S'or'N')end
  if length<=remaining then a.x,a.y=p[1],p[2];remaining=remaining-length;a.routeIndex=a.routeIndex+1
  else a.x=a.x+dx/length*remaining;a.y=a.y+dy/length*remaining;remaining=0 end
 end
 a.mode=a.route and'walk'or target
 if not a.route then a.direction=working and d.facing or'S'end
 a.serviceActive=working and not a.route and not r
 if a.serviceActive then a.serviceTicks=(a.serviceTicks or 0)+1 end
 if a.route then b.phase='场内步行';return true end
 if not working then b.phase=b.enabled==false and'停工休息'or'场内休息';return true end
 if not r then b.phase='场内值守';return true end
 return false
end
function M.Service(w,b)
 if not M.Applies(b)then return end
 local u=w.units[b.designPersonId];M.BeforeWork(w,b,u,C.Recipe(b))
end
function M.Resolve(w,b)
 local d=D.scenes[b.type];local a=b.sceneActor;local u=w.units[b.workerId or b.designPersonId]
 local present=u and u.alive and u.inBuildingId==b.id and not u.inDoorway
 local p=b.production;local active=present and a and a.mode=='work'and b.enabled~=false and((p and p.action=='work'and p.stage=='processing')or a.serviceActive)
 return{definition=d,actor=a,person=u,present=not not present,active=not not active,clock=w.tick or 0,
  workTicks=b.visualWorkTicks or(a and a.serviceTicks)or 0,inProcess=b.task and not b.task.done,rest=present and a and a.mode=='rest'}
end
return M
