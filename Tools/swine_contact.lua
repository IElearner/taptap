-- User-authorized display-only pig/fence and trough contact improvement.
local M={};local A=require('scheme1.Assets');local Nav=require('Tools.swine_navigation')
local tau=math.pi*2;local period=tau/8
local poses={
 {x=-1.91240669540029,y=.32406332806501764,p=-42,head=10,front=42,hind=12,air=0,lo=6,hi=10.5},
 {x=-1.8137348950312942,y=.2912116514590341,p=-34,head=0,front=34,hind=34,air=0,lo=-3.5,hi=10},
 {x=-1.7145432407822623,y=.24244551781905326,p=-26,head=-15,front=26,hind=26,air=-15,lo=-17,hi=-6},
 {x=-1.5688178876992078,y=.1878724317949663,p=-18,head=-15,front=0,hind=18,air=-35,lo=-18,hi=-14.5},
}
local support={{-.375,-.046030282974243164},{-.37465792894363403,-.07817801833152771},{-.3732946217060089,-.08632126450538635}}
local function clamp(x,a,b)return math.max(a,math.min(b,x))end
local function ageof(pig)local raw=pig.age or 0;if raw<0 or raw%1~=0 then return nil end;return math.min(3,raw)end
local function alive(pig)return pig and not pig.empty and not pig.removed and pig.alive~=false end
local function rearHeight(size,pitch,hind,u)
 local r,t=math.rad(pitch),math.rad(pitch+hind);local m=math.huge
 for _,v in ipairs(support)do m=math.min(m,v[1]*math.cos(t)-v[2]*math.sin(t))end
 return .05+.007*u-size*(.375*math.cos(r)+.298*math.sin(r)+m)
end
local function cancel(s,i)
 local dropped=s.pending[i];if dropped then s.cancelledEvents=(s.cancelledEvents or 0)+dropped.cycles end
 s.pending[i]=nil;for n=#s.queue,1,-1 do if s.queue[n]==i then table.remove(s.queue,n)end end
 if s.owner and s.owner.i==i then s.cancelledEvents=(s.cancelledEvents or 0)+s.owner.event.cycles;s.owner=nil;s.cancelled=s.cancelled+1 end
 s.meta[i]=nil
