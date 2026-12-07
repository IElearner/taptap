local Arrival=require('sim.Arrival')
-- Original outside work variants; the miner's ore work remains inside its mine.
local R=require('sim.economy.Runtime');local D=R.D;local N=require('sim.Navigation');local P=require('sim.economy.Production')
local G={}
-- Derived spatial buckets retain references, so growth, quantities and work
-- reservations are read live. Membership changes use the same revisions as
-- navigation/field construction; no index data is written into saved worlds.
local resourceIndexes=setmetatable({},{__mode='k'})
local CELL=8
local function indexFor(w,fields)
 local holder=resourceIndexes[w];if not holder then holder={};resourceIndexes[w]=holder end
 local name=fields and'fields'or'resources';local objects=w[name]
 local revision=fields and(w.navigationRevision or 0)or(w.resourceRevision or 0)
 local index=holder[name]
 if not index or index.objects~=objects or index.revision~=revision then
  index={objects=objects,revision=revision,buckets={},positions={}}
  for id,r in pairs(objects)do
   local k=math.floor(r.x/CELL)..','..math.floor(r.y/CELL)
   local bucket=index.buckets[k];if not bucket then bucket={};index.buckets[k]=bucket end
   bucket[#bucket+1]={id=id,resource=r};index.positions[r.x..','..r.y]=true
  end
  holder[name]=index
 end
 return index
end
local function nearby(w,x1,y1,x2,y2,fields)
 local index=indexFor(w,fields);local result={}
 for y=math.floor(y1/CELL),math.floor(y2/CELL)do for x=math.floor(x1/CELL),math.floor(x2/CELL)do
  for _,entry in ipairs(index.buckets[x..','..y]or{})do
   local r=entry.resource
   if r.x>=x1 and r.x<=x2 and r.y>=y1 and r.y<=y2 then result[#result+1]=entry end
  end
 end end
 return result
end
local growthBuildingCache=setmetatable({},{__mode='k'})
local function houseAt(w,key)
 local cache=growthBuildingCache[w]
 if not cache or cache.revision~=(w.navigationRevision or 0)then
  cache={revision=w.navigationRevision or 0,tiles={},entrances={}}
  for _,b in pairs(w.buildings)do if b.state~='destroyed'then local e=N.Entrance(w,b);cache.entrances[e.x..','..e.y]=true;for _,p in ipairs(N.Footprint(b))do cache.tiles[p.x..','..p.y]=b end end end
  growthBuildingCache[w]=cache
 end
 return cache.tiles[key]
end
local function resourceKind(kind)return kind=='goldOre'and'gold'or kind=='ironOre'and'iron'or kind end
function G.MiningArea(w,b)
 if b.inheritedMiningArea then return b.inheritedMiningArea end
 local h=D.houses[b.type];local kind=h and h.gather and resourceKind(h.gather.resource)
 local custom=h and h.gather and h.gather.miningArea
 local r=custom and {custom.left or -custom.x1,custom.up or -custom.y1,custom.right or custom.x2,custom.down or custom.y2}or(kind=='coal'or kind=='brine')and{4,5,5,2}or kind=='gold'and{7,11,6,2}or kind=='iron'and{7,11,5,2}
 if not r then return nil end
 local p=N.Entrance(w,b)
 return{x1=p.x-r[1],y1=p.y-r[2],x2=p.x+r[3],y2=p.y+r[4],resourceKind=kind,source='KM_Terrain.GetMiningRect'}
end
local dirs={{0,-1,'N'},{1,-1,'NE'},{1,0,'E'},{1,1,'SE'},{0,1,'S'},{-1,1,'SW'},{-1,0,'W'},{-1,-1,'NW'}}
local function distance(a,b)return(a.x-b.x)^2+(a.y-b.y)^2 end
local function variant(h,script)for _,v in ipairs(h.gather.workVariants or{})do if v.script==script then return v end end end
local function occupied(w,u,p)
 for _,other in pairs(w.units)do local t=other.task;local q=t and t.workPoint
  if other.id~=u.id and other.alive and q and q.x==p.x and q.y==p.y then return true end
 end
 return false
end
local function workPoint(w,u,r,kind)
 if kind=='cornField'or kind=='wineField'or kind=='plant'then
  if not occupied(w,u,r)and N.Passable(w,r.x,r.y,false)and N.FindShared(w,u,r,false)then return{x=r.x,y=r.y},'N'end;return
 end
 local best,dir,score
 for _,v in ipairs(dirs)do
  local permitted=kind~='tree'or v[1]~=0 and v[2]~=0
  if kind=='stone'then permitted=v[3]=='N'end
  local p={x=r.x-v[1],y=r.y-v[2]}
  if permitted and not occupied(w,u,p)and N.Passable(w,p.x,p.y,false)then local d=distance(u,p)
   if(not score or d<score)and N.FindShared(w,u,p,false)then best,dir,score=p,v[3],d end
  end
 end
 return best,dir
end
local function forestPolicy()return D.chinese and D.chinese.forest or{maxTrees=20,spacing=2,clearance=1,replantCooldown=300}end
local function plantable(w,p,taskId)
 local policy=forestPolicy();local key=p.x..','..p.y
 houseAt(w,key)
 for dy=-policy.clearance,policy.clearance do for dx=-policy.clearance,policy.clearance do
  local k=(p.x+dx)..','..(p.y+dy)
  if w.roads[k]or w.fields[k]or growthBuildingCache[w].tiles[k]or growthBuildingCache[w].entrances[k]then return false end
 end end
 for _,entry in ipairs(nearby(w,p.x-policy.spacing+1,p.y-policy.spacing+1,p.x+policy.spacing-1,p.y+policy.spacing-1))do local r=entry.resource
  if(r.kind or r.type)=='tree'and(r.state=='growing'or(r.quantity or 0)>0)and math.abs(r.x-p.x)<policy.spacing and math.abs(r.y-p.y)<policy.spacing then return false end
 end
 for k,id in pairs(w.economyPlantSites or{})do if id~=taskId then
  local x,y=k:match('^(%-?%d+),(%-?%d+)$')
  if x and math.abs(tonumber(x)-p.x)<policy.spacing and math.abs(tonumber(y)-p.y)<policy.spacing then return false end
 end end
 -- Stump jobs also reserve their centre before a new tree exists.
 for _,entry in ipairs(nearby(w,p.x-policy.spacing+1,p.y-policy.spacing+1,p.x+policy.spacing-1,p.y+policy.spacing-1))do local r=entry.resource;if(r.kind or r.type)=='tree'and r.state=='stump'and r.economyReservedBy and r.economyReservedBy~=taskId and math.abs(r.x-p.x)<policy.spacing and math.abs(r.y-p.y)<policy.spacing then return false end end
 return N.Passable(w,p.x,p.y,false)
end
function G.ForestCount(w,b,u,excludeTaskId)
 local home=N.Entrance(w,b);local range=D.units[u.type].miningRange;local count=0
 local function reachable(p)
  if distance(home,p)>range*range then return false end
  for _,v in ipairs(dirs)do local q={x=p.x-v[1],y=p.y-v[2]};if v[1]~=0 and v[2]~=0 and N.Passable(w,q.x,q.y,false)and N.FindShared(w,home,q,false)then return true end end
  return false
 end
 for _,entry in ipairs(nearby(w,home.x-range,home.y-range,home.x+range,home.y+range))do local r=entry.resource
  if(r.kind or r.type)=='tree'and(r.state=='growing'or(r.quantity or 0)>0 or r.state=='stump'and r.economyReservedBy and r.economyReservedBy~=excludeTaskId)and reachable(r)then count=count+1 end
 end
 for k,id in pairs(w.economyPlantSites or{})do if id~=excludeTaskId then local x,y=k:match('^(%-?%d+),(%-?%d+)$');if x and reachable{x=tonumber(x),y=tonumber(y)}then count=count+1 end end end
 return count
end
local function resourcePositions(w)
 return indexFor(w,false).positions
end
local function vacantPlantSite(w,u,home,range)
 local objects=resourcePositions(w)
 for radius=1,range do
  for dy=-radius,radius do for dx=-radius,radius do
   -- Each ring is visited once; first reachable candidate returns immediately.
   if math.abs(dx)==radius or math.abs(dy)==radius then
    local p={x=math.floor(home.x+dx),y=math.floor(home.y+dy)}
    if distance(home,p)<=range*range and not objects[p.x..','..p.y]and plantable(w,p)then
     local wp=workPoint(w,u,p,'plant');if wp then return p,wp end
    end
   end
  end end
 end
end
local growthSchedules=setmetatable({},{__mode='k'})
function G.Grow(w)
 require('sim.Minerals').Update(w)
 -- Keep the original tile phase and age thresholds. Only visit this tick's
 -- due bucket; topology edits still clear overlapping trees immediately.
 local pace=D.constants.TERRAIN_PACE or 200
 local cache=growthSchedules[w]
 if not cache or cache.objects~=w.resources or cache.fields~=w.fields or cache.revision~=(w.resourceRevision or 0)or cache.navigation~=(w.navigationRevision or 0)or cache.width~=w.width or cache.pace~=pace then
  cache={objects=w.resources,fields=w.fields,navigation=w.navigationRevision or 0,width=w.width,pace=pace,trees={},crops={}}
  local function add(buckets,p)
   local phase=((p.y-1)*w.width+p.x-1)%pace
   local bucket=buckets[phase];if not bucket then bucket={};buckets[phase]=bucket end;bucket[#bucket+1]=p
  end
  for _,r in pairs(w.resources)do if r.kind=='tree'then
   local key=r.x..','..r.y;local site=w.roads[key]or w.fields[key]or houseAt(w,key)
   if site and(site==true or site.state=='complete')then
    if r.state~='cleared'then r.state='cleared';r.quantity=0;r.removed=true;r.workedBy=nil;w.resourceRevision=(w.resourceRevision or 0)+1 end
   elseif not site then add(cache.trees,r)end
  end end
  for _,f in pairs(w.fields)do if f.state=='complete'then
   if f.age==nil then f.age=f.kind=='wine'and 1 or 0 end
   add(cache.crops,f)
  end end
  cache.revision=w.resourceRevision or 0;growthSchedules[w]=cache
 end
 for _,r in ipairs(cache.trees[w.tick%pace]or{})do if r.state=='growing'then
  r.age=(r.age or 1)+1;if r.age>=(D.constants.TREE_AGE_FULL or 40)then r.quantity=1;r.state='mature';w.resourceRevision=(w.resourceRevision or 0)+1 end
 end end
 for _,f in ipairs(cache.crops[w.tick%pace]or{})do
  if f.age>0 and f.age<255 then f.age=f.age+1
   local full=f.kind=='wine'and(D.constants.WINE_AGE_FULL or 25)or(D.constants.CORN_AGE_FULL or 32)
   if f.age>=full then f.age=255;f.stage='ripe'else f.stage='growing'end
  end
 end
end
-- The on-deposit design keeps extraction at the internal tool station.
-- A quarry's former outward strike sequence is now performed at the rock face.
local function startBound(w,b,u,index,recipe)
 local r,why=require('sim.DepositBinding').Active(w,b)
 if not r then b.waitReason=why;return false end
 if b.type=='htQuarry' then
  recipe=R.Copy(recipe)
  local strikes=assert(recipe.outside.ticksByDirection.N)
  table.insert(recipe.houseStages,1,{action='haWork2',ticks=strikes})
  recipe.outside=nil
 end
 local t=R.Task(u,'production',b)
 t.mineResourceId=r.id;t.resourceId=r.id
 local okay,reserveError=R.Reserve(b,u,t,recipe.inputs or{},recipe.outputs)
 if not okay then b.waitReason=reserveError;return false end
 r.economyReservedBy=t.id
 if not P.Start(w,b,u,index,recipe,t)then r.economyReservedBy=nil;R.Release(b,t);return false end
 return true
end
function G.Start(w,b,u,index,recipe)
 if b.boundDepositId then return startBound(w,b,u,index,recipe)end
 local retry=u.gatherRetry
 local resourceRev=w.resourceRevision or 0;local navRev=w.navigationRevision or 0;local explorationRev=w.exploration and w.exploration.revision or 0
 local stockChanged=false
 if retry and retry.outputStock then for ware,n in pairs(retry.outputStock)do if(b.inventory[ware]or 0)+(b.reservedIn[ware]or 0)~=n then stockChanged=true;break end end end
 if retry and not stockChanged and retry.buildingId==b.id and w.tick<retry.tick and retry.resourceRev==resourceRev and retry.navRev==navRev and retry.explorationRev==explorationRev then return false end
 u.gatherRetry=nil
 local h=D.houses[b.type];local kind=resourceKind(h.gather.resource);local range=b.inheritedGatherRange or D.units[u.type].miningRange
 -- KM_Terrain.GetMiningRect is relative to PointBelowEntrance; miners have
 -- no outside MiningRange and never walk onto an ore tile.
 local oreRect=not recipe.outside and G.MiningArea(w,b)or nil
 if not range and not oreRect then b.waitReason='missing original mining range';return false end
 -- Full houses and missing inputs need no resource search or pathfinding. A
 -- forester has no product promise: planting must remain possible at full stock.
 if h.gather.mode~='plant'then
  for ware,n in pairs(recipe.inputs or{})do if(b.inventory[ware]or 0)-(b.reservedOut[ware]or 0)<n then b.waitReason='waiting for '..ware;return false end end
  if kind~='cornField'then for ware,n in pairs(recipe.outputs or{})do if(b.inventory[ware]or 0)+(b.reservedIn[ware]or 0)+n>R.Capacity(b,ware,'outputs')then b.waitReason='output full: '..ware;return false end end end
 end
 local outputRoom=true
 for ware,n in pairs(recipe.outputs or{})do if(b.inventory[ware]or 0)+(b.reservedIn[ware]or 0)+n>R.Capacity(b,ware,'outputs')then outputRoom=false end end
 local home=N.Entrance(w,b);local target,point,direction,script,targetKey;local best
 local fieldKind=kind=='cornField'or kind=='wineField'
 local candidates={}
 if not(kind=='tree'and h.gather.mode=='plant')then
 local rect=oreRect or{x1=home.x-range,y1=home.y-range,x2=home.x+range,y2=home.y+range}
 for _,entry in ipairs(nearby(w,rect.x1,rect.y1,rect.x2,rect.y2,fieldKind))do local id,r=entry.id,entry.resource;local matching
  if fieldKind then matching=r.state=='complete'and r.kind==(kind=='cornField'and'corn'or'wine')and((r.age or 0)>=255 and outputRoom or not u.fieldHarvestOnly and kind=='cornField'and(r.age or 0)==0)
  else local actual=r.kind or r.type;matching=(actual==kind or kind=='fishWater'and actual=='fish')and(r.quantity or 0)>0 end
  local d=distance(fieldKind and u or home,r)
  if fieldKind and(r.age or 0)<255 then d=d+100000 end
  local within=require('sim.Exploration').IsExplored(w,r.x,r.y)and(oreRect and r.x>=oreRect.x1 and r.x<=oreRect.x2 and r.y>=oreRect.y1 and r.y<=oreRect.y2 or not oreRect and range and distance(home,r)<=range*range)
  if matching and not r.boundBuildingId and not r.economyReservedBy and within then candidates[#candidates+1]={id=id,resource=r,distance=d}end
 end
 end
 table.sort(candidates,function(a,other)if a.distance==other.distance then if type(a.id)==type(other.id)then return a.id<other.id end;return tostring(a.id)<tostring(other.id)end;return a.distance<other.distance end)
 for _,candidate in ipairs(candidates)do local r,id=candidate.resource,candidate.id
  if not recipe.outside then target,point,direction,best,targetKey=r,home,'N',candidate.distance,id;break
  else local p,dir=workPoint(w,u,r,kind);if p then target,point,direction,best,targetKey=r,p,dir,candidate.distance,id;break end end
 end
 if target then
  script=recipe.outside and recipe.outside.script
  if kind=='cornField'and(target.age or 0)==0 then script='gsFarmerSow'end
 elseif kind=='tree'and h.gather.mode~='cut'and b.woodcutterMode~='cut'then
  if w.tick<(u.forestRestUntil or 0)then b.waitReason='forester resting between planting jobs';return false end
  if G.ForestCount(w,b,u)>=forestPolicy().maxTrees then b.waitReason='managed forest at tree limit';u.gatherRetry={buildingId=b.id,tick=w.tick+200,resourceRev=resourceRev,navRev=navRev,explorationRev=explorationRev};return false end
  -- Replant a real stump first, then a vacant tile. No timber is minted by planting.
  local stumps=nearby(w,home.x-range,home.y-range,home.x+range,home.y+range)
  table.sort(stumps,function(a,other)if type(a.id)==type(other.id)then return a.id<other.id end;return tostring(a.id)<tostring(other.id)end)
  for _,entry in ipairs(stumps)do local r=entry.resource
   if(r.kind or r.type)=='tree'and r.state=='stump'and plantable(w,r)and not r.economyReservedBy and distance(home,r)<=range*range then local p=workPoint(w,u,r,'plant');if p then target,point,direction,script=r,p,'N','gsWoodCutterPlant';break end end
  end
  if not target then
   local p,wp=vacantPlantSite(w,u,home,range)
   if p then target={x=p.x,y=p.y,newTree=true};point=wp;direction='N';script='gsWoodCutterPlant'end
  end
 end
 if not target then
  if not outputRoom then
   b.waitReason='output full: '..tostring(next(recipe.outputs or{}))
   local stock={};for ware in pairs(recipe.outputs or{})do stock[ware]=(b.inventory[ware]or 0)+(b.reservedIn[ware]or 0)end
   u.gatherRetry={buildingId=b.id,tick=w.tick+10,resourceRev=resourceRev,navRev=navRev,explorationRev=explorationRev,outputStock=stock};return false
  end
  b.waitReason='no available '..kind;u.gatherRetry={buildingId=b.id,tick=w.tick+10,resourceRev=resourceRev,navRev=navRev,explorationRev=explorationRev};return false
 end
 if b.type=='htForesters'and script=='gsWoodCutterPlant'and not require('sim.economy.Nursery').HasReady(b)then return require('sim.economy.Nursery').Start(w,b,u,index)end
 local t=R.Task(u,recipe.outside and'gather'or'production',b);t.recipeIndex=index;t.resourceId=target.id or targetKey;t.workPoint=point;t.direction=direction;t.script=script;t.stage=recipe.outside and'outbound'or'return'
 local outputs,why=R.Outputs(recipe);if not outputs then b.waitReason=why;return false end
 if script=='gsFarmerSow'or script=='gsWoodCutterPlant'then outputs={}end
 t.sowingOnly=script=='gsFarmerSow'
 local okay,reason=R.Reserve(b,u,t,recipe.inputs or{},outputs);if not okay then b.waitReason=reason;return false end
 if b.type=='htForesters'and script=='gsWoodCutterPlant'and not require('sim.economy.Nursery').Reserve(b,t)then R.Release(b,t);return false end
 if target.newTree then t.plantPoint={x=target.x,y=target.y};w.economyPlantSites=w.economyPlantSites or{};w.economyPlantSites[target.x..','..target.y]=t.id else target.economyReservedBy=t.id end
 if recipe.outside then
  local v=variant(h,script)or recipe.outside;t.outside=R.Copy(v);t.workTicks=v.ticksByDirection and v.ticksByDirection[direction]
  -- A tree falls only after a sustained series of visible axe strikes.
  -- Original work frames loop for the whole phase; the remake's slower
  -- harvesting cadence keeps the tree standing during those strikes.
  if script=='gsWoodCutterCut'and t.workTicks then t.workTicks=math.max(t.workTicks,240)end
  if not t.workTicks then R.Release(b,t);if target.id then target.economyReservedBy=nil end;b.waitReason='missing actual outside animation count';return false end
  t.preTicks=script=='gsFisherCatch'and 13 or 0;t.postTicks=script=='gsFisherCatch'and 15 or script=='gsWoodCutterCut'and 10 or 0
  t.afterTicks=v.afterDelay or 0;t.elapsed=0;u.task=t;if u.inBuildingId==b.id then t.stage='exitHouse'end
 else t.mineResourceId=target.id;P.Start(w,b,u,index,recipe,t)end
 b.waitReason=nil;return true
end
local function acquire(w,b,u,t)
 local h=D.houses[b.type];local field=h.gather.resource=='cornField'or h.gather.resource=='wineField'
 local r=t.resourceId and(field and w.fields[t.resourceId]or w.resources[t.resourceId])
 if t.script=='gsWoodCutterPlant'then
  local point=r or t.plantPoint
  if not point or not plantable(w,point,t.id)then return false end
  if b.type=='htForesters'and not require('sim.economy.Nursery').Plant(w,b,u,t)then return false end
  if not r then local id=w.nextId;w.nextId=id+1;r={id=id,x=t.plantPoint.x,y=t.plantPoint.y,kind='tree',type='tree'};w.resources[id]=r end
  u.forestRestUntil=w.tick+forestPolicy().replantCooldown
  r.quantity=0;r.age=1;r.state='growing';r.economyReservedBy=nil;if w.economyPlantSites then w.economyPlantSites[r.x..','..r.y]=nil end;R.Event(w,'plant',nil,0,u.id,r.id,u,'original forester planting');w.resourceRevision=(w.resourceRevision or 0)+1;return true
 elseif t.script=='gsFarmerSow'then
  if not r or r.economyReservedBy~=t.id or(r.age or 0)~=0 then return false end
  r.age=1;r.stage='growing';r.sownAt=w.tick;r.economyReservedBy=nil;R.Event(w,'sow',nil,0,u.id,r.id or t.resourceId,u,'original corn sowing');return true
 end
 if not r or r.economyReservedBy~=t.id then return false end
 if field then if(r.age or 0)<255 then return false end;r.harvestedAt=w.tick;r.age=h.gather.resource=='wineField'and 1 or 0;r.stage=r.age==0 and'empty'or'growing'
 else if(r.quantity or 0)<=0 then return false end;require('sim.Minerals').Initialize(r);r.quantity=r.quantity-1;if h.gather.resource=='tree'then r.quantity=0;r.state='stump';r.age=0 end;w.resourceRevision=(w.resourceRevision or 0)+1 end
 r.economyReservedBy=nil
 local ware=D.houses[b.type].recipes[t.recipeIndex].outputTypes[1]
 local prior=field and u.carry and u.carry.raw and u.carry.ware==ware and u.carry or nil
 local count=(prior and prior.quantity or 0)+1
 u.carry={ware=ware,quantity=count,fieldHarvestBundle=field or nil,sourceId=prior and prior.sourceId or r.id or t.resourceId,destId=b.id,raw=true,instanceId=prior and prior.instanceId or t.id..':gathered'};t.acquired=true
 if field then t.fieldTripCount=count end
 R.Event(w,'gather',ware,1,r.id or t.resourceId,u.id,u,'real outside resource acquired; original house processing still pending')
 return true
end
-- Continue real adjacent plots without a ceremonial return/rest per tile.
-- A single visible sheaf represents at most three actual harvested field lots.
local function continueField(w,b,u,t)
 local kind=D.houses[b.type].gather.resource
 if(kind~='cornField'and kind~='wineField')or(u.condition or 0)<(D.constants.UNIT_MIN_CONDITION or 360)then return false end
 local carry=u.carry;local count=carry and carry.quantity or 0
 if count>=3 then return false end
 local recipe=D.houses[b.type].recipes[t.recipeIndex]
 if count>0 then for ware,n in pairs(recipe.outputs)do if(b.inventory[ware]or 0)+(b.reservedIn[ware]or 0)+n>R.Capacity(b,ware,'outputs')then return false end end end
 local oldOutputs=R.Copy(t.outputs);R.Release(b,t);u.task=nil;u.fieldHarvestOnly=count>0 or nil
 local started=G.Start(w,b,u,t.recipeIndex,recipe);u.fieldHarvestOnly=nil
 if started then
  local next=u.task
  if count>0 then
   local record=b.economyReservations[next.id]
   for ware,n in pairs(oldOutputs)do next.outputs[ware]=(next.outputs[ware]or 0)+n;record.outputs[ware]=(record.outputs[ware]or 0)+n;b.reservedIn[ware]=(b.reservedIn[ware]or 0)+n end
   next.fieldTripCount=count+1
  end
  R.Event(w,'fieldWorkContinued',nil,0,t.id,next.id,u,'same field trip; tools retained')
  return true
 end
 assert(R.Reserve(b,u,t,t.inputs or{},oldOutputs));u.task=t;return false
end
local function preserveHarvest(w,b,u,t)
 local carry=u.carry
 if not(carry and carry.raw and carry.fieldHarvestBundle)then return false end
 R.Release(b,t);local outputs={}
 for ware,n in pairs(D.houses[b.type].recipes[t.recipeIndex].outputs)do outputs[ware]=n*carry.quantity end
 assert(R.Reserve(b,u,t,{},outputs));t.stage='return';t.acquired=true;t.fieldTripCount=carry.quantity;t.fieldContinuationChecked=true;t.failed=nil
 return true
end
function G.Update(w,b,u,t)
 -- KM_UnitTaskMining.WalkShouldAbandon / FindAnotherWorkPlan: a later
 -- construction plan may invalidate a previously selected outside workplace.
 if not t.acquired and(t.stage=='outbound'or t.stage=='prepare'or t.stage=='outside'or t.stage=='post')then
  local r=t.resourceId and(w.resources[t.resourceId]or w.fields[t.resourceId])
  local valid=t.workPoint and N.Passable(w,t.workPoint.x,t.workPoint.y,false)
  if t.script=='gsWoodCutterPlant'then valid=valid and(r or t.plantPoint)and plantable(w,r or t.plantPoint,t.id)
  elseif t.resourceId then valid=valid and r and r.economyReservedBy==t.id end
  if valid and t.stage=='outbound'and u.waitReason and not u.path then valid=N.Find(w,u,t.workPoint,false)~=nil end
  if not valid then
   require('sim.economy.Nursery').Cancel(w,b,u,t)
   R.Release(b,t)
   if r and r.economyReservedBy==t.id then r.economyReservedBy=nil end
   if t.plantPoint and w.economyPlantSites then w.economyPlantSites[t.plantPoint.x..','..t.plantPoint.y]=nil end
   if preserveHarvest(w,b,u,t)then u.path=nil;u._pathTarget=nil;u.waitReason=nil;return end
   u.task=nil;u.path=nil;u._pathTarget=nil;u.waitReason=nil;b.production=nil;b.progress=0
   R.Event(w,'workReplanned',nil,0,t.id,b.id,u,'outside workplace changed; old reservations released')
   local recipe=D.houses[b.type].recipes[t.recipeIndex]
   if not G.Start(w,b,u,t.recipeIndex,recipe)then u.task=R.Task(u,'economyReturn',b);u.state='returning';u.action='walk'end
   return
  end
 end
 if t.stage=='recoverCargo'then
  local drop=w.economyDrops and w.economyDrops[t.dropId];if not drop or drop.state~='ground'then b.waitReason='same gathered cargo unavailable';return end
  u.inBuildingId=nil;if R.WalkVisual(w,u,t,drop,'uaWalk','recoverCargo')then u.carry=R.Copy(drop.carry);drop.state='recovered';t.stage='return';R.Event(w,'transfer',u.carry.ware,u.carry.quantity or 1,drop.id,u.id,u,'same raw cargo recovered')end;return
 elseif t.stage=='exitHouse'then
  if R.DoorVisual(w,u,t,b,false,t.outside.to or'uaWalk')then if b.type=='htForesters'and not require('sim.economy.Nursery').Pick(w,b,u,t)then b.waitReason='等待同一棵树苗';return end;t.stage='outbound'end;return
 elseif t.stage=='return'then
  if not Arrival.Ready(w,'fromField',u,b,t)then return end
  if not t.fieldContinuationChecked then t.fieldContinuationChecked=true;if continueField(w,b,u,t)then return end end
  if not R.EnterHouse(w,u,t,b,t.outside and t.outside.returnAction or'uaWalk')then return end
  if t.sowingOnly and not next(t.outputs or{})then
   R.Release(b,t);u.task=nil;u.action='idle';u.state='idle';u.workAnimation=nil;u.restUntil=w.tick+(D.houses[b.type].workerRestTicks or 0);b.production=nil;b.progress=0;return
  end
  t.kind='production';P.Start(w,b,u,t.recipeIndex,D.houses[b.type].recipes[t.recipeIndex],t);return
 elseif t.stage=='outbound'then
  u.inBuildingId=nil;u.state='working';if R.WalkVisual(w,u,t,t.workPoint,t.outside.to or'uaWalk','outbound')then t.stage=t.preTicks>0 and'prepare'or'outside';t.elapsed=0;u.direction=t.direction end
 else
  if not Arrival.Ready(w,'field',u,b,t)then return end
  u.state='working';u.direction=t.direction;u.workAnimation=t.outside.action
  u.action=t.script=='gsWoodCutterCut'and'chop'or t.script=='gsWoodCutterPlant'and'plant'or t.script=='gsFarmerSow'and'sow'or t.script=='gsFisherCatch'and'fish'or'harvest'
  t.elapsed=t.elapsed+1
  local shownPhase=t.stage
  local sourceAction=t.stage=='prepare'and'uaWork1'or t.stage=='post'and t.script=='gsFisherCatch'and'uaWork'or t.outside.action
  local still=(t.stage=='post'and t.script=='gsWoodCutterCut'or t.stage=='afterDelay')and(t.script=='gsWoodCutterCut'and 5 or 0)or nil
  local limit=t.stage=='prepare'and t.preTicks or t.stage=='outside'and t.workTicks or t.stage=='post'and t.postTicks or t.afterTicks
  R.Visual(u,t,shownPhase,sourceAction,t.elapsed,limit,{stillFrame=still})
  if t.elapsed>=limit then t.elapsed=0
   if t.stage=='prepare'then t.stage='outside'
   elseif t.stage=='outside'and t.postTicks>0 then t.stage='post'
   elseif t.stage=='outside'or t.stage=='post'then
    if not acquire(w,b,u,t)then require('sim.economy.Nursery').Cancel(w,b,u,t);if preserveHarvest(w,b,u,t)then local r=t.resourceId and w.fields[t.resourceId];if r and r.economyReservedBy==t.id then r.economyReservedBy=nil end;return end;b.waitReason='actual gathering target changed';t.outputs={};t.failed=true;t.stage='return';local r=t.resourceId and(w.resources[t.resourceId]or w.fields[t.resourceId]);if r and r.economyReservedBy==t.id then r.economyReservedBy=nil end;if t.plantPoint and w.economyPlantSites then w.economyPlantSites[t.plantPoint.x..','..t.plantPoint.y]=nil end;return end
    t.stage=t.afterTicks>0 and'afterDelay'or'return'
   else t.stage='return'end
  end
 end
 R.Publish(b,u,t)
end
return G
