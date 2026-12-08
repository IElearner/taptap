-- Prototype for the TWO exact inspected source stable interior routes only.
-- Call after original LeadingMotion.Update. Does not edit its ordered trail.
local M={};local paths;local metrics={};local totalHandler=3.02+2.0644
local function angle(a,b)return(b-a+math.pi)%(2*math.pi)-math.pi end
local function len(a,b)return math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2)end
function M.Configure(data)
 paths=assert(data);metrics={}
 for key,path in pairs(paths)do
  local rows={{u=0,distance=0}};local u,d=0,0
  for i=2,#path do local n=len(path[i-1],path[i]);d=d+n;u=u+n+.4*math.abs(angle(path[i-1][3],path[i][3]));rows[i]={u=u,distance=d}end
  metrics[key]={rows=rows,length=u,distance=d}
 end
end
local function sample(key,u)
 local p=paths[key];local m=metrics[key];u=math.max(0,math.min(m.length,u))
 for i=2,#p do
  if u<=m.rows[i].u then
   local a,b=p[i-1],p[i];local q=(u-m.rows[i-1].u)/(m.rows[i].u-m.rows[i-1].u)
   return a[1]+(b[1]-a[1])*q,a[2]+(b[2]-a[2])*q,a[3]+angle(a[3],b[3])*q,m.rows[i-1].distance+(m.rows[i].distance-m.rows[i-1].distance)*q
  end
 end
 local a=p[#p];return a[1],a[2],a[3],m.distance
end
M.Sample=sample
local function progress(x,z,direction)
 local route={{-2.1356,1.18},{-2.1356,4.2},{-4.2,4.2}}
 if direction=='in'then route={{-4.2,4.2},{-4.2,1.18},{-2.1356,1.18}}end
 local nearest,along,passed=nil,0,0
 for i=2,#route do
  local a,b=route[i-1],route[i];local dx,dz=b[1]-a[1],b[2]-a[2];local n=math.sqrt(dx*dx+dz*dz);local t=math.max(0,math.min(1,((x-a[1])*dx+(z-a[2])*dz)/(n*n)))
  local dd=(x-a[1]-dx*t)^2+(z-a[2]-dz*t)^2
  if not nearest or dd<nearest then nearest,along=dd,passed+n*t end
  passed=passed+n
 end
 return along/totalHandler,math.sqrt(nearest)
end
-- context={kind='htStables',direction='out'|'in',origin={x,y,z},
-- token=<actual interior traversal identity>,doorsFullyOpen=true/false,
-- floorY=function(localX,localZ)return SOURCE ground localY end}
-- Full open means original Door=-86/DoorRight=+86, not a guessed .9 threshold.
function M.Apply(f,pose,c)
 assert(paths,'Configure source-derived safe stable paths')
 if not c or c.kind~='htStables'or not f.active or pose.visible==false then return{active=false}end
 assert(c.direction=='out'or c.direction=='in');assert(type(c.floorY)=='function','Stable contact requires actual source floor sampler')
 local origin=c.origin;local key=c.direction;local x,z=pose.position[1]-origin[1],pose.position[3]-origin[3]
 local ratio,offRoute=progress(x,z,key)
 if c.progress~=nil then ratio=c.progress;offRoute=c.offRoute or 0 end
 if offRoute>.45 then return{active=false,holdDoors=true,requiresWorldRoute=true}end
 if key=='in'and not c.doorsFullyOpen then
  -- Initial source tail can be in the facade. Caller must prepare the actual
  -- outer approach/open window first; never hide or silently shrink the horse.
  return{active=false,holdDoors=true,requiresOpenOuterApproach=true}
 end
 local s=f.stableContact;local initialized=false
 if not s or s.token~=c.token or s.key~=key then
  s={token=c.token,key=key,u=0,phase=f.phase or 0,lastDistance=0,lastTime=pose.time,previousRatio=ratio,maxURate=0};f.stableContact=s;initialized=true
 end
 local dt=math.max(0,pose.time-s.lastTime)
 if dt>0 then s.maxURate=math.max(s.maxURate,math.max(0,ratio-s.previousRatio)*metrics[key].length/dt)end
 s.previousRatio=ratio
 local target=math.max(s.u,ratio*metrics[key].length)
 if not c.doorsFullyOpen then
  for i,p in ipairs(paths[key])do if p[2]>=2.9 then target=math.max(s.u,math.min(target,metrics[key].rows[math.max(1,i-1)].u));break end end
 end
 if initialized then
  s.u=target;local _,_,_,distance=sample(key,target);s.lastDistance=distance
 elseif dt>0 then s.u=math.min(target,s.u+s.maxURate*dt)end
 local px,pz,yaw,distance=sample(key,s.u);local moved=distance-s.lastDistance
 assert(moved>=-.0000001,'Display route reversed without new traversal token')
 s.phase=(s.phase+math.max(0,moved)/f.d.gaitDistanceM)%1;s.lastDistance=distance;s.lastTime=pose.time
 local y=assert(c.floorY(px,pz));f.root.position=Vector3(origin[1]+px,origin[2]+y,origin[3]+pz);f.root.rotation=Quaternion(0,math.deg(yaw),0)
 -- Undo original raw-root step's phase advancement exactly once. No extra
 -- engine animation clock: original controller remains speed0/owner of Play.
 if not c.deferGait then
 f.phase=s.phase
 local close=f.near and f.near.enabled~=false
 if close and (moved>.000001 or pose.mode=='walk')then
  if not f.playing then assert(f.controller:PlayExclusive(f.d.gait,0,true,0));f.controller:SetSpeed(f.d.gait,0);f.playing=true end
  f.controller:SetTime(f.d.gait,s.phase)
 elseif f.playing then f.controller:StopAll(0);f.playing=false end
 end
 return{active=true,holdDoors=true,route=key,u=s.u,complete=s.u>=metrics[key].length-.000001,distance=distance,phase=s.phase,localPosition={px,y,pz},yaw=yaw,sourceTrailRetained=true}
end
return M
