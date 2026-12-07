-- Bridge decks connect actual grid roads while the river remains water below.
local Space=require('reborn.Space')
local Resources=require('reborn.Resources')
local Geo=require('reborn.Geography')
local B={}
local function key(x,y)return x..','..y end
function B.At(w,x,y)
 for _,b in ipairs(w.bridges or{})do if b.state=='complete'then
  if b.orientation=='NS'then if x==b.x and y>=b.y0 and y<=b.y1 then return b end
  elseif y==b.y and x>=b.x0 and x<=b.x1 then return b end
 end end
end
function B.Cells(b)
 local out={}
 if b.orientation=='NS'then for y=b.y0,b.y1 do out[#out+1]={x=b.x,y=y}end
 else for x=b.x0,b.x1 do out[#out+1]={x=x,y=b.y}end end
 return out
end
function B.AddCrossing(w,orientation,axis,near)
 local function point(t)return orientation=='NS'and axis or t,orientation=='NS'and t or axis end
 local limit=orientation=='NS'and w.height or w.width
 local first,last
 if near then
  near=math.floor(near+.5);local centre
  for r=0,14 do for _,t in ipairs({near-r,near+r})do local x,y=point(t);if t>2 and t<limit-1 and Resources.Water(w,x,y)then centre=t;break end end;if centre then break end end
  if centre then first,last=centre,centre;while first>2 do local x,y=point(first-1);if not Resources.Water(w,x,y)then break end;first=first-1 end;while last<limit-1 do local x,y=point(last+1);if not Resources.Water(w,x,y)then break end;last=last+1 end end
 else
  for t=2,limit-1 do local x,y=point(t);if Resources.Water(w,x,y)then first=first or t;last=t elseif first then break end end
 end
 if not first or not last or first<=2 or last>=limit-1 or last-first>12 then return nil,'没有可横跨的河段'end
 local ax,ay=point(first-1);local bx,by=point(last+1)
 if Resources.Water(w,ax,ay)or Resources.Water(w,bx,by)then return nil,'桥头不在陆地'end
 local level=Space.Level(w.spatial,ax,ay);if level~=Space.Level(w.spatial,bx,by)then return nil,'两岸高度不同'end
 local b={id='bridge-'..(#(w.bridges or{})+1),orientation=orientation,state='complete',waterFirst=first,waterLast=last,level=level,
  elevation=w.groundLevels and Geo.HeightForLevel(level)or 0}
 if orientation=='NS'then b.x=axis;b.y0=first-1;b.y1=last+1;b.y=(first+last)/2
 else b.y=axis;b.x0=first-1;b.x1=last+1;b.x=(first+last)/2 end
 local occupied=Space.Occupancy(w.spatial)
 for _,p in ipairs(B.Cells(b))do if occupied[Space.Key(p.x,p.y)]or Resources.Available(w,Resources.At(w,p.x,p.y))then return nil,'桥位存在建筑或资源'end end
 w.bridges=w.bridges or{};w.bridges[#w.bridges+1]=b
 w.spatial.bridgeHeights=w.spatial.bridgeHeights or{}
 for _,p in ipairs(B.Cells(b))do local sk=Space.Key(p.x,p.y)
  w.spatial.blocked[sk]=nil;w.spatial.roads[sk]='complete';w.spatial.bridgeHeights[sk]=b.elevation
  if w.spatial.levels then w.spatial.levels[sk]=level end
  w.roads[key(p.x,p.y)]={x=p.x,y=p.y,state='complete',roadType='bridge',bridgeId=b.id}
 end
 w.roadRevision=(w.roadRevision or 0)+1
 return b
end
function B.AddRiverCrossing(w,y)return B.AddCrossing(w,'EW',y,w.riverCentre and w.riverCentre[y])end
function B.Check(w)
 for _,b in ipairs(w.bridges or{})do
  if b.state~='complete'then return false,'桥梁数据无效'end
  for _,p in ipairs(B.Cells(b))do local road=w.roads[key(p.x,p.y)]
   if not road or road.bridgeId~=b.id or w.spatial.blocked[Space.Key(p.x,p.y)]or w.spatial.roads[Space.Key(p.x,p.y)]~='complete'then return false,'桥面与通行数据不一致'end
  end
  for t=b.waterFirst,b.waterLast do local x,y=b.orientation=='NS'and b.x or t,b.orientation=='NS'and t or b.y;if not Resources.Water(w,x,y)then return false,'桥下水域丢失'end end
 end
 return true
end
return B
