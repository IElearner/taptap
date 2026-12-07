-- Preserve access that exists before planning, including people currently outside.
-- Native navigation allows a diagonal only when both cardinal corners are
-- passable, so its connected components equal those of the four-neighbour grid.
local Navigation=require('sim.Navigation')
local A={}
local cached=setmetatable({},{__mode='k'})

local function survey(w)
 local stride=w.width+2
 local offsets={-stride,1,stride,-1}
 local function cell(x,y)return math.floor(y+.5)*stride+math.floor(x+.5)end
 local clear,anchors={},{}
 local function protect(x,y,reason,id)
  local i=cell(x,y)
  if clear[i] and not anchors[i]then anchors[i]={reason=reason,id=id}end
 end
 for y=1,w.height do for x=1,w.width do
  if Navigation.Passable(w,x,y,false)then clear[cell(x,y)]=true end
 end end
 for id,b in pairs(w.buildings)do
  if b.state~='destroyed' and (b.team or'player')=='player'then
   local e=Navigation.Entrance(w,b);protect(e.x,e.y,'会封住既有建筑的通路',id)
  end
 end
 for _,f in pairs(w.fields)do
  local home=w.buildings[f.buildingId]
  if home and home.state~='destroyed' and (home.team or'player')=='player'then
   protect(f.x,f.y,'会截断农田与农舍之间的通路',home.id)
  end
 end
 for id,u in pairs(w.units)do
  if u.alive and (u.team or'player')=='player' and not u.inBuildingId and not u.inDoorway then
   protect(u.x,u.y,'会堵住正在此处活动的人员',id)
  end
 end
 local parent,groups,witness={},{},{}
 for start in pairs(anchors)do
  if not groups[start]then
   local q={start};local cursor=1;local group={anchors={}}
   groups[start]=group;parent[start]=false
   while cursor<=#q do
    local p=q[cursor];cursor=cursor+1
    if anchors[p]then group.anchors[#group.anchors+1]=p end
    if not group.road then
     local road=w.roads[(p%stride)..','..(p//stride)]
     if road==true or type(road)=='table' and road.state=='complete'then group.road=p end
    end
    for _,d in ipairs(offsets)do local n=p+d
     if clear[n] and not groups[n]then groups[n]=group;parent[n]=p;q[#q+1]=n end
    end
   end
   -- A public road also provides a safe destination for an unassigned traveller.
   if group.road and not anchors[group.road]then group.anchors[#group.anchors+1]=group.road end
   for _,anchor in ipairs(group.anchors)do
    local p=anchor
    while p and not witness[p]do witness[p]=group;p=parent[p]end
   end
  end
 end
 return {tick=w.tick,revision=w.navigationRevision,resources=w.resourceRevision,clear=clear,anchors=anchors,
    witness=witness,offsets=offsets,cell=cell}
end

function A.Allows(w,footprint)
 local map=cached[w]
 if not map or map.tick~=w.tick or map.revision~=w.navigationRevision or map.resources~=w.resourceRevision then
  map=survey(w);cached[w]=map
 end
 local blocked,affected={},{}
 for _,p in ipairs(footprint)do
  local id=map.cell(p.x,p.y);blocked[id]=true
  local anchor=map.anchors[id]
  if anchor then return false,anchor.reason,anchor.id end
  local group=map.witness[id]
  if group then affected[group]=true end
 end
 -- A plan that misses all the saved connecting paths cannot separate any of
 -- their endpoints. Otherwise flood the proposed remaining floor to test for
 -- alternative paths. Each affected component is checked independently.
 for group in pairs(affected)do
  local reached={};local first=group.anchors[1];local q={first};reached[first]=true
  local remaining=#group.anchors;local targets={}
  for _,p in ipairs(group.anchors)do targets[p]=true end
  local cursor=1
  while cursor<=#q and remaining>0 do
   local p=q[cursor];cursor=cursor+1
   if targets[p]then remaining=remaining-1 end
   for _,d in ipairs(map.offsets)do local n=p+d
    if map.clear[n] and not blocked[n] and not reached[n]then reached[n]=true;q[#q+1]=n end
   end
  end
  if remaining>0 then
   for _,p in ipairs(group.anchors)do if not reached[p]then
    local lost=map.anchors[p]
    return false,lost and lost.reason or '会截断现有公共道路',lost and lost.id
   end end
  end
 end
 return true
end
return A
