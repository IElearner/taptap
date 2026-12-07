-- SPDX-License-Identifier: AGPL-3.0-only
-- Height checks and twelve-neighbour half-step levelling follow
-- KM_Terrain.CheckHeightPass / DoFlattenTerrain (c24539fd). Source height units.
local T={metresPerHeight=.08}
local function real(w)return rawget(w,'_navigationWorld')or w end
local function key(x,y)return x..','..y end
local function round(v)local f=math.floor(v);local r=v-f;return r>.5 and f+1 or r==.5 and(f%2==0 and f or f+1)or f end
function T.Height(w,x,y)
 w=real(w);return w.heightMap and w.heightMap[key(x,y)]or 0
end
function T.Sample(w,x,y)
 local ix,iy=math.floor(x),math.floor(y);local fx,fy=x-ix,y-iy
 if w.mapStyle=='river-valley-relief-v1' then
  -- The two actual ground triangles share the NE/SW diagonal. Sample precisely
  -- that plane so feet, road corners and placement rays lie on the same surface.
  local b,c=T.Height(w,ix+1,iy),T.Height(w,ix,iy+1)
  if fx+fy<=1 then return (T.Height(w,ix,iy)*(1-fx-fy)+b*fx+c*fy)*T.metresPerHeight end
  return (b*(1-fy)+c*(1-fx)+T.Height(w,ix+1,iy+1)*(fx+fy-1))*T.metresPerHeight
 end
 return((T.Height(w,ix,iy)*(1-fx)+T.Height(w,ix+1,iy)*fx)*(1-fy)+(T.Height(w,ix,iy+1)*(1-fx)+T.Height(w,ix+1,iy+1)*fx)*fy)*T.metresPerHeight
end
-- Scenario roads can cross water only on a complete, geographically matching deck.
function T.Bridge(w,x,y)
 w=real(w)
 local road=w.roads and w.roads[key(x,y)]
 if type(road)~='table' or road.state~='complete' or road.roadType~='bridge' or not road.bridgeId then return nil end
 local b=w.bridges and w.bridges[road.bridgeId]
 if b and b.id==road.bridgeId and b.state=='complete' and x>=b.x0 and x<=b.x1 and y>=b.y0 and y<=b.y1 then return b end
end
T.riverLevel=.40
-- Navigation uses tile centres, while the rendered vertices surround them at
-- half-integers. Only sand and water tiles receive the clipped water surface.
function T.DryFeet(w,x,y)
 w=real(w)
 local tx,ty=x+.5,y+.5
 local ix,iy=math.floor(tx),math.floor(ty)
 local kind=w.terrain and w.terrain[key(ix,iy)]
 if kind=='water' then return T.Bridge(w,ix,iy)~=nil end
 if kind~='sand' or w.mapStyle~='river-valley-relief-v1' or T.Bridge(w,ix,iy) then return true end
 return T.Sample(w,tx,ty)>=T.riverLevel-1e-8
end

local shoreCaches=setmetatable({},{__mode='k'})
local function nearShore(w,x,y)
 local c=shoreCaches[w]
 if not c or c.terrain~=w.terrain or c.revision~=w.navigationRevision then
  c={terrain=w.terrain,revision=w.navigationRevision,cells={}};shoreCaches[w]=c
 end
 local ix,iy=math.floor(x+.5),math.floor(y+.5)
 local index=iy*(w.width+2)+ix
 local found=c.cells[index]
 if found~=nil then return found end
 for yy=iy-1,iy+1 do for xx=ix-1,ix+1 do
  local kind=w.terrain[key(xx,yy)]
  if kind=='water' or kind=='sand' then c.cells[index]=true;return true end
 end end
 c.cells[index]=false;return false
end
-- Inland routes can share the rounded start-cell cache. At a clipped bank
-- two fractional starts in the same tile may need different first legs.
function T.ShoreDeparture(w,x,y)
 w=real(w)
 return w.mapStyle=='river-valley-relief-v1' and (x%1~=0 or y%1~=0) and nearShore(w,x,y)
end
local function nextBoundary(start,delta)
 if delta>1e-12 then return (math.floor(start+1e-10)+1-start)/delta,1/delta end
 if delta< -1e-12 then return (math.ceil(start-1e-10)-1-start)/delta,-1/delta end
 return math.huge,math.huge
