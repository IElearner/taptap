-- Independent fixed-step test build, using the new project's audited ledger and task clocks.
local C=require('reborn.Catalog')
local Book=require('reborn.StockBook')
local Space=require('reborn.Space')
local Clock=require('reborn.TaskClock')
local Military=require('reborn.Military')
local School=require('reborn.School')
local Civilians=require('reborn.CivilMeals')
local Recovery=require('reborn.FreightRecovery')
local TroopFood=require('reborn.TroopFood')
local Work=require('reborn.Work')
local Movement=require('reborn.Movement')
local Resources=require('reborn.Resources')
local Bridges=require('reborn.Bridges')
local Geo=require('reborn.Geography')
local Construction=require('reborn.Construction')
local Roadworks=require('reborn.Roadworks')
local Doors=require('reborn.CarrierDoors')
local G={schema='reborn-world-1',project='412caad2-5329-4839-b101-603cf727e7f7',stepSeconds=Movement.stepSeconds}
local cache=setmetatable({},{__mode='k'})
local function aid(b)return b.roadKey and Roadworks.Account(b.roadKey)or'b:'..b.id end
local function sorted(t)return C.Keys(t)end
local function alloc(w)local n=w.nextId;w.nextId=n+1;return n end
local function addUnit(w,kind,x,y,role)
 local u={id=alloc(w),type=kind,x=x,y=y,alive=true,action='idle',state='idle',direction='S',condition=2700,role=role}
 w.units[u.id]=u
 if role=='carrier'then Book.Open(w.book,'u:'..u.id,'cargo');w.carriers[#w.carriers+1]=u.id end
 return u
end
function G.New()
 return {schema=G.schema,project=G.project,saveVersion=1,roadStyleVersion=11,roadPlanSequence=0,roadPlanKeys={},width=96,height=100,seed=24539,tick=0,nextId=1,paused=true,speed=1,
  buildings={},units={},resources={},fields={},roads={},terrain={},events={},messages={},stats={},squads={},carriers={},book=Book.New(),
  spatial={width=96,height=100,buildings={},roads={},blocked={}},metrics={produced={},recipes={},delivered=0,orders=0,meals=0,constructed=0,trained=0,exchange=0},assignmentCursor=0}
end
G.RetireServices=require('reborn.RetiredServices').Apply
-- The painted valley ends beside a brine vein. The full-size salt well needs
-- buildable ground south of it for its door, builders and delivery road.
local function extendNormalValley(w)
 if not w.normalVersion or w.extensionVersion or not w.fixedMap or w.fixedMap.id~='fixed-valley-v8' then return end
 if w.width~=60 or w.height~=40 then return end
 w.height=48;w.spatial.height=w.height
 for y=41,w.height do for x=1,w.width do
  local key=x..','..y
  w.terrain[key]='grass';w.groundLevels[key]=0
  w.spatial.levels[Space.Key(x,y)]=0
 end end
 w.spatial.geoReachable=Geo.Reachable(w,w.buildings[w.warehouseId].entrance)
 w.terrainRevision=(w.terrainRevision or 0)+1;w.extensionVersion=1
end
function G.Rebind(w)
 G.RetireServices(w)
 Resources.Normalize(w)
 Work.NormalizeFields(w)
 -- Legacy dirt roads keep their occupied cells and transport state; only the
 -- obsolete material is converted. Bridges and all simulation clocks survive.
 local converted=false
 for _,road in pairs(w.roads)do if type(road)=='table'and not road.fieldKind and road.roadType~='bridge'and road.roadType~='stone'then road.roadType='stone';converted=true end end
 Roadworks.Normalize(w);w.roadStyleVersion=11;if converted then w.roadRevision=(w.roadRevision or 0)+1 end
 w.spatial.buildings={}
 for id,b in pairs(w.buildings)do b.inventory=w.book.accounts[aid(b)].stock;w.spatial.buildings[id]={id=id,x=b.x,y=b.y,layout=C.Layout(b)}end
 extendNormalValley(w)
 for _,b in pairs(w.buildings)do Work.Setup(w,b)end
 cache[w]=nil;if w.workflowTown then G.PrimeRoads(w)end;return w
end
function G.CanRoad(w,x,y)
 if type(x)~='number'or type(y)~='number'or x%1~=0 or y%1~=0 then return false,'道路必须按格子建造'end
 local key=Space.Key(x,y)
 if Bridges.At(w,x,y)then return true end
 if x<1 or y<1 or x>w.width or y>w.height or Resources.Water(w,x,y)or w.spatial.blocked[key]or Space.Occupancy(w.spatial)[key]then return false end
 local node=Resources.At(w,x,y)
 if Resources.Available(w,node)and Resources.Kind(node)~='corn'and Resources.Kind(node)~='wine'then return false,'先采尽资源后再造路'end
 return true
end
function G.AddRoad(w,x,y,kind)
 local okay,why=G.CanRoad(w,x,y);if not okay then return false,why end
 if Bridges.At(w,x,y)then return true end
 Resources.ClearExhausted(w,x,y);Roadworks.ClearField(w,x,y)
 local key=Space.Key(x,y)
 w.roads[x..','..y]={x=x,y=y,state='complete',roadType='stone'};w.spatial.roads[key]='complete';w.roadRevision=(w.roadRevision or 0)+1;cache[w]=nil;return true
end
-- Player actions are single-cell plans. AddRoad remains the completed-road
-- initializer used only by fixed map/scenario data and fieldwork completion.
function G.RoadCells(w,x,y,kind)return {{x=x,y=y}}end
function G.CanRoadStamp(w,x,y,kind)
 local okay,why
 if kind=='erase'then okay,why=Roadworks.CanRemove(w,x,y)else okay,why=G.CanRoad(w,x,y)end
 return okay,why,{{x=x,y=y}}
end
function G.PlanRoad(w,x,y)
 local okay,why=G.CanRoad(w,x,y);if not okay then return false,why end
 local ok,msg,n=Roadworks.Plan(w,x,y);cache[w]=nil;return ok,msg,n
end
function G.AddRoadStamp(w,x,y,kind)
 if kind=='erase'then local ok,why,n=Roadworks.Remove(w,x,y);cache[w]=nil;return ok,why,n end
 return G.PlanRoad(w,x,y)
end
local function route(w,from,to,road)
 local revision=w.navigationRevision or w.resourceRevision
 local c=cache[w];if not c then c={roadRoutes={},roadTrees={},routes={},navigationRevision=revision};cache[w]=c end
 if c.navigationRevision~=revision then c.routes={};c.navigationRevision=revision end
 local routes=road and c.roadRoutes or c.routes
 local x,y=math.floor(from.x+.5),math.floor(from.y+.5)
 local key=x..','..y..'>'..to.x..','..to.y..':'..tostring(road)
 if routes[key]~=nil then return routes[key]or nil end
 local p
 if road and w.workflowTown then
  local origin=x..','..y
  if c.roadTrees[origin]==nil then c.roadTrees[origin]=Space.RoadTree(w.spatial,{x=x,y=y})or false end
  p=c.roadTrees[origin]and Space.TreeRoute(c.roadTrees[origin],to)or nil
 else p=Space.Route(w.spatial,{x=x,y=y},to,road)end
 routes[key]=p or false;return p
end
function G.PrimeRoads(w)
 if not w.workflowTown then return end
 for _,b in pairs(w.buildings)do route(w,b.entrance,b.entrance,true)end
 for _,uid in ipairs(w.carriers)do local u=w.units[uid];route(w,u,u,true)end
end
local function sourceRoute(w,u,to)
 local direct=route(w,u,to,true);if direct then return direct end
 local walk=route(w,u,to,false);if not walk then return nil end
 local prefix={}
 for _,p in ipairs(walk)do
  prefix[#prefix+1]=p
  if w.spatial.roads[Space.Key(p.x,p.y)]=='complete'then
   local tail=route(w,p,to,true)
   if tail then for _,q in ipairs(tail)do prefix[#prefix+1]=q end;return prefix end
  end
 end
end
local function setRoute(w,u,to,road)
 local p=route(w,u,to,road)
 if not p then return false end
 u.route,u.routeIndex=Space.AlignRoute(u,p),1;return true
end
local function move(u)
 local p=u.route and u.route[u.routeIndex]
 if not p then u.route=nil;u.action='idle';return true end
 local dx,dy=p.x-u.x,p.y-u.y;local distance=math.sqrt(dx*dx+dy*dy);local speed=Movement.tilesPerStep
 u.direction=math.abs(dx)>math.abs(dy)and(dx>0 and'E'or'W')or(dy>0 and'S'or'N');u.action='walk'
 if distance<=speed then u.x,u.y=p.x,p.y;u.routeIndex=u.routeIndex+1 else u.x,u.y=u.x+dx/distance*speed,u.y+dy/distance*speed end
 return false
end
function G.CanBuilding(w,kind,x,y,testFixture,geometryVersion)
 geometryVersion=geometryVersion or (w.normalVersion and 43)
 local d=C.buildings[kind];if not d then return false,'未知建筑'end
 if geometryVersion==31 or geometryVersion==32 or geometryVersion==34 or geometryVersion==43 then d=setmetatable({layout=C.Layout({type=kind,geometryVersion=geometryVersion})},{__index=d})end
 local okay,why=Space.CanPlace(w.spatial,d.layout,x,y,d.source);if not okay then return false,why end
 local resourceOkay,resourceWhy,sourceId,corridor=true,nil,nil,nil
 if not testFixture then resourceOkay,resourceWhy,sourceId,corridor=Resources.Placement(w,kind,x,y,geometryVersion)end
 if not resourceOkay then return false,resourceWhy end
 if not testFixture then
  for _,p in ipairs(d.layout.cells)do
   local xx,yy=x+p.x,y+p.y;local node=Resources.At(w,xx,yy)
   if w.fields[xx..','..yy]or Resources.Available(w,node)and node.source~=d.source then return false,'建筑占地仍有其他资源'end
  end
  if w.mapPlan and w.warehouseId and not corridor then
   local proposed={type=kind,geometryVersion=geometryVersion,x=x,y=y,entrance=Space.Street({x=x,y=y,layout=d.layout})}
   if not Resources.AccessPath(w,proposed)then return false,'此处没有通往仓库的可修路通道'end
  end
 end
 return true,nil,sourceId
end
function G.AddBuilding(w,kind,x,y,recipeIndex,completed,testFixture,geometryVersion)
 geometryVersion=geometryVersion or (w.normalVersion and 43)
 local okay,why,sourceId=G.CanBuilding(w,kind,x,y,testFixture,geometryVersion);if not okay then return nil,why end
 local d=C.buildings[kind]
 if geometryVersion==31 or geometryVersion==32 or geometryVersion==34 or geometryVersion==43 then d=setmetatable({layout=C.Layout({type=kind,geometryVersion=geometryVersion})},{__index=d})end
 if not testFixture then for _,p in ipairs(d.layout.cells)do Resources.ClearExhausted(w,x+p.x,y+p.y)end end
 local b={id=alloc(w),type=kind,x=x,y=y,recipeIndex=recipeIndex or 1,state=completed and'complete'or'planned',enabled=true,inventory={},reservedIn={},reservedOut={},orders={},queue={},phase='等待原料',cycles=0}
 if kind=='htWoodcutters'then b.geometryVersion=23 end
 if kind=='htSawmill'then b.geometryVersion=30 end
 if geometryVersion==31 or geometryVersion==32 or geometryVersion==34 or geometryVersion==43 then b.geometryVersion=geometryVersion end
 b.sourceId=sourceId
 w.buildings[b.id]=b;w.spatial.buildings[b.id]={id=b.id,x=x,y=y,layout=d.layout};Book.Open(w.book,aid(b),'building');b.inventory=w.book.accounts[aid(b)].stock
 b.entrance=Space.Street(w.spatial.buildings[b.id]);cache[w]=nil
 if not w.normalVersion and d.worker and d.worker~='utNone'then local u=addUnit(w,d.worker,b.entrance.x,b.entrance.y,'worker');u.workplaceId=b.id;b.workerId=u.id end
 if not w.normalVersion and geometryVersion==43 and kind~='htStore' and not b.workerId then
  local p=require('data.WorkflowsV43').buildings[kind];local door=Space.Door(w.spatial.buildings[b.id])
  local u=addUnit(w,p.role,door.x,door.y,'service');u.workplaceId=b.id;u.inBuildingId=b.id;u.inside=true;u.hidden=true;b.designPersonId=u.id
 end
 if not completed then b.required=d.cost;if w.normalVersion then b.site={stage='prepare',cell=1,ticks=0,spent={},effort=0,reserve=0}end end
 if w.scheme1 then require('scheme1.World').PrepareBuilding(w,b)end
 Work.Setup(w,b)
 if geometryVersion==43 then require('reborn.Workflow43').Ensure(w,b)end
 return b
end
function G.CreateTest()
 local w=G.New();w.name='全链路与军阵测试档';w.scenario='reborn-all-chains-v1'
 -- Group by real supply chains; each recipe gets its own completed workshop.
 local order={'htStore','htSchool','htInn','htMoneyHouse','htTownHall','htWoodcutters','htForesters','htSawmill','htQuarry','htStoneWorks','htFarm','htFarm','htMill','htBakery','htSaltWell','htSaltWorks','htFishermans','htBakery','htSwine','htButchers','htBakery','htVineyard','htBrewery','htTannery','htStables','htCoalMine','htCoalMine','htCoalMine','htIronMine','htIronMine','htIronSmithy','htIronSmithy','htIronSmithy','htGoldMine','htMetallurgists','htWeaponWorkshop','htWeaponWorkshop','htWeaponWorkshop','htArmorWorkshop','htArmorWorkshop','htWeaponSmithy','htWeaponSmithy','htWeaponSmithy','htArmorSmithy','htArmorSmithy','htBarracks','htWatchTower','htSiegeWorkshop'}
 local variants={};local warehouse
 for i,kind in ipairs(order)do
  local d=C.buildings[kind];variants[kind]=(variants[kind]or 0)+1
  local n=variants[kind];local index=#d.recipes>0 and math.min(n,#d.recipes)or 1
  local x,y=4+((i-1)%7)*11,7+math.floor((i-1)/7)*8
  local b=assert(G.AddBuilding(w,kind,x,y+4-d.layout.height,index,true,true));if kind=='htStore'then warehouse=b;w.warehouseId=b.id end
  -- Door-front roads join the vertical trunk at x=2; no road crosses a footprint.
  for xx=2,b.entrance.x do assert(G.AddRoad(w,xx,b.entrance.y))end
  if d.source then
   local kindMap={cornField='corn',wineField='wine',fishWater='fish',goldOre='gold',ironOre='iron'}
   local source={id=alloc(w),kind=kindMap[d.source]or d.source,type=kindMap[d.source]or d.source,x=x+6,y=y+1,quantity=600,source=d.source}
   w.resources[source.id]=source;b.sourceId=source.id
   if d.source=='cornField'or d.source=='wineField'then
    for yy=y,y+2 do for xx=x+5,x+8 do w.fields[xx..','..yy]={x=xx,y=yy,kind=d.source=='cornField'and'corn'or'wine',state='complete',stage='ripe',age=255}end end
   elseif d.source=='fishWater'then for yy=y-1,y+2 do for xx=x+5,x+8 do w.terrain[xx..','..yy]='water';w.spatial.blocked[Space.Key(xx,yy)]=true end end
   elseif d.source=='tree'or d.source=='stone'then w.spatial.blocked[Space.Key(source.x,source.y)]=true end
  end
 end
 for y=3,65 do assert(G.AddRoad(w,2,y))end
 -- Only opening supplies: final industrial products are made and delivered, never seeded.
 for ware,n in pairs({wtTimber=80,wtStone=80,wtCopper=300,wtBread=80,wtCuredMeat=80,wtWine=60,wtSaltFish=60})do Book.Introduce(w.book,aid(warehouse),ware,n,'测试档公开开局物资')end
 for i=1,84 do addUnit(w,'utSerf',2,4+i%58,'carrier')end
 for i=1,6 do addUnit(w,'utBuilder',3,58+i,'builder')end
 for i,kind in ipairs(sorted(C.troops))do
  local shape=Military.shapes[(i-1)%4+1];local g={id=i,type=kind,name=C.troops[kind].name,unitIds={},shape=shape,facing='S',x=10+((i-1)%7)*12,y=73+math.floor((i-1)/7)*16,state='ready',width=shape=='line'and 12 or shape=='column'and 1 or 4}
  w.squads[i]=g
  for j=1,12 do local u=addUnit(w,kind,g.x,g.y,'soldier');u.squadId=i;g.unitIds[j]=u.id end
  g.leaderId=g.unitIds[1];g.slots=Military.Targets(g,g.x,g.y,shape,g.facing)
  for uid,p in pairs(g.slots)do w.units[uid].x,w.units[uid].y=p.x,p.y end
 end
 w.metrics.startingSquads=14;w.testNotes='所有预建建筑与军队为独立测试场景的明确初始配置；不读取其他档。'
 return w
end
function G.CreateGeneratedStart(seed)
 local config=require('reborn.StartConfig');local w=G.New();w.name='村落开拓';w.scenario='reborn-foundation-v2';w.mapArtVersion=5
 w.seed=seed or math.random(1,2147483646)
 local inn
 for _,v in ipairs(config.buildings)do
  local b=assert(G.AddBuilding(w,v.kind,v.x,v.y,1,true))
  if v.kind=='htStore'then w.warehouseId=b.id elseif v.kind=='htInn'then inn=b end
 end
 for _,ware in ipairs(sorted(config.stock))do Book.Introduce(w.book,aid(w.buildings[w.warehouseId]),ware,config.stock[ware],'固定开局物资')end
 for _,ware in ipairs(sorted(config.innStock))do Book.Introduce(w.book,aid(inn),ware,config.innStock[ware],'固定开局旅店物资')end
 for x=6,30 do assert(G.AddRoad(w,x,10,'stone'));assert(G.AddRoad(w,x,16,'stone'))end
 for y=10,16 do assert(G.AddRoad(w,6,y,'stone'))end
 for _,b in pairs(w.buildings)do for y=b.entrance.y,10 do assert(G.AddRoad(w,b.entrance.x,y,'stone'))end end
 for i=1,config.carriers do addUnit(w,'utSerf',7+i,16,'carrier')end
 for i=1,config.builders do addUnit(w,'utBuilder',14+i,16,'builder')end
 Geo.Generate(w);Geo.CreatePassages(w)
 assert(Bridges.AddRiverCrossing(w,35))
 assert(Bridges.AddCrossing(w,'NS',35,Geo.BranchY(35)))
 assert(Bridges.AddCrossing(w,'NS',50,73))
 w.spatial.geoReachable=Geo.Reachable(w,w.buildings[w.warehouseId].entrance)
 for _,p in ipairs(w.geoTargets)do assert(w.spatial.geoReachable[Space.Key(p.x,p.y)],'地形板块未连通：'..p.name)end
 for _,p in ipairs(Geo.FishSites(w,13))do Resources.Add(w,'fish',p.x,p.y,50)end
 require('reborn.MapLayout').Populate(w,function()
  -- Connect both banks after placing real resources, so approach roads never
  -- split a mineral pocket or erase a tree. Flora are scattered afterwards.
  local spatial={width=w.width,height=w.height,blocked={},roads=w.spatial.roads,buildings=w.spatial.buildings,levels=w.spatial.levels,rampCells=w.spatial.rampCells,ramps=w.spatial.ramps}
  for k,v in pairs(w.spatial.blocked)do spatial.blocked[k]=v end
  for _,r in pairs(w.resources)do if Resources.Available(w,r)then spatial.blocked[Space.Key(r.x,r.y)]=true end end
  for _,target in ipairs(w.geoTargets)do
   local path=assert(Space.Route(spatial,w.buildings[w.warehouseId].entrance,target,false),'板块道路不可达：'..target.name)
   for _,p in ipairs(path)do assert(G.AddRoad(w,p.x,p.y,'stone'))end
  end
 end)
 w.terrainRevision=1;return w
end
function G.PrepareCastReview(w)require('scheme1.CastGarrison').Prepare(w,G,addUnit)end
function G.CreateReviewFoundation(seed)return require('reborn.MapBuilder').Create(G,seed,addUnit)end
function G.CreateStart(seed)
 local w=G.CreateReviewFoundation(seed)
 local sites={htStore={9,13},htSchool={19,13},htInn={8,6},htMoneyHouse={24,15}}
 w.normalVersion=1;w.normalInitialPeople=#sorted(w.units);w.spatial.buildings={}
 for _,id in ipairs(sorted(w.buildings))do
  local b=w.buildings[id];local site=sites[b.type]
  b.x,b.y,b.geometryVersion=site[1],site[2],43
  local layout=C.Layout(b)
  assert(Space.CanPlace(w.spatial,layout,b.x,b.y),'正常开局地块冲突 '..b.type)
  w.spatial.buildings[id]={id=id,x=b.x,y=b.y,layout=layout}
  b.entrance=Space.Street(w.spatial.buildings[id])
 end
 w.spatial.geoReachable=require('reborn.Geography').Reachable(w,w.buildings[w.warehouseId].entrance)
 w.scenario='reborn-normal-valley';w.name='溪谷新城'
 return G.Rebind(w)
end
function G.CreateFromPlan(seed,definition)return require('reborn.MapBuilder').Create(G,seed,addUnit,definition)end
function G.CreateInteraction()return require('reborn.InteractionReview').Create(G)end
function G.CreateRoadReview()return require('reborn.RoadWalkReview').Create(G,addUnit)end
function G.CreateWoodcuttersReview()return require('reborn.WoodcuttersReview').Create(G)end
function G.CreateSawmillReview()return require('reborn.SawmillReview').Create(G)end
function G.CreateBuildingDesignReview()return require('reborn.BuildingDesignReview').Create(G,addUnit)end
function G.CreateBuildingTownReview()return require('reborn.BuildingTownReview').Create(G,addUnit)end
function G.CreateBuildingAnimationReview()return require('reborn.BuildingAnimationReview').Create(G,addUnit)end
function G.CreateWorkflowTown()return require('reborn.WorkflowTown43').Create(G,addUnit)end
function G.CanField(w,x,y,kind)
 if kind~='corn'and kind~='wine'then return false,'未知田地类型'end
 if type(x)~='number'or type(y)~='number'or x%1~=0 or y%1~=0 or x<1 or y<1 or x>w.width or y>w.height then return false,'田地必须位于地图格内'end
 local k,sk=x..','..y,Space.Key(x,y)
 if(w.spatial.noBuild or{})[sk]then return false,'此处禁止开垦'end
 if w.groundLevels and(w.terrain[k]~='grass'or(w.spatial.rampCells or{})[sk]or not w.spatial.geoReachable[sk])then return false,'需要可达的平坦草地'end
 if Resources.Water(w,x,y)or w.spatial.blocked[sk]or Space.Occupancy(w.spatial)[sk]or w.roads[k]or w.fields[k]or Resources.Available(w,Resources.At(w,x,y))then return false,'此格已有道路、建筑、田地或资源'end
 return true
end
function G.AddField(w,x,y,kind,finish)
 local okay,reason=G.CanField(w,x,y,kind);if not okay then return false,reason end
 local k=x..','..y
 if w.normalVersion and not finish then
  local ok,why=Roadworks.Plan(w,x,y);if not ok then return false,why end
  local r=w.roads[k];r.fieldKind=kind;r.required=kind=='wine'and{wtTimber=1}or{};r.roadType='field'
  return true,nil,r
 end
 Resources.ClearExhausted(w,x,y)
 w.fields[k]={x=x,y=y,kind=kind,state='complete',stage='bare',age=0};Resources.Add(w,kind,x,y,1);return true
end
local function allInputs(w,b,inputs)
 if b.workflowInputsConsumed then return true end
 local source=b.workflowInputAccount or aid(b)
 for ware,n in pairs(inputs)do if Book.Available(w.book,source,ware)<n then return false end end;return true
end
local function produce(w,b,r,destination)
 local source=b.sourceId and w.resources[b.sourceId]
 if C.buildings[b.type].source and(not source or not Resources.Available(w,source))then return false end
 if source and not Resources.Take(w,source,1)then return false end
 if not b.workflowInputsConsumed then for ware,n in pairs(r.inputs or{})do assert(Book.Consume(w.book,b.workflowInputAccount or aid(b),ware,n,'生产 '..b.type))end end
 local outputs=r.outputs or{}
 if b.geometryVersion==43 and(b.type=='htSwine'or b.type=='htStables')then
  if b.readyBeast then b.beasts[b.readyBeast].age=0;b.readyBeast=nil else outputs={}end
 end
 for ware,n in pairs(outputs)do
  assert(Book.Introduce(w.book,destination or aid(b),ware,n,'生产 '..b.type))
  w.metrics.produced[ware]=(w.metrics.produced[ware]or 0)+n
 end
 b.cycles=b.cycles+1;w.metrics.recipes[b.type..':'..b.recipeIndex]=(w.metrics.recipes[b.type..':'..b.recipeIndex]or 0)+1
 return true
end
local function production(w,b)
 if b.state~='complete'then
  b.production=nil
  Construction.Update(w,b,{allInputs=allInputs,aid=aid,setRoute=setRoute,move=move});return
 end
 if w.normalVersion then
  School.Update(w,b,addUnit)
  local person=w.units[b.workerId]
  if not person or not person.alive or person.commute or person.meal then
   if b.type=='htStore'then b.phase='仓储收发'elseif b.type~='htSchool' then b.phase=b.type=='htInn'and'食堂营业'or'等待到岗' end
   return
  end
 end
 if b.type=='htStore'then b.phase='仓储收发';return end
 if b.workerId then
  Work.Update(w,b,C.Recipe(b),{move=move,setRoute=setRoute,aid=aid,allInputs=allInputs,produce=produce})
 elseif b.geometryVersion==43 then
  require('reborn.Workflow43').Service(w,b)
 elseif b.geometryVersion==34 then
  require('reborn.BuildingScene').Service(w,b)
 end
end
local food={'wtBread','wtCuredMeat','wtWine','wtSaltFish'}
local function demands(w)
 local out,warehouses={},{}
 for _,id in ipairs(sorted(w.buildings))do local b=w.buildings[id]
  if b.enabled then
   if b.type=='htStore'and b.state=='complete'then warehouses[#warehouses+1]=b end
   local wanted={};local r=C.Recipe(b)
   if b.required then for ware,n in pairs(b.required)do wanted[ware]=n-(b.site and b.site.spent[ware]or 0) end
   elseif r then for ware,n in pairs(r.inputs or{})do wanted[ware]=math.max(2,n*2)end end
   if b.type=='htInn'and(b.state=='complete'or not w.normalVersion)then for _,ware in ipairs(food)do wanted[ware]=10 end end
   if w.normalVersion and b.state=='complete'then School.Demands(b,wanted)end
   if w.workflowTown and b.type=='htMoneyHouse'then wanted.wtGold=2 end
   if b.type=='htBarracks'and (not w.normalVersion or b.state=='complete')then
    for kind,troop in pairs(C.troops)do
     if not w.normalVersion or not C.definitions.units[kind].mercenaryCost then
      for ware in pairs(troop.equipment)do wanted[ware]=12 end
     end
    end
   end
   for _,ware in ipairs(sorted(wanted))do local a=w.book.accounts[aid(b)];local gap=wanted[ware]-(a.stock[ware]or 0)-(a.incoming[ware]or 0)
    if gap>0 then out[#out+1]={b=b,ware=ware,gap=gap,lastSupplied=(b.lastSupplied or{})[ware]or 0}end
   end
  end
 end
 if #warehouses>0 then
  for _,id in ipairs(sorted(w.buildings))do
   local source=w.buildings[id]
   if source.state=='complete' then
    for _,ware in ipairs(sorted(C.buildings[source.type].outputs))do
     local surplus=Book.Available(w.book,aid(source),ware)-3
     if surplus>0 then
      local nearest,length
      for _,store in ipairs(warehouses)do
       local path=route(w,source.entrance,store.entrance,true)
       if path and(not length or #path<length)then nearest,length=store,#path end
      end
      if nearest then out[#out+1]={b=nearest,sourceId=id,ware=ware,gap=surplus,lastSupplied=0,storage=true}end
     end
    end
   end
  end
 end
 Roadworks.Demands(w,out)
 table.sort(out,function(a,b)
 if (a.storage==true)~=(b.storage==true)then return b.storage==true end
 if (a.b.roadKey~=nil)~=(b.b.roadKey~=nil)then return a.b.roadKey~=nil end
 if w.workflowTown and a.lastSupplied~=b.lastSupplied then return a.lastSupplied<b.lastSupplied end
 if (a.b.required~=nil)~=(b.b.required~=nil)then return a.b.required~=nil end;if a.b.id~=b.b.id then return a.b.id<b.b.id end;if a.ware~=b.ware then return a.ware<b.ware end;return (a.sourceId or 0)<(b.sourceId or 0) end)
 return out
end
local function storageRoom(w,q)
 if not w.normalVersion or not q.storage then return math.huge end
 local max=(C.definitions.chinese.defaultStoreTargets or{})[q.ware]
 if not max then return math.huge end
 local a=w.book.accounts[aid(q.b)]
 return max-(a.stock[q.ware]or 0)-(a.incoming[q.ware]or 0)
end
local function takeDelivery(w,u,requests,supplies)
 for offset=1,#requests do
  local origin=(requests[1].b.required or w.workflowTown)and 0 or w.assignmentCursor
  local i=(origin+offset-1)%#requests+1;local q=requests[i]
  if q.gap>0 and storageRoom(w,q)>0 then
   local best,bestCost,toSource,toDestination
   for _,source in ipairs(supplies[q.ware])do
    if (not q.sourceId or q.sourceId==source.id)and source~=q.b and Book.Available(w.book,aid(source),q.ware)>(q.storage and 3 or 0) then
     local cost=math.abs(u.x-source.entrance.x)+math.abs(u.y-source.entrance.y)+math.abs(source.entrance.x-q.b.entrance.x)+math.abs(source.entrance.y-q.b.entrance.y)
     if not bestCost or cost<bestCost then
      local first=sourceRoute(w,u,source.entrance);local second
      if first then second=q.b.roadKey and Roadworks.DeliveryRoute(w,source.entrance,q.b,route)or(not q.b.roadKey and route(w,source.entrance,q.b.entrance,true))end
      if first and second then best,bestCost,toSource,toDestination=source,cost,first,second end
     end
    end
   end
   if best then
    local claim=assert(Book.Reserve(w.book,aid(best),aid(q.b),q.ware,1))
    u.job={claim=claim,sourceId=best.id,destId=not q.b.roadKey and q.b.id or nil,destRoadKey=q.b.roadKey,phase='source',deliveryRoute=toDestination};u.route,u.routeIndex=toSource,1
    q.gap=q.gap-1;w.assignmentCursor=i;return true
   end
  end
 end
 return false
end
local function demandClass(q)
 if q.storage then return 0 end
 if q.b.state=='complete'and q.b.type=='htSchool'and q.ware==C.definitions.chinese.schoolFee.ware then return 5 end
 if q.b.state=='complete'and q.b.type=='htInn'and C.definitions.chinese.foodRestore[q.ware]then return 3 end
 if q.b.required then return 2 end
 return 1
end
local function assign(w)
 local requests=demands(w);local hungry=TroopFood.Requests(w)
 if #requests==0 and #hungry==0 then return end
 -- Index only unreserved export stock once. Idle carriers should not each scan
 -- every shop for materials that do not exist anywhere in the town.
 local supplies={}
 for _,sid in ipairs(sorted(w.buildings))do local source=w.buildings[sid]
  if source.state=='complete'then
   local exports=C.buildings[source.type].outputs;local general=source.type=='htStore'or source.type=='htMoneyHouse'or source.legacyFreightDepot
   for ware in pairs(source.inventory)do
    if(general or exports[ware])and Book.Available(w.book,aid(source),ware)>0 then
     local list=supplies[ware]or{};supplies[ware]=list;list[#list+1]=source
    end
   end
  end
 end
 local available={};for _,q in ipairs(requests)do if supplies[q.ware]then available[#available+1]=q end end
 requests=available;if #requests==0 and #hungry==0 then return end
 -- KM_HandLogistics.TKMDemandImportance orders school fees, troop rations,
 -- inn food, worker materials, and ordinary jobs. Store surplus fills spare trips.
 local tiers={[0]={},[1]={},[2]={},[3]={},[5]={}}
 if w.normalVersion then
  for _,q in ipairs(requests)do local group=tiers[demandClass(q)];group[#group+1]=q end
 end
 for _,uid in ipairs(w.carriers)do local u=w.units[uid]
  Civilians.BeforeDelivery(w,u,route)
  if w.normalVersion and u.alive and not(u.job or u.meal or u.commute or u.recoveryJob)then takeDelivery(w,u,tiers[5],supplies)end
  if u.alive and not(u.job or u.meal or u.commute or u.recoveryJob)and #hungry>0 then TroopFood.Assign(w,u,hungry,supplies,sourceRoute)end
  if u.alive and not(u.job or u.meal or u.commute or u.recoveryJob)then
   if w.normalVersion then
    for rank=3,0,-1 do if takeDelivery(w,u,tiers[rank],supplies)then break end end
   else
    takeDelivery(w,u,requests,supplies)
   end
  end
 end
end
local function transport(w,u)
 local j=u.job;if not j then return end
 if j.replanFreight then
  local src=w.buildings[j.sourceId]
  local dest=j.destId and w.buildings[j.destId]
  local function path(a,b)
   local p=route(w,a,b,true)or route(w,a,b,false)
   return p and Space.AlignRoute(a,p)
  end
  if dest then
   j.deliveryRoute=path(src.entrance,dest.entrance)
  elseif j.destRoadKey then
   j.deliveryRoute=Roadworks.DeliveryRoute(w,src.entrance,w.roads[j.destRoadKey],route)
  end
  if not j.deliveryRoute then return end
  if j.phase=='source' then u.route=path(u,src.entrance);u.routeIndex=1;if not u.route then return end
  elseif j.phase=='destination'and dest then u.route=path(u,dest.entrance);u.routeIndex=1;if not u.route then return end
  elseif j.phase=='destination'and j.destRoadKey then
   local p=Roadworks.DeliveryRoute(w,u,w.roads[j.destRoadKey],route);if not p then return end
   u.route=Space.AlignRoute(u,p);u.routeIndex=1
  end
  j.replanFreight=nil
 end
 if j.targetUnitId then TroopFood.Recover(w,u);if not u.job then return end end
 local function pickup()
  local ok=Book.Pickup(w.book,j.claim,'u:'..u.id)
  if ok then u.carry={ware=w.book.claims[j.claim].ware,quantity=1}end
  return ok
 end
 local function putdown()
  if j.targetUnitId and not TroopFood.Ready(w,u)then return false end
  local okay=Book.Deliver(w.book,j.claim)
  if okay and j.targetUnitId then TroopFood.Complete(w,u)end
  if okay and j.destRoadKey then assert(Roadworks.AcceptStone(w,j.destRoadKey))end
  if okay then
   if j.destId then local b=w.buildings[j.destId];b.lastSupplied=b.lastSupplied or{};b.lastSupplied[w.book.claims[j.claim].ware]=w.tick end
   u.carry=nil;w.metrics.delivered=w.metrics.delivered+1
  end
  return okay
 end
 local function departed(kind)
  if kind=='pickup'then j.phase='destination';u.route,u.routeIndex=j.deliveryRoute,1
  else w.book.claims[j.claim]=nil;u.job=nil;u.action='idle'end
 end
 if j.phase=='door'then
  local kind=j.door.kind
  if Doors.Update(w,u,move,kind=='pickup'and pickup or putdown)then departed(kind)end
  return
 end
 if j.phase=='source'then
  if move(u)then
   if not Doors.Begin(w,u,w.buildings[j.sourceId],'pickup')then j.phase='pickup';j.task=Clock.New('pickup',{{name='lift',ticks=4,contact=3}})end
  end
 elseif j.phase=='pickup'then
  if not j.task.committed and not j.task.done and Doors.Begin(w,u,w.buildings[j.sourceId],'pickup',j.task)then return end
  u.action='pickup'
  Clock.Step(j.task,pickup)
  if j.task.done then j.phase='destination';u.route,u.routeIndex=j.deliveryRoute,1 end
 elseif j.phase=='destination'then
  if j.destRoadKey then local r=w.roads[j.destRoadKey];local p=u.route and u.route[u.routeIndex]
   if r and((p and not Roadworks.Free(w,p))or(not u.route and(u.x-r.x)^2+(u.y-r.y)^2>2.01))then
    u.route=nil;local replacement=Roadworks.DeliveryRoute(w,u,r,route)
    if not replacement then u.action='idle';return end
    u.route=Space.AlignRoute(u,replacement);u.routeIndex=1
   end
  end
  local arrived
  if j.targetUnitId then arrived=TroopFood.Approach(w,u,move)else arrived=move(u)end
  if arrived then
   if j.targetUnitId or j.destRoadKey or not Doors.Begin(w,u,w.buildings[j.destId],'putdown')then j.phase='putdown';j.task=Clock.New('putdown',{{name='place',ticks=j.destRoadKey and 5 or 4,contact=j.destRoadKey and 1 or 3}})end
  end
 else
  if j.targetUnitId and not j.task.committed and not TroopFood.Ready(w,u)then j.phase='destination';j.task=nil;return end
  if not j.targetUnitId and not j.destRoadKey and not j.task.committed and not j.task.done and Doors.Begin(w,u,w.buildings[j.destId],'putdown',j.task)then return end
  if j.destRoadKey and not j.task.committed and not Roadworks.Ready(w,j.destRoadKey)then u.action='idle';return end
  u.action='putdown'
  Clock.Step(j.task,putdown)
  if j.task.done then w.book.claims[j.claim]=nil;u.job=nil;u.action='idle'end
 end
end
function G.Step(w)
 if w.paused then return false end
 if w.buildingAnimationReview then require('reborn.BuildingAnimationReview').Step(w);return true end
 w.tick=w.tick+1
 if w.roadWalkReview then require('reborn.RoadWalkReview').Update(w,move)else
 for _,u in pairs(w.units)do if u.roadCooldown then u.roadCooldown=u.roadCooldown-1;if u.roadCooldown<=0 then u.roadCooldown=nil end end end
 if w.normalVersion then
  local api={setRoute=setRoute,route=route,move=move}
  Civilians.Update(w,api);Recovery.Update(w,api);School.Assign(w,route,move)
 end
 Roadworks.Update(w,{setRoute=setRoute,move=move,complete=G.AddRoad,field=G.AddField})
 for _,id in ipairs(sorted(w.buildings))do production(w,w.buildings[id])end
 for _,uid in ipairs(w.carriers)do if w.units[uid].alive then transport(w,w.units[uid])end end
 if not w.normalVersion then TroopFood.Spend(w)end
 if w.tick%5==1 then assign(w)end
 if w.workflowTown then require('reborn.WorkflowTown43').Update(w)end
 -- The inn consumes actual delivered food; test provision is transparent in metrics.
 if not w.normalVersion and w.tick%60==0 then for _,b in pairs(w.buildings)do if b.type=='htInn'then for _,ware in ipairs(food)do
  if Book.Available(w.book,aid(b),ware)>0 then
   Book.Consume(w.book,aid(b),ware,1,'旅店供餐');w.metrics.meals=w.metrics.meals+1
   if w.workflowTown then require('reborn.WorkflowTown43').Meal(w,b,ware)end
   break
  end
 end end end end
 for _,g in pairs(w.squads)do local moving=false
  for _,uid in ipairs(g.unitIds)do local u=w.units[uid];if u.alive and u.route and not move(u)then moving=true end end
  if not moving then g.state='ready'end
 end
 end
 for _,u in pairs(w.units)do if u.role~='worker' then
  -- Handoffs have their own atlas poses; uaWork would draw a building action at the door.
  local action=u.action=='work'and'work'or u.action=='walk'and'walk'or u.action=='pickup'and'pickup'or u.action=='putdown'and'putdown'or'idle'
  local frame=0
  if action=='walk'then u.walkAnimationTicks=(u.walkAnimationTicks or 0)+1;frame=u.walkAnimationTicks%8
  elseif action=='pickup'or action=='putdown'then
   local task=u.job and u.job.task
   local phase=task and(task.phases[task.index]or task.phases[#task.phases])
   frame=phase and math.min(7,math.floor((task.done and phase.ticks or task.elapsed)*8/phase.ticks))or 0
  end
  u.visualAnimation={version=1,owner='reborn',phase=u.action,action=action,direction=u.direction,frameCount=8,frameIndex0=frame,loop=action=='walk',visibility=(u.hidden or u.inside or u.inBuildingId)and'inside'or'world'}
 end end
 if w.castReview then require('scheme1.CastGarrison').Step(w,Military,move)end
 if #w.book.events>128 then local events={};for i=#w.book.events-63,#w.book.events do events[#events+1]=w.book.events[i]end;w.book.events=events end
 return true
end
function G.Train(w,kind)
 local troop=C.troops[kind];if not troop then return false,'未知兵种'end
 local barracks,recruit
 local mercenary=w.normalVersion and C.definitions.units[kind].mercenaryCost
 local equipment=troop.equipment;local houseType='htBarracks'
 if mercenary then
  houseType='htTownHall';equipment={}
  for ware,n in pairs(mercenary)do
   local k=ware=='wtGold'and'wtCopper'or ware
   equipment[k]=(equipment[k]or 0)+n*(ware=='wtGold'and C.definitions.chinese.townHallCoinMultiplier or 1)
  end
 end
 local office
 for _,id in ipairs(sorted(w.buildings))do local b=w.buildings[id]
  if b.type==houseType and b.state=='complete'and b.enabled then
   office=office or b
   local supplied=true
   for ware,n in pairs(equipment)do if Book.Available(w.book,aid(b),ware)<n then supplied=false;break end end
   local candidate=w.units[b.workerId]
   if supplied and(not w.normalVersion or mercenary or candidate and candidate.alive and candidate.type=='utRecruit'and candidate.inBuildingId==b.id and not(candidate.meal or candidate.commute))then
    barracks=b;recruit=not mercenary and candidate;break
   end
  end
 end
 if not barracks then
  if mercenary and office then office.hireWanted=equipment end
  return false,mercenary and'等候市政厅收到雇佣费用'or'等候军营新兵及已配送的装备'
 end
 barracks.hireWanted=nil
 for ware,n in pairs(equipment)do assert(Book.Consume(w.book,aid(barracks),ware,n,'招募 '..kind))end
 local id=#w.squads+1;local g={id=id,type=kind,name=troop.name,unitIds={},shape='block',facing='S',x=barracks.entrance.x,y=barracks.entrance.y,state='ready',width=1};w.squads[id]=g
 local u
 if w.normalVersion and recruit then
  u=recruit;u.type=kind;u.role='soldier';u.workplaceId=nil;u.inBuildingId=nil;u.inside=nil;u.hidden=nil;u.route=nil
  u.x,u.y=g.x,g.y;barracks.workerId=nil;barracks.workVersion=nil;barracks.workerJob=nil
  barracks.workflowActor=nil;barracks.workflowPresentationVersion=nil
 else u=addUnit(w,kind,g.x,g.y,'soldier');if w.normalVersion then w.metrics.hiredMercenaries=(w.metrics.hiredMercenaries or 0)+1 end end
 u.squadId=id;g.unitIds[1]=u.id;g.leaderId=u.id;g.slots={[u.id]={x=u.x,y=u.y}};w.metrics.trained=w.metrics.trained+1;return true
end
function G.Exchange(w)
 if w.normalVersion then
  for _,id in ipairs(sorted(w.buildings))do local b=w.buildings[id]
   if b.type=='htMoneyHouse'and b.enabled and b.state=='complete'and Book.Consume(w.book,aid(b),'wtGold',1,'钱庄本地兑金')then
    assert(Book.Introduce(w.book,aid(b),'wtCopper',10,'钱庄兑金铸铜'));w.metrics.exchange=w.metrics.exchange+1;return true
   end
  end
  return false,'钱庄内尚无可兑换的金锭'
 end
 for _,b in pairs(w.buildings)do if b.type=='htMoneyHouse'and b.state=='complete'then
  for _,s in pairs(w.buildings)do if Book.Available(w.book,aid(s),'wtGold')>0 then Book.Consume(w.book,aid(s),'wtGold',1,'钱庄兑换');Book.Introduce(w.book,aid(b),'wtCopper',10,'钱庄兑换');w.metrics.exchange=w.metrics.exchange+1;return true end end
 end end;return false,'需要钱庄和实际产出的金锭'
end
function G.Check(w)
 if type(w)~='table'or w.schema~=G.schema or w.project~=G.project then return false,'不是新生测试档'end
 local okay,why=Book.Check(w.book);if not okay then return false,why end
 local doorsOkay,doorsWhy=Doors.Check(w);if not doorsOkay then return false,doorsWhy end
 local reviewOkay,reviewWhy=require('reborn.RoadWalkReview').Check(w);if not reviewOkay then return false,reviewWhy end
 local roadOkay,roadWhy=Roadworks.Check(w);if not roadOkay then return false,roadWhy end
 local bridgeOkay,bridgeWhy=Bridges.Check(w);if not bridgeOkay then return false,bridgeWhy end
 for id,r in pairs(w.resources)do
  if r.id~=id or r.x%1~=0 or r.y%1~=0 or(r.quantity or 0)<0 then return false,'资源节点无效'end
  if Resources.Kind(r)=='fish'and not Resources.Water(w,r.x,r.y)then return false,'鱼群必须位于实际水格'end
 end
 local positioned,problem=Work.Check(w);if not positioned then return false,problem end
 if w.normalVersion then
  if w.normalInitialPeople and #sorted(w.units)~=w.normalInitialPeople+(w.metrics.graduated or 0)+(w.metrics.hiredMercenaries or 0)then return false,'普通开局人口来源失配'end
  for _,b in pairs(w.buildings)do
   if b.workerId then local u=w.units[b.workerId]
    if not u or not u.alive or u.workplaceId~=b.id or b.state~='complete'then return false,'居民与岗位归属不符'end
   end
   if b.site then
    local paid=0;for _,n in pairs(b.site.spent)do paid=paid+n end
    if paid*require('data.ConstructionRules').reservePerMaterial~=b.site.effort+b.site.reserve then return false,'工地材料储备与锤击进度不符'end
   end
   for seat,id in pairs(b.eaters or{})do local u=w.units[id]
    if seat<1 or seat>6 or not u or not u.alive or not u.meal or u.meal.innId~=b.id or u.meal.seat~=seat then return false,'用餐座位归属不符'end
   end
  end
 end
 local occupancy={};for _,b in pairs(w.buildings)do
  for _,p in ipairs(C.Layout(b).cells)do local k=Space.Key(b.x+p.x,b.y+p.y);if occupancy[k]then return false,'建筑重叠'end;occupancy[k]=b.id end
  local e=b.entrance;if occupancy[Space.Key(e.x,e.y)]then return false,'门前被阻挡'end
 end
 for _,b in pairs(w.buildings)do if occupancy[Space.Key(b.entrance.x,b.entrance.y)]then return false,'门前被其他建筑阻挡'end end
 for key in pairs(w.spatial.roads)do if occupancy[key]then return false,'道路穿过建筑'end end
 for _,u in pairs(w.units)do if u.x<1 or u.y<1 or u.x>w.width or u.y>w.height then return false,'单位越界'end end
 for id,g in pairs(w.squads)do
  local seen={};for _,uid in ipairs(g.unitIds)do local u=w.units[uid];if not u or u.squadId~=id or seen[uid]then return false,'军队绑定错误'end;seen[uid]=true end
 end
 return true
end
function G.Command(w,kind,args)
 args=args or{}
 local x,y=args.x,args.y
 if kind=='build'or kind=='road'or kind=='field'then
  if type(x)~='number'or type(y)~='number'or x%1~=0 or y%1~=0 then return false,'请选择有效地块'end
 end
 if kind=='build'then
  local d=C.buildings[args.buildingType];local n=args.recipeIndex or 1
  if not d or type(n)~='number'or n%1~=0 or n<1 or n>math.max(1,#d.recipes)then return false,'未知建筑或配方'end
  local b,why=G.AddBuilding(w,args.buildingType,x,y,n,false);return b~=nil,why,b
 elseif kind=='road'then return G.AddRoadStamp(w,x,y,args.erase and'erase'or'stone')
 elseif kind=='field'then return G.AddField(w,x,y,args.fieldKind)
 elseif kind=='recruit'then return School.Enqueue(w,args.unitType,args.schoolId)
 elseif kind=='cancelRecruit'then return School.Cancel(w,args.schoolId,args.ticketId)
 elseif kind=='train'then return G.Train(w,args.troopType)
 elseif kind=='exchange'then return G.Exchange(w)
 elseif kind=='toggleBuilding'or kind=='recipe'then
  local b=w.buildings[args.buildingId];if not b then return false,'未找到建筑'end
  if kind=='toggleBuilding'then b.enabled=not b.enabled;return true,nil,b.enabled end
  local n=args.recipeIndex;local d=C.buildings[b.type]
  if type(n)~='number'or not d.recipes[n]then return false,'无效配方'end
  local a=b.workflowActor
  if b.task or b.workflowInputAccount or b.workflowInputsConsumed or b.workerJob and b.workerJob.phase~='idle'
      or a and a.mode~='idle'and a.mode~='rest'and a.mode~='offDuty' then return false,'请等待当前工序结束'end
  b.recipeIndex=n;if w.scheme1 then require('scheme1.World').PrepareBuilding(w,b)end;return true,nil,n
 end
 return false,'未知命令'
end
G.Military=Military
return G
