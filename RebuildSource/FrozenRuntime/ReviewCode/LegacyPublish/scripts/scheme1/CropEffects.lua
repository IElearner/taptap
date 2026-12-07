-- Bounded cosmetic instances, driven by the same evaluated hand/tool transforms as the actor.
-- No physics objects, simulation randomness, inventory events or per-citizen emitters.
local A=require('scheme1.Assets');local W=require('scheme1.World');local Growth=require('scheme1.CropGrowth')
local M={maxWater=3,maxSow=6,waterDrops=18,splashes=6,seeds=12,dust=4}
local zero=Vector3(0,0,0);local up=Vector3.UP
local function group(f,kind,count)
 local row=Growth.Data().effects[kind];local root=f.scene:CreateChild('CropFX_'..kind,LOCAL);local g=root:CreateComponent('StaticModelGroup')
 g.model=assert(cache:GetResource('Model',row.model));g.material=assert(cache:GetResource('Material','crop-care-v1/Wheat.xml'));g.castShadows=false
 local pool={}
 for i=1,count do local node=f.scene:CreateChild('CropFX_'..kind..i,LOCAL);node.scale=zero;g:AddInstanceNode(node);pool[i]=node end
 f.groups[kind]=g;f.pools[kind]=pool
end
function M.Create(scene)
 local f={scene=scene,groups={},pools={},sowing={},audit={}}
 group(f,'water',M.maxWater*M.waterDrops);group(f,'splash',M.maxWater*M.splashes);group(f,'seed',M.maxSow*M.seeds);group(f,'dust',M.maxSow*M.dust)
 return f
end
local function show(f,kind,index,pos,size,direction)
 local n=f.pools[kind][index];local q=direction and direction.length>.0001 and Quaternion(up,direction.normalized)or Quaternion()
 A.SetTransform(n,pos,q,Vector3(size,size,size))
end
local function hideFrom(f,kind,start)
 for i=start,#f.pools[kind]do A.SetTransform(f.pools[kind][i],nil,nil,zero)end
end
local function attached(a,key)
 for _,item in ipairs(a.attachments or{})do if item.key==key then return item.node end end
end
local function landingTime(y,ground,vy)
 return math.max(.01,(vy+math.sqrt(math.max(0,vy*vy+19.6*math.max(0,y-ground))))/9.8)
end
local function active(a,p)
 return a and a.skinned and a.visible and p and p.inView~=false and p.visible~=false and(p.actorPixels or 100)>=22
end
local function waterCan(f,p,a,can,index,audit)
 local forward=a.node.worldRotation*Vector3.FORWARD
 local nursery=(p.stationProfile or {}).nursery
 local origin=p.buildingOrigin
 if not nursery or not origin or a.clip~=nursery.clip then return end
 local tip=nursery.tools[1].tip
 local nozzle=can:LocalToWorld(Vector3(tip[1],tip[2],tip[3]))
 local dir=can.worldRotation*Vector3(0,-.18,1).normalized
 local ground=origin[2]+nursery.seedBedContact[2]
 local forwardDot=Vector3(dir.x,0,dir.z).normalized:DotProduct(Vector3(forward.x,0,forward.z).normalized)
 -- A detail rig can enter the view one drawable update before its bones
 -- evaluate. Its socket is at the character root for that update.
 -- The carried can is level. Check the actual inclination as well as
 -- the clip so a still-evaluating socket cannot briefly pour on the floor.
 if nozzle.y<ground+.045 or dir.y>-.40 or forwardDot<.95 then return end
 local velocity=dir*.53
 local flight=landingTime(nozzle.y,ground,velocity.y)
 local clock=p.time or 0
 local function point(t)
  return nozzle+velocity*t-Vector3(0,4.9*t*t,0)
 end
 local land=point(flight)
 -- Inner soil face measured on htForesters/Structure.mdl (building-local XZ).
 -- The surrounding wooden lip is higher and must not receive the impact.
 local x,z=land.x-origin[1],land.z-origin[3]
 if x< -2.025 or x>-.375 or z< -1.775 or z>-.985 then return end
 -- Connected spine through the lip, then separate droplets where the stream breaks.
 local stream=12
 for j=1,stream do
  local t0=(j-1)/stream*.79*flight
  local t1=j/stream*.79*flight
  local first,last=point(t0),point(t1)
  local delta=last-first
  local width=.72+.10*math.sin(clock*16-j*.6)
  local node=f.pools.water[(index-1)*M.waterDrops+j]
  A.SetTransform(node,(first+last)*.5,Quaternion(up,delta.normalized),Vector3(width,delta.length/.09*1.48,width))
 end
 for j=stream+1,M.waterDrops do
  local u=(clock/flight+(j-stream)/(M.waterDrops-stream))%1
  local t=flight*(.79+.21*u)
  local drop=point(t)+Vector3(math.sin(j*2.4)*u*.009,0,math.cos(j*2.4)*u*.009)
  show(f,'water',(index-1)*M.waterDrops+j,drop,.76-.25*u,velocity-Vector3(0,9.8*t,0))
 end
 for j=1,M.splashes do
  local t=(clock*3.2+j/M.splashes)%1
  local angle=j*2.399
  local radius=(.07+.018*(j%3))*t
  local splash=land+Vector3(math.cos(angle)*radius,.074*4*t*(1-t),math.sin(angle)*radius)
  show(f,'splash',(index-1)*M.splashes+j,splash,(1-t*t)*.76,Vector3(math.cos(angle),1-2*t,math.sin(angle)))
 end
 audit.water=audit.water+M.waterDrops
 audit.emitters=audit.emitters+1
 return {kind='water',nozzle={nozzle.x,nozzle.y,nozzle.z},landing={land.x,land.y,land.z},
  forwardDot=forwardDot}
