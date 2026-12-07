local Arrival=require('sim.Arrival')
local Deposits=require('sim.DepositBinding')
local D=require('data.Definitions')
local Terrain=require('sim.Terrain')
local N={}
-- Native pacing is a session binding, not a change to source KaM timing or saves.
local movementScales=setmetatable({}, {__mode='k'})
function N.SetMovementScale(w,scale)movementScales[w]=scale end
function N.MovementScale(w)return movementScales[rawget(w,'_navigationWorld')or w]or 1 end
local trafficStates=setmetatable({}, {__mode='k'})
function N.SetTraffic(w,enabled)trafficStates[w]=enabled and{crossings={}}or nil end
-- Optional metric geometry binding supplied by the native 3D client. The
-- original standalone simulator retains its original footprint and save data.
local physicalFootprints=setmetatable({}, {__mode='k'})
function N.SetPhysicalFootprint(b,cells)physicalFootprints[b]=cells end
local routeCaches=setmetatable({}, {__mode="k"})
local caches=setmetatable({}, {__mode="k"})
local sourceCaches=setmetatable({}, {__mode='k'})
local sourceWalks=setmetatable({}, {__mode='k'})
-- Per-tick route geometry is presentation data. It stays out of saved units.
local tickPaths=setmetatable({}, {__mode='k'})
function N.TickPath(w,u)
 w=rawget(w,'_navigationWorld')or w
 local paths=tickPaths[w];local p=paths and paths[u]
 return p and p.tick==w.tick and p or nil
end
-- Resource quantity revisions also cover ore/fish/brine, which never obstruct
-- walking. Keep topology derived and weakly owned, outside authoritative saves.
local topologies=setmetatable({}, {__mode='k'})
local roadNetworks=setmetatable({}, {__mode='k'})
local function topology(w)
 w=rawget(w,'_navigationWorld')or w
 local t=topologies[w]
 if not t then t={version=0,blocking={},scratch={}};topologies[w]=t end
 local geology=Deposits.Index(w)
 local geologicalRevision=t.geology~=geology.topologyToken;t.geology=geology.topologyToken
 local replaced=t.resources~=w.resources
 local changed=geologicalRevision or t.navigation~=(w.navigationRevision or 0)or t.buildings~=w.buildings or t.roads~=w.roads or t.terrain~=w.terrain or replaced
 if replaced or t.resourceRevision~=(w.resourceRevision or 0)then
  local blocking=t.scratch;for k in pairs(blocking)do blocking[k]=nil end
  for _,r in pairs(w.resources or{})do
   if r.kind=='tree'and(r.quantity or 0)>0 and r.state~='stump'and r.state~='growing'then blocking[r.x..','..r.y]=true end
  end
  if not changed then
   for k in pairs(blocking)do if not t.blocking[k]then changed=true;break end end
   if not changed then for k in pairs(t.blocking)do if not blocking[k]then changed=true;break end end end
  end
  if changed then t.scratch=t.blocking;t.blocking=blocking end
  t.resources=w.resources;t.resourceRevision=w.resourceRevision or 0
 end
 if changed then t.version=t.version+1 end
 t.navigation=w.navigationRevision or 0;t.buildings=w.buildings;t.roads=w.roads;t.terrain=w.terrain
 return t
end
function N.Invalidate(w) w.navigationRevision=(w.navigationRevision or 0)+1;caches[w]=nil;routeCaches[w]=nil;sourceCaches[w]=nil;topologies[w]=nil end
local function key(x,y) return x..','..y end
local function routeRevision(w)
 return (w.navigationRevision or 0)..':obstacles:'..topology(w).version
end
-- Decisions can watch collision changes without treating a mined ore count as
-- a road edit. This derived revision is also safe to rebuild after loading.
function N.RouteRevision(w)return routeRevision(w)end
N.stoneRoadMultiplier=1.08
local function onStone(w,x,y)
 local r=w.roads[key(math.floor(x+.5),math.floor(y+.5))]
 return r==true or type(r)=='table'and r.state=='complete'and(r.roadType or'stone')=='stone'
end
local function roadMultiplier(w,ax,ay,bx,by)
 return onStone(w,ax,ay)and onStone(w,bx,by)and N.stoneRoadMultiplier or 1
end
function N.RoadMultiplier(w,from,to)return roadMultiplier(w,from.x,from.y,to.x,to.y)end

function N.Entrance(w,b)
 if b.type=='htWoodcutters'and b.geometryVersion==23 then return{x=b.x+2,y=b.y+3}end
 if b.type=='htWoodcutters'and b.geometryVersion==18 then return{x=b.x+3,y=b.y+3}end
 local d=D.houses[b.type]; local e=assert(d.entrance,'missing source entrance')
 return {x=b.x+e.x,y=b.y+e.y}
end
function N.Door(w,b)
 if b.type=='htWoodcutters'and b.geometryVersion==23 then return{x=b.x+2,y=b.y+2}end
 if b.type=='htWoodcutters'and b.geometryVersion==18 then return{x=b.x+3,y=b.y+2}end
 local h=D.houses[b.type];local p=assert(h.doorTile,'missing source door tile')
 return{x=b.x+p.x,y=b.y+p.y}
end
-- KM_Points.GetLengthDiag. This is the original bidding/path length metric,
-- distinct from Euclidean distance used for a sprite's continuous movement.
function N.LengthDiag(a,b)
 local dx,dy=math.abs(a.x-b.x),math.abs(a.y-b.y)
 return math.max(dx,dy)+.41*math.min(dx,dy)
end
function N.EffectiveSpeed(kind,diagonal,w)
 local raw=assert(D.units[kind].speed,'missing source unit speed')
 -- KM_ResUnits: StepsPerTile=Round(1/Speed), diagonal=Round(1.41/Speed).
 local value=(diagonal and 1.41 or 1)/raw;local floor=math.floor(value)
 local steps=(value-floor==.5)and(floor%2==0 and floor or floor+1)or math.floor(value+.5)
 local world=w and(rawget(w,'_navigationWorld')or w)
 return (world and movementScales[world]or 1)/math.max(1,steps),math.max(1,steps)
