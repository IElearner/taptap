local Arrival=require('sim.Arrival')
-- SPDX-License-Identifier: AGPL-3.0-only
-- KaM c24539fd: shared material reserve, individual workers and original bids.
local D=require('data.Definitions')
local R=require('data.ConstructionRules')
local N=require('sim.Navigation')
local C={}
-- Let a supplied house use a builder whose road has waited 120 ticks with no material en route.
local MATERIAL_WAIT_YIELD_TICKS=120
local TASK_SOURCE='src/units/tasks/KM_UnitTaskBuild.pas'
local function sorted(t)
 local a={};for _,v in pairs(t)do a[#a+1]=v end
 table.sort(a,function(x,y)return x.id<y.id end);return a
end
local function event(w,kind,u,b,ware,n,extra)
 local e={tick=w.tick,kind=kind,unitId=u and u.id,destId=b and b.id,ware=ware,quantity=n}
 for k,v in pairs(extra or {})do e[k]=v end;w.events[#w.events+1]=e
end
local function taskId(w,u,kind,key)
 return kind..':'..tostring(key)..':'..u.id..':'..w.tick
end
local function finish(u,waiting)
 u.constructionWait=waiting
 u._constructionAccessId=nil;u.task=nil;u.path=nil;u.state=u.alive and'idle'or'dead';u.action=u.alive and'idle'or'die';u.waitReason=nil
 if u.visualAnimation and u.visualAnimation.owner=='construction'then u.visualAnimation=nil end
end
local function publish(u,t,phase,action,duration,elapsed,offset,still)
 if u.hungerTask and u.visualAnimation and u.visualAnimation.owner~='construction'then return end
 local dir=u.direction or 'S';local frames=assert(D.units[u.type].animationCounts[action][dir],'missing original builder frames')
 local fid=math.min(frames-1,(offset or 0)+math.max(0,elapsed or 0))
 if action=='uaWalk'and not still then fid=math.floor(elapsed or 0)%frames end
 u.visualAnimation={version=1,owner='construction',taskId=t.constructionTaskId,phase=phase,action=action,direction=dir,
  elapsedTicks=elapsed or 0,durationTicks=duration or 0,frameIndex0=fid,frameCount=frames,loop=action=='uaWalk'and not still,
  stillFrame=still==true,paused=u.hungerTask~=nil,visibility='world',carryWare=u.carry and u.carry.ware,
  toolSemantic=action=='uaWork'and'builderHammer'or(action=='uaWork1'and'builderShovel'or(action=='uaWork2'and'builderPavingTool'or nil)),sourceRef=TASK_SOURCE}
 if t.spot then u.visualAnimation.workSpot={x=t.spot.x,y=t.spot.y,direction=t.spot.direction,buildingId=t.buildingId}end
end
local function phaseWare(c)
 local wood=(c.required.wtTimber or 0)*R.reservePerMaterial
 if c.progressEffort<wood then return 'wtTimber','wood' end
 if c.progressEffort<wood+(c.required.wtStone or 0)*R.reservePerMaterial then return 'wtStone','stone'end
 return nil,'done'
end
local function progress(b)
 local c=b.construction;local total=0;for _,n in pairs(c.required)do total=total+n*R.reservePerMaterial end
 b.progress=total>0 and c.progressEffort/total or 1
end
local function initialize(b)
 local c=b.construction
 if not c or c.version or b.state=='complete'then return end
 if c.activeWare and c.phase~='prepare'then return end -- old paid partial piece: finish its real clock first
 c.version=2;c.rulesVersion=R.version;c.reserve=0;c.progressEffort=0
 for _,n in pairs(c.consumed)do c.progressEffort=c.progressEffort+n*R.reservePerMaterial end
 c.work=nil;c.activeWare=nil
 local _,phase=phaseWare(c);c.materialPhase=phase
 progress(b)
end
local function countBuilders(b)local n=0;for _ in pairs(b.builderIds or {})do n=n+1 end;return n end
local function groundwork(b)
 local c=b.construction;local cells=N.SourceFootprint(b)
 if not c.groundwork then
  local g={version=1,done={},ticks={},workers={}};local cursor=c.prepareIndex or #cells
  for i=cursor+1,#cells do local p=cells[i];g.done[p.x..','..p.y]=true end
  if cells[cursor]and(c.prepareTicks or 0)>0 then local p=cells[cursor];g.ticks[p.x..','..p.y]=c.prepareTicks end
  c.groundwork=g;c.prepareTicks=0
 end
 return c.groundwork,cells
end
local function preparationLimit(b)if b.boundDepositId then return 1 end;return math.min(#N.SourceFootprint(b),math.max(3,D.houses[b.type].construction.maxWorkers or 1))end
local function preparationRemaining(b)
 local g,cells=groundwork(b);local n=0
 for _,p in ipairs(cells)do if not g.done[p.x..','..p.y]then n=n+1 end end
 return n
end

function C.Cleanup(w)
 -- Road separation limits new jobs and material sourcing, not the identity of
 -- builders already assigned while the two towns were connected. Rebuilding
 -- house ownership from a single supply domain erased builders standing in
 -- another domain after a road was cut. Reconcile the player's existing task
 -- links together; scheduling and actual construction still use local views.
 local world=rawget(w,'_navigationWorld')
 if world and rawget(w,'_supplyRegion')~=nil then w=require('sim.FactionWorld').Player(world)end
 for _,b in pairs(w.buildings)do if b.construction or b.upgrade or b.lastUpgradeConstruction then b.builderIds={};b.builderId=nil end end
 for _,u in pairs(w.units)do local t=u.task
  if t and t.kind=='construction'then local b=w.buildings[t.buildingId]
   if not u.alive or not b or b.state=='destroyed'then finish(u)
   else b.builderIds=b.builderIds or {};b.builderIds[u.id]=true
    if not b.builderId or u.id<b.builderId then b.builderId=u.id end
   end
  end
 end
 for _,collection in ipairs({w.roads,w.fields})do for key,p in pairs(collection)do if type(p)=='table'and p.builderId then local u=w.units[p.builderId]
  local kind=collection==w.roads and'road'or'field'
  if not u or not u.alive or not u.task or u.task.kind~=kind or u.task.key~=key then p.builderId=nil end
 end end end
end
function C.OnDeath(w,u)
 if u.task and(u.task.kind=='construction'or u.task.kind=='road'or u.task.kind=='field')then finish(u)end
 C.Cleanup(w)
end
local function bid(a,b)
 local dx,dy=math.abs(a.x-b.x),math.abs(a.y-b.y)
 return math.max(dx,dy)+R.diagonalBidWeight*math.min(dx,dy)
end
local function anchor(b)
 local p=D.houses[b.type].construction.bidAnchorOffset
 return {x=b.x+p.x,y=b.y+p.y}
end
function C.WorkSpots(w,b)
 local mask=D.houses[b.type].footprint;local out={}
 local function filled(x,y)return mask[y]and mask[y][x]and mask[y][x]~=0 end
 local function add(x,y,direction)
  if N.Passable(w,x,y,false)then out[#out+1]={x=x,y=y,direction=direction}end
 end
 for y,row in ipairs(mask)do for x,v in ipairs(row)do if v~=0 then
  local wx,wy=b.x+x-1,b.y+y-1
  if not filled(x,y-1)then add(wx,wy-1,'S')end
  if not filled(x,y+1)then add(wx,wy+1,'N')end
  if not filled(x+1,y)then add(wx+1,wy,'W')end
  if not filled(x-1,y)then add(wx-1,wy,'E')end
 end end end
 return out
end
local function random(w,n)
 w.randomState=((w.randomState or w.seed or 1)*48271)%2147483647
 return math.floor(w.randomState/2147483647*n)+1
end
local function spotClaimed(w,b,u,p)
 for id in pairs(b.builderIds or{})do if id~=u.id then local other=w.units[id];local task=other and other.task
  if other and other.alive and task and task.kind=='construction'and task.buildingId==b.id then
   if task.spot and task.spot.x==p.x and task.spot.y==p.y then return true end
   if math.abs(other.x-p.x)<.00001 and math.abs(other.y-p.y)<.00001 then return true end
  end
 end end
 return false
end
local function chooseSpot(w,b,u,t)
 local candidates={}
 for _,p in ipairs(C.WorkSpots(w,b))do
  if (math.abs(u.x-p.x)>.00001 or math.abs(u.y-p.y)>.00001)and not spotClaimed(w,b,u,p)and N.Find(w,u,p,false)then candidates[#candidates+1]=p end
 end
 if #candidates==0 then u.waitReason='没有可达的新施工工位';b.construction.waitReason=u.waitReason;return false end
 t.spot=candidates[random(w,#candidates)];t.phase='move';t.phaseTicks=0;t.moveTicks=0;t.hitsAtSpot=0;u.path=nil
 return true
end
-- Outbound deliveries own their reserved pieces until pickup or cancellation.
local function freeMaterial(b,ware)
 return (b.inventory[ware]or 0)-((b.reservedOut or{})[ware]or 0)
end
local function ready(b)
 local c=b.construction
 if b.enabled==false or b.state=='complete'or b.state=='destroyed'or c.phase=='prepare'then return false end
 if not c.version then return c.activeWare~=nil end
 local ware=phaseWare(c)
 return ware and(c.reserve>0 or freeMaterial(b,ware)>0)or false
end
-- Remember the reason for a genuine stop, without reserving a builder or
-- changing scheduling. The presentation clears it as soon as work resumes.
local function materialWait(b)
 local c=b and b.construction
 if not c or c.version~=2 or c.phase=='prepare'or b.state=='complete'or b.state=='destroyed'then return nil end
 local ware=phaseWare(c)
 if ware and(c.reserve or 0)==0 and freeMaterial(b,ware)<=0 then return{buildingId=b.id,ware=ware}end
end
local function idle(w)
 local a={};for _,u in ipairs(sorted(w.units))do if u.alive and u.type=='utBuilder'and not u.retraining and not u.task and not u.hungerTask and not u.carry then a[#a+1]=u end end;return a
end
local function give(w,u,job)
 u.constructionWait=nil
 if job.kind=='construction'then
  local b=job.building;local c=b.construction
  u.task={kind='construction',buildingId=b.id,constructionTaskId=taskId(w,u,'house',b.id),phase=c.phase=='prepare'and'prepare'or'choose',phaseTicks=0,hitsAtSpot=0}
  b.builderIds[u.id]=true;if not b.builderId or u.id<b.builderId then b.builderId=u.id end
 else
  job.site.builderId=u.id;u.task={kind=job.kind,key=job.key,constructionTaskId=taskId(w,u,job.kind,job.key),work=0}
 end
end
local function eligible(w,u,job)
 if job.kind=='construction'then
  local b=job.building;local c=b.construction
  if c.phase=='prepare'then return countBuilders(b)<preparationLimit(b)and countBuilders(b)<preparationRemaining(b)and N.Find(w,u,job.goal,false,b.id)~=nil end
  local limit=c.version and D.houses[b.type].construction.maxWorkers or 1
  return ready(b)and countBuilders(b)<limit and N.Find(w,u,N.Entrance(w,b),false)~=nil
 end
 return not job.site.builderId and N.Find(w,u,job.goal,false)~=nil
end
local function assignGroup(w,jobs,houseBid)
 local workers=idle(w);if #workers==0 or #jobs==0 then return end
 if #jobs>#workers then
  for _,u in ipairs(workers)do local best,score
   -- Original house BestBid scans newest list entries first; other lists scan forwards.
   for i=1,#jobs do local j=jobs[houseBid and(#jobs-i+1)or i]
    local n=bid(u,j.bidPoint)+(houseBid and countBuilders(j.building)*R.assignedPenalty or 0)
    if (not score or n<score)and eligible(w,u,j)then best,score=j,n end
   end
   if best then give(w,u,best)end
  end
 else
  for _,j in ipairs(jobs)do local chosen,score
   for _,u in ipairs(workers)do if not u.task then local target=(not houseBid and j.kind=='construction')and j.bidPoint or j.goal;local n=bid(u,target)
    if (not score or n<score)and eligible(w,u,j)then chosen,score=u,n end
   end end
   if chosen then give(w,chosen,j)end
  end
 end
end
local Ground=require('sim.DepositGround')
local function prepPoint(w,b,cells,index)
 local p=cells[index]
 if not p then return nil end
 if b.boundDepositId then
  local apron=N.Entrance(w,b)
  if not N.Passable(w,p.x,p.y,false,b.id)or not N.Find(w,apron,p,false,b.id)then
   if Ground.Group(w,b.boundDepositId)then
    for _,d in ipairs({{0,1},{-1,0},{1,0},{0,-1}})do local at={x=p.x+d[1],y=p.y+d[2]}
     if N.Passable(w,at.x,at.y,false,b.id)and N.Find(w,apron,at,false,b.id)then return at end
    end
    return nil
   end
   return apron
  end
 end
 return p
end
local function schedule(w)
 local plans,fields,houses={},{},{}
 for _,b in ipairs(sorted(w.buildings))do local c=b.construction
  if c and b.state~='complete'and b.state~='destroyed'and b.enabled~=false then
   if c.phase=='prepare'then
    local cells=N.SourceFootprint(b);local goal=prepPoint(w,b,cells,c.prepareIndex or #cells)or N.Entrance(w,b)
    local slots=math.min(preparationLimit(b),preparationRemaining(b))-countBuilders(b)
    for _=1,slots do plans[#plans+1]={kind='construction',building=b,goal=goal,bidPoint=anchor(b)}end
   elseif ready(b)then houses[#houses+1]={kind='construction',building=b,goal=N.Entrance(w,b),bidPoint=anchor(b)}end
  end
 end
 for _,collection in ipairs({w.roads,w.fields})do local keys={};for k in pairs(collection)do keys[#keys+1]=k end;table.sort(keys)
  for _,key in ipairs(keys)do local p=collection[key]
   if type(p)=='table'and(p.state=='planned'or p.upgrading)and not p.builderId then fields[#fields+1]={kind=collection==w.roads and'road'or'field',key=key,site=p,goal=p,bidPoint=p}end
  end
 end
 assignGroup(w,plans,false);assignGroup(w,houses,true);assignGroup(w,fields,false)
end
local function complete(w,b,u)
 if b.state=='complete'then return end
 b.state='complete';b.progress=1;N.Invalidate(w);event(w,b._upgradeConstruction and'buildingUpgradeComplete'or'buildingComplete',u,b)
end
local function oldBridge(w,b,u,t)
 local c=b.construction
 if not N.Walk(w,u,N.Entrance(w,b),false)then publish(u,t,'legacyMove','uaWalk',0,(t.moveTicks or 0),0,false);return end
 c.work=(c.work or 0)+1;u.state='working';u.action='build'
 local used,total=0,0;for k,n in pairs(c.required)do total=total+n;used=used+(c.consumed[k]or 0)end
 b.progress=(used-1+math.min(1,c.work/R.legacyTicksPerMaterial))/total
 publish(u,t,'legacyPaidMaterial','uaWork',R.legacyTicksPerMaterial,c.work,0,false)
 if c.work>=R.legacyTicksPerMaterial then
  local ware=c.activeWare;c.activeWare=nil;c.work=nil
  initialize(b);t.phase='choose';t.phaseTicks=0
  event(w,'legacyConstructionBridgeComplete',u,b,ware,0)
  if phaseWare(c)==nil then complete(w,b,u);finish(u)end
 end
end
local function prepare(w,b,u,t)
 local c=b.construction;local g,cells=groundwork(b);u._constructionAccessId=b.id;g.workers[tostring(u.id)]=true
 if t.prepareCell and g.done[cells[t.prepareCell].x..','..cells[t.prepareCell].y]then t.prepareCell=nil end
 if not t.prepareCell then
  local claimed={}
  for id in pairs(b.builderIds or{})do local other=w.units[id];local task=other and other.task
   if id~=u.id and task and task.buildingId==b.id and task.prepareCell then claimed[task.prepareCell]=true end
  end
  local best,score
  for i=#cells,1,-1 do local p=cells[i]
   if not g.done[p.x..','..p.y]and not claimed[i]then
    local at=prepPoint(w,b,cells,i);local cost=at and bid(u,at)
    if cost and(not score or cost<score)and N.Find(w,u,at,false,b.id)then best,score=i,cost end
   end
  end
  t.prepareCell=best
 end
 local cell=t.prepareCell and prepPoint(w,b,cells,t.prepareCell)
 if cell then
  local source=cells[t.prepareCell];local key=source.x..','..source.y
  if N.Walk(w,u,cell,false)then
   local ticks=(g.ticks[key]or 0)+1;g.ticks[key]=ticks;u.state='working';u.action='dig'
   if ticks%R.prepareHitTicks==0 then
    require('sim.Terrain').Flatten(w,source.x,source.y,b.id)
    Ground.Excavate(w,b,source)
   end
   publish(u,t,'prepareDig','uaWork1',R.prepareHitTicks,(ticks-1)%R.prepareHitTicks,0,false)
   if ticks>=R.prepareHitsPerTile*R.prepareHitTicks then g.done[key]=true;g.ticks[key]=nil;t.prepareCell=nil end
   c.prepareIndex=0
   for i=#cells,1,-1 do local p=cells[i];if not g.done[p.x..','..p.y]then c.prepareIndex=i;break end end
  else t.moveTicks=(t.moveTicks or 0)+1;publish(u,t,'prepareMove','uaWalk',0,t.moveTicks,0,false)end
 elseif N.Walk(w,u,N.Entrance(w,b),false)then
  finish(u)
  local active=false;local units=(rawget(w,'_navigationWorld')or w).units
  for id in pairs(b.builderIds or{})do local other=units[id];local task=other and other.task
   if task and task.kind=='construction'and task.buildingId==b.id then active=true;break end
  end
  if not active and preparationRemaining(b)==0 then
   require('sim.Terrain').Foundation(w,b);c.phase='materials';b.state='building'
   if Ground.Group(w,b.boundDepositId)then
    local real=rawget(w,'_navigationWorld') or w
    real.resourceRevision=(real.resourceRevision or 0)+1;N.Invalidate(real)
   end
   event(w,'foundationPrepared',u,b)
   for id in pairs(g.workers)do local other=units[tonumber(id)];if other and other.alive and not other.task then other.constructionWait=materialWait(b)end end
  end
 else t.moveTicks=(t.moveTicks or 0)+1;publish(u,t,'prepareExit','uaWalk',0,t.moveTicks,0,false)end
end
local function contact(w,b,u,t)
 local c=b.construction;local ware,phase=phaseWare(c)
 if not ware then return false end
 if c.reserve==0 then
  if freeMaterial(b,ware)<=0 then return false end
  b.inventory[ware]=b.inventory[ware]-1;c.consumed[ware]=(c.consumed[ware]or 0)+1;c.reserve=R.reservePerMaterial;c.activeWare=ware
  event(w,'consume',u,b,ware,1,{constructionTaskId=t.constructionTaskId})
 end
 c.reserve=c.reserve-R.effortPerHit;c.progressEffort=c.progressEffort+R.effortPerHit
 if c.reserve==0 then c.activeWare=nil end
 local _,nextPhase=phaseWare(c);c.materialPhase=nextPhase;progress(b)
 t.hitsAtSpot=(t.hitsAtSpot or 0)+1
 event(w,'constructionHit',u,b,nil,nil,{effort=R.effortPerHit,reserve=c.reserve,x=u.x,y=u.y,direction=u.direction,materialPhase=phase,constructionTaskId=t.constructionTaskId,hitsAtSpot=t.hitsAtSpot})
 if nextPhase=='done'then complete(w,b,u)end
 return true
end
local function build(w,b,u,t)
 local c=b.construction;t.phase=t.phase or'choose';t.phaseTicks=t.phaseTicks or 0;t.hitsAtSpot=t.hitsAtSpot or 0
 local finishing=t.phase=='recover'or(t.phase=='return'and t.resumePhase=='recover')
 if b.state=='complete'and not finishing then finish(u);return end
 -- Hunger owns the actual actor while suspended. Return by real walking before
 -- resuming any paid windup/recovery clock; being at the Inn never performs work.
 if t.spot and t.phase~='move'and t.phase~='choose'and t.phase~='return'and
  (math.abs(u.x-t.spot.x)>.00001 or math.abs(u.y-t.spot.y)>.00001)then
  t.resumePhase=t.phase;t.resumePhaseTicks=t.phaseTicks;t.phase='return';t.phaseTicks=0;t.moveTicks=0;u.path=nil
 end
 if t.phase=='return'then
  if not N.Passable(w,t.spot.x,t.spot.y,false)or not N.Find(w,u,t.spot,false)then
   b.construction.waitReason='原施工工位不可达，释放后重新派工';finish(u);return
  end
  if N.Walk(w,u,t.spot,false)then
   u.direction=t.spot.direction;t.phase=t.resumePhase;t.phaseTicks=t.resumePhaseTicks;t.resumePhase=nil;t.resumePhaseTicks=nil
   publish(u,t,t.phase,t.phase=='face'and'uaWalk'or'uaWork',t.phase=='recover'and R.recoveryTicks or R.windupTicks,t.phaseTicks,t.phase=='recover'and R.windupTicks or 0,t.phase=='face')
  else t.moveTicks=t.moveTicks+1;publish(u,t,'returnToWorkSpot','uaWalk',0,t.moveTicks,0,false)end
  return
 end
 if t.phase=='choose'then
  if not ready(b)then finish(u,materialWait(b));return end
  if not chooseSpot(w,b,u,t)then finish(u);return end
 end
 if t.phase=='move'then
  if not ready(b)then finish(u,materialWait(b));return end
  if not N.Passable(w,t.spot.x,t.spot.y,false)or not N.Find(w,u,t.spot,false)then t.phase='choose';u.path=nil;u.waitReason='施工工位被阻挡，重新选点';return end
  if N.Walk(w,u,t.spot,false)then u.direction=t.spot.direction;t.phase='face';t.phaseTicks=0;publish(u,t,'face','uaWalk',0,0,0,true)
  else t.moveTicks=t.moveTicks+1;publish(u,t,'move','uaWalk',0,t.moveTicks,0,false)end
 elseif t.phase=='face'then
  if not Arrival.Ready(w,'hammerSpot',u,b,t)then return end
  u.direction=t.spot.direction;t.phase='windup';t.phaseTicks=0;u.action='build';publish(u,t,'windup','uaWork',R.windupTicks,0,0,false)
 elseif t.phase=='windup'then
  if not N.Passable(w,t.spot.x,t.spot.y,false)then t.phase='choose';u.path=nil;return end
  t.phaseTicks=t.phaseTicks+1;u.state='working';u.action='build';u.direction=t.spot.direction
  if t.phaseTicks>=R.windupTicks then
   if contact(w,b,u,t)then t.phase='recover';t.phaseTicks=0;publish(u,t,'recover','uaWork',R.recoveryTicks,0,R.windupTicks,false)
   else u.waitReason='当前施工阶段缺料';finish(u,materialWait(b))end
  else publish(u,t,'windup','uaWork',R.windupTicks,t.phaseTicks,0,false)end
 elseif t.phase=='recover'then
  u.action='build';u.state='working';t.phaseTicks=t.phaseTicks+1
  if t.phaseTicks>=R.recoveryTicks then
   if b.state=='complete'then finish(u)
   elseif t.hitsAtSpot%R.hitsPerSpot==0 then t.phase='choose';t.phaseTicks=0;publish(u,t,'choose','uaWalk',0,0,0,true)
   elseif ready(b)then t.phase='windup';t.phaseTicks=0;publish(u,t,'windup','uaWork',R.windupTicks,0,0,false)
   else finish(u,materialWait(b))end
  else publish(u,t,'recover','uaWork',R.recoveryTicks,t.phaseTicks,R.windupTicks,false)end
 end
end
function C.SupplyTarget(w,kind,key)
 if kind=='road'then return nil end
 local collection=kind=='road'and w.roads or kind=='field'and w.fields
 local p=collection and collection[key];if not p or(p.state~='planned'and not p.upgrading)or not p.builderId or not p.supplyRequested then return nil end
 if kind=='field'and p.kind~='wine'then return nil end
 local u=w.units[p.builderId];local t=u and u.task
 if not u or not u.alive or not t or t.kind~=kind or t.key~=key then return nil end
 local taskKey=t.constructionTaskId or(kind..':'..key..':'..u.id)
 local atSite=math.abs(u.x-p.x)<.00001 and math.abs(u.y-p.y)<.00001
 if p.supplyTaskKey~=taskKey and not(p.supplyTaskKey==nil and atSite)then return nil end
 return{unitId=u.id,taskKey=taskKey,ready=not u.hungerTask and math.abs(u.x-p.x)<.00001 and math.abs(u.y-p.y)<.00001 and(p.workTicks or 0)>=(kind=='road'and R.roadDigTicks or R.wineDigTicks)}
end
local function field(w,u,t)
 local collection=t.kind=='road'and w.roads or w.fields;local p=collection[t.key]
 if not p or(p.state=='complete'and not p.upgrading)then finish(u);return end
 if not N.Walk(w,u,p,false)then
  if (u.waitReason=='目的地不可通行'or u.waitReason=='无可行道路')and not N.FindShared(w,u,p,false)then
   -- Leave the site and its real progress/materials intact. A worker can eat
   -- or take reachable work while the site remains ineligible for dispatch.
   if p.builderId==u.id then p.builderId=nil;p.supplyRequested=nil;p.supplyTaskKey=nil end
   finish(u);return
  end
  t.moveTicks=(t.moveTicks or 0)+1
  publish(u,t,'fieldMove','uaWalk',0,t.moveTicks,0,false)
  return
 end
 u.state='working';u.action=t.kind=='road'and'roadwork'or'fieldwork'
 p.supplyRequested=t.kind~='road'and true or nil;p.supplyTaskKey=p.supplyRequested and t.constructionTaskId or nil
 t.work=p.workTicks or 0;t.materialConsumed=p.materialConsumed
 local c=p.construction;local needed=t.kind=='field'and p.kind=='wine'and'wtTimber'or nil
 local dig=t.kind=='road'and R.roadDigTicks or(p.kind=='wine'and R.wineDigTicks or R.cornTicks)
 if needed and t.work>=dig and not t.materialConsumed then
  if (p.inventory[needed]or 0)>0 then
   p.inventory[needed]=p.inventory[needed]-1;c.consumed[needed]=(c.consumed[needed]or 0)+1;t.materialConsumed=true
   event(w,'consume',u,nil,needed,1,{destKind=t.kind,destKey=t.key})
  else
   u.waitReason='等待铺设材料 '..needed;u.action='idle'
   if require('sim.Hunger').TryBeginConstructionWait(w,u)then return end
  end
 else t.work=t.work+1;u.waitReason=nil end
 if t.work>0 and t.work%11==0 then require('sim.Terrain').Flatten(w,p.x,p.y)end
 p.workTicks=t.work;p.materialConsumed=t.materialConsumed
 local laying=t.materialConsumed or t.kind=='road'and t.work>=dig
 p.pavingStarted=t.kind=='road'and laying or nil
 local action=laying and'uaWork2'or'uaWork1';local frames=D.units[u.type].animationCounts[action][u.direction or'S']
 if needed and t.work>=dig and not t.materialConsumed then
  t.waitTicks=(t.waitTicks or 0)+1;publish(u,t,'fieldSupplyWait',action,frames,(t.waitTicks-1)%frames,0,false)
 else
  t.waitTicks=nil;local elapsed=laying and math.max(0,t.work-dig-1)or math.max(0,t.work-1)
  publish(u,t,laying and'fieldLay'or'fieldDig',action,frames,elapsed%frames,0,false)
 end
 if t.work>=(t.kind=='road'and(R.roadDigTicks+R.roadLayTicks)or(p.kind=='wine'and(R.wineDigTicks+R.wineLayTicks)or R.cornTicks))then
  if t.kind=='road'then p.roadType='stone';p.upgrading=nil end
  p.state='complete';p.builderId=nil;p.supplyRequested=nil;p.supplyTaskKey=nil;N.Invalidate(w);event(w,t.kind..'Complete',u);finish(u)
 end
end
local function releaseUnprovidedRoadWorkers(w)
 local housesReady=false
 for _,b in pairs(w.buildings)do
  if b.construction and b.state~='complete'and b.state~='destroyed'and b.construction.phase~='prepare'and ready(b)then housesReady=true;break end
 end
 if not housesReady then return end
 for _,u in ipairs(sorted(w.units))do
  local t=u.task
  if u.alive and t and(t.kind=='road'or t.kind=='field')and(t.waitTicks or 0)>=MATERIAL_WAIT_YIELD_TICKS then
   local collection=t.kind=='road'and w.roads or w.fields
   local site=collection[t.key]
   local needed=t.kind=='road'and'wtStone'or site and site.kind=='wine'and'wtTimber'or nil
   if site and needed and site.builderId==u.id and(site.inventory[needed]or 0)==0 and(site.reservedIn[needed]or 0)==0 then
    site.builderId=nil;site.supplyRequested=nil;site.supplyTaskKey=nil
    finish(u)
   end
  end
 end
end
function C.Update(w)
 if w.paused then return end
 for _,b in pairs(w.buildings)do initialize(b)end
 C.Cleanup(w);releaseUnprovidedRoadWorkers(w);schedule(w)
 for _,u in ipairs(sorted(w.units))do local t=u.task
  if u.alive and u.type=='utBuilder'and t and(t.kind=='construction'or t.kind=='road'or t.kind=='field')then
   t.constructionTaskId=t.constructionTaskId or(t.kind..':'..tostring(t.buildingId or t.key)..':'..u.id)
   if u.hungerTask then if u.visualAnimation and u.visualAnimation.owner=='construction'then u.visualAnimation.paused=true end
   elseif t.kind=='construction'then local b=w.buildings[t.buildingId]
    if not b or b.state=='destroyed'then finish(u)
    elseif b.enabled==false then u.waitReason='工地暂停';if u.visualAnimation and u.visualAnimation.owner=='construction'then u.visualAnimation.paused=true end
    elseif b.construction.phase=='prepare'then prepare(w,b,u,t)
    elseif not b.construction.version then if b.builderId==u.id then oldBridge(w,b,u,t)end
    else build(w,b,u,t)end
   else field(w,u,t)end
  end
 end
 C.Cleanup(w)
end
function C.Describe(b)
 local c=b.construction;if not c then return nil end
 return{version=c.version or 1,phase=c.phase,materialPhase=c.materialPhase,assigned=countBuilders(b),maxWorkers=c.phase=='prepare'and preparationLimit(b)or D.houses[b.type].construction.maxWorkers,reserve=c.reserve or 0,progress=(b.state=='complete'and 1 or(c.version==2 and(c.progressEffort/((c.required.wtTimber+c.required.wtStone)*R.reservePerMaterial))or b.progress or 0)),legacyBridge=c.version==nil and c.activeWare~=nil}
end
function C.Check(w)
 if type(w)~='table'or type(w.units)~='table'or type(w.buildings)~='table'then return false,{'invalid construction world'}end
 local errors={};local function check(ok,msg)if not ok then errors[#errors+1]=msg end end
 local function integer(n)return type(n)=='number'and n==math.floor(n)end
 local assigned={}
 for _,u in pairs(w.units)do local t=u.task;if type(t)=='table'and t.kind=='construction'and u.alive then
  local b=t.buildingId and w.buildings[t.buildingId]
  check(u.type=='utBuilder','foreign profession holds construction task '..u.id)
  check(b and(b.construction or b.lastUpgradeConstruction)and b.state~='destroyed','builder task missing site '..u.id)
  if b then
   assigned[b.id]=assigned[b.id]or{};assigned[b.id][u.id]=true
   if type(b.construction)=='table'and b.construction.version==2 and b.construction.phase~='prepare'then
    check(type(t.constructionTaskId)=='string'and #t.constructionTaskId>0,'missing construction task identity '..u.id)
    check(t.phase=='choose'or t.phase=='move'or t.phase=='face'or t.phase=='windup'or t.phase=='recover'or t.phase=='return','invalid builder phase '..u.id)
    check(integer(t.phaseTicks)and t.phaseTicks>=0,'invalid builder phase clock '..u.id)
    if t.phase=='windup'then check(integer(t.phaseTicks)and t.phaseTicks<R.windupTicks,'invalid windup clock '..u.id)end
    if t.phase=='return'then check((t.resumePhase=='face'or t.resumePhase=='windup'or t.resumePhase=='recover')and integer(t.resumePhaseTicks)and t.resumePhaseTicks>=0,'invalid suspended construction phase '..u.id)end
    if t.phase=='recover'then check(integer(t.phaseTicks)and t.phaseTicks<R.recoveryTicks,'invalid recovery clock '..u.id)end
    if t.phase~='choose'then check(type(t.spot)=='table','missing builder work spot '..u.id)end
    if type(t.spot)=='table'then check(integer(t.spot.x)and integer(t.spot.y)and(t.spot.direction=='N'or t.spot.direction=='S'or t.spot.direction=='E'or t.spot.direction=='W'),'invalid builder work spot '..u.id)end
   end
  end
 end end
 for _,b in pairs(w.buildings)do local c=b.construction;if c then
  check(type(c)=='table','invalid construction state '..b.id)
  if type(c)=='table'then
   check(c.version==nil or c.version==2,'unknown construction version '..b.id)
   check(type(c.required)=='table'and type(c.consumed)=='table','missing construction quantities '..b.id)
   local house=D.houses[b.type];local cost=house and house.cost or{};check(house~=nil,'unknown construction house '..b.id)
   local spent,total=0,0;local quantities=house~=nil and type(c.required)=='table'and type(c.consumed)=='table'
   check(c.phase=='prepare'or c.phase=='materials','invalid construction stage '..b.id)
   for ware,n in pairs(cost)do
    local required=type(c.required)=='table'and c.required[ware]
    local consumed=type(c.consumed)=='table'and(c.consumed[ware]or 0)
    check(required==n,'construction requirement changed '..b.id..':'..ware);if required~=n then quantities=false end
    local valid=integer(consumed)and consumed>=0 and consumed<=n
    check(valid,'invalid consumed construction material '..b.id..':'..ware)
    if valid then spent=spent+consumed else quantities=false end;total=total+n*R.reservePerMaterial
   end
   for ware in pairs(type(c.required)=='table'and c.required or{})do check(cost[ware]~=nil,'foreign required construction ware '..b.id..':'..ware)end
   for ware in pairs(type(c.consumed)=='table'and c.consumed or{})do check(cost[ware]~=nil,'foreign consumed construction ware '..b.id..':'..ware)end
   if c.version==2 then
    check(c.rulesVersion==R.version,'construction rules mismatch '..b.id)
    local reserve=integer(c.reserve)and c.reserve>=0 and c.reserve<=R.reservePerMaterial and c.reserve%R.effortPerHit==0
    local effort=integer(c.progressEffort)and c.progressEffort>=0 and c.progressEffort<=total and c.progressEffort%R.effortPerHit==0
    check(reserve,'invalid shared build reserve '..b.id);check(effort,'invalid build effort '..b.id)
    if reserve and effort and quantities then
     check(c.reserve+c.progressEffort==spent*R.reservePerMaterial,'construction material conservation '..b.id)
     local ware,phase=phaseWare(c);check(c.materialPhase==phase,'construction phase mismatch '..b.id)
     check((c.reserve==0 and c.activeWare==nil)or(c.reserve>0 and c.activeWare==ware),'construction reserve ware mismatch '..b.id)
     if b.state~='complete'then check(b.progress==(total>0 and c.progressEffort/total or 1),'construction progress mismatch '..b.id)end
    end
    local map=assigned[b.id]or{};local count=0;for _ in pairs(map)do count=count+1 end
    local limit=c.phase=='prepare'and preparationLimit(b)or(house and house.construction.maxWorkers or 0)
    local representative;for id in pairs(map)do if not representative or id<representative then representative=id end end
    check(b.builderId==representative,'builder representative mismatch '..b.id)
    if c.phase=='prepare'then
     check(c.progressEffort==0 and c.reserve==0 and spent==0,'material consumed before foundation preparation '..b.id)
     check(c.prepareTicks==nil or(integer(c.prepareTicks)and c.prepareTicks>=0 and c.prepareTicks<R.prepareHitsPerTile*R.prepareHitTicks),'invalid groundwork clock '..b.id)
     check(c.prepareIndex==nil or(integer(c.prepareIndex)and c.prepareIndex>=0 and c.prepareIndex<=(house and #N.SourceFootprint(b)or 0)),'invalid groundwork cursor '..b.id)
    end
    local spots={}
    for id in pairs(map)do local t=w.units[id].task;if type(t.spot)=='table'and integer(t.spot.x)and integer(t.spot.y)then local key=t.spot.x..','..t.spot.y;check(not spots[key],'duplicate construction work position '..b.id);spots[key]=id end end
    check(count<=limit,'too many builders '..b.id)
    check(type(b.builderIds)=='table','missing construction worker map '..b.id)
    for id in pairs(type(b.builderIds)=='table'and b.builderIds or{})do check(map[id]==true,'stale builder ownership '..b.id..':'..id)end
    for id in pairs(map)do check(b.builderIds and b.builderIds[id]==true,'missing builder ownership '..b.id..':'..id)end
   elseif c.activeWare then
    local legacyCount=0;for _ in pairs(assigned[b.id]or{})do legacyCount=legacyCount+1 end;check(legacyCount<=1,'multiple legacy bridge owners '..b.id)
    check((c.activeWare=='wtTimber'or c.activeWare=='wtStone')and type(c.consumed)=='table'and(c.consumed[c.activeWare]or 0)>0,'invalid legacy reserve ware '..b.id)
    check(integer(c.work or 0)and(c.work or 0)>=0 and(c.work or 0)<R.legacyTicksPerMaterial,'invalid legacy material clock '..b.id)
   end
  end
 end end
 return #errors==0,errors
end
return C