end
function T.DryStep(w,x0,y0,x1,y1)
 w=real(w)
 if w.mapStyle~='river-valley-relief-v1' or not w.heightMap then return true end
 -- Grid, half-grid and passing-lane legs stay within the adjacent tiles.
 if math.abs(x1-x0)<=1 and math.abs(y1-y0)<=1 and not nearShore(w,x0,y0) then return true end
 local ax,ay=x0+.5,y0+.5;local dx,dy=x1-x0,y1-y0
 local crossX,stepX=nextBoundary(ax,dx)
 local crossY,stepY=nextBoundary(ay,dy)
 local crossD,stepD=nextBoundary(ax+ay,dx+dy)
 local lo=0
 while lo<1-1e-9 do
  local hi=math.min(1,crossX,crossY,crossD)
  local mid=(lo+hi)*.5
  local x,y=math.floor(ax+dx*mid),math.floor(ay+dy*mid)
  local kind=w.terrain[key(x,y)]
  if (kind=='water' or kind=='sand') and not T.Bridge(w,x,y) then
   -- Height is linear on each of the two actual triangles. The endpoints of
   -- every clipped interval therefore suffice, even for a diagonal sand bar.
   if kind=='water' or T.Sample(w,ax+dx*lo,ay+dy*lo)<T.riverLevel-1e-8
     or T.Sample(w,ax+dx*hi,ay+dy*hi)<T.riverLevel-1e-8 then return false end
  end
  if crossX<=hi+1e-10 then crossX=crossX+stepX end
  if crossY<=hi+1e-10 then crossY=crossY+stepY end
  if crossD<=hi+1e-10 then crossD=crossD+stepD end
  lo=hi
 end
 return true
end

-- Traverse only the horizontal cells clipped by the ray and the KaM height slab.
function T.Pick(w,ox,oy,oz,dx,dy,dz,cell)
 if dy>=-1e-6 then return nil end
 local first=math.max(0,(255*T.metresPerHeight+.01-oy)/dy)
 local last=(-.2-oy)/dy
 local gx,gz=ox/cell+.5,oz/cell+.5
 local vx,vz=dx/cell,dz/cell
 local function clip(origin,speed,limit)
  if math.abs(speed)<1e-10 then return origin>=1 and origin<=limit+1 end
  local a,b=(1-origin)/speed,(limit+1-origin)/speed
  first=math.max(first,math.min(a,b));last=math.min(last,math.max(a,b))
  return first<=last
 end
 if not clip(gx,vx,w.width) or not clip(gz,vz,w.height)then return nil end
 local function boundary(origin,speed,index)
  if math.abs(speed)<1e-10 then return math.huge end
  return ((speed>0 and index+1 or index)-origin)/speed
 end
 local function intercept(a,b,fa,fb)
  if fa>=-1e-7 and fb<=1e-7 then
   if math.abs(fa-fb)<1e-9 then return a end
   return a+math.max(0,math.min(1,fa/(fa-fb)))*(b-a)
  end
 end
 local visits=0
 while first<last-1e-8 do
  local inside=math.min(first+1e-7,(first+last)*.5)
  local x,y=math.floor(gx+vx*inside),math.floor(gz+vz*inside)
  if x<1 or x>w.width or y<1 or y>w.height then break end
  local finish=math.min(last,boundary(gx,vx,x),boundary(gz,vz,y))
  if finish<=first then break end
  visits=visits+1
  local bridge=T.Bridge(w,x,y)
  local flat=bridge and bridge.elevation
  local hit
  if flat then hit=intercept(first,finish,oy+dy*first-flat,oy+dy*finish-flat)
  else
   local nw,ne,sw,se=T.Height(w,x,y),T.Height(w,x+1,y),T.Height(w,x,y+1),T.Height(w,x+1,y+1)
   local function delta(t)
    local u,v=gx+vx*t-x,gz+vz*t-y
    local h
    if u+v<=1 then h=nw*(1-u-v)+ne*u+sw*v
    else h=ne*(1-v)+sw*(1-u)+se*(u+v-1)end
    return oy+dy*t-h*T.metresPerHeight
   end
   local split=finish
   if math.abs(vx+vz)>1e-10 then split=math.min(finish,math.max(first,(1+x+y-gx-gz)/(vx+vz)))end
   local middle=delta(split)
   hit=intercept(first,split,delta(first),middle) or intercept(split,finish,middle,delta(finish))
   local kind=w.terrain[key(x,y)]
   if kind=='water'or kind=='sand'then
    local water=(T.riverLevel-oy)/dy
    if water>=first and water<=finish and (not hit or water<hit)and delta(water)>=-1e-7 then hit=water end
   end
  end
  if hit then return hit,visits end
  first=finish
 end
 return nil,visits
