-- Worker location owns the production clock. Rendering never starts or commits work.
local C=require('reborn.Catalog')
local Space=require('reborn.Space')
local Clock=require('reborn.TaskClock')
local Book=require('reborn.StockBook')
local Resources=require('reborn.Resources')
local WoodRest=require('reborn.WoodcutterRest')
local Chop=require('reborn.WoodcutterChop')
local W={version=1}
local outside={tree=true,stone=true,cornField=true,wineField=true,fishWater=true}
local function key(p)return p.x..','..p.y end
local function account(b)return'work:'..b.id end
function W.NormalizeFields(w)
 for _,f in pairs(w.fields or{})do if type(f.stage)=='number'then
  local stage=f.stage;f.stage=stage>=4 and'ripe'or stage<=0 and'bare'or'growing';f.age=stage>=4 and 255 or math.floor(stage*255/4)
 end end
 for _,b in pairs(w.buildings)do if b.nextFieldPhase=='sow'then b.growUntil=nil end end
end
function W.Outdoor(b)return outside[C.buildings[b.type].source]==true end
function W.Setup(w,b)
 if b.geometryVersion==43 then require('reborn.Workflow43').Ensure(w,b)end
 if not b.workerId then return end
 local u=w.units[b.workerId]
 if b.workVersion~=W.version then
  b.workVersion=W.version;b.workerJob={phase='idle'};b.production=nil
  -- Legacy saves only positioned workers on the frontage. No teleport or production replay.
  u.action='idle';u.state='idle';u.route=nil;u.visualAnimation=nil
 end
 if not w.book.accounts['u:'..u.id]then Book.Open(w.book,'u:'..u.id,'cargo')end
 if not w.book.accounts[account(b)]then Book.Open(w.book,account(b),'ground')end
end
local function pose(w,u,action,phase,elapsed)
 u.action=action;u.state=action=='work'and'working'or action=='walk'and'walking'or'idle'
 local raw=action=='work'and(u.workSemantic=='sow'and'uaWork1'or'uaWork')or action=='walk'and'uaWalk'or'idle'
 if u.workSemantic=='plant'and action=='work'then u.action='plant'end
 u.visualAnimation={version=1,owner='reborn-work',phase=phase,action=raw,direction=u.direction or'S',frameCount=8,
  frameIndex0=action=='idle'and 0 or(elapsed or 0)%8,loop=true,visibility=u.inBuildingId and'inside'or'world',
  toolSemantic=action=='work'and u.workSemantic=='plant'and'shovel'or nil}
end
local function walk(w,u,api)
 u.workWalkTicks=(u.workWalkTicks or 0)+1
 local arrived=api.move(u);pose(w,u,arrived and'idle'or'walk','walk',u.workWalkTicks)
 return arrived
end
local function doorRoute(w,b,u,inside)
 local door=Space.Door(w.spatial.buildings[b.id]);local front=b.entrance
 u.hidden=nil;u.inside=nil;u.inBuildingId=nil;u.inDoorway=true
 u.route={{x=inside and door.x or front.x,y=inside and door.y or front.y}};u.routeIndex=1
end
local function atHome(w,b,u)
 u.inBuildingId=b.id;u.inside=true;u.hidden=true;u.inDoorway=nil;u.route=nil
 pose(w,u,'idle','inside',0)
end
local function home(w,b,u,api,phase)
 if u.inBuildingId==b.id then atHome(w,b,u);return true end
 local front=b.entrance
 if not u.inDoorway then
  if math.abs(u.x-front.x)>.00001 or math.abs(u.y-front.y)>.00001 then
   if not u.route and not api.setRoute(w,u,front,false)then b.phase='无法返回建筑';pose(w,u,'idle','blocked',0);return false end
   if not walk(w,u,api)then b.phase=phase or'返回建筑';return false end
  end
  doorRoute(w,b,u,true)
 end
 if walk(w,u,api)then atHome(w,b,u);return true end
 b.phase='进门';return false
end
local function field(w,b)
 local resource=w.resources[b.sourceId];return resource and w.fields[key(resource)]
end
local function chooseSite(w,b,u,api)
 local source=w.resources[b.sourceId];if not source then return nil end
 -- Farmers stand on the field; fishers stand on the bank, never in water.
 local candidates=Resources.Sites(w,b,source)
 if b.type=='htWoodcutters'then
  local preferred=Chop.Prefer(w,b.workerJob)
  table.sort(candidates,function(a,c)
   local pa,pc=Chop.Plan(source,a,b.geometryVersion),Chop.Plan(source,c,b.geometryVersion)
   local av=pa and pa.direction==preferred;local cv=pc and pc.direction==preferred
   if av~=cv then return av end
   return a.x<c.x
  end)
 end
 if b.geometryVersion==43 and b.type=='htFishermans'then
  table.sort(candidates,function(a,c)
   local pa=a.y==source.y and a.x<source.x;local pc=c.y==source.y and c.x<source.x
   if pa~=pc then return pa end
   return math.abs(a.x-b.entrance.x)+math.abs(a.y-b.entrance.y)<math.abs(c.x-b.entrance.x)+math.abs(c.y-b.entrance.y)
  end)
 end
 for _,p in ipairs(candidates)do
  if api.setRoute(w,u,p,false)then
   if b.type=='htWoodcutters'then b.workerJob.treePlan=Chop.Plan(source,p,b.geometryVersion)end
   return p
  end
 end