end
-- The sole permitted house-interior movement segment: PointBelowEntrance to
-- Entrance (PlanYX=2). Ordinary walking never bypasses a building footprint.
function N.WalkDoor(w,u,b,goingIn)
 if goingIn and not u.inDoorway and not Arrival.Ready(w,'enter',u,b,u.task)then return false end
 if not goingIn and u.inBuildingId==b.id and not Arrival.Ready(w,'leave',u,b,u.task)then return false end
 local outside,door=N.Entrance(w,b),N.Door(w,b)
 -- Walk has always accepted arrivals within 1e-5. Old saves can therefore
 -- already be waiting to enter while a few millionths off the entrance;
 -- normalize only that reached outside point before the stricter door leg.
 if math.abs(u.x-outside.x)<.00001 and math.abs(u.y-outside.y)<.00001 then
  u.x,u.y=outside.x,outside.y
 end
 if not goingIn and u.inBuildingId==b.id and math.abs(u.x-outside.x)<1e-6 and math.abs(u.y-outside.y)<1e-6 then
  -- Legacy saves represented an invisible inside unit at the outside point.
  u.x,u.y=door.x,door.y
 end
 local target=goingIn and door or outside
 if math.abs(u.x-target.x)<1e-6 and math.abs(u.y-target.y)<1e-6 then
  u.x,u.y=target.x,target.y;u.inDoorway=nil;u.doorHouseId=nil;u.inBuildingId=goingIn and b.id or nil;return true
 end
 if math.abs(u.x-door.x)>1e-6 or u.y<door.y-1e-6 or u.y>outside.y+1e-6 then
  u.waitReason='需要从建筑正门进出';return false
 end
 if u._movedTick==w.tick then return false end
 local speed=N.EffectiveSpeed(u.type,false,w)
 u._movedTick=w.tick;u.walkOffset=nil;u.inBuildingId=nil;u.inDoorway=true;u.doorHouseId=b.id
 u.walkAnimationTicks=(u.walkAnimationTicks or 0)+1
 u.y=u.y+(goingIn and-1 or 1)*math.min(speed,math.abs(target.y-u.y))
 u.direction=goingIn and'N'or'S';u.action='walk';u.path=nil;u.waitReason=nil
 if math.abs(u.y-target.y)<1e-6 then u.x,u.y=target.x,target.y;u.inDoorway=nil;u.doorHouseId=nil;u.inBuildingId=goingIn and b.id or nil;return true end
 return false