end
function T.Pass(w,x,y,limit)
 w=real(w);if not w.heightMap then return true end
 limit=limit or 25
 local a,b,c,d=T.Height(w,x,y),T.Height(w,x+1,y),T.Height(w,x,y+1),T.Height(w,x+1,y+1)
 return math.abs(a-b)<limit and math.abs(c-d)<limit and math.abs(c-a)<limit and math.abs(d-b)<limit*2 and math.abs(a-d)<limit and math.abs(c-b)<limit*2
end
function T.CanBuild(w,b,cells)
 local mine=b.type=='htIronMine'or b.type=='htGoldMine'
 for _,p in ipairs(cells)do if not T.Pass(w,p.x,p.y,mine and 25 or 18)then return false,'地势过陡，无法建造'end end
 return true
end
local offsets={{0,-1},{1,-1},{-1,0},{0,0},{1,0},{2,0},{-1,1},{0,1},{1,1},{2,1},{0,2},{1,2}}
local function locked(w,x,y,owner)
 local N=require('sim.Navigation')
 for _,b in pairs(w.buildings)do if b.id~=owner and b.state~='destroyed'and(b.state=='complete'or b.construction and b.construction.phase~='prepare')then
  for _,p in ipairs(N.Footprint(b))do if x>=p.x and x<=p.x+1 and y>=p.y and y<=p.y+1 then return true end end
 end end
 return false
end
-- Levelling one vertex also edits up to four neighbouring road and farm tiles.
-- Keep already legal built and planned tiles within the same strict KaM limits.
-- In particular, two neighbours can otherwise turn a reachable planned field
-- into a slope its assigned builder cannot enter.
local roadEdges={{1,2,25},{3,4,25},{3,1,25},{4,2,50},{1,4,25},{3,2,50}}
local function siteSafeHeight(w,x,y,value)
 local lower,upper=0,255
 for cy=y-1,y do for cx=x-1,x do
  local tile=key(cx,cy)
  local road=w.roads and w.roads[tile]
  local field=w.fields and w.fields[tile]
  local planned=type(road)=='table'and(road.state=='complete'or road.state=='planned'or road.state=='building')
   or type(field)=='table'and(field.state=='complete'or field.state=='planned'or field.state=='building')
  if (road==true or planned) and T.Pass(w,cx,cy,25)then
   local heights={T.Height(w,cx,cy),T.Height(w,cx+1,cy),T.Height(w,cx,cy+1),T.Height(w,cx+1,cy+1)}
   -- A finished or funded bank road must retain its dry subgrade while
   -- an adjacent road/field or building foundation is levelled.
   if w.mapStyle=='river-valley-relief-v1' and road and w.terrain[tile]=='sand'
     and (type(road)~='table' or road.roadType~='bridge') then lower=math.max(lower,6)end
   local corner=(x==cx and 1 or 2)+(y==cy and 0 or 2)
   for _,edge in ipairs(roadEdges)do
    local other=edge[1]==corner and edge[2]or edge[2]==corner and edge[1]
    if other then
     -- Heights written by levelling are integers; preserve strict inequalities
     -- even for a legacy fractional neighbour. The old value is always legal.
     lower=math.max(lower,math.floor(heights[other]-edge[3])+1)
     upper=math.min(upper,math.ceil(heights[other]+edge[3])-1)
    end
   end
  end
 end end
 if lower>upper then return T.Height(w,x,y)end
 return math.max(lower,math.min(upper,value))
