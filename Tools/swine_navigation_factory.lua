-- STAGING candidate: no file I/O. Call factory(originalNavigation, cooperativeData).
return function(Base,Data)
local A=require('scheme1.Assets')
local M={Data=Base.Data,Pose=Base.Pose,Route=Base.Route,Nearest=Base.Nearest,MainWithoutSeed=Base.MainWithoutSeed,CooperativeData=Data}
local function delta(a,b)return(b-a+math.pi)%(2*math.pi)-math.pi end
local function distance(a,b)local x,z=a.x-b.x,a.z-b.z;return math.sqrt(x*x+z*z)end
local function at(slot)return Base.Pose(Data.parking[slot])end
local winning={};for _,mask in ipairs(Data.winningMasks)do winning[mask]=true end
local function maskof(slots,except)local m=0;for i,k in ipairs(slots)do if i~=except then m=m|(1<<(k-1))end end;return m end
local function initialize(view,b,time)
 assert(#Data.winningMasks>0,'Cooperative staging has no verified five-pig reservation layout')
 local best,score
 for _,mask in ipairs(Data.winningMasks)do
  local slots={};for k=1,#Data.parking do if mask&(1<<(k-1))~=0 then slots[#slots+1]=k end end
  local used,chosen={},{}
  local function visit(i,cost)
   if score and cost>=score then return end
   if i==6 then score=cost;best={table.unpack(chosen)};return end
   local pig=b.beasts and b.beasts[i];local pen=pig and pig.pen;local anchor=view.definition.anchors.animals[i]
   local x,z,yaw=pen and pen.x or anchor[1],pen and pen.z or anchor[3],math.rad(pen and pen.yaw or(i%2==0 and 90 or -90))
   for _,k in ipairs(slots)do if not used[k]then local p=at(k);used[k]=true;chosen[i]=k;visit(i+1,cost+(p.x-x)^2+(p.z-z)^2+.025*delta(yaw,p.yaw)^2);used[k]=nil end end
  end
  visit(1,0)
 end
 assert(best);local all={lastTime=time,animals={},states={},slots=best,initialMappings={},moves=0,lastRoam=time,roamNext=1}
 for i,k in ipairs(best)do local p=at(k);local state={at=Data.parking[k],x=p.x,z=p.z,yaw=p.yaw,phase=0};all.states[i]=state;all.initialMappings[i]={pig=i,mapped={x=p.x,z=p.z,yaw=p.yaw},reason='Joint collision-free fixed wait-layout; five source identities retained'}end
 view.safeSwineNavigation=all;return all
end
local function advance(s,dt)
 local moved,turns=0,0
 for _=1,1000 do
  s.next=s.next or(s.path and s.path[s.cursor]);if not s.next then break end
  local p=Base.Pose(s.next);local d=distance(s,p);local dh=delta(s.yaw,p.yaw);local duration=math.max(d/.75,math.abs(dh)/(math.pi*2/3))
  if duration<=dt+1e-8 then moved=moved+d;turns=turns+math.abs(dh);s.x,s.z,s.yaw=p.x,p.z,p.yaw;s.at=s.next;s.next=nil;s.cursor=s.cursor+1;dt=math.max(0,dt-duration)
  else if dt>0 then local t=dt/duration;s.x=s.x+(p.x-s.x)*t;s.z=s.z+(p.z-s.z)*t;s.yaw=s.yaw+dh*t;moved=moved+d*t;turns=turns+math.abs(dh)*t end;break end
  local nextId=s.path and s.path[s.cursor];if d>1e-7 and nextId and distance(s,Base.Pose(nextId))<1e-7 then break end -- settle before gait0 in-place turn
  if dt<=1e-9 then break end
 end
 s.phase=s.phase+moved*10;s.moved=moved;s.turned=turns;s.ready=s.at==Base.Data.seed and s.goal==Base.Data.seed and not s.next
 return not s.next and(not s.path or not s.path[s.cursor])
end
local function begin(all,i,dest)
 local from=all.slots[i];local blocked=maskof(all.slots,i);local paths=assert(Data.paths[blocked]);local path=assert(paths[from..','..dest]);local s=all.states[i]
 s.path=path;s.cursor=2;s.next=nil;s.goal=Data.parking[dest];s.ready=false;all.active={i=i,from=from,to=dest};all.moves=all.moves+1
end
function M.Apply(view,b,time,far,controls)
 if not b or b.type~='htSwine'then return end
 local all=view.safeSwineNavigation or initialize(view,b,time);local dt=math.max(0,math.min(.1,time-all.lastTime));all.lastTime=time
 local owner
 for i=1,5 do
  local pig=b.beasts and b.beasts[i];local live=pig and not pig.removed and not pig.empty and pig.alive~=false;local s=all.states[i]
  s.moved=0;s.turned=0;s.beast=pig;s.blockSeed=controls and controls[i]and controls[i].blockSeed or false
  if live then all.animals[i]=s;if controls and controls[i]and controls[i].feed then owner=i end else all.animals[i]=nil end
 end
 if all.active and not all.animals[all.active.i]then all.active=nil end -- reservation ghost stays at its original fixed slot
 if not all.active and dt>0 then
  if owner then
   local ownerSlot=all.slots[owner];local action=Data.policy[maskof(all.slots)..':'..ownerSlot]
   if ownerSlot~=Data.station then assert(action,'Verified cooperative owner-goal policy missing');local i;for j,k in ipairs(all.slots)do if k==action.from then i=j end end;assert(i);begin(all,i,action.to)end
  elseif time-all.lastRoam>=.5 then
   -- One bounded source-directed roam move; do not reset a moving route.
   all.lastRoam=time;local i=all.roamNext;all.roamNext=i%5+1;local s=all.states[i];local pig=b.beasts and b.beasts[i];local pen=pig and pig.pen
   if all.animals[i]then local from=all.slots[i];local blocked=maskof(all.slots,i);local best,cost
    for k,path in pairs(Data.paths[blocked]or{})do local a,z=k:match('^(%d+),(%d+)$');a,z=tonumber(a),tonumber(z)
     if a==from and z~=Data.station and winning[blocked|(1<<(z-1))]then local p=at(z);local gx=pen and pen.east and .10 or-1.55;local gz=.15+.17*(i-1);local rank=(p.x-gx)^2+(p.z-gz)^2+.03*#path;if not cost or rank<cost then best,cost=z,rank end end
    end
    if best then begin(all,i,best)end
   end
  end
 end
 if all.active and dt>0 then
  local move=all.active;local s=all.states[move.i]
  if all.animals[move.i]then if advance(s,dt)then all.slots[move.i]=move.to;all.active=nil end
  else all.slots[move.i]=move.to;local p=at(move.to);s.x,s.z,s.yaw=p.x,p.z,p.yaw;s.at=Data.parking[move.to];all.active=nil end
 end
 for i=1,5 do local pig=b.beasts and b.beasts[i];local s=all.animals[i]
  if s then
   s.goal=owner==i and Base.Data.seed or s.goal;s.ready=all.slots[i]==Data.station and owner==i and not(all.active and all.active.i==i)
   if dt>0 or s.renderStride==nil then s.renderStride=s.moved>1e-9 and math.sin(s.phase)or 0 end;local stride=s.renderStride;local size=.93+math.min(3,pig.age or 0)*.085;local anchor=view.definition.anchors.animals[i]
   local pos=Vector3(s.x,anchor[2]+.014*math.abs(stride),s.z);local rot=Quaternion(0,math.deg(s.yaw),0);local scale=Vector3(size,size,size)
   local animal=view.animals and view.animals[i];local low=view.distantAnimals and view.distantAnimals[i]
   if animal then
    A.SetTransform(animal.root,pos,rot,scale);if animal.head then A.SetTransform(animal.head,nil,Quaternion(stride*4,0,0))end
    local legs=animal.penLegs;if not legs then legs={};for j,name in ipairs({'LegFrontL','LegFrontR','LegHindL','LegHindR'})do legs[j]=animal.root:GetChild(name,true)end;animal.penLegs=legs end
    for j,leg in pairs(legs)do A.SetTransform(leg,nil,Quaternion(stride*((j==1 or j==4)and 1 or-1)*24,0,0))end
   end
   if low then A.SetTransform(low,pos,rot,scale)end
  end
 end
 return all
end
function M.State(view,i)return view.safeSwineNavigation and view.safeSwineNavigation.animals[i]end
return M

end
