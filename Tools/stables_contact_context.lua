-- Actual Native cargo leases -> source-stable display-only portal projection.
local C={};local core;local state;local owners={};local candidates={};local audit={};local A=require('scheme1.Assets');local W=require('scheme1.World')
local Library=require('scheme1.Library');local Nav=require('scheme1.Navigation');local B=require('scheme1.Buildings')
local function up(f,key)for i=1,100 do local n,v=debug.getupvalue(f,i);if n==key then return v end end;error('Frozen stable contact contract '..key)end
local updateDoors=up(B.Update,'updateDoors');local animateDoors=up(updateDoors,'animateDoors');local doorProgress=up(animateDoors,'doorProgress')
local build=up(Nav.Route,'build');local cell=up(up(Nav.Route,'elbow'),'cell')
local bodyLength=1.6213473677635193 -- exact original leading Walk.mdl Z extent; unchanged model and scale1
local bbox={-.31465998840332027,-.012041033473948621,-.783945536136627,.31466000042698367,1.9563161487579341,.8614018316268919}
local doorMaxZ=5.546279541717844 -- exact complete original Door/DoorRight 0..86 swept-vertex bound
local function note(row)if #audit>=64 then table.remove(audit,1)end;audit[#audit+1]=row end
function C.Configure(contact,paths)core=contact;core.Configure(paths);C.Reset()end
function C.Reset()owners={};candidates={};audit={};state=nil end
function C.Release(id,reason)
 local o=owners[id];if o and o.follower then o.follower.stableContact=nil end;if o then note{kind='release',unit=id,building=o.building,claim=o.claim,reason=reason,tick=state and state.world.tick};owners[id]=nil end
end
local function claim(u)return u and u.alive and type(u.carry)=='table'and u.carry.ware=='wtHorse'and(u.carry.quantity or 0)>0 and u.carry end
local function originalPath(m)
 return{{m.anchors.output[1],m.anchors.output[3]},{m.anchors.output[1],m.anchors.door[3]},{m.anchors.door[1],m.anchors.door[3]},{m.anchors.door[1],m.anchors.door[3]+W.cell}}
end
local function progress(route,x,z)
 local total=0;for i=2,#route do total=total+math.sqrt((route[i][1]-route[i-1][1])^2+(route[i][2]-route[i-1][2])^2)end
 local best,along,passed
 passed=0
 for i=2,#route do local a,b=route[i-1],route[i];local dx,dz=b[1]-a[1],b[2]-a[2];local n=math.sqrt(dx*dx+dz*dz);local t=math.max(0,math.min(1,((x-a[1])*dx+(z-a[2])*dz)/(n*n)));local d=(x-a[1]-t*dx)^2+(z-a[2]-t*dz)^2
  if not best or d<best then best,along=d,passed+t*n end;passed=passed+n
 end
 return along/total,math.sqrt(best)
end
local function acquire(s,id,carry,b,outsideOnly)
 local m=W.Definition(b);local x,z=W.Center(b)
 local o={unit=id,building=b.id,claim=carry.deliveryId,token=id..':'..carry.deliveryId..':'..b.id,origin={x,W.BaseY(s.world,b),z},route=originalPath(m),ready=not not outsideOnly,outsideOnly=outsideOnly,mode='portal'}
 owners[id]=o;note{kind='acquire',unit=id,building=b.id,claim=carry.deliveryId,origin=o.origin,tick=s.world.tick,outsideOnly=outsideOnly};return o
end
local function deliveryComplete(d,id,bid)
 return d and d.id==id and d.sourceId==bid and d.pickupCommitted and(d.phase=='destination'or d.phase=='enterDest'or d.phase=='delivery')
