-- Sample the path actually traversed in one simulation tick, including landings
-- and height. Turning corners must never be replaced with an invented elbow.
local M={}
local EPS=1e-8
local function copy(p)return{p[1],p[2],p[3]}end
function M.New(tick,space)return{tick=tick,space=space or'local',parts={},elapsed=0}end
function M.Add(trace,from,to,duration)
 if duration<=EPS then return end
 trace.elapsed=trace.elapsed+duration
 trace.parts[#trace.parts+1]={from=copy(from),to=copy(to),untilTime=trace.elapsed}
end
local function segment(a,b,t,yaw)
 local dx,dy,dz=b[1]-a[1],b[2]-a[2],b[3]-a[3]
 yaw=yaw or(dx*dx+dz*dz>EPS and math.deg(math.atan(dx,dz))or nil)
 return {a[1]+dx*t,a[2]+dy*t,a[3]+dz*t},yaw,math.abs(dy)>.00001 and(dy>0 and'up'or'down')or nil
end
function M.Sample(trace,alpha,previous,cx,cz)
 local list=trace and trace.parts
 if not list or #list==0 then return end
 local clock=math.max(0.0,math.min(1.0,alpha or 1.0))
 local before=0
 local elapsed=list[#list].untilTime
 -- A doorway tick may finish the outside walk and start an inside segment.
 -- Grid lanes likewise begin away from the centre used by the door. Give
 -- the approach to the trace's first point its own share of that same tick.
 if previous and (trace.space~='local' or cx) and elapsed>EPS then
  local first=list[1]
  local a,b=first.from,first.to
  local x,z=previous.x-(cx or 0),previous.z-(cz or 0)
  local y=trace.grid and a[2] or previous.height or 0
  local dx,dy,dz=a[1]-x,a[2]-y,a[3]-z
  local gapSquared=dx*dx+dy*dy+dz*dz
  if gapSquared>EPS and gapSquared<9 then
   local length=math.sqrt((b[1]-a[1])^2+(b[2]-a[2])^2+(b[3]-a[3])^2)
   if length>EPS then
    local approach=math.sqrt(gapSquared)*first.untilTime/length
    clock=clock*(elapsed+approach)/elapsed
    if clock<approach then return segment({x,y,z},a,clock/approach)end
    clock=clock-approach
   end
  end
 end
 for i,part in ipairs(list)do
  if clock<=part.untilTime+EPS or i==#list then
   local a,b=part.from,part.to;local span=part.untilTime-before
   local t=span>EPS and math.max(0,math.min(1,(clock-before)/span))or 1
   return segment(a,b,t,part.yaw)
  end
  before=part.untilTime
 end
end
function M.FromGrid(path,cell,reuse)
 if not path or not path.parts then return end
 local trace=reuse or M.New(path.tick,'world')
 trace.tick=path.tick;trace.space='world';trace.grid=true;trace.elapsed=0
 local parts=trace.parts;local previous,count=0,0
 for _,p in ipairs(path.parts)do
  local duration=p.untilTime-previous
  if duration>EPS then
   count=count+1;local part=parts[count]
   if not part then part={from={},to={}};parts[count]=part end
   local a,b=part.from,part.to
   a[1],a[2],a[3]=p.x0*cell,0,p.y0*cell
   b[1],b[2],b[3]=p.x1*cell,0,p.y1*cell
   trace.elapsed=trace.elapsed+duration;part.untilTime=trace.elapsed
  end
  parts[count].yaw=p.yaw;previous=p.untilTime
 end
 for i=#parts,count+1,-1 do parts[i]=nil end
 return trace
end
return M