end
function N.SourceFootprint(b)
 if b.type=='htWoodcutters'and(b.geometryVersion==18 or b.geometryVersion==23)then
  local out={};for y=0,2 do for x=0,5 do out[#out+1]={x=b.x+x,y=b.y+y}end end;return out
 end
 local d=D.houses[b.type]; local out={}
 if d.footprint then
  for y,row in ipairs(d.footprint) do for x,value in ipairs(row) do if value~=0 then out[#out+1]={x=b.x+x-1,y=b.y+y-1} end end end
 else for y=0,d.height-1 do for x=0,d.width-1 do out[#out+1]={x=b.x+x,y=b.y+y} end end end
 return out
end
function N.Footprint(b)return physicalFootprints[b] or N.SourceFootprint(b)end
-- A synchronous path search cannot change terrain. Resolve its collision maps
-- once, instead of revalidating deposits/topology for every A* neighbour.
local function collisionContext(w)
 w=rawget(w,'_navigationWorld')or w
 local stamp=topology(w)
 local c=caches[w]
 if not c or c.revision~=stamp.version then
  c={revision=stamp.version,occupied={}}
  for _,b in pairs(w.buildings)do if b.state~='destroyed'then
   for _,p in ipairs(N.Footprint(b))do c.occupied[key(p.x,p.y)]=b.id end
  end end
  for k in pairs(stamp.blocking)do c.occupied[k]=true end
  caches[w]=c
 end
 return w,c,Deposits.Index(w)
end
local function passable(w,c,geology,x,y,roadOnly,accessId,site)
 if x<1 or y<1 or x>w.width or y>w.height then return false end
 local k=key(x,y);local terrain=w.terrain and w.terrain[k];local rocks=geology.cells[k]
 if not Terrain.Pass(w,x,y,25)then return false end
 if (terrain=='water' or terrain=='sand') and not Terrain.DryFeet(w,x,y) or terrain=='blocked'or terrain=='mountain'and not(site and(rocks or site.allows[geology.roots[k]]))then return false end
 if rocks then for _,id in ipairs(rocks)do if not site or not site.allows[id]then return false end end end
 if c.occupied[k]and c.occupied[k]~=accessId then return false end
 if roadOnly then local r=w.roads[k];return r and(r==true or r.state=='complete')or false end
 return true
end
function N.Passable(w,x,y,roadOnly,accessId,site)
 local world,collision,geology=collisionContext(w)
 return passable(world,collision,geology,x,y,roadOnly,accessId,site)
end
local function queryPassable(w)
 local world,collision,geology=collisionContext(w)
 -- Access checks are pure while the same collision context and native tick
 -- remain current. Share them across synchronous route queries: a moving
 -- handover may test many road joins against the same terrain in one tick.
 -- Geometry invalidation replaces this context; the tick bounds retention.
 local memo=collision.queryMemo
 if not memo or memo.tick~=world.tick then
  memo={tick=world.tick,modes={},nilAccess={},nilResult={}}
  collision.queryMemo=memo
 end
 return function(x,y,roadOnly,accessId)
  local mode=roadOnly and 1 or 2
  local modes=memo.modes[mode];if not modes then modes={};memo.modes[mode]=modes end
  local access=accessId==nil and memo.nilAccess or accessId
  local cells=modes[access];if not cells then cells={};modes[access]=cells end
  local k=key(x,y);local result=cells[k]
  if result~=nil then if result==memo.nilResult then return nil end;return result end
  result=passable(world,collision,geology,x,y,roadOnly,accessId)
  cells[k]=result==nil and memo.nilResult or result
  return result
 end
end
-- Separate enemy settlements add disconnected road networks. A citizen joining
-- its own supplier network must not run A* from every road tile on the map.
local function roadComponent(w,x,y)
 w=rawget(w,'_navigationWorld')or w
 local stamp=topology(w);local cache=roadNetworks[w]
 if not cache or cache.stamp~=stamp or cache.version~=stamp.version then cache={stamp=stamp,version=stamp.version,labels={},cells={},nextId=0};roadNetworks[w]=cache end
 local k=key(x,y);if cache.labels[k]then return cache.labels[k]end
 local canPass=queryPassable(w)
 if not canPass(x,y,true)then return nil end
 cache.nextId=cache.nextId+1;local id=cache.nextId;local queue={{x=x,y=y}};local head=1;cache.labels[k]=id
 while head<=#queue do local p=queue[head];head=head+1
  for _,d in ipairs({{0,-1},{1,0},{0,1},{-1,0}})do local px,py=p.x+d[1],p.y+d[2];local cell=key(px,py)
   if not cache.labels[cell]and canPass(px,py,true)and Terrain.DryStep(w,p.x,p.y,px,py)then cache.labels[cell]=id;queue[#queue+1]={x=px,y=py}end
  end
 end
 cache.cells[id]=queue;return id
end
function N.RoadComponent(w,point)
 return roadComponent(w,math.floor(point.x+.5),math.floor(point.y+.5))
end
-- Reusable pathfinding workspaces, like KaM's retained node lists. Returned
-- paths own their points; only search scratch records are recycled.
local searchWork=setmetatable({}, {__mode='k'})
local cardinal={{0,-1},{1,0},{0,1},{-1,0}}
local diagonalDirs={{0,-1},{1,0},{0,1},{-1,0},{1,-1},{1,1},{-1,1},{-1,-1}}
local function clearSearch(t)for k in pairs(t)do t[k]=nil end end
local function acquireSearch(w,kind)
 local all=searchWork[w];if not all then all={};searchWork[w]=all end
 local work=all[kind]
 if not work or work.busy then
  work={heap={},cost={},parent={},closed={},nodes={},parents={},candidates={},candidateRows={},reverse={}}
  if not all[kind]then all[kind]=work end
 end
 work.busy=true;work.sequence=0;work.parentCount=0;return work
end
local function releaseSearch(work)
 clearSearch(work.heap);clearSearch(work.cost);clearSearch(work.parent);clearSearch(work.closed)
 clearSearch(work.candidates);clearSearch(work.reverse)
 for _,pool in ipairs({work.nodes,work.parents,work.candidateRows})do
  for i=#pool,4097,-1 do pool[i]=nil end
 end
 work.busy=false
end
local function aStarLess(a,b)
 if math.abs(a.f-b.f)>1e-7 then return a.f<b.f end
 if math.abs(a.h-b.h)>1e-7 then return a.h<b.h end
 return a.order<b.order
end
local function distanceLess(a,b)return a.g<b.g or a.g==b.g and a.order<b.order end
local function pushSearch(work,x,y,g,h,less)
 local sequence=work.sequence+1;work.sequence=sequence
 local item=work.nodes[sequence]
 if not item then item={};work.nodes[sequence]=item end
 item.x,item.y,item.g,item.h,item.f,item.order=x,y,g,h,g+h,sequence
 local heap=work.heap;heap[#heap+1]=item
 local i=#heap
 while i>1 do local parent=math.floor(i/2);if not less(heap[i],heap[parent])then break end;heap[i],heap[parent]=heap[parent],heap[i];i=parent end
end
local function popSearch(work,less)
 local heap=work.heap;local item=heap[1];heap[1]=heap[#heap];heap[#heap]=nil
 local i=1
 while i*2<=#heap do local j=i*2;if j+1<=#heap and less(heap[j+1],heap[j])then j=j+1 end;if not less(heap[j],heap[i])then break end;heap[i],heap[j]=heap[j],heap[i];i=j end
 return item
end
local function parentPoint(work,x,y)
 local i=work.parentCount+1;work.parentCount=i
 local p=work.parents[i];if not p then p={};work.parents[i]=p end
 p.x,p.y=x,y;return p
end
local function candidateLess(a,b)return a.d<b.d or a.d==b.d and(a.y<b.y or a.y==b.y and a.x<b.x)end
local function findPath(w,from,to,roadOnly,accessId,blocked,unitCentres)
 local canPass=queryPassable(w)
 local cornerPass=canPass
 if blocked then
  local terrainPassable=canPass
  canPass=function(x,y,onRoad,access)
   return not blocked[key(x,y)] and terrainPassable(x,y,onRoad,access)
  end
 end
 if not unitCentres then cornerPass=canPass end
 local sx,sy=math.floor(from.x+.5),math.floor(from.y+.5)
 local tx,ty=math.floor(to.x+.5),math.floor(to.y+.5)
 if roadOnly and not canPass(sx,sy,true,accessId) then return nil,'当前位置没有完整道路' end
 if sx==tx and sy==ty then
  if Terrain.DryStep(w,from.x,from.y,to.x,to.y)then return {{x=to.x,y=to.y}} end
  return nil,'岸边路径浸水'
 end
 if not canPass(tx,ty,roadOnly,accessId) then return nil,'目的地不可通行' end
 if roadOnly and not accessId and roadComponent(w,sx,sy)~=roadComponent(w,tx,ty)then return nil,'道路尚未连通'end
 local work=acquireSearch(w,'astar')
 local heap,g,parent,closed=work.heap,work.cost,work.parent,work.closed;g[key(sx,sy)]=0
 local function push(x,y,cost)
  local dx,dy=math.abs(tx-x),math.abs(ty-y)
  local h=(roadOnly and dx+dy or math.max(dx,dy)+.41*math.min(dx,dy))/N.stoneRoadMultiplier
  pushSearch(work,x,y,cost,h,aStarLess)
 end
 push(sx,sy,0)
 local dirs=roadOnly and cardinal or diagonalDirs
 while #heap>0 do
  local p=popSearch(work,aStarLess);local pk=key(p.x,p.y)
  if not closed[pk] and p.g==g[pk] then
   if p.x==tx and p.y==ty then
    local rev=work.reverse;rev[1]={x=to.x,y=to.y};local c=parent[pk]
    while c and not(c.x==sx and c.y==sy) do rev[#rev+1]=c;c=parent[key(c.x,c.y)] end
    local path={};for i=#rev,1,-1 do local point=rev[i];path[#path+1]={x=point.x,y=point.y}end
    releaseSearch(work);return path
   end
   closed[pk]=true
   local origin=p.x==sx and p.y==sy and from or p
   for _,v in ipairs(dirs) do local x,y=p.x+v[1],p.y+v[2];local k=key(x,y)
    local diagonal=v[1]~=0 and v[2]~=0
    local corners=not diagonal or (cornerPass(p.x+v[1],p.y,roadOnly,accessId) and cornerPass(p.x,p.y+v[2],roadOnly,accessId))
    if not closed[k] and corners and canPass(x,y,roadOnly,accessId)
     and Terrain.DryStep(w,origin.x,origin.y,
       x==tx and y==ty and to.x or x,x==tx and y==ty and to.y or y) then
     local cost=p.g+(diagonal and 1.41 or 1)/roadMultiplier(w,p.x,p.y,x,y)
     if not g[k] or cost<g[k] then g[k]=cost;parent[k]=parentPoint(work,p.x,p.y);push(x,y,cost) end
    end
   end
  end
 end
 releaseSearch(work);return nil,'无可行道路'
end
local function cachedPath(w,from,to,roadOnly,accessId)
 local rev=topology(w).version
 local c=routeCaches[w]
 if not c or c.revision~=rev then c={revision=rev,entries={},queue={},next=1,size=0};routeCaches[w]=c end
 local start=Terrain.ShoreDeparture(w,from.x,from.y) and key(from.x,from.y) or key(math.floor(from.x+.5),math.floor(from.y+.5))
 local k=start..'>'..key(to.x,to.y)..':'..tostring(roadOnly)..':'..tostring(accessId)
 local stored=c.entries[k]
 if stored==nil then
  local path,reason=findPath(w,from,to,roadOnly,accessId)
  -- Evict one oldest query. Clearing the entire cache made busy road networks
  -- repeatedly recompute the same paths as soon as they crossed 256 pairs.
  if c.size>=4096 then local old=c.queue[c.next];c.entries[old]=nil else c.size=c.size+1 end
  c.queue[c.next]=k;c.next=c.next%4096+1
  stored={path=path,reason=reason};c.entries[k]=stored
 end
 return stored.path,stored.reason
end
-- Costing callers only inspect these paths; walkers retain independent copies.
N.FindShared=cachedPath
function N.Find(w,from,to,roadOnly,accessId)
 local path,reason=cachedPath(w,from,to,roadOnly,accessId)
 if not path then return nil,reason end
 local out={};for i,p in ipairs(path)do out[i]={x=p.x,y=p.y}end;return out
end
-- Moving squads can avoid occupied cells without changing static navigation.
function N.FindAround(w,from,to,blocked,unitCentres)
 -- Warriors occupy tile centres, not the full square of terrain. A diagonal
 -- can pass between two centres while still respecting both terrain corners.
 return findPath(w,from,to,false,nil,blocked,unitCentres==true)
end
-- A blocked formation may need the space between two neighbouring warriors.
-- Search a small half-tile lattice, keeping static tile walls and every body.
function N.FindBetweenUnits(w,from,to,centres)
 if math.abs(from.x-to.x)>16 or math.abs(from.y-to.y)>16 then return nil end
 local canPass=queryPassable(w)
 local minX=math.max(2,math.floor(math.min(from.x,to.x)*2)-12)
 local maxX=math.min(w.width*2,math.ceil(math.max(from.x,to.x)*2)+12)
 local minY=math.max(2,math.floor(math.min(from.y,to.y)*2)-12)
 local maxY=math.min(w.height*2,math.ceil(math.max(from.y,to.y)*2)+12)
 local sx,sy=math.floor(from.x*2+.5),math.floor(from.y*2+.5)
 local tx,ty=math.floor(to.x*2+.5),math.floor(to.y*2+.5)
 if math.abs(to.x-tx*.5)>.00001 or math.abs(to.y-ty*.5)>.00001 then return nil end
 local clearance2=.4*.4
 local function segment(a,b)
  if not Terrain.DryStep(w,a.x,a.y,b.x,b.y)then return false end
  local ax,ay=math.floor(a.x+.5),math.floor(a.y+.5)
  local bx,by=math.floor(b.x+.5),math.floor(b.y+.5)
  if not canPass(bx,by,false)or ax~=bx and ay~=by and
   (not canPass(ax,by,false)or not canPass(bx,ay,false))then return false end
  local dx,dy=b.x-a.x,b.y-a.y;local length2=dx*dx+dy*dy
  -- Half-tile points must also leave room for the body beside static walls,
  -- riverbanks and cliffs. Do not skim along the boundary of a blocked tile.
  for x=math.floor(math.min(a.x,b.x))-1,math.ceil(math.max(a.x,b.x))+1 do
   for y=math.floor(math.min(a.y,b.y))-1,math.ceil(math.max(a.y,b.y))+1 do
    if not canPass(x,y,false)then
     local first,last=0,1
     for _,axis in ipairs({{a.x,dx,x},{a.y,dy,y}})do
      local lo,hi=axis[3]-.7,axis[3]+.7
      if math.abs(axis[2])<1e-9 then
       if axis[1]<lo or axis[1]>hi then first,last=1,0;break end
      else
       local enter,leave=(lo-axis[1])/axis[2],(hi-axis[1])/axis[2]
       if enter>leave then enter,leave=leave,enter end
       first,last=math.max(first,enter),math.min(last,leave)
       if first>last then break end
      end
     end
     if first<=last then return false end
    end
   end
  end
  for _,other in ipairs(centres)do
   local t=length2>0 and math.max(0,math.min(1,((other.x-a.x)*dx+(other.y-a.y)*dy)/length2))or 0
   local rx,ry=a.x+dx*t-other.x,a.y+dy*t-other.y
   local start2=(a.x-other.x)^2+(a.y-other.y)^2
   local end2=(b.x-other.x)^2+(b.y-other.y)^2
   if rx*rx+ry*ry<clearance2-1e-8 and
    (rx*rx+ry*ry<start2-1e-8 or end2<=start2+1e-8)then return false end
  end
  return true
 end
 local sharedCell=sx==tx and sy==ty
 -- An off-centre start and the destination can round to one half-grid node.
 -- A blocked last fraction still needs a real detour to the true endpoint.
 if sharedCell and segment(from,to)then return {{x=to.x,y=to.y}}end
 local heap,order={},0
 local function less(a,b)return a.f<b.f or a.f==b.f and(a.h<b.h or a.h==b.h and a.order<b.order)end
 local function push(x,y,g,virtualStart)
  order=order+1;local h=math.sqrt((tx-x)^2+(ty-y)^2)
  local item={x=x,y=y,g=g,h=h,f=g+h,order=order,virtualStart=virtualStart};heap[#heap+1]=item
  local i=#heap;while i>1 do local p=math.floor(i/2);if not less(heap[i],heap[p])then break end;heap[i],heap[p]=heap[p],heap[i];i=p end
 end
 local function pop()
  local item=heap[1];heap[1]=heap[#heap];heap[#heap]=nil;local i=1
  while i*2<=#heap do local j=i*2;if j+1<=#heap and less(heap[j+1],heap[j])then j=j+1 end;if not less(heap[j],heap[i])then break end;heap[i],heap[j]=heap[j],heap[i];i=j end
  return item
 end
 local start=sharedCell and '@start' or key(sx,sy)
 local costs,parents,closed={[start]=0},{},{}
 local departures={}
 local dirs={{0,-1},{1,0},{0,1},{-1,0},{1,-1},{1,1},{-1,1},{-1,-1}}
 local function departure(a,b)
  local best,length
  for i=1,4 do
   local d=dirs[i]
   local point={x=a.x+d[1]*.5,y=a.y+d[2]*.5}
   local cost=1+2*math.sqrt((b.x-point.x)^2+(b.y-point.y)^2)
   if (not length or cost<length)and segment(a,point)and segment(point,b)then best,length=point,cost end
  end
  return best,length
 end
 push(sx,sy,0,sharedCell)
 while #heap>0 do
  local p=pop();local pk=p.virtualStart and start or key(p.x,p.y)
  if not closed[pk]and p.g==costs[pk]then
   if not p.virtualStart and p.x==tx and p.y==ty then
    local reverse={{x=to.x,y=to.y}};local prior=parents[pk]
    local first=pk
    while prior and not prior.virtualStart and not(not sharedCell and prior.x==sx and prior.y==sy)do
     reverse[#reverse+1]={x=prior.x*.5,y=prior.y*.5};first=key(prior.x,prior.y);prior=parents[first]
    end
    if departures[first]then reverse[#reverse+1]=departures[first]end
    local path={};for i=#reverse,1,-1 do path[#path+1]=reverse[i]end;return path
   end
   closed[pk]=true
   local a=pk==start and from or{x=p.x*.5,y=p.y*.5}
   for _,dir in ipairs(dirs)do
    local x,y=p.x+dir[1],p.y+dir[2];local k=key(x,y)
    if not closed[k]and x>=minX and x<=maxX and y>=minY and y<=maxY then
     local b={x=x*.5,y=y*.5}
     local via,edge
     if segment(a,b)then edge=dir[1]~=0 and dir[2]~=0 and math.sqrt(2)or 1
     elseif pk==start and (a.x~=sx*.5 or a.y~=sy*.5)then
      -- An off-grid unit between two nearby bodies can leave tangentially.
      -- Rounding its first step can turn that exit into an approach.
      via,edge=departure(a,b)
     end
     if edge then
      local cost=p.g+edge
      if not costs[k]or cost<costs[k]then
       costs[k]=cost;parents[k]=p;departures[k]=via;push(x,y,cost)
      end
     end
    end
   end
  end
 end
 return nil
end
-- KaM's fast bidding phase needs connectivity, not an A* route for every
-- supplier/destination pair. Preserve the cheap hit for already cached paths.
function N.RoadConnected(w,from,to)
 local rev=topology(w).version
 local cached=routeCaches[w]
 local sx,sy=math.floor(from.x+.5),math.floor(from.y+.5)
 local tx,ty=math.floor(to.x+.5),math.floor(to.y+.5)
 if cached and cached.revision==rev then
  local hit=cached.entries[key(sx,sy)..'>'..key(to.x,to.y)..':true:nil']
  if hit then return hit.path~=nil end
 end
 local canPass=queryPassable(w)
 if not canPass(sx,sy,true)then return false end
 if sx==tx and sy==ty then return true end
 if not canPass(tx,ty,true)then return false end
 return roadComponent(w,sx,sy)==roadComponent(w,tx,ty)
end
-- Empty-handed access is a separate leg: join the nearest reachable tile of
-- the supplier's completed road network, then stay on that network.
local function sourceRoute(w,from,to,allowDeparture)
 local x,y=math.floor(from.x+.5),math.floor(from.y+.5)
 if not N.Passable(w,math.floor(to.x+.5),math.floor(to.y+.5),true)then return nil end
 if N.Passable(w,x,y,true) then
  local road=cachedPath(w,from,to,true)
  if road or not allowDeparture then return road,nil end
 end
 local work=acquireSearch(w,'join')
 local candidates=work.candidates
 local component=roadComponent(w,math.floor(to.x+.5),math.floor(to.y+.5))
 local network=roadNetworks[rawget(w,'_navigationWorld')or w]
 for i,r in ipairs(network and network.cells[component]or{})do
  local c=work.candidateRows[i];if not c then c={};work.candidateRows[i]=c end
  c.x,c.y,c.d=r.x,r.y,N.LengthDiag(from,r);candidates[#candidates+1]=c
 end
 table.sort(candidates,candidateLess)
 if #candidates==0 then releaseSearch(work);return nil end
 -- One unweighted search supplies conservative physical-distance bounds for
 -- all road joins. The original A* still chooses every retained access path;
 -- its weighting, candidate order and exact final tie remain unchanged.
 local canPass=queryPassable(w)
 local heap,dist,settled=work.heap,work.cost,work.closed;dist[key(x,y)]=0
 local dirs=diagonalDirs
 local function step()
  local p=popSearch(work,distanceLess);local pk=key(p.x,p.y)
  if settled[pk]~=nil or p.g~=dist[pk]then return nil end
  settled[pk]=p.g
  local origin=p.x==x and p.y==y and from or p
  for _,v in ipairs(dirs)do
   local px,py=p.x+v[1],p.y+v[2];local k=key(px,py);local diagonal=v[1]~=0 and v[2]~=0
   if settled[k]==nil and(not diagonal or canPass(p.x+v[1],p.y,false)and canPass(p.x,p.y+v[2],false))and canPass(px,py,false)
    and Terrain.DryStep(w,origin.x,origin.y,px,py)then
    -- Match the first segment's exact fractional departure. Starting-cell
    -- cost zero is only a lower bound, including the same-cell special case.
    local edge=p.x==x and p.y==y and N.LengthDiag(from,{x=px,y=py})or(diagonal and 1.41 or 1)
    local g=p.g+edge
    if not dist[k]or g<dist[k]then dist[k]=g;pushSearch(work,px,py,g,0,distanceLess)end
   end
  end
  return network.labels[pk]==component and{x=p.x,y=p.y}or nil
 end
 pushSearch(work,x,y,0,0,distanceLess)
 local seed
 while #heap>0 and not seed do seed=step()end
 if not seed then releaseSearch(work);return nil end
 local seedRoad=cachedPath(w,seed,to,true)
 local seedAccess=cachedPath(w,from,seed,false)
 -- Both exist by the original road component and access graph. Retain the
 -- original search as a defensive fallback if an unusual legacy map disagrees.
 local function length(path)local cost=0;local prev=from;for _,p in ipairs(path)do cost=cost+N.LengthDiag(prev,p);prev=p end;return cost end
 local bestAccess,bestRoad,bestJoin,bestCost,bestIndex
 if seedRoad and seedAccess then
  bestAccess,bestRoad,bestJoin,bestCost=seedAccess,seedRoad,{x=seed.x,y=seed.y},length(seedAccess)
  for i,p in ipairs(candidates)do if p.x==seed.x and p.y==seed.y then bestIndex=i;break end end
  while #heap>0 and heap[1].g<=bestCost+1e-7 do step()end
 end
 for i,join in ipairs(candidates)do
  if bestCost and join.d>bestCost then break end
  local lower=settled[key(join.x,join.y)]
  if not bestCost or lower~=nil and lower<=bestCost+1e-7 then
   local road=cachedPath(w,join,to,true)
   if road then local access=cachedPath(w,from,join,false)
    if access then
     local cost=length(access)
     if not bestCost or cost<bestCost or cost==bestCost and i<bestIndex then
      bestAccess,bestRoad,bestJoin,bestCost,bestIndex=access,road,{x=join.x,y=join.y},cost,i
     end
    end
   end
  end
 end
 if not bestAccess then releaseSearch(work);return nil end
 local best={};for _,p in ipairs(bestAccess)do best[#best+1]=p end;for _,p in ipairs(bestRoad)do best[#best+1]=p end
 releaseSearch(work);return best,bestJoin
end
-- Access routes depend on exact endpoints and obstacle topology, not the tick.
-- Reuse stationary queries across ticks; bound retention so walking coordinates
-- cannot accumulate an unbounded history. Both successful and failed routes
-- expire when a road, building, blocking tree or deposit changes.
function N.SourceRoute(w,from,to,allowDeparture)
 local stamp=topology(w)
 local c=sourceCaches[w]
 if not c or c.stamp~=stamp or c.version~=stamp.version then
  c={stamp=stamp,version=stamp.version,entries={},queue={},next=1,size=0};sourceCaches[w]=c
 end
 local k=key(from.x,from.y)..'>'..key(to.x,to.y)..':'..tostring(allowDeparture)
 local hit=c.entries[k]
 if not hit then
  local path,join=sourceRoute(w,from,to,allowDeparture);hit={path=path,join=join}
  if c.size>=512 then c.entries[c.queue[c.next]]=nil else c.size=c.size+1 end
  c.queue[c.next]=k;c.next=c.next%512+1;c.entries[k]=hit
 end
 return hit.path,hit.join
end
function N.WalkSource(w,u,to,allowDeparture)
 local token=key(to.x,to.y)..':'..routeRevision(w)
 if u._sourceRouteToken~=token then u._sourceRouteToken=token;u._sourceJoin=nil;sourceWalks[u]=nil end
 local plan=sourceWalks[u];local depart=not u.carry or allowDeparture==true
 -- Keep this action's road-joining decision while its own movement advances.
 -- External movement, a different target/cargo mode or changed obstacles must
 -- revalidate it. A failed static route also waits for one of those changes.
 if not plan or plan.token~=token or plan.x~=u.x or plan.y~=u.y or plan.depart~=depart then
  local path,join=N.SourceRoute(w,u,to,depart)
  plan={token=token,x=u.x,y=u.y,depart=depart,available=path~=nil};sourceWalks[u]=plan
  u._sourceJoin=join
 end
 if not plan.available then u.waitReason='取货处没有可达的完整道路';return false end
 if u._sourceJoin then
  if not N.Walk(w,u,u._sourceJoin,false)then plan.x,plan.y=u.x,u.y;return false end
  u._sourceJoin=nil
 end
 local reached=N.Walk(w,u,to,true)
 plan.x,plan.y=u.x,u.y
 return reached
end
-- Mobile receivers (road workers and troops) need a final terrain leg. Choose
-- the nearest reachable exit of the sender's road network, rather than giving
-- the complete journey unrestricted terrain movement. Ordinary house cargo
-- never calls this exception. The reverse access search minimizes terrain use.
function N.ApproachRoute(w,from,to)
 if not N.Passable(w,math.floor(from.x+.5),math.floor(from.y+.5),true)then return N.Find(w,from,to,false),nil end
 local reverse,join=N.SourceRoute(w,to,from,true)
 if not reverse then return nil end
 if not join then return N.Find(w,from,to,true),nil end
 local road=N.Find(w,from,join,true);local spur=N.Find(w,join,to,false)
 if not road or not spur then return nil end
 for _,p in ipairs(spur)do road[#road+1]=p end
 return road,join
end
function N.WalkApproach(w,u,to)
 local shipment=u.deliveryId and w.deliveries and w.deliveries[u.deliveryId]
 local receiver=shipment and tostring(shipment.targetUnitId or shipment.destKey or shipment.destId)..':'..tostring(shipment.workerTaskKey)or''
 local owner=tostring(u.deliveryId)..':'..receiver
 local token=key(to.x,to.y)..':'..owner..':'..routeRevision(w)
 local t=u._roadApproach
 -- A moving receiver must not send a carrier back to the road after its
 -- off-road handover leg has begun. The rounded first step may still lie in
 -- a road tile; restarting that leg there causes permanent forward/back loops.
 -- Keep the leg for this same shipment and receiver. Walk below independently
 -- replans against every static revision; unrelated construction must not send
 -- a carrier back to its road join either. Legacy records replan once.
 if t and t.phase=='spur'and t.owner==owner then
  t.token=token
 elseif not t or t.token~=token then
  local onRoad=N.Passable(w,math.floor(u.x+.5),math.floor(u.y+.5),true)
  local path,join=N.ApproachRoute(w,u,to)
  if not path then u.waitReason='交接点没有可达路径';return false end
  t={token=token,owner=owner,phase=onRoad and'road'or'spur',exit=join or{x=to.x,y=to.y}}
  u._roadApproach=t
 end
 if t.phase=='road'then
  if not N.Walk(w,u,t.exit,true)then return false end
  t.phase='spur'
 end
 if N.Walk(w,u,to,false)then u._roadApproach=nil;return true end
 return false
end
-- Routine civilian trips prefer the destination's completed road network.
-- Like KM_UnitActionWalkTo.Route_ReturnToWalkable, a citizen outside that
-- network joins its nearest reachable tile, then follows the entire road leg.
-- A missing/disconnected road must not strand a citizen: houses without a
-- completed doorway road retain ordinary terrain access. Cargo uses the
-- separate strict WalkSource/Walk APIs and never inherits this fallback.
function N.FindCommute(w,from,to,roadOnly,accessId)
 if N.Passable(w,math.floor(to.x+.5),math.floor(to.y+.5),true,accessId)then
  local path=N.SourceRoute(w,from,to,true)
  if path then local out={};for i,p in ipairs(path)do out[i]={x=p.x,y=p.y}end;return out end
 end
 return N.Find(w,from,to,false,accessId)
end
function N.WalkCommute(w,u,to)return N.Walk(w,u,to,'commute')end
-- Accept a precomputed route without moving the unit. A squad can reuse one
-- corridor and give each member a short local join/tail; Walk still owns speed,
-- residual tick time, obstruction checks, and the rendered TickPath.
function N.AssignPath(w,u,to,path,roadOnly,halfTile)
 if type(path)~='table' or #path==0 then return false,'路径为空'end
 local passRoad=roadOnly==true
 local x,y=math.floor(u.x+.5),math.floor(u.y+.5)
 local previousX,previousY=u.x,u.y
 local copy={}
 for i,p in ipairs(path)do
  if type(p)~='table' or type(p.x)~='number' or type(p.y)~='number' or p.x~=p.x or p.y~=p.y then return false,'路径坐标无效'end
  local nx,ny=math.floor(p.x+.5),math.floor(p.y+.5)
  local dx,dy=nx-x,ny-y
  if math.abs(dx)>1 or math.abs(dy)>1 or dx==0 and dy==0 and i>1 and not halfTile then return false,'路径不连续'end
  if halfTile and((p.x-previousX)^2+(p.y-previousY)^2>2.0001 or p.x==previousX and p.y==previousY)then return false,'路径不连续'end
  if not Terrain.DryStep(w,previousX,previousY,p.x,p.y) or not N.Passable(w,nx,ny,passRoad,u._constructionAccessId)then return false,'路径已阻挡'end
  if dx~=0 and dy~=0 and(not N.Passable(w,x+dx,y,passRoad,u._constructionAccessId)
   or not N.Passable(w,x,y+dy,passRoad,u._constructionAccessId))then return false,'路径斜角被阻挡'end
  copy[i]={x=p.x,y=p.y};x,y=nx,ny;previousX,previousY=p.x,p.y
 end
 if math.abs(path[#path].x-to.x)>.00001 or math.abs(path[#path].y-to.y)>.00001 then return false,'路径终点不符'end
 local token=key(to.x,to.y)..tostring(roadOnly)..':'..routeRevision(w)
 u.path=copy;u._pathTarget=token;u.pathPrecision=halfTile and .5 or nil
 return true
end
-- Keep-right lanes belong to the actual movement trace. Routes stay cached on
-- road centres; reservations only yield movement, never restart pathfinding.
local function trafficWorld(w)return rawget(w,'_navigationWorld')or w end
local function trafficMover(u)
 -- A cached route is not motion: formations retain paths while holding or
 -- regrouping. Genuine queued traffic still follows its moving lane.
 return u.path and #u.path>0 and(u.action=='walk'or u.trafficWaiting==true)
  and u.state~='regrouping'and u.state~='holding'and u.state~='fighting'
end
local function laneOffset(w,u,dx,dy,to,x,y)
 if not trafficStates[trafficWorld(w)]or u.inDoorway or u.inBuildingId or D.units[u.type].isSoldier then return{x=0,y=0}end
 local len=math.sqrt(dx*dx+dy*dy)
 if len<1e-8 or not N.Passable(w,math.floor(x+.5),math.floor(y+.5),true)then return{x=0,y=0}end
 local width=.115
 local state=trafficStates[trafficWorld(w)]
 -- A resident stopped at a destination occupies the centre rather than a
 -- directional lane. Pass around it instead of walking through its shoulders.
 for ix=math.floor(x)-1,math.floor(x)+1 do for iy=math.floor(y)-1,math.floor(y)+1 do
  for _,entry in ipairs(state and state.hash and state.hash[key(ix,iy)]or{})do local other=entry.unit
   if other.id~=u.id and not trafficMover(other)then
    local rx,ry=entry.x-x,entry.y-y;local along=(rx*dx+ry*dy)/len;local across=math.abs(rx*dy-ry*dx)/len
    if along>-.4 and along<1.2 and across<.16 then width=.225 end
   end
  end
 end end
 local amount=width*math.min(1,math.sqrt((x-to.x)^2+(y-to.y)^2)/.65)
 return{x=-dy/len*amount,y=dx/len*amount}
end
local function crossingCourse(u,p,hx,hy)
 local after=u.path and u.path[2]
 local ex,ey=hx,hy
 if after then
  local dx,dy=after.x-p.x,after.y-p.y;local len=math.sqrt(dx*dx+dy*dy)
  if len>1e-8 then ex,ey=dx/len,dy/len end
 end
 return{hx=hx,hy=hy,ex=ex,ey=ey,straight=hx*ex+hy*ey>.999}
end
local function compatibleCrossing(a,b)
 local ingress=a.hx*b.hx+a.hy*b.hy
 -- Following the same route is governed by the .29-tile queue below.
 if ingress>.999 and a.ex*b.ex+a.ey*b.ey>.999 then return true end
 -- Opposite straight lanes are physically separate. A single exclusive
 -- junction owner deadlocked two queues at adjacent T junctions: each queue
 -- held one junction while waiting for the other, despite clear right lanes.
 return a.straight and b.straight and ingress<-.999
end
local function trafficBudget(w,u,p,to,dx,dy,length,budget)
 local world=trafficWorld(w);local state=trafficStates[world]
 if not state or u.inDoorway or u.inBuildingId or D.units[u.type].isSoldier then return budget end
 if state.tick~=w.tick then
  state.tick=w.tick;state.hash={}
  for _,other in pairs(world.units)do
   if other.alive and not other.inBuildingId and not other.inDoorway then
    local offset=other.walkOffset or{x=0,y=0};local x,y=other.x+offset.x,other.y+offset.y
    local k=key(math.floor(x),math.floor(y));local list=state.hash[k]or{};state.hash[k]=list
    list[#list+1]={unit=other,x=x,y=y}
   end
  end
  for k,claims in pairs(state.crossings)do
   for id,reservation in pairs(claims)do
    local owner=world.units[id]
    -- A stopped queue must release its old junction instead of holding it
    -- while waiting for a downstream crossing. Reservations are derived and
    -- are deliberately rebuilt after loading a save.
    if not owner or not owner.alive or owner.inBuildingId or owner.inDoorway or owner.trafficWaiting
     or not trafficMover(owner)or(owner.x-reservation.x)^2+(owner.y-reservation.y)^2>.85^2
     or w.tick-reservation.tick>70 then claims[id]=nil end
   end
   if not next(claims)then state.crossings[k]=nil end
  end
 end
 local hx,hy=dx/length,dy/length
 local px,py=math.floor(p.x+.5),math.floor(p.y+.5)
 local crossingKey,course
 if N.Passable(w,px,py,true)then
  local degree=0
  for _,d in ipairs({{1,0},{0,1},{-1,0},{0,-1}})do if N.Passable(w,px+d[1],py+d[2],true)then degree=degree+1 end end
  if degree>=3 and length<.9 and not(px==to.x and py==to.y)then
   crossingKey=key(px,py);course=crossingCourse(u,p,hx,hy)
   for id,reservation in pairs(state.crossings[crossingKey]or{})do
    if id~=u.id and not compatibleCrossing(course,reservation)then
     budget=math.min(budget,math.max(0,length-.62))
    end
   end
  end
 end
 local offset=laneOffset(w,u,dx,dy,to,u.x,u.y)
 local x,y=u.x+offset.x,u.y+offset.y
 for ix=math.floor(x)-1,math.floor(x)+1 do for iy=math.floor(y)-1,math.floor(y)+1 do
  for _,entry in ipairs(state.hash[key(ix,iy)]or{})do local other=entry.unit
   if other.id~=u.id and trafficMover(other)then
    local q=other.path[1];local ox,oy=q.x-other.x,q.y-other.y;local ol=math.sqrt(ox*ox+oy*oy)
    if ol>1e-8 and(hx*ox+hy*oy)/ol>.8 then
     local rx,ry=entry.x-x,entry.y-y;local ahead=rx*hx+ry*hy;local sideways=math.abs(rx*hy-ry*hx)
     if q.x==p.x and q.y==p.y then
      -- Visual lanes rotate at corners. Their previous-frame offsets can make
      -- both carriers appear ahead of each other. Order a converging queue by
      -- remaining centreline distance, with one deterministic overlap owner.
      ahead=length-ol
      if math.abs(ahead)<=1e-5 and other.id<u.id then ahead=1e-4 end
     end
     if ahead>1e-5 and sideways<.17 then budget=math.min(budget,math.max(0,ahead-.29))end
    end
   end
  end
 end end
 -- Claim only after checking the downstream queue. Previously a carrier
 -- unable to advance still renewed its exclusive lock on every tick.
 if crossingKey then
  local claims=state.crossings[crossingKey]
  if budget>1e-8 then
   claims=claims or{};state.crossings[crossingKey]=claims
   course.x,course.y,course.tick=px,py,w.tick;claims[u.id]=course
  elseif claims then claims[u.id]=nil;if not next(claims)then state.crossings[crossingKey]=nil end end
 end
 return budget
end
function N.Walk(w,u,to,roadOnly)
 if math.abs(u.x-to.x)<.00001 and math.abs(u.y-to.y)<.00001 then u.x,u.y=to.x,to.y;u.path=nil;u.pathPrecision=nil;return true end
 if u._movedTick==w.tick then return false end
 u._movedTick=w.tick;u.trafficWaiting=nil
 local commute=roadOnly=='commute'
 local passRoad=roadOnly==true
 local target=key(to.x,to.y)..tostring(roadOnly)..':'..routeRevision(w)
 if u._pathTarget~=target or not u.path or #u.path==0 then
  local finder=commute and N.FindCommute or N.Find
  local path,reason=finder(w,u,to,passRoad,u._constructionAccessId); u.path=path; u._pathTarget=target
  u.pathPrecision=nil
  if not path then u.waitReason=reason; return false end
 end
 local remaining=1;local parts={};local elapsed=0;local blocked=false
 while remaining>1e-9 and #u.path>0 do
  local p=u.path[1]
  if not N.Passable(w,math.floor(p.x+.5),math.floor(p.y+.5),passRoad,u._constructionAccessId)
    or not Terrain.DryStep(w,u.x,u.y,p.x,p.y)then
   u.path=nil;u.waitReason='路径已阻挡';blocked=true;break
  end
  local dx,dy=p.x-u.x,p.y-u.y;local len=math.sqrt(dx*dx+dy*dy)
  if len<1e-9 then table.remove(u.path,1)
  else
   local diagonal=math.abs(dx)>.00001 and math.abs(dy)>.00001
   local component=N.EffectiveSpeed(u.type,diagonal,w)
   local boost=N.RoadMultiplier(w,u,p)
   local speed=component*(diagonal and math.sqrt(2)or 1)*boost
   local distance=trafficBudget(w,u,p,to,dx,dy,len,math.min(len,speed*remaining))
   if distance<1e-8 then u.action='idle';u.trafficWaiting=true;u.waitReason=nil;break end
   local duration=distance/speed
   local offset0=u.walkOffset or laneOffset(w,u,dx,dy,to,u.x,u.y)
   local x0,y0=u.x,u.y
   if len<=distance+1e-9 then u.x,u.y=p.x,p.y;table.remove(u.path,1)
   else local f=speed*duration/len;u.x=u.x+dx*f;u.y=u.y+dy*f end
   if math.floor(x0+.5)~=math.floor(u.x+.5) or math.floor(y0+.5)~=math.floor(u.y+.5)then
    require('sim.Exploration').ObserveUnit(trafficWorld(w),u)
   end
   elapsed=elapsed+duration;remaining=remaining-duration
   local nx,ny=dx,dy
   if #u.path>0 and len<=distance+1e-9 then nx,ny=u.path[1].x-u.x,u.path[1].y-u.y end
   local offset1=laneOffset(w,u,nx,ny,to,u.x,u.y)
   if not Terrain.DryStep(w,x0+offset0.x,y0+offset0.y,u.x+offset1.x,u.y+offset1.y)then
    offset1={x=0,y=0}
    if not Terrain.DryStep(w,x0+offset0.x,y0+offset0.y,u.x,u.y)then offset0=offset1 end
   end
   u.walkOffset=offset1
   parts[#parts+1]={x0=x0+offset0.x,y0=y0+offset0.y,x1=u.x+offset1.x,y1=u.y+offset1.y,
    untilTime=elapsed,boost=boost,yaw=math.deg(math.atan(dx,dy))}
   u.walkAnimationTicks=(u.walkAnimationTicks or 0)+boost*duration
   if diagonal then u.direction=(dy>0 and'S'or'N')..(dx>0 and'E'or'W')
   else u.direction=math.abs(dx)>math.abs(dy)and(dx>0 and'E'or'W')or(dy>0 and'S'or'N')end
  end
 end
 if #parts>0 then
  local world=rawget(w,'_navigationWorld')or w
  local paths=tickPaths[world];if not paths then paths=setmetatable({}, {__mode='k'});tickPaths[world]=paths end
  paths[u]={tick=w.tick,parts=parts}
  u.action='walk';if not blocked then u.waitReason=nil end
 end
 local arrived=math.abs(u.x-to.x)<.00001 and math.abs(u.y-to.y)<.00001
 if arrived then u.x,u.y=to.x,to.y;u.path=nil;u.pathPrecision=nil end
 return arrived
end
return N