end

local function sowSeeds(f,s,id,p,a,index,hand,audit)
 local start=hand:GetFinalWorldTransform():Translation()
 local age=p.workElapsed or p.time or s.time
 local duration=(a.definition.clips[a.clip] or {}).duration or 1.2
 local phase=(a.clipTime or age)%duration/duration
 local task=s.world.units[id] and s.world.units[id].task
 local row=f.sowing[id]
 if not row or row.taskKey~=(task and task.id) or age<row.lastAge then
  row={taskKey=task and task.id,lastAge=age,particles={},cursor=0,credit=0}
  f.sowing[id]=row
 end
 row.visible=true
 local dt=math.max(0,math.min(.2,age-row.lastAge))
 row.lastAge=age
 local contact=p.contact or p.position
 local target=Vector3(contact[1],W.Ground(s.world,contact[1],contact[3])+.022,contact[3])
 -- scatter_seed reaches across the pouch, swings out and opens the right hand.
 -- Release only on that outward sweep. Each kernel keeps its world-space path.
 if phase>=.51 and phase<=.80 then
  row.credit=row.credit+dt*28
  local emit=math.min(6,math.floor(row.credit))
  row.credit=row.credit-emit
  for _=1,emit do
   row.cursor=row.cursor%M.seeds+1
   local k=row.cursor
   local across=(phase-.51)/.29-.5
   local aim=a.node.worldRotation*Vector3(across*.85+.16*math.sin(k*2.4),0,.27+.15*math.cos(k*2.4))
   local x,z=target.x+aim.x,target.z+aim.z
   local field=task and s.world.fields[task.resourceId]
   if field then
    x=math.max((field.x-.46)*W.cell,math.min((field.x+.46)*W.cell,x))
    z=math.max((field.y-.46)*W.cell,math.min((field.y+.46)*W.cell,z))
   end
   local endAt=Vector3(x,W.Ground(s.world,x,z)+.023,z)
   local life=.43+(k%4)*.032
   row.particles[k]={born=age,life=life,start=start,landing=endAt,velocity=(endAt-start)/life+Vector3(0,4.9*life,0)}
  end
 end
 local dust=0
 for j=1,M.seeds do
  local grain=row.particles[j]
  local t=grain and age-grain.born
  local slot=(index-1)*M.seeds+j
  if grain and t>=0 and t<grain.life then
   local point=grain.start+grain.velocity*t-Vector3(0,4.9*t*t,0)
   show(f,'seed',slot,point,1.05,grain.velocity-Vector3(0,9.8*t,0))
   audit.seeds=audit.seeds+1
  else
   A.SetTransform(f.pools.seed[slot],nil,nil,zero)
   if grain and t>=grain.life and t<grain.life+.18 and dust<M.dust then
    local u=(t-grain.life)/.18
    dust=dust+1
    local fleck=grain.landing+Vector3(math.cos(j*2.4)*.065*u,.033*4*u*(1-u),math.sin(j*2.4)*.065*u)
    show(f,'dust',(index-1)*M.dust+dust,fleck,(1-u)*.95)
   end
  end
 end
 for j=dust+1,M.dust do A.SetTransform(f.pools.dust[(index-1)*M.dust+j],nil,nil,zero) end
 audit.dust=audit.dust+dust
 audit.emitters=audit.emitters+1
 return {kind='sow',hand={start.x,start.y,start.z},landing={target.x,target.y,target.z}}
end
function M.Update(f,s)
 if not f then return end
 if s.world.paused and f.lastTime==s.time and f.lastTick==s.world.tick and f.lastPitch==s.pitch and f.lastFocusX==s.focusX and f.lastFocusZ==s.focusZ and f.lastSpan==s.span and f.lastYaw==s.yaw and f.lastSelected==s.selectedId and f.lastCutaway==s.cutaway and f.lastReady and not s.detailPending then return end
 f.lastTime=s.time;f.lastTick=s.world.tick;f.lastPitch=s.pitch;f.lastFocusX=s.focusX;f.lastFocusZ=s.focusZ;f.lastSpan=s.span;f.lastYaw=s.yaw;f.lastSelected=s.selectedId;f.lastCutaway=s.cutaway;f.lastReady=not s.detailPending
 local water,sow=0,0
 local audit={water=0,seeds=0,dust=0,emitters=0}
 for _,row in pairs(f.sowing) do row.visible=false end
 for id,a in pairs(s.actors) do
  local p=s.poses and s.poses[id]
  if active(a,p) and p.mode=='nurseryCare' and p.nurseryCan and water<M.maxWater then
   local can=attached(a,'can')
   if can then
    audit[id]=waterCan(f,p,a,can,water+1,audit)
    if audit[id] then water=water+1 else f.lastReady=false end
   end
  elseif active(a,p) and p.mode=='work' and p.fieldAction=='sow' and sow<M.maxSow then
   local skeleton=a.model.skeleton
   local hand=a.clip=='scatter_seed' and (skeleton:GetBone('mixamorig:RightHandMiddle2') or skeleton:GetBone('RightHandMiddle2'))
   if not hand then f.lastReady=false else
    sow=sow+1
    audit[id]=sowSeeds(f,s,id,p,a,sow,hand,audit)
   end
  end
 end
 for id,row in pairs(f.sowing) do if not row.visible then f.sowing[id]=nil end end
 hideFrom(f,'water',water*M.waterDrops+1);hideFrom(f,'splash',water*M.splashes+1);hideFrom(f,'seed',sow*M.seeds+1);hideFrom(f,'dust',sow*M.dust+1)
 f.audit=audit
end
return M