end
local function event(s,i,meta)
 local e=s.pending[i]
 if not e then e={i=i,cycles=0,ticks=0,sourceActive=true};s.pending[i]=e;s.queue[#s.queue+1]=i end
 e.cycles=e.cycles+1;e.sourceActive=true;meta.event=e;s.events=s.events+1
 return e
end
local function observe(s,b,time)
 local tick=math.floor(time*10+.000001)
 for i=1,5 do
  local pig=b.beasts and b.beasts[i]
  if not alive(pig)then cancel(s,i)
  else
   local meta=s.meta[i]
   if not meta or meta.beast~=pig then cancel(s,i);meta={beast=pig};s.meta[i]=meta end
   local p=pig.pen or{};local signal=p.mode=='eat'or(p.previousMode=='eat'and p.mode~='approach')
   if signal and not meta.signal then event(s,i,meta)end
   local e=meta.event
   if e then
    e.sourceActive=not not signal
    if signal then
     local t=p.mode=='eat'and tick or tick-1
     if not e.lastTick or t>e.lastTick then e.ticks=e.ticks+1;e.lastTick=t end
    end
   end
   meta.signal=not not signal
  end
 end
end
local function stationClear(view,owner)
 for i=1,5 do if i~=owner then local n=Nav.State(view,i);if n and(not Nav.MainWithoutSeed[n.at]or n.next and not Nav.MainWithoutSeed[n.next])then return false end end end
 return true
end
local function stage(o,name)o.stage=name;o.elapsed=0 end
local function writePose(view,i,near,far,size)
 local animal=view.animals and view.animals[i];local low=view.distantAnimals and view.distantAnimals[i]
 if animal then
  A.SetTransform(animal.root,Vector3(near.x,near.y,-.8),Quaternion(0,-90,0)*Quaternion(near.pitch,0,0),Vector3(size,size,size))
  if animal.head then A.SetTransform(animal.head,nil,Quaternion(near.head,0,0))end
  local legs=animal.penLegs or{}
  for j,leg in pairs(legs)do A.SetTransform(leg,nil,Quaternion(j<=2 and near.front or near.hind,0,0))end
 end
 if low then A.SetTransform(low,Vector3(far.x,.05,-.8),Quaternion(0,-90,0),Vector3(size,size,size))end
end
function M.Apply(view,b,time,far)
 if not b or b.type~='htSwine'then return end
 local s=view.safeSwineContact
 if not s then s={lastTime=time,meta={},pending={},queue={},events=0,completed=0,cancelled=0,claims=0,emptyFeedFrames=0};view.safeSwineContact=s end
 local dt=clamp(time-s.lastTime,0,.1);s.lastTime=time;observe(s,b,time)
 if not s.owner then
  while #s.queue>0 do local i=table.remove(s.queue,1);local e=s.pending[i];s.pending[i]=nil
   if e and alive(b.beasts[i])then s.owner={i=i,event=e,stage='route',elapsed=0};s.claims=s.claims+1;break end
  end
 end
 local controls={};for i=1,5 do controls[i]={blockSeed=s.owner~=nil and s.owner.stage~='route',forceRoam=true}end
 local o=s.owner
 if o then controls[o.i]={feed=true,hold=o.stage~='route'}end
 Nav.Apply(view,b,time,far,controls)
 if not o then return s end
 local nav=assert(Nav.State(view,o.i));local pig=b.beasts[o.i]
 if o.stage=='route'then
  if nav.ready and stationClear(view,o.i)then nav.contactHold=true;stage(o,'raise')else return s end
 end
 nav.contactHold=true
 local age=ageof(pig)
 if age==nil then
  -- Original walking proxy covers every size between age0and3. Do not apply
  -- an unverified fractional feeding morph or freeze the town on old saves.
  nav.contactHold=false;s.unverifiedEvents=(s.unverifiedEvents or 0)+o.event.cycles;s.fractionalAgeFallbacks=(s.fractionalAgeFallbacks or 0)+1;s.owner=nil;return s
 end
 local d=poses[age+1];local size=.93+age*.085
 if o.age and o.age~=age then s.ageRetargets=(s.ageRetargets or 0)+1 end;o.age=age
 local movingSeconds=math.abs(d.x+1.1)/.75
 local duration=(o.stage=='raise'or o.stage=='lower')and .65 or(o.stage=='move'or o.stage=='return')and movingSeconds or .35
 o.elapsed=o.elapsed+dt
 local u=clamp(o.elapsed/duration,0,1);local p={x=d.x,y=d.y,pitch=d.p,head=d.head,front=d.front,hind=d.hind};local fx=-2.032499828338623+.6428278088569641*size+.025
 if o.stage=='raise'then
  p.x=-1.1;p.pitch=d.p*u;p.front=d.front*u;p.hind=d.hind*u;p.head=d.air*u;p.y=rearHeight(size,p.pitch,p.hind,u);fx=-1.1
 elseif o.stage=='move'then p.x=-1.1+(d.x+1.1)*u;p.head=d.air;fx=-1.1+(fx+1.1)*u
 elseif o.stage=='headDown'then p.head=d.air+(d.head-d.air)*u
 elseif o.stage=='loop'then
  local center,amp=(d.lo+d.hi)*.5,(d.hi-d.lo)*.5;local phase=math.asin(clamp((d.head-center)/amp,-1,1))
  local loops=math.max(o.event.cycles,math.ceil(o.event.ticks*.1/period),1);local stop=loops*period
  if not o.event.sourceActive and o.elapsed>=stop then o.elapsed=stop end
  p.head=center+amp*math.sin(o.elapsed*8+phase)
  if dt>0 and(b.troughFeed or 0)<=0 then s.emptyFeedFrames=s.emptyFeedFrames+1 end
  if not o.event.sourceActive and o.elapsed>=stop then p.head=d.head;o.nextStage='headUp'end
 elseif o.stage=='headUp'then p.head=d.head+(d.air-d.head)*u
 elseif o.stage=='return'then p.x=d.x+(-1.1-d.x)*u;p.head=d.air;fx=fx+(-1.1-fx)*u
 elseif o.stage=='lower'then
  local a=1-u;p.x=-1.1;p.pitch=d.p*a;p.front=d.front*a;p.hind=d.hind*a;p.head=d.air*a;p.y=rearHeight(size,p.pitch,p.hind,a);fx=-1.1
 end
 writePose(view,o.i,p,{x=fx},size);o.pose=p;o.farX=fx
 if o.stage~='loop'and u>=1 then
  local nextStage={raise='move',move='headDown',headDown='loop',headUp='return',['return']='lower'}
  if o.stage=='lower'then nav.contactHold=false;s.completed=s.completed+o.event.cycles;s.owner=nil
  else o.nextStage=nextStage[o.stage]end
 end
 if o.nextStage then local name=o.nextStage;o.nextStage=nil;stage(o,name)end
 return s
end
function M.Snapshot(view)
 local s=view.safeSwineContact;if not s then return{}end
 local pending={};for _,i in ipairs(s.queue)do if s.pending[i]then pending[#pending+1]=i end end
 local pendingEvents=0;for _,e in pairs(s.pending)do pendingEvents=pendingEvents+e.cycles end
 local o=s.owner
 return{unverifiedEvents=s.unverifiedEvents or 0,fractionalAgeFallbacks=s.fractionalAgeFallbacks or 0,pendingEvents=pendingEvents,activeEvents=o and o.event.cycles or 0,cancelledEvents=s.cancelledEvents or 0,owner=o and o.i,stage=o and o.stage,elapsed=o and o.elapsed,queue=pending,events=s.events,completed=s.completed,cancelled=s.cancelled,claims=s.claims,emptyFeedFrames=s.emptyFeedFrames,ageRetargets=s.ageRetargets or 0}
end
M.Navigation=Nav;M.Poses=poses;M.RearHeight=rearHeight
return M