end
local function changed(w,kind,x,y,b)
 w.heightRevision=(w.heightRevision or 0)+1
 require('sim.Navigation').Invalidate(w)
 w.events[#w.events+1]={tick=w.tick,kind=kind,x=x,y=y,destId=b,heightRevision=w.heightRevision}
end
function T.Flatten(w,x,y,owner)
 w=real(w);if not w.heightMap then return false end
 local total,n=0,0
 for _,o in ipairs(offsets)do local xx,yy=x+o[1],y+o[2]
  if xx>=1 and yy>=1 and xx<=w.width+1 and yy<=w.height+1 then total=total+T.Height(w,xx,yy);n=n+1 end
 end
 local average=round(total/math.max(1,n));local moved=false
 for _,o in ipairs({{0,0},{1,0},{0,1},{1,1}})do local xx,yy=x+o[1],y+o[2]
  if not locked(w,xx,yy,owner)then
   local old=T.Height(w,xx,yy);local value=siteSafeHeight(w,xx,yy,math.max(0,math.min(255,round((old+average)*.5))))
   if value~=old then w.heightMap[key(xx,yy)]=value;moved=true end
  end
 end
 if moved then changed(w,'terrainLevelled',x,y,owner)end
 return moved
end
function T.Foundation(w,b)
 w=real(w);if not w.heightMap then b.foundationHeight=0;return end
 local vertices={};local total,n=0,0
 for _,p in ipairs(require('sim.Navigation').Footprint(b))do
  for _,o in ipairs({{0,0},{1,0},{0,1},{1,1}})do local x,y=p.x+o[1],p.y+o[2];local k=key(x,y)
   if not vertices[k]then vertices[k]={x=x,y=y};total=total+T.Height(w,x,y);n=n+1 end
  end
 end
 local average=round(total/math.max(1,n));local moved=false
 local ordered={};for _,p in pairs(vertices)do ordered[#ordered+1]=p end
 table.sort(ordered,function(a,c)if a.y~=c.y then return a.y<c.y end;return a.x<c.x end)
 for _,p in ipairs(ordered)do if not locked(w,p.x,p.y,b.id)then
  local value=siteSafeHeight(w,p.x,p.y,average)
  if T.Height(w,p.x,p.y)~=value then w.heightMap[key(p.x,p.y)]=value;moved=true end
 end end
 b.foundationHeight=average
 if moved then changed(w,'foundationLevelled',b.x,b.y,b.id)end
end
-- Older construction could lower a completed shore road into eight cm of
-- water. Repair its existing sand foundation in the restored copy only.
function T.RestoreBankRoads(w)
 if w.mapStyle~='river-valley-relief-v1' or not w.heightMap then return end
 local affected,vertices={},{}
 for k,r in pairs(w.roads or{})do
  if type(r)=='table' and r.state=='complete' and r.roadType~='bridge' and w.terrain[k]=='sand'
    and not T.DryFeet(w,r.x,r.y)then
   affected[#affected+1]=k
   for y=r.y,r.y+1 do for x=r.x,r.x+1 do vertices[key(x,y)]={x=x,y=y} end end
  end
 end
 if #affected==0 then return end
 table.sort(affected)
 local count,maxRaise=0,0
 for k,p in pairs(vertices)do
  local old=T.Height(w,p.x,p.y)
  if old<6 then w.heightMap[k]=6;count=count+1;maxRaise=math.max(maxRaise,6-old)end
 end
 if count>0 then
  w.heightRevision=(w.heightRevision or 0)+1
  require('sim.Navigation').Invalidate(w)
 end
 return affected,count,maxRaise*T.metresPerHeight
end
function T.Check(w,check)
 if w.heightMap==nil then return end
 check(type(w.heightMap)=='table','地形高度表无效')
 if type(w.heightMap)~='table'then return end
 for k,h in pairs(w.heightMap)do
  local x,y=tostring(k):match('^(%d+),(%d+)$');x,y=tonumber(x),tonumber(y)
  check(x and y and x>=1 and y>=1 and x<=w.width+1 and y<=w.height+1 and type(h)=='number'and h==h and h>=0 and h<=255,'地形顶点高度无效')
 end
end
return T
