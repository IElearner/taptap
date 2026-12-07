-- Room furniture and standing places are shared by the two shifts of an upgraded
-- workplace. Ownership travels with the saved actor until they clear the spot.
local Library=require('scheme1.Library')
local Nav=require('scheme1.Navigation')
local World=require('scheme1.World')
local R={}
local ppm=Library.PixelsPerMetre()
local floorChoices=setmetatable({},{__mode='k'})
local function distance(a,b)
 if not a or not b or math.abs(a[2]-b[2])>.75 then return math.huge end
 return (a[1]-b[1])^2+(a[3]-b[3])^2
end
local function pose(m)
 local rest=m.castRecipe and m.castRecipe.rest or {}
 return {mode=rest.mode or m.restMode,clip=rest.clip,feet=rest.feet or m.anchors.rest,seat=rest.seat or m.anchors.restSeat,
  seatTopY=rest.seatTopY,seatHeightAboveFloor=rest.seatHeightAboveFloor,yawDeg=rest.yawDeg,facing=m.restFacing,
  contact=rest.contact or m.anchors.restContact,visible=rest.visible,prop=rest.prop,action=rest.action}
end
local function resident(s,u,a)
 local b=s.authority.buildings[a.house]
 return u and u.alive and u.workplaceId==a.house and u.inBuildingId==a.house and b and b.state~='destroyed'
end
local function available(s,u,b,key,p)
 for id,other in pairs(s.actors)do
  if id~=u.id and other.house==b.id and other.restSlot and resident(s,s.authority.units[id],other)then
   local old=other.restProfile
   if other.restSlot==key or old and (distance(p.feet,old.feet)<.85^2 or distance(p.feet,old.seat)<.85^2
      or distance(p.seat,old.feet)<.85^2 or distance(p.seat,old.seat)<.85^2)then return false end
  end
 end
 return true
end
local function facing(yaw)
 return ({'S','E','N','W'})[math.floor(yaw/90+.5)%4+1]
