-- Shortest four-direction paths within the measured rooms of a building.
-- Immutable walk masks stay outside player saves. Coordinates here are metres.
local N={}
local Library=require('scheme1.Library')
local compiled=setmetatable({},{__mode='k'})
local EPS=1e-6
local function length(a,b)return math.abs(a[1]-b[1])+math.abs(a[2]-b[2])+math.abs(a[3]-b[3])end
local function key(layer,row,col)return layer..':'..row..':'..col end
local function push(heap,item)
 local i=#heap+1
 while i>1 do
  local p=i//2;local v=heap[p]
  if v.f<item.f or v.f==item.f and v.h<=item.h then break end
  heap[i]=v;i=p
 end
 heap[i]=item
end
local function pop(heap)
 local result,last=heap[1],table.remove(heap)
 if #heap==0 then return result end
 local i=1
 while i*2<=#heap do
  local child=i*2
  if child<#heap then local a,b=heap[child],heap[child+1];if b.f<a.f or b.f==a.f and b.h<a.h then child=child+1 end end
  local v=heap[child]
  if last.f<v.f or last.f==v.f and last.h<=v.h then break end
  heap[i]=v;i=child
 end
 heap[i]=last;return result
end
local function build(plan)
 if compiled[plan]then return compiled[plan]end
 local g={nodes={},cells={},special={},plan=plan,routes={}}
 for li,layer in ipairs(plan.layers)do
  local heights={}
  for _,at in ipairs(layer.heights or{})do heights[at[1]..':'..at[2]]=at[3]end
  for row,line in ipairs(layer.rows)do for col=1,#line do if line:sub(col,col)=='.'then
   local id=#g.nodes+1
   local at={plan.x0+(col-1)*plan.step,heights[row..':'..col]or layer.y,plan.z0+(row-1)*plan.step}
   g.nodes[id]={id=id,layer=li,row=row,col=col,at=at};g.cells[key(li,row,col)]=id
  end end end
 end
 for _,link in ipairs(plan.links or{})do
  local from=g.cells[key(table.unpack(link.from))];local to=g.cells[key(table.unpack(link.to))]
  assert(from and to,'stairs must join two walkable floor cells')
  local points=link.points
  assert(points and #points>=2,'stairs need their actual tread positions')
  assert(length(points[1],g.nodes[from].at)<.06 and length(points[#points],g.nodes[to].at)<.06,'stair endpoints differ from the floor grid')
  local cost=0
  for i=2,#points do
   local a,b=points[i-1],points[i]
   assert(math.abs(a[1]-b[1])<EPS or math.abs(a[3]-b[3])<EPS,'stair X/Z segments must be cardinal')
   cost=cost+length(a,b)
  end
  g.special[from]=g.special[from]or{};g.special[to]=g.special[to]or{}
  g.special[from][#g.special[from]+1]={to=to,cost=cost,points=points}
  local reverse={};for i=#points,1,-1 do reverse[#reverse+1]=points[i]end
  g.special[to][#g.special[to]+1]={to=from,cost=cost,points=reverse}
 end
 compiled[plan]=g;return g
end
local function cell(g,layer,point)
 local p=g.plan
 local col=math.floor((point[1]-p.x0)/p.step+.5)+1
 local row=math.floor((point[3]-p.z0)/p.step+.5)+1
 local id=g.cells[key(layer,row,col)]
 return id and g.nodes[id]
end
local function segment(g,layer,a,b)
 if math.abs(a[1]-b[1])>EPS and math.abs(a[3]-b[3])>EPS then return false end
 local samples=math.max(1,math.ceil(length(a,b)/(g.plan.step*.24)))
 local previous
 for i=0,samples do
  local t=i/samples
  local point={a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t,a[3]+(b[3]-a[3])*t}
  local at=cell(g,layer,point)
  if not at or math.abs(at.at[2]-point[2])>.07 then return false end
  if previous and math.abs(previous-at.at[2])>.25 then return false end
  previous=at.at[2]
 end
 return true
end
local function elbow(g,layer,a,b)
 local corners={{a[1],a[2],b[3]},{b[1],a[2],a[3]}}
 for _,mid in ipairs(corners)do
  local floor=cell(g,layer,mid);if floor then mid[2]=floor.at[2]end
  if segment(g,layer,a,mid)and segment(g,layer,mid,b)then
   local result={};if length(a,mid)>EPS then result[#result+1]=mid end
   if length(mid,b)>EPS then result[#result+1]=b end
   return result
  end
 end
end
local function candidates(g,point)
 local result={};local p=g.plan
 local col=math.floor((point[1]-p.x0)/p.step+.5)+1
 local row=math.floor((point[3]-p.z0)/p.step+.5)+1
 local radius=math.max(1,math.ceil(.44/p.step))
 for li in ipairs(p.layers)do for rr=row-radius,row+radius do for cc=col-radius,col+radius do
  local id=g.cells[key(li,rr,cc)]
  if id then
   local node=g.nodes[id]
   if math.abs(node.at[2]-point[2])<.28 and length(node.at,point)<.65 then
    local route=elbow(g,li,point,node.at)
    if route then result[#result+1]={node=node,route=route,cost=length(node.at,point)}end
   end
  end
 end end end
 table.sort(result,function(a,b)return a.cost<b.cost or a.cost==b.cost and a.node.id<b.node.id end)
 return result
end
local function append(out,point)
 if not out[#out]or length(out[#out],point)>EPS then out[#out+1]={point[1],point[2],point[3]}end
end
-- A change of task can interrupt a real walk between two landings. Only the
-- actual authored stair segment is accessible from that position.
local function stairStarts(g,point)
 local starts={}
 for _,link in ipairs(g.plan.links or{})do
  local points=link.points
  for i=2,#points do
   local a,b=points[i-1],points[i]
   local dx,dy,dz=b[1]-a[1],b[2]-a[2],b[3]-a[3]
   local squared=dx*dx+dy*dy+dz*dz
   if squared>EPS*EPS then
    local t=((point[1]-a[1])*dx+(point[2]-a[2])*dy+(point[3]-a[3])*dz)/squared
    if t>=-EPS and t<=1+EPS and length(point,{a[1]+t*dx,a[2]+t*dy,a[3]+t*dz})<EPS then
     local function landing(endpoint,first,last,step)
      local route={point}
      for j=first,last,step do append(route,points[j])end
      local node=g.nodes[g.cells[key(table.unpack(endpoint))]]
      starts[#starts+1]={node=node,route=route,cost=N.Length(route)}
     end
     landing(link.from,i-1,1,-1)
     landing(link.to,i,#points,1)
     break
    end
   end
  end
 end
 return starts
end
local function compact(points)
 local result={}
 for _,p in ipairs(points)do
  local a,b=result[#result-1],result[#result]
  if a and b then
   local dx,dy,dz=b[1]-a[1],b[2]-a[2],b[3]-a[3]
   local ex,ey,ez=p[1]-b[1],p[2]-b[2],p[3]-b[3]
   local parallel=math.abs(dx*ey-dy*ex)<EPS and math.abs(dx*ez-dz*ex)<EPS and math.abs(dy*ez-dz*ey)<EPS
   if parallel and dx*ex+dy*ey+dz*ez>=0 then result[#result]=nil end
  end
  append(result,p)
 end
 return result
end
-- Equal-length grid paths can alternate every cell. Replace only corridors
-- already proved clear by the same floor/height mask with longer straight
-- runs and one rectilinear corner. Stair treads remain authored geometry.
local function straighten(g,points)
 local total=N.Length(points)
 while true do
  local best,bestLength,bestCount
  for i=1,#points-2 do
   local oldLength=0
   for j=i+1,#points do
    oldLength=oldLength+length(points[j-1],points[j])
    if j>=i+2 and math.abs(points[i][2]-points[j][2])<.005 then
     local flat=true
     for k=i+1,j-1 do if math.abs(points[k][2]-points[i][2])>.07 then flat=false;break end end
     if flat and length(points[i],points[j])<=oldLength+EPS then
      for li in ipairs(g.plan.layers)do
       local a,b=points[i],points[j]
       for _,mid in ipairs({{a[1],a[2],b[3]},{b[1],a[2],a[3]}})do
        local floor=cell(g,li,mid);if floor then mid[2]=floor.at[2]end
        if segment(g,li,a,mid)and segment(g,li,mid,b)then
         local candidate={}
         for k=1,i do append(candidate,points[k])end
         append(candidate,mid);append(candidate,b)
         for k=j+1,#points do append(candidate,points[k])end
         candidate=compact(candidate)
         local value=N.Length(candidate)
         if value<=total+EPS and(value<total-EPS or #candidate<#points)
          and(not best or value<bestLength-EPS or math.abs(value-bestLength)<=EPS and #candidate<bestCount)then
          best,bestLength,bestCount=candidate,value,#candidate
         end
        end
       end
      end
     end
    end
   end
  end
  if not best then return points end
  points,total=best,bestLength
 end
end
function N.Route(plan,source,target)
 local g=build(plan)
 local stamp=string.format('%.4f,%.4f,%.4f>%.4f,%.4f,%.4f',table.unpack({source[1],source[2],source[3],target[1],target[2],target[3]}))
 if g.routes[stamp]then local out={};for _,p in ipairs(g.routes[stamp])do append(out,p)end;return out end
 local starts,goals=candidates(g,source),candidates(g,target)
 if #starts==0 then starts=stairStarts(g,source)end
 if #starts==0 or #goals==0 then return nil,'station is outside its clear floor'end
 -- The two rectilinear elbows already have the shortest possible length.
 for _,s in ipairs(starts)do for _,t in ipairs(goals)do if s.node.layer==t.node.layer then
  local direct=elbow(g,s.node.layer,source,target)
  if direct then local out={source};for _,p in ipairs(direct)do append(out,p)end;g.routes[stamp]=compact(out);return N.Route(plan,source,target)end
 end end end
 local destinations={}
 for _,t in ipairs(goals)do
  local route=elbow(g,t.node.layer,t.node.at,target)
  if route then destinations[t.node.id]={cost=t.cost,route=route}end
 end
 local heap,cost,previous,initial={},{},{},{}
 for _,s in ipairs(starts)do
  local id=s.node.id
  if not cost[id]or s.cost<cost[id]then
   cost[id]=s.cost;initial[id]=s.route
   local h=length(s.node.at,target);push(heap,{id=id,g=s.cost,h=h,f=s.cost+h})
  end
 end
 local best,bestCost
 while #heap>0 do
  local item=pop(heap);local id=item.id
  if bestCost and item.f>=bestCost-EPS then break end
  if item.g<=cost[id]+EPS then
   local node=g.nodes[id];local finish=destinations[id]
   if finish and(not bestCost or item.g+finish.cost<bestCost)then best,bestCost=id,item.g+finish.cost end
   local edges={}
   for _,d in ipairs({{0,1},{1,0},{0,-1},{-1,0}})do
    local other=g.cells[key(node.layer,node.row+d[1],node.col+d[2])]
    if other and math.abs(g.nodes[other].at[2]-node.at[2])<=.25 then edges[#edges+1]={to=other,cost=length(node.at,g.nodes[other].at)}end
   end
   for _,e in ipairs(g.special[id]or{})do edges[#edges+1]=e end
   for _,edge in ipairs(edges)do
    local value=item.g+edge.cost
    if not cost[edge.to]or value<cost[edge.to]-EPS then
     cost[edge.to]=value;previous[edge.to]={from=id,edge=edge};initial[edge.to]=nil
     local h=length(g.nodes[edge.to].at,target);push(heap,{id=edge.to,g=value,h=h,f=value+h})
    end
   end
  end
 end
 if not best then return nil,'rooms are not connected'end
 local backward={};local at=best
 while previous[at]do backward[#backward+1]=previous[at];at=previous[at].from end
 local out={source};for _,p in ipairs(initial[at]or{})do append(out,p)end
 for i=#backward,1,-1 do
  local link=backward[i]
  if link.edge.points then for _,p in ipairs(link.edge.points)do append(out,p)end
  else append(out,g.nodes[link.edge.to].at)end
 end
 for _,p in ipairs(destinations[best].route)do append(out,p)end
 out=straighten(g,compact(out));g.routes[stamp]=out
 return N.Route(plan,source,target)
end
function N.Find(kind,source,target)
 local plans=Library.navigation
 local plan=assert(plans[kind],'missing room navigation '..tostring(kind))
 local scale=Library.PixelsPerMetre()
 local route,why=N.Route(plan,{source[1]/scale,source[3]or 0,source[2]/scale},{target[1]/scale,target[3]or 0,target[2]/scale})
 if not route then return nil,why end
 local out={}
 for i=2,#route do local p=route[i];out[#out+1]={p[1]*scale,p[3]*scale,p[2]}end
 if #out==0 then out[1]={target[1],target[2],target[3]}end
 return out
end
-- One-time room-layout migration for presentation saves. Preserve ownership
-- and queue progress; choose the closest real floor cell that reaches the goal.
function N.Nearest(plan,point,target)
 local g=build(plan);local rows={}
 for _,node in ipairs(g.nodes)do
  local d=length(point,node.at)
  if math.abs(point[2]-node.at[2])<.3 and d<3 then rows[#rows+1]={at=node.at,d=d}end
 end
 table.sort(rows,function(a,b)return a.d<b.d end)
 for _,row in ipairs(rows)do
  if not target or N.Route(plan,row.at,target)then return {table.unpack(row.at)}end
 end
end
N.Length=function(route)local n=0;for i=2,#route do n=n+length(route[i-1],route[i])end;return n end
return N
