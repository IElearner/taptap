-- All completed buildings on the ordinary authored map, with stationary actors.
local Data=require('data.BuildingTownV32')
local Art=require('data.BuildingsV31')
local C=require('reborn.Catalog')
local Space=require('reborn.Space')
local Resources=require('reborn.Resources')
local Town={}

function Town.Layout(kind)
 local d=assert(Data.layouts[kind]);local rows={}
 for y=1,d.height do rows[y]=string.rep('#',d.width)end
 rows[d.height]=string.rep('#',d.doorX)..'D'..string.rep('#',d.width-d.doorX-1)
 return Space.Layout(rows)
end

function Town.Create(game,addUnit)
 local w=game.CreateReviewFoundation(24539)
 w.name='溪谷全建筑实景';w.scenario='building-town-v32'
 w.buildingTownReview={version=32,clearedTrees=0,buildingIds={},originalTerrain=w.fixedMap.masterSha256}
 w.buildingDesignReview={version=32,group=0,placement='entrance',worldActors=true,groups={},sockets=false}
 local byKind={};for _,b in pairs(w.buildings)do byKind[b.type]=b end
 -- Private completed-town fixture. The ordinary opening and saves are separate.
 local roads,spatialRoads={},{}
 for key,r in pairs(w.roads)do if r.roadType=='bridge'then roads[key]=r;spatialRoads[Space.Key(r.x,r.y)]='complete'end end
 w.roads=roads;w.spatial.roads=spatialRoads;w.roadPlanKeys={};w.roadPlanSequence=0
 local cleared={}
 local function clearTree(x,y)
  local r=Resources.At(w,x,y)
  while r and r.kind=='tree'and Resources.Available(w,r)do
   assert(Resources.Take(w,r,r.quantity));Resources.ClearExhausted(w,x,y)
   cleared[#cleared+1]=r.id
   r=Resources.At(w,x,y)
  end
 end
 for _,p in ipairs(Data.buildings)do local layout=Town.Layout(p.kind)
  for _,cell in ipairs(layout.cells)do clearTree(p.x+cell.x,p.y+cell.y)end
  clearTree(p.street[1],p.street[2])
 end
 for _,p in ipairs(Data.roads)do clearTree(p[1],p[2])end
 w.buildingTownReview.clearedTrees=#cleared;w.buildingTownReview.clearedTreeIds=cleared
 -- Upgrade the existing four at their original grid locations.
 for _,b in pairs(w.buildings)do
  b.geometryVersion=32
  w.spatial.buildings[b.id]={id=b.id,x=b.x,y=b.y,layout=Town.Layout(b.type)}
  b.entrance=Space.Street(w.spatial.buildings[b.id])
 end
 for _,p in ipairs(Data.buildings)do
  if p.kind~='htMarket' then
  local b=byKind[p.kind]
  if not b then b=assert(game.AddBuilding(w,p.kind,p.x,p.y,1,true,true,32));byKind[p.kind]=b end
  b.enabled=false;b.phase='已建成 · 原地站立检阅'
  if b.type~='htStore' and not b.workerId then
   local u=addUnit(w,Art.buildings[b.type].role,b.entrance.x,b.entrance.y,'design');b.designPersonId=u.id
  end
  local u=w.units[b.designPersonId or b.workerId]
  if u then u.x,u.y=b.entrance.x,b.entrance.y;u.hidden=nil;u.inside=nil;u.inBuildingId=nil;u.inDoorway=nil
  u.direction='S';u.action='idle';u.state='idle';u.route=nil;u.visualAnimation=nil end
  w.buildingTownReview.buildingIds[#w.buildingTownReview.buildingIds+1]=b.id
  end
 end
 for _,p in ipairs(Data.roads)do assert(game.AddRoad(w,p[1],p[2],'stone'),'街道不可达：'..p[1]..','..p[2])end
 local used={};local bodyBoxes={};local peopleBoxes={}
 for _,b in pairs(w.buildings)do used[Space.Key(b.entrance.x,b.entrance.y)]=true
  if C.buildings[b.type].source then b.sourceId=(Resources.Find(w,b)or{}).id end
  local door=Space.Door(w.spatial.buildings[b.id]);local art=Art.buildings[b.type]
  local bounds=Data.layouts[b.type].bounds
  local ox,oy=door.x*40-art.siteEntrance[1],door.y*40-art.siteEntrance[2]
  bodyBoxes[#bodyBoxes+1]={ox+bounds[1]-3,oy+bounds[2]-3,ox+bounds[3]+3,oy+bounds[4]+3}
  peopleBoxes[#peopleBoxes+1]={b.entrance.x*40-20,b.entrance.y*40-42,b.entrance.x*40+20,b.entrance.y*40+4}
 end
 local function overlaps(a,b)return a[1]<b[3]and a[3]>b[1]and a[2]<b[4]and a[4]>b[2]end
 local function clearStanding(p)
  local box={p.x*40-26,p.y*40-42,p.x*40+26,p.y*40+4}
  for _,other in ipairs(bodyBoxes)do if overlaps(box,other)then return nil end end
  for _,other in ipairs(peopleBoxes)do if overlaps(box,other)then return nil end end
  return box
 end
 local free={}
 for _,r in pairs(w.roads)do if r.roadType~='bridge'and not used[Space.Key(r.x,r.y)]then free[#free+1]=r end end
 table.sort(free,function(a,b)local x=math.abs(a.x-16)+math.abs(a.y-15);local y=math.abs(b.x-16)+math.abs(b.y-15);return x==y and(a.y==b.y and a.x<b.x or a.y<b.y)or x<y end)
 for _,u in pairs(w.units)do if not u.workplaceId and u.role~='design'then
  local chosen
  for _,p in ipairs(free)do local box=clearStanding(p)
   if box then chosen=p;peopleBoxes[#peopleBoxes+1]=box;break end
  end
  local p=assert(chosen,'没有完整可见的居民站位')
  u.x,u.y=p.x,p.y;u.direction='S';u.action='idle';u.state='idle';u.route=nil
 end end
 for _,group in ipairs(Art.groups)do
  local g={id=group.id,name=group.name,buildingIds={},camera={0,0,1}}
  local minX,minY,maxX,maxY
  for _,kind in ipairs(group.buildings)do local b=byKind[kind];if b then g.buildingIds[#g.buildingIds+1]=b.id
   minX=math.min(minX or b.x,b.x);maxX=math.max(maxX or b.x,b.x+Data.layouts[kind].width)
   minY=math.min(minY or b.y,b.y);maxY=math.max(maxY or b.y,b.y+Data.layouts[kind].height)
  end end
  g.camera={(minX+maxX)/2,(minY+maxY)/2-1,1}
  w.buildingDesignReview.groups[#w.buildingDesignReview.groups+1]=g
 end
 w.paused=true;assert(game.Check(w));return w
end
return Town
