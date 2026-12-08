-- Authorized display-only pig navigation. Call after original PenAnimals.Update.
-- No writes to b, beasts, pen, age, trough/feed, authority actors or cargo.
local M={};local A=require('scheme1.Assets')
local D=require('Tools.swine_navigation_data');local nodes=D.nodes;local positions={};local ids={}
local tau=math.pi*2
local function delta(a,b)return(b-a+math.pi)%tau-math.pi end
local function pose(k)
 local p=positions[k];if p then return p end
 local v=k-1;local yaw=v%D.ny;v=math.floor(v/D.ny);local x=v%D.nx;local z=math.floor(v/D.nx)
 p={x=D.x0+x*D.step,z=D.z0+z*D.step,yaw=yaw*tau/D.ny};positions[k]=p;return p
end
for k in pairs(nodes)do ids[#ids+1]=k;pose(k)end;table.sort(ids)
-- Seed removal has one dead-end configuration leaf in the generated graph.
-- Reserve only after other pigs drain into the large component, and initialize
-- newly visible nonowners there while the station is held.
local mainWithoutSeed={};local visited={[D.seed]=true};local largest={}
for _,k in ipairs(ids)do if not visited[k]then
 local q={k};visited[k]=true
 for _,at in ipairs(q)do for _,n in ipairs(nodes[at])do if not visited[n]then visited[n]=true;q[#q+1]=n end end end
 if #q>#largest then largest=q end
end end
for _,k in ipairs(largest)do mainWithoutSeed[k]=true end

local function distance(a,b)local x,z=a.x-b.x,a.z-b.z;return math.sqrt(x*x+z*z)end
local function nearest(x,z,yaw,occupied,allowed)
 local best,cost
 for _,k in ipairs(ids)do
  local p=pose(k);local blocked=false
  for _,old in ipairs(occupied or {})do if distance(p,old)<.5 then blocked=true;break end end
  if not blocked and(not allowed or allowed[k])then
   local c=(p.x-x)^2+(p.z-z)^2+.025*delta(yaw,p.yaw)^2
   if not cost or c<cost then cost,best=c,k end
  end
 end
 assert(best,'No legal source-derived swine pose');return best
end
local function heappush(h,k,f)
 local i=#h+1;while i>1 do local p=math.floor(i/2);if h[p].f<=f then break end;h[i]=h[p];i=p end;h[i]={k=k,f=f}
end
local function heappop(h)
 local result=h[1];local v=h[#h];h[#h]=nil
 if #h>0 then local i=1;while i*2<=#h do local j=i*2;if j<#h and h[j+1].f<h[j].f then j=j+1 end;if h[j].f>=v.f then break end;h[i]=h[j];i=j end;h[i]=v end
 return result.k
end
local function edgeCost(a,b)return distance(a,b)+.4*math.abs(delta(a.yaw,b.yaw))end
local function route(start,goal,blockSeed)
 if start==goal then return{start}end
 local open,came,g,closed={}, {}, {[start]=0},{};local target=pose(goal)
 local function h(k)return distance(pose(k),target)+.4*math.abs(delta(pose(k).yaw,target.yaw))end
 heappush(open,start,h(start))
 while #open>0 do
  local k=heappop(open)
  if not closed[k]then
   if k==goal then local reverse={k};while came[k]do k=came[k];reverse[#reverse+1]=k end;local path={};for i=#reverse,1,-1 do path[#path+1]=reverse[i]end;return path end
   closed[k]=true
   for _,n in ipairs(nodes[k])do
    local score=g[k]+edgeCost(pose(k),pose(n))
    if(not blockSeed or n~=D.seed)and(not g[n]or score<g[n])then g[n]=score;came[n]=k;heappush(open,n,score+h(n))end
   end
  end
 end
 error('Generated main swine component disconnected')
end
-- Test/review APIs expose no native mutable state.
M.Route=route;M.Pose=pose;M.Nearest=nearest;M.Data=D;M.MainWithoutSeed=mainWithoutSeed
local roamGoals={}
local function goal(i,p,control)
 if control and control.feed then return D.seed,'feed' end
 if not control and p and(p.mode=='eat'or p.mode=='approach')then return D.seed,'feed' end
 -- Original top two strips are inside the L divider and unreachable for an
 -- adult body. Map their alternating roam endpoints into the same south court.
 -- This is an explicit authorized visual remap, not a simulation correction.
 local east=p and p.east;local x=east and .10 or -1.55;local z=.15+.17*(i-1)
 local key='roam:'..tostring(east)..':'..i
 if not roamGoals[key]then roamGoals[key]=nearest(x,z,east and math.pi/2 or -math.pi/2,nil,mainWithoutSeed)end
 return roamGoals[key],key
end
local function plan(s)
 s.path=route(s.at,s.goal,s.blockSeed);s.cursor=2;s.replan=false
end
local function advance(s,dt)
 local moved=0;local turns=0
 for _=1,1000 do
  if not s.next then
   if s.replan then plan(s)end
   s.next=s.path and s.path[s.cursor]
   if not s.next then break end
  end
  local p=pose(s.next);local d=distance(s,p);local dh=delta(s.yaw,p.yaw)
  local duration=d>.0000001 and d/.75 or math.abs(dh)/(math.pi*2/3)
  if duration<=dt+.00000001 then
   moved=moved+d;turns=turns+math.abs(dh);s.x,s.z,s.yaw=p.x,p.z,p.yaw;s.at=s.next;s.next=nil;s.cursor=s.cursor+1;dt=math.max(0,dt-duration)
  else
   if dt>0 then local t=dt/duration;s.x=s.x+(p.x-s.x)*t;s.z=s.z+(p.z-s.z)*t;s.yaw=s.yaw+dh*t;moved=moved+d*t;turns=turns+math.abs(dh)*t end
   break
  end
  if dt<=.000000001 then break end
 end
 s.phase=(s.phase or 0)+moved*10;s.moved=moved;s.turned=turns
 s.ready=s.at==D.seed and s.goal==D.seed and not s.next
end
function M.Apply(view,b,time,far,controls)
 if not b or b.type~='htSwine'then return end
 local all=view.safeSwineNavigation
 if not all then all={lastTime=time,animals={},initialMappings={}};view.safeSwineNavigation=all end
 -- Clock is source visual seconds. Repeated/paused frames have dt0. On a long
 -- hidden-view gap only the next .1s is shown; never teleport through a route.
 local dt=math.max(0,math.min(.1,time-all.lastTime));all.lastTime=time
 local occupied={}
 for i=1,5 do
  local pig=b.beasts and b.beasts[i]
  local alive=pig and not pig.removed and not pig.empty and pig.alive~=false
  if alive then
   local p=pig.pen;local anchor=view.definition.anchors.animals[i];local s=all.animals[i]
   if not s or s.beast~=pig then
    local original={x=p and p.x or anchor[1],z=p and p.z or anchor[3],yaw=math.rad(p and p.yaw or(i%2==0 and 90 or -90))}
    local k=nearest(original.x,original.z,original.yaw,occupied,controls and controls[i]and controls[i].blockSeed and mainWithoutSeed or nil);local at=pose(k)
    s={at=k,x=at.x,z=at.z,yaw=at.yaw,phase=0,beast=pig};all.animals[i]=s
    all.initialMappings[i]={pig=i,original=original,mapped={x=at.x,z=at.z,yaw=at.yaw},reason='Initialize in adult-safe main configuration component; no interpolation through isolated L interior'}
   end
   occupied[#occupied+1]=s
   local control=controls and controls[i]
   local blocked=control and control.blockSeed or false;if blocked~=s.blockSeed then s.blockSeed=blocked;s.replan=true end
   local target,key=goal(i,p,control)
   if key~=s.goalKey then s.goalKey=key;s.goal=target;s.replan=true end
   if s.contactHold or control and control.hold then s.moved=0;s.turned=0;s.ready=s.at==D.seed and s.goal==D.seed and not s.next else advance(s,dt)end
   local stride=s.moved>.000000001 and math.sin(s.phase)or 0
   local size=.93+math.min(3,pig.age or 0)*.085
   local pos=Vector3(s.x,anchor[2]+.014*math.abs(stride),s.z);local rot=Quaternion(0,math.deg(s.yaw),0);local scale=Vector3(size,size,size)
   local animal=view.animals and view.animals[i];local low=view.distantAnimals and view.distantAnimals[i]
   if animal then
    A.SetTransform(animal.root,pos,rot,scale)
    if animal.head then A.SetTransform(animal.head,nil,Quaternion(stride*4,0,0))end
    local legs=animal.penLegs
    if not legs then legs={};for j,name in ipairs({'LegFrontL','LegFrontR','LegHindL','LegHindR'})do legs[j]=animal.root:GetChild(name,true)end;animal.penLegs=legs end
    for j,leg in pairs(legs)do A.SetTransform(leg,nil,Quaternion(stride*((j==1 or j==4)and 1 or -1)*24,0,0))end
   end
   if low then A.SetTransform(low,pos,rot,scale)end
  else all.animals[i]=nil end
 end
 return all
end
function M.State(view,i)return view.safeSwineNavigation and view.safeSwineNavigation.animals[i]end
return M