end
local function faceSource(w,b,u)
 local r=w.resources[b.sourceId];if not r then return end
 local dx,dy=r.x-u.x,r.y-u.y
 u.direction=math.abs(dx)>math.abs(dy)and(dx>0 and'E'or'W')or(dy>0 and'S'or'N')
end
local function carryOutput(w,b,u,r,api)
 -- Gathered goods belong to this worker until they cross their own door again.
 if not api.produce(w,b,r,account(b))then return false end
 for ware,n in pairs(r.outputs or{})do
  local claim=assert(Book.Reserve(w.book,account(b),api.aid(b),ware,n))
  assert(Book.Pickup(w.book,claim,'u:'..u.id))
  b.workerJob.claim=claim;u.carry={ware=ware,quantity=n}
 end
 return true
end
local function deliver(w,b,u)
 local j=b.workerJob
 if j.claim then assert(Book.Deliver(w.book,j.claim));w.book.claims[j.claim]=nil;j.claim=nil;u.carry=nil end
end
local function plant(w,b)
 if C.buildings[b.type].source=='tree'then
  if not Resources.RestoreTree(w,w.resources[b.sourceId])then return false end
  w.metrics.planted=(w.metrics.planted or 0)+1
 end
 return true
end
function W.Update(w,b,r,api)
 W.Setup(w,b)
 local u=w.units[b.workerId];local j=b.workerJob;local d=C.buildings[b.type]
 b.production=nil
 if not u.alive then b.phase='缺少工人';return end
 if b.geometryVersion==43 and require('reborn.Workflow43').BeforeWork(w,b,u,r)then return end
 if require('reborn.BuildingScene').BeforeWork(w,b,u,r)then return end
 if b.geometryVersion~=43 and WoodRest.Update(w,b,u,deliver)then return end
 if j.phase=='idle'and d.source and not Resources.Bind(w,b)then home(w,b,u,api);b.phase='附近没有可达的'..(Resources.names[({ironOre='iron',goldOre='gold',fishWater='fish',cornField='corn',wineField='wine'})[d.source]or d.source]or'资源');return end
 local f=field(w,b)
 if f and f.growUntil then b.growUntil=f.growUntil end
 if f and j.phase=='idle'then b.nextFieldPhase=f.stage=='bare'and'sow'or'harvest'end
 if f and b.growUntil then
  local remaining=math.max(0,b.growUntil-w.tick);f.stage=remaining==0 and'ripe'or'growing';f.age=math.floor((1-remaining/180)*255)
 end
 if j.phase=='idle'then
  local reason
  if not b.enabled then reason='已停工'
  elseif not r then reason='待命'
  elseif b.growUntil and w.tick<b.growUntil then reason='等待作物生长'
  else
   for ware in pairs(r.outputs or{})do if (b.inventory[ware]or 0)>=12 then reason='成品待运';break end end
   if not reason and not api.allInputs(w,b,r.inputs or{})then reason='等待原料'end
   local source=b.sourceId and w.resources[b.sourceId]
   if not reason and source and source.quantity<1 and b.type~='htForesters'then reason='资源耗尽'end
  end
  if reason then home(w,b,u,api);b.phase=reason;return end
  if W.Outdoor(b)then
   if u.inBuildingId==b.id then doorRoute(w,b,u,false);j.phase='exit'
   else j.phase='findSite'end
  else j.phase='enter'end
 end
 if j.phase=='exit'then
  b.phase='出门';if walk(w,u,api)then u.inDoorway=nil;j.phase='findSite'end;return
 end
 if j.phase=='findSite'then
  local p=chooseSite(w,b,u,api)
  if not p then b.phase='找不到可达作业点';j.phase='idle';b.sourceId=nil;return end
  j.site=p;j.phase='outbound';b.phase='前往作业点';return
 end
 if j.phase=='outbound'then
  b.phase='前往作业点';if walk(w,u,api)then
   if j.treePlan then j.phase='approachTree';u.route={{x=j.treePlan.x,y=j.treePlan.y}};u.routeIndex=1
   else j.phase='working';faceSource(w,b,u)end
  end;return
 end
 if j.phase=='approachTree'then
  b.phase='靠近树干';if walk(w,u,api)then j.site={x=u.x,y=u.y};j.phase='working';u.direction=j.treePlan.direction end;return
 end
 if j.phase=='enter'then
  if home(w,b,u,api)then j.phase='working'end;return
 end
 if j.phase=='working'then
  local source=b.sourceId and w.resources[b.sourceId]
  if b.type=='htWoodcutters'and(not j.treePlan or(j.treePlan.direction~='W'and j.treePlan.direction~='E'))then
   j.phase='findSite';u.route=nil;b.phase='调整作业位置';return
  end
  if d.source and(not source or source.removed or b.type=='htForesters'and not Resources.Plantable(source)or b.type~='htForesters'and not Resources.Available(w,source))then
   b.task=nil;j.phase=W.Outdoor(b)and'return'or'idle';b.phase='资源耗尽';pose(w,u,'idle','depleted',0);return
  end
  if not b.enabled then
   b.phase='已停工';pose(w,u,'idle','paused',0)
   if b.type=='htWoodcutters'and b.task then Chop.Animation(u,j,b.task.elapsed,true)end
   return
  end
  if not b.task then
   local sow=f and b.nextFieldPhase=='sow'
   j.sowing=not not sow
   u.workSemantic=b.type=='htForesters'and'plant'or sow and'sow'or nil
   local ticks=sow and 60 or r.ticks or(d.source=='cornField'and 160 or d.source=='wineField'and 180 or 150)
   b.task=Clock.New('production',{{name=sow and'sow'or'work',ticks=ticks,contact=ticks}})
  end
  if f and(j.sowing and f.stage~='bare'or not j.sowing and f.stage~='ripe')then b.task=nil;j.phase='return';b.phase='田地状态已变化';return end
  b.phase=j.sowing and'播种'or'生产中'
  local elapsed=b.task.elapsed
  if b.geometryVersion==43 then require('reborn.Workflow43').Process(w,b,u,elapsed)end
  pose(w,u,'work',j.sowing and'sow'or'work',elapsed)
  if b.type=='htWoodcutters'then Chop.Animation(u,j,elapsed,false)end
  if not W.Outdoor(b)then
   b.visualWorkTicks=(b.visualWorkTicks or 0)+1
   -- Indoor workers are invisible; only the building's real production clock animates.
   b.production={action='work',stage='processing',stageTicks=elapsed,stageDuration=b.task.phases[b.task.index].ticks,animation={frameIndex0=elapsed%8,frameCount=8}}
  end
  Clock.Step(b.task,function()
   if j.sowing then
    f.stage='growing';f.age=0;b.growUntil=w.tick+180;f.growUntil=b.growUntil;b.nextFieldPhase='harvest';return true
   end
   if not next(r.outputs or{})then return plant(w,b)end
   if not api.allInputs(w,b,r.inputs or{})then return false end
   if W.Outdoor(b)then
    if not carryOutput(w,b,u,r,api)then return false end
    if f then f.stage='bare';f.age=0;b.growUntil=nil;f.growUntil=nil;b.nextFieldPhase='sow' end
   elseif not api.produce(w,b,r,b.geometryVersion==43 and require('reborn.Workflow43').OutputAccount(w,b)or nil)then return false end
   return true
  end)
  if b.task.done then
   b.task=nil;b.production=nil
   if W.Outdoor(b)then j.phase='return';u.route=nil else j.phase='idle';atHome(w,b,u)end
  end
  return
 end
 if j.phase=='return'then
  b.phase='携货返回'
  if home(w,b,u,api,'返回建筑')then
   if b.geometryVersion~=43 and WoodRest.Applies(b)and j.claim then WoodRest.Begin(b)
   else deliver(w,b,u);b.workerJob={phase='idle'};if b.geometryVersion==43 then b.sceneTrips=(b.sceneTrips or 0)+1 end end
  end
 end
end
function W.Check(w)
 for _,b in pairs(w.buildings)do if b.workerId and b.workVersion==W.version then
  local u=w.units[b.workerId];local j=b.workerJob
  if u.inBuildingId and not u.meal then
   local p=Space.Door(w.spatial.buildings[b.id])
   if u.inBuildingId~=b.id or math.abs(u.x-p.x)>.00001 or math.abs(u.y-p.y)>.00001 then return false,'室内工人不在正门内点'end
  end
  if j.phase=='working'and W.Outdoor(b)then
   if not j.site or math.abs(u.x-j.site.x)>.00001 or math.abs(u.y-j.site.y)>.00001 then return false,'户外生产未到作业点'end
  elseif j.phase=='working'and not W.Outdoor(b)and u.inBuildingId~=b.id then return false,'室内生产未进屋'end
  if j.claim then
   local claim=w.book.claims[j.claim]
   if not claim or claim.carrier~='u:'..u.id or not u.carry then return false,'采集携货归属丢失'end
  end
 end end
 return true
end
return W