end
local function choices(m)
 if floorChoices[m]then return floorChoices[m]end
 local main=pose(m);local plan=Library.navigation[m.kind];local rows={}
 local keepClear={m.anchors.door,m.anchors.work,m.anchors.input,m.anchors.output}
 for _,tool in ipairs(m.toolStations or {})do keepClear[#keepClear+1]=tool.feet end
 if m.machine then keepClear[#keepClear+1]=m.machine.feet end
 for li,layer in ipairs(plan.layers)do
  local heights={}
  for _,p in ipairs(layer.heights or {})do heights[p[1]..':'..p[2]]=p[3]end
  for row,line in ipairs(layer.rows)do for col=1,#line do
   if line:sub(col,col)=='.' then
    local x,z=plan.x0+(col-1)*plan.step,plan.z0+(row-1)*plan.step
    local y=heights[row..':'..col] or layer.y
    local p={x,y,z};local d=distance(p,main.feet)
    if x>=m.bounds.min[1]+.24 and x<=m.bounds.max[1]-.24 and z>=m.bounds.min[3]+.24 and z<=m.bounds.max[3]-.24
       and d>=1.05^2 and distance(p,main.seat)>=1.05^2 then
     local separation=math.huge
     for _,at in ipairs(keepClear)do separation=math.min(separation,distance(p,at))end
     if separation>=.65^2 then
      local neighbors=0
      for _,dir in ipairs({{0,1},{0,-1},{1,0},{-1,0}})do
       local near=layer.rows[row+dir[1]] or ''
       if near:sub(col+dir[2],col+dir[2])=='.'then neighbors=neighbors+1 end
      end
      local indoor=(heights[row..':'..col]~=nil or layer.y>.12)
      -- Prefer an open point on a measured interior floor overlooking the
      -- ordinary break area. Thresholds, work contacts and stairs stay clear.
      local score=math.abs(math.sqrt(math.min(d,36))-1.65)+(4-neighbors)*1.1
        +(indoor and 0 or 3)+math.abs(y-main.feet[2])*.6
      local yaw=math.deg(math.atan(main.feet[1]-x,main.feet[3]-z))
      rows[#rows+1]={key=('stand/%d/%d/%d'):format(li,row,col),score=score,
       profile={mode='stand',clip='idle',feet=p,yawDeg=yaw,facing=facing(yaw),visible=true}}
     end
    end
   end
  end end
 end
 table.sort(rows,function(a,b)return a.score==b.score and a.key<b.key or a.score<b.score end)
 floorChoices[m]=rows
 return rows
end
function R.Clear(a)
 a.restSlot=nil;a.restProfile=nil;a.restDeparting=nil
end
function R.CheckResident(s,u,a)
 if a and a.restSlot and not resident(s,u,a)then
  R.Clear(a);a.restArrival=nil;a.restDuration=nil
  if a.key=='rest::' or a.mode=='rise'then a.key=nil;a.mode='idle';a.path=nil;a.finished=false end
 end
end
function R.Moved(a)
 if a.restDeparting and a.restProfile and distance(a.point,a.restProfile.feet)>=.65^2
    and distance(a.point,a.restProfile.seat)>=.65^2 then R.Clear(a)end
end
function R.Acquire(s,u,b,a,m)
 a.restDeparting=nil
 if a.restSlot then return a.restProfile end
 local primary=pose(m)
 if available(s,u,b,'fixture',primary)then
  a.restSlot,a.restProfile='fixture',primary
 else
  for _,spot in ipairs(choices(m))do
   if spot.reachable~=false and available(s,u,b,spot.key,spot.profile)then
    if spot.reachable==nil then spot.reachable=Nav.Route(Library.navigation[m.kind],m.anchors.door,spot.profile.feet)~=nil end
    if spot.reachable then a.restSlot,a.restProfile=spot.key,spot.profile;break end
   end
  end
 end
 assert(a.restProfile,'no reachable standing place in '..b.type)
 return a.restProfile
end
local function setPoint(a,at)
 a.point={at[1],at[2],at[3]};a.x,a.floorY,a.y=at[1]*ppm,at[2],at[3]*ppm
 a.path=nil;a.traversal=nil
end
local function resting(a)
 return a.mode=='rest' or a.mode=='restStart' or a.mode=='rise'
end
function R.Restore(s)
 local ids,oldSlots={},{}
 for id,a in pairs(s.actors)do
  if a.restSlot or a.key=='rest::' or resting(a)then
   local u=s.authority.units[id]
   if resident(s,u,a) and s.view.buildings[a.house]then
    ids[#ids+1]=id
    oldSlots[id]={key=a.restSlot,profile=a.restProfile,departing=a.restDeparting}
   else
    R.Clear(a)
    if a.key=='rest::' or resting(a)then a.key=nil;a.mode='idle';a.finished=false;a.restDuration=nil;a.restArrival=nil end
   end
  end
 end
 -- Preserve legitimate holders on round-trip. For old overlapping saves the
 -- stable occupant takes precedence over an approach, with unit ID as a tie.
 table.sort(ids,function(i,j)
  local function rank(id)
   if oldSlots[id].key then return 0 end
   return resting(s.actors[id]) and 1 or 2
  end
  return rank(i)==rank(j) and i<j or rank(i)<rank(j)
 end)
 for _,id in ipairs(ids)do R.Clear(s.actors[id])end
 for _,id in ipairs(ids)do
  local a,u=s.actors[id],s.authority.units[id];local b=s.view.buildings[a.house]
  local old=oldSlots[id];local m=World.Definition(b)
  if old.key and old.profile and old.profile.feet and available(s,u,b,old.key,old.profile)then
   a.restSlot,a.restProfile,a.restDeparting=old.key,old.profile,old.departing
  else
   local p=R.Acquire(s,u,b,a,m)
   a.restDeparting=old.departing or a.key~='rest::' or nil
   if a.key=='rest::' and (a.mode=='rest' or a.mode=='restStart')then
    setPoint(a,p.feet)
    if p.mode=='stand' then
     a.mode='rest';a.direction=p.facing;a.queue={{at=p.feet,mode='rest',duration=0,data={facing=p.facing}}}
     a.finished=true;a.step=2;a.atStep=false
     a.restArrival=a.restArrival or s.authority.tick
    end
   elseif a.key=='rest::' then
    a.path=nil;a.key=nil;a.finished=false
   elseif resting(a) and p.mode=='stand' then
    -- Old interrupted rises can carry a paid task in the rest of the queue.
    setPoint(a,p.feet);a.mode='idle'
    if a.queue and a.queue[a.step] and a.queue[a.step].mode=='rise'then a.step=a.step+1;a.atStep=false end
   end
  end
 end
end
return R
