-- Assemble live terrain/resources/roads from an editable blueprint.
local Space=require('reborn.Space')
local Geo=require('reborn.Geography')
local Bridges=require('reborn.Bridges')
local Resources=require('reborn.Resources')
local Book=require('reborn.StockBook')
local Codec=require('platform.Codec')
local Catalog=require('reborn.Catalog')
local B={}
function B.Create(api,seed,addUnit,definition)
 if not definition then return require('reborn.FixedWorldV8').Create(api,seed,addUnit)end
 local config=require('reborn.StartConfig');local w=api.New()
 w.mapPlan=Codec.Clone(definition or require('reborn.MapBlueprintV6'))
 w.width,w.height=w.mapPlan.width,w.mapPlan.height;w.spatial.width,w.spatial.height=w.width,w.height
 w.seed=seed or math.random(1,2147483646);w.name=w.mapPlan.name;w.scenario='reborn-foundation-v2';w.mapArtVersion=6
 Geo.Generate(w);Geo.CreatePassages(w)
 local inn
 for i=#w.mapPlan.buildings,1,-1 do
  if w.mapPlan.buildings[i].kind=='htMarket' then table.remove(w.mapPlan.buildings,i) end
 end
 for _,v in ipairs(w.mapPlan.buildings)do
  local b=assert(api.AddBuilding(w,v.kind,v.x,v.y,1,true))
  if v.kind=='htStore'then w.warehouseId=b.id elseif v.kind=='htInn'then inn=b end
 end
 for _,ware in ipairs(Catalog.Keys(config.stock))do Book.Introduce(w.book,'b:'..w.warehouseId,ware,config.stock[ware],'固定开局物资')end
 for _,ware in ipairs(Catalog.Keys(config.innStock))do Book.Introduce(w.book,'b:'..inn.id,ware,config.innStock[ware],'固定开局旅店物资')end
 for _,hint in ipairs(w.mapPlan.bridgeHints)do
  assert(Bridges.AddCrossing(w,hint.orientation,hint.axis,hint.near))
 end
 w.spatial.geoReachable=Geo.Reachable(w,w.buildings[w.warehouseId].entrance)
 for _,p in ipairs(w.geoTargets)do assert(w.spatial.geoReachable[Space.Key(p.x,p.y)],'地形区域未连通：'..p.name)end
 -- The opening lanes use exactly the player road API and the same renderer.
 local origin=w.buildings[w.warehouseId].entrance
 for _,b in pairs(w.buildings)do
  local path=assert(Space.Route(w.spatial,origin,b.entrance,false),'开局建筑门前不连通')
  for _,p in ipairs(path)do assert(api.AddRoad(w,p.x,p.y,'stone'))end
 end
 assert(api.AddRoad(w,origin.x,origin.y,'stone'))
 for _,p in ipairs(Geo.FishSites(w,13))do Resources.Add(w,'fish',p.x,p.y,50)end
 require('reborn.MapLayout').Populate(w,function()
  local spatial={width=w.width,height=w.height,buildings=w.spatial.buildings,roads=w.spatial.roads,
   blocked={},levels=w.spatial.levels,rampCells=w.spatial.rampCells,ramps=w.spatial.ramps}
  for k,v in pairs(w.spatial.blocked)do spatial.blocked[k]=v end
  for _,r in pairs(w.resources)do if Resources.Available(w,r)then spatial.blocked[Space.Key(r.x,r.y)]=true end end
  for _,target in ipairs(w.geoTargets)do
   local path=assert(Space.Route(spatial,origin,target,false),'区域之间无可修路通道')
   for _,p in ipairs(path)do assert(api.AddRoad(w,p.x,p.y,'stone'))end
  end
 end)
 for _,kind in ipairs({'htCoalMine','htIronMine','htGoldMine','htFishermans','htSaltWell'})do
  assert(Resources.FindBuildingSite(w,kind,api.CanBuilding),'地图资源缺少可建设、可修路的落点：'..kind)
 end
 local spawn={}
 for _,p in pairs(w.roads)do
  local distance=math.abs(p.x-origin.x)+math.abs(p.y-origin.y)
  if distance<=9 then spawn[#spawn+1]={x=p.x,y=p.y,distance=distance}end
 end
 table.sort(spawn,function(a,b)return a.distance==b.distance and(a.y==b.y and a.x<b.x or a.y<b.y)or a.distance<b.distance end)
 assert(#spawn>=config.carriers+config.builders,'开局道路没有足够的居民站位')
 for i=1,config.carriers do local p=spawn[i];addUnit(w,'utSerf',p.x,p.y,'carrier')end
 for i=1,config.builders do local p=spawn[i+config.carriers];addUnit(w,'utBuilder',p.x,p.y,'builder')end
 return w
end
return B