end
function C.BeginFrame(s)
 if state and state.native~=s.native then C.Reset()end;state=s;candidates={}
 local alive={}
 for id,u in pairs(s.native.authority.units)do
  local carry=claim(u);local o=owners[id]
  if o and(not carry or carry.deliveryId~=o.claim or carry.sourceId~=o.building)then C.Release(id,'actual-cargo-claim-ended');o=nil end
  if carry then
   local b=s.world.buildings[carry.sourceId];local a=s.native.actors[id];local vu=s.world.units[id];local d=vu and vu.delivery
   local building=b and b.type=='htStables'and b.state=='complete'
   if o and not building then C.Release(id,'source-building-no-longer-complete');o=nil end
   local relevant=building and a and a.house==b.id and(u.inBuildingId==b.id or u.inDoorway and u.doorHouseId==b.id)
   if not o and relevant then
    local m=W.Definition(b);local at=a.shelfAccess and a.shelfAccess.feet
    local pickup=(a.key or''):match('^pickup:')and at and math.abs(at[1]-m.anchors.output[1])+math.abs(at[3]-m.anchors.output[3])<.06
    local leave=a.key=='leave::'and a.path and math.abs(a.path[1][1]-m.anchors.output[1])+math.abs(a.path[1][3]-m.anchors.output[3])<.06 and math.abs(a.path[#a.path][1]-m.anchors.door[1])+math.abs(a.path[#a.path][3]-m.anchors.door[3])<.06
    local public=a.key=='leave::'and u.inDoorway and u.doorHouseId==b.id and d and d.phase=='exitSource'and d.id==carry.deliveryId
    if pickup or leave or public then o=acquire(s,id,carry,b,false)end
   end
   -- A fresh visible follower can be loaded just after the native actor was
   -- cleared at exitSource->destination. This is still the actual source claim,
   -- bounded to its real street aperture, not a generic road-horse remap.
   if not o and building and not u.inBuildingId and not u.inDoorway and deliveryComplete(d,carry.deliveryId,b.id)then
    local m=W.Definition(b);local x,z=W.Center(b);local dx,dz=u.x*W.cell-x-m.anchors.door[1],u.y*W.cell-z-m.anchors.door[3]-W.cell
    if dx*dx+dz*dz<(bodyLength+.95)^2 then candidates[id]={carry=carry,building=b}end
   end
   if o then alive[id]=true;o.carry=carry;o.viewUnit=vu;o.exitComplete=o.exitComplete or deliveryComplete(d,o.claim,o.building)end
  end
 end
 for id in pairs(owners)do if not alive[id]then C.Release(id,'source-unit-or-cargo-absent')end end
end

local function held(bid)for _,o in pairs(owners)do if o.building==bid and not o.outsideOnly then return true end end;return false end
local function floor(o,x,z)
 local b=state.world.buildings[o.building];local plan=Library.navigation[b.type];local g=build(plan);local support
 for li in ipairs(plan.layers)do local n=cell(g,li,{x,.085,z});if n and n.at[2]<.30 then support=math.max(support or-math.huge,n.at[2])end end
 local wx,wz=o.origin[1]+x,o.origin[3]+z
 local ground=W.Ground(state.world,wx,wz)-o.origin[2]
 local road=state.world.roads[math.floor(wx/W.cell+.5)..','..math.floor(wz/W.cell+.5)]
 if road then ground=ground+.045 end -- exact Scene.flatPose source road-foot offset
 -- Source clear-floor heights represent structural floor/steps. Native terrain
 -- supplies outdoor support and actual relief; no invented constant exterior Y.
 return math.max(ground,support or ground),support and(road and'original-navigation-floor+World.Ground+Scene.045road'or'original-navigation-floor+terrain')or(road and'original-World.Ground+Scene.045road'or'original-World.Ground')
end
local function projectDoors(view,time)
 for name,m in pairs(view.definition.motions or{})do if m.drive=='door'and view.doors and view.doors[name]then
  local d=view.doors[name]
  if d.target~=1 then d.from=doorProgress(d,time);d.start=time;d.target=1 end
 end end
 animateDoors(view,time)
end
function C.Doors(s,room)
 local bid=room.building.id;if not held(bid)then return end
 local m=room.definition;local flow=require('reborn.Workflow43').Resolve(s.world,room.building);local targets={}
 local production=s.buildings[bid];if production and production.motion and production.motion.Door then targets[#targets+1]=production end
 if room.motion and room.motion.Door and room~=production then targets[#targets+1]=room end
 for _,view in ipairs(targets)do
  -- Invoke the original door occupancy/lease and original progress curves first.
  updateDoors(view,s.world,room.building,m,flow,false,s.time);projectDoors(view,s.time)
 end
 local read=targets[1];local ready=read and read.doors and read.doors.Door and read.doors.DoorRight and read.doors.Door.progress==1 and read.doors.DoorRight.progress==1
 for _,o in pairs(owners)do if o.building==bid then o.ready=not not ready end end
end
local function minZ(raw,origin)
 local z=math.huge
 for _,x in ipairs({bbox[1],bbox[4]})do for _,y in ipairs({bbox[2],bbox[5]})do for _,zz in ipairs({bbox[3],bbox[6]})do local p=raw.position+raw.rotation*Vector3(x,y,zz);z=math.min(z,p.z-origin[3])end end end
 return z
end
local function sampleGait(f,p,close,phase,moved)
 f.phase=phase
 if close and f.near and(moved>.000001 or p.mode=='walk')then
  if not f.playing then assert(f.controller:PlayExclusive(f.d.gait,0,true,0));f.controller:SetSpeed(f.d.gait,0);f.playing=true end
  f.controller:SetTime(f.d.gait,phase)
 elseif f.playing then f.controller:StopAll(0);f.playing=false end
end
function C.Apply(id,f,p,close,inView,wasActive)
 local o=owners[id]
 local candidate=candidates[id]
 if not o and candidate and wasActive~=true and inView and p.visible~=false then
  local x,z=W.Center(candidate.building);local origin={x,W.BaseY(state.world,candidate.building),z}
  if minZ({position=f.root.position,rotation=f.root.rotation},origin)<=doorMaxZ+.025 then o=acquire(state,id,candidate.carry,candidate.building,true);o.exitComplete=true end
 end
 if not o then return end
 o.follower=f
 if not inView or p.visible==false then C.Release(id,'source-not-visible');return end
 local raw={position=f.root.position,rotation=f.root.rotation};local now;local mode=o.mode
 if mode=='portal'then
  local ratio,off=progress(o.route,p.position[1]-o.origin[1],p.position[3]-o.origin[3]);o.sourceProgress=math.max(o.sourceProgress or 0,ratio)
  if o.exitComplete then o.sourceProgress=1 end -- native lifecycle, never require rendering the exact street endpoint
  local result=core.Apply(f,p,{kind='htStables',direction='out',token=o.token,origin=o.origin,doorsFullyOpen=o.ready,progress=o.sourceProgress,offRoute=0,deferGait=true,floorY=function(x,z)return floor(o,x,z)end})
  assert(result.active,'Supported actual stable route lost contact projection')
  now=f.root.position;o.complete=result.complete
  local forward=raw.rotation*Vector3.FORWARD
  if o.complete and minZ(raw,o.origin)>doorMaxZ+.025 and forward.x<-.99 and math.abs(forward.z)<.15 then
   o.mode='handoff';o.offset=now-raw.position;o.blendTravel=0;o.lastRaw=raw.position
   note{kind='handoff-start',unit=id,tick=state.world.tick,raw={raw.position.x,raw.position.y,raw.position.z}}
  end
 else
  local distance=(raw.position-o.lastRaw).length;o.lastRaw=raw.position;o.blendTravel=o.blendTravel+distance
  local u=math.min(1,o.blendTravel/bodyLength);local weight=1-u*u*(3-2*u);now=raw.position+o.offset*weight;f.root.position=now
  local direction=o.last and now-o.last
  if direction and direction.length>.000001 then f.root.rotation=Quaternion(Vector3.FORWARD,Vector3(direction.x,0,direction.z).normalized)end
  local by=floor(o,now.x-o.origin[1],now.z-o.origin[3]);now=Vector3(now.x,o.origin[2]+by,now.z);f.root.position=now
  if u==1 then f.root.rotation=raw.rotation;o.done=(now-raw.position).length<.0001 end
 end
 local moved=o.last and(now-o.last).length or 0
 o.phase=((o.phase or f.phase or 0)+moved/f.d.gaitDistanceM)%1;sampleGait(f,p,close,o.phase,moved);o.last=now
 local supportY,sampler=floor(o,now.x-o.origin[1],now.z-o.origin[3])
 o.lastFrame={supportErrorM=math.abs(now.y-o.origin[2]-supportY),floorSampler=sampler,mode=o.mode,localPosition={now.x-o.origin[1],now.y-o.origin[2],now.z-o.origin[3]},ready=o.ready,phase=o.phase,progress=o.sourceProgress,claim=o.claim,building=o.building}
 if o.done then C.Release(id,'safe-handoff-to-original-history')end
end
function C.Owner(id)return owners[id]end
function C.Audit()return audit end
function C.Floor(id,x,z)local o=assert(owners[id]);return floor(o,x,z)end
return C
