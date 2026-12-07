-- One authored map. Terrain, passages and resources use fixed image coordinates.
local Plan=require('reborn.FixedTerrainV8')
local Space=require('reborn.Space')
local Geo=require('reborn.Geography')
local Resources=require('reborn.Resources')
local Bridges=require('reborn.Bridges')
local Book=require('reborn.StockBook')
local Codec=require('platform.Codec')
local Catalog=require('reborn.Catalog')
local M={}
function M.Create(api,seed,addUnit)
 local config=require('reborn.StartConfig');local w=api.New()
 w.width,w.height=Plan.width,Plan.height;w.spatial.width,w.spatial.height=w.width,w.height
 w.fixedMap={id=Plan.id,version=8,masterSha256=Plan.source_sha256}
 w.mapPlan={id=Plan.id,name='溪谷定景',version=8,focus={{x=16,y=13,zoom=.85},{x=23,y=27,zoom=.85},{x=54,y=26,zoom=.85},{x=44,y=22,zoom=.9},{x=30.5,y=20.5,zoom=.35}}}
 w.name='溪谷定景';w.mapArtVersion=8
 w.scenario='reborn-foundation-v2';w.seed=seed or 24539;w.geographyVersion=8
 -- Screen-space terrain is already projected in the painting. Walkability is
 -- derived from painted grass, water and cliff masks, with real passage gaps.
 w.groundLevels={};w.waterKinds={};w.ramps={};w.bridges={};w.riverCentre={}
 w.spatial.levels={};w.spatial.rampCells={};w.spatial.ramps=w.ramps
 w.spatial.geoReserved={};w.spatial.bridgeHeights={};w.spatial.resourceBlocks={}
 w.spatial.noBuild={}
 for y,row in ipairs(Plan.rows)do for x=1,w.width do local k=x..','..y;local sk=Space.Key(x,y);local value=row:sub(x,x)
  w.terrain[k]=value=='.'and'grass'or value=='~'and'water'or'mountain'
  w.groundLevels[k]=value=='~'and-1 or 0;w.spatial.levels[sk]=0
  if value~='.'then w.spatial.blocked[sk]=true end
  if value=='~'then w.waterKinds[k]='river';w.riverCentre[y]=w.riverCentre[y]or x end
 end end
 for _,area in ipairs(Plan.no_build)do for y=area.y0,area.y1 do for x=area.x0,area.x1 do
  if w.terrain[x..','..y]=='grass'then w.spatial.noBuild[Space.Key(x,y)]=true end
 end end end
 w.terrainRevision=1
 local inn
 for _,p in ipairs(Plan.buildings)do local b=assert(api.AddBuilding(w,p.kind,p.x,p.y,1,true))
  if p.kind=='htStore'then w.warehouseId=b.id elseif p.kind=='htInn'then inn=b end
 end
 for _,ware in ipairs(Catalog.Keys(config.stock))do Book.Introduce(w.book,'b:'..w.warehouseId,ware,config.stock[ware],'固定开局物资')end
 for _,ware in ipairs(Catalog.Keys(config.innStock))do Book.Introduce(w.book,'b:'..inn.id,ware,config.innStock[ware],'固定开局旅店物资')end
 for i,p in ipairs(Plan.bridges)do
  local b=Codec.Clone(p);b.id='fixed-bridge-'..i;b.state='complete';b.level=0;b.elevation=0
  b.x=b.x or(b.x0+b.x1)/2;b.y=b.y or(b.y0+b.y1)/2;w.bridges[#w.bridges+1]=b
  for _,cell in ipairs(Bridges.Cells(b))do local sk=Space.Key(cell.x,cell.y)
   w.spatial.blocked[sk]=nil;w.spatial.roads[sk]='complete';w.spatial.bridgeHeights[sk]=0
   w.roads[cell.x..','..cell.y]={x=cell.x,y=cell.y,state='complete',roadType='bridge',bridgeId=b.id}
  end
 end
 for _,p in ipairs(Plan.resources)do local r=Resources.Add(w,p.kind,p.x,p.y,p.quantity)
  r.artVariant=p.artVariant;r.artOffsetX=p.artOffsetX;r.artOffsetY=p.artOffsetY
 end
 local layout=require('reborn.RoadLayoutV16')
 local opening=layout.Build(w,Plan.opening_roads)
 w.openingRoadLayoutVersion=layout.version
 for _,p in ipairs(opening)do assert(api.AddRoad(w,p.x,p.y,'stone'),'opening road blocked at '..p.x..','..p.y)end
 w.roadStyleVersion=11
 local origin=w.buildings[w.warehouseId].entrance
 w.spatial.geoReachable=Geo.Reachable(w,origin);w.geoTargets={{name='东岸矿区',x=53,y=23},{name='南部林地',x=31,y=38}}
 for _,p in ipairs(w.geoTargets)do assert(Space.Route(w.spatial,origin,p,false),'绘制地形中的区域未连通：'..p.name)end
 for _,p in ipairs(Geo.FishSites(w,6))do Resources.Add(w,'fish',p.x,p.y,50)end
 w.decorations={};w.mapLayoutVersion=8
 for _,kind in ipairs({'htCoalMine','htIronMine','htGoldMine','htFishermans','htSaltWell','htWoodcutters','htQuarry'})do
  assert(Resources.FindBuildingSite(w,kind,api.CanBuilding),'固定地图缺少实际可建设的资源落点：'..kind)
 end
 local spawn={}
 for _,p in ipairs(opening)do local distance=math.abs(p.x-origin.x)+math.abs(p.y-origin.y)
  if distance<=9 and not Bridges.At(w,p.x,p.y)then spawn[#spawn+1]={x=p.x,y=p.y,distance=distance}end
 end
 table.sort(spawn,function(a,b)return a.distance==b.distance and(a.y==b.y and a.x<b.x or a.y<b.y)or a.distance<b.distance end)
 assert(#spawn>=config.carriers+config.builders)
 for i=1,config.carriers do local p=spawn[i];addUnit(w,'utSerf',p.x,p.y,'carrier')end
 for i=1,config.builders do local p=spawn[i+config.carriers];addUnit(w,'utBuilder',p.x,p.y,'builder')end
 return w
end
return M
