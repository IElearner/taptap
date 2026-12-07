-- Union contours contain only outer edges, never internal terrain-grid seams.
local C={}
local dirs={{0,-1,0},{1,0,1},{0,1,2},{-1,0,3}}
local function key(x,y)return x..','..y end
local function vertex(x,y)return x..':'..y end
function C.Build(cells,raw)
 local edges,starts={},{}
 local function add(x0,y0,x1,y1,dir)
  local e={x0=x0,y0=y0,x1=x1,y1=y1,dir=dir};edges[#edges+1]=e
  local k=vertex(x0,y0);starts[k]=starts[k]or{};starts[k][#starts[k]+1]=e
 end
 for _,p in pairs(cells)do
  local x,y=p.x,p.y
  if not cells[key(x,y-1)]then add(x-.5,y-.5,x+.5,y-.5,0)end
  if not cells[key(x+1,y)]then add(x+.5,y-.5,x+.5,y+.5,1)end
  if not cells[key(x,y+1)]then add(x+.5,y+.5,x-.5,y+.5,2)end
  if not cells[key(x-1,y)]then add(x-.5,y+.5,x-.5,y-.5,3)end
 end
 local loops={}
 for _,first in ipairs(edges)do if not first.used then
  local points={};local e=first
  repeat
   e.used=true;points[#points+1]={x=e.x0,y=e.y0}
   local nextEdge,score
   for _,candidate in ipairs(starts[vertex(e.x1,e.y1)]or{})do if not candidate.used then
    local turn=(candidate.dir-e.dir)%4;local priority=({[1]=0,[0]=1,[3]=2,[2]=3})[turn]
    if not score or priority<score then score=priority;nextEdge=candidate end
   end end
   e=nextEdge
  until not e
  local area=0;for i,p in ipairs(points)do local q=points[i%#points+1];area=area+p.x*q.y-q.x*p.y end
  if raw then loops[#loops+1]={points=points,hole=area<0,area=area/2} else
  local smooth={}
  for i,p in ipairs(points)do local a=points[(i-2)%#points+1];local b=points[i%#points+1]
   local dx,dy=p.x-a.x,p.y-a.y;local ex,ey=b.x-p.x,b.y-p.y
   if dx*ey-dy*ex~=0 then
    local d=math.sqrt(dx*dx+dy*dy);local f=math.sqrt(ex*ex+ey*ey);local cut=.22
    smooth[#smooth+1]={x=p.x-dx/d*cut,y=p.y-dy/d*cut};smooth[#smooth+1]={x=p.x+ex/f*cut,y=p.y+ey/f*cut}
   else smooth[#smooth+1]=p end
  end
  loops[#loops+1]={points=smooth,hole=area<0,area=area/2}
  end
 end end
 return loops
end
return C
