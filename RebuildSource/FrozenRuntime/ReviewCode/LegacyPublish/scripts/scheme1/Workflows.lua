-- Equipment belongs to a measured workstation. Production still belongs to
-- the original Lua ledger/clock; this module gates it on actual worker actions.
local Nav=require('scheme1.Navigation')
local Shelf=require('scheme1.ShelfAccess')
local Book=require('reborn.StockBook')
local C=require('reborn.Catalog')
local Resources=require('reborn.Resources')
local Library=require('scheme1.Library')
local F={}
local function inside(b)return'b:'..b.id end
local function work(b)return'work:'..b.id end
local function output(b)return'output:'..b.id end
local function first(t)for _,k in ipairs(C.Keys(t or{}))do return k end end
local function profile(b)return b.workflow3dProfile end
local function route(b,a,point,after)
 local p=profile(b)
 if after~='take' and after~='put' then Shelf.Leave(a) end
 local path,why=Nav.Find(p.navigationId,{a.x,a.y,a.floorY},point)
 assert(path,b.type..': '..tostring(why)..' -> '..after)
 local distance=0;local x,z=a.x,a.y
 for _,at in ipairs(path)do distance=distance+math.abs(at[1]-x)+math.abs(at[2]-z);x,z=at[1],at[2]end
 a.lastPath={from={a.x,a.y,a.floorY},to={point[1],point[2],point[3]},length=distance/Library.PixelsPerMetre(),after=after}
 a.route=path;a.routeIndex=1;a.after=after;a.mode='walk';a.timer=0
end
local function walk(a,budget,oneSegment)
 while a.route and budget>0 do
  local p=a.route[a.routeIndex]
  if not p then a.route=nil;break end
  local dx,dz=p[1]-a.x,p[2]-a.y
  local height=a.floorY or p[3]or 0
  local dy=(p[3]or height)-height
  local length=math.abs(dx)+math.abs(dz)+math.abs(dy)*Library.PixelsPerMetre()
  if length<1e-7 then a.routeIndex=a.routeIndex+1
  else
   local step=math.min(budget,length);local fraction=step/length
   if math.abs(dx)>1e-7 then a.direction=dx>0 and'E'or'W'
   elseif math.abs(dz)>1e-7 then a.direction=dz>0 and'S'or'N'end
   a.x=a.x+dx*fraction;a.y=a.y+dz*fraction;a.floorY=height+dy*fraction
   a.distance=a.distance+step;budget=budget-step
   if step==length then
    a.x,a.y,a.floorY=p[1],p[2],p[3]or height;a.routeIndex=a.routeIndex+1
    if oneSegment then
     if not a.route[a.routeIndex]then a.route=nil end
     break
    end
   end
  end
 end
 if not a.route then a.mode=a.after;a.timer=0;return true end
 return false
end
local function fieldRoute(a,points,reverse)
 local scale=Library.PixelsPerMetre();local list={}
 if reverse then
  for i=#points,1,-1 do local p=points[i];list[#list+1]={p[1]*scale,p[3]*scale,p[2]}end
 else
  for _,p in ipairs(points)do list[#list+1]={p[1]*scale,p[3]*scale,p[2]}end
 end
 local first=list[1]
 a.field={x=first[1],y=first[2],floorY=first[3],direction=a.direction,distance=0,
  route=list,routeIndex=2,after='fieldReady',mode='walk'}
end
local function outdoorPresentation(w,b,u,a,speed)
 if Library.version<3 or not profile(b).outdoor or u.inBuildingId then return false end
 local fieldSpeed=math.min(speed,.16*Library.PixelsPerMetre())
 local working=b.workerJob and b.workerJob.phase=='working'
 if working and not a.outdoorPlan then
  local plan=require('scheme1.OutdoorMotion').Plan(w,b,u,Library.buildings[b.type])
  if plan then a.outdoorPlan=plan;a.fieldEntering=true;a.fieldReturning=false;fieldRoute(a,plan.waypoints,false)end
 end
 if not a.outdoorPlan then return false end
 if working then
  if a.fieldEntering then
   if walk(a.field,fieldSpeed,true)then a.fieldEntering=false;return false end
   b.phase='走近实际作业面';return true
  end
  return false
 end
 if not a.fieldReturning then a.fieldReturning=true;fieldRoute(a,a.outdoorPlan.waypoints,true)end
 if walk(a.field,fieldSpeed,true)then
  a.outdoorPlan=nil;a.field=nil;a.fieldEntering=nil;a.fieldReturning=nil
 else b.phase='从作业面返回道路'end
 return true
end
local function animalApproach(w,b,u,a)
 local p=profile(b)
 if not p.animalWork or u.inBuildingId~=b.id or u.inDoorway or a.mode~='work'
     or (a.seenCycles or 0)<(b.cycles or 0)then return false end
 if a.animalPlan then
  local beast=b.beasts and b.beasts[a.animalPlan.index]
  if not beast or beast.removed or beast.empty or beast.alive==false or (beast.age or 0)~=a.animalPlan.age then
   a.animalPlan=nil
  end
 end
 if a.animalPlan then return false end
 local m=require('scheme1.World').Definition(b)
 local plan=require('scheme1.OutdoorMotion').AnimalPose(w,b,m,nil,w.tick*.1)
 if not plan then a.noAnimalTarget=true;b.phase='等待可照料的马匹';return true end
 a.noAnimalTarget=nil;a.animalPlan=plan
 if plan.needsApproach then
  local cx=(b.x+(m.width-1)*.5)*Library.cellSize;local cz=(b.y+(m.height-1)*.5)*Library.cellSize
  local scale=Library.PixelsPerMetre();local feet=plan.feet
  route(b,a,{(feet[1]-cx)*scale,(feet[3]-cz)*scale,feet[2]},'work')
  return true
 end
 return false
end
local function have(w,b,r)
 if b.enabled==false then return false end
 if b.task or b.workflowInputAccount then return true end
 for ware,n in pairs(r and r.inputs or{})do if Book.Available(w.book,inside(b),ware)+(w.normalVersion and Book.Available(w.book,work(b),ware)or 0)<n then return false end end
 for ware in pairs(r and r.outputs or{})do if(w.book.accounts[inside(b)].stock[ware]or 0)>=12 then return false end end
 if C.buildings[b.type].source and not Resources.Bind(w,b)then return false end
 return true
end
local function transfer(w,b,source,dest,wares,reason)
 for _,ware in ipairs(C.Keys(wares))do local n=wares[ware]
  if n>0 then
   local claim=assert(Book.Reserve(w.book,source,dest,ware,n),reason)
   assert(Book.Pickup(w.book,claim,'u:'..(b.workerId or b.designPersonId)))
   assert(Book.Deliver(w.book,claim));w.book.claims[claim]=nil
  end
 end
end
local function goodsSlot(b,group,ware,n)
 local station=require('scheme1.CastStations').Station(b.type,C.Recipe(b))
 local slots=station and station.slots and station.slots[group] or {}
 local choices={}
 for _,slot in ipairs(slots)do if slot.ware==ware and slot.transfer then choices[#choices+1]=slot end end
 if #choices==0 then return nil end
 return choices[(math.max(1,math.min(6,n))-1)%#choices+1]
end
local function goSlot(b,a,group,ware,n,after)
 local slot=goodsSlot(b,group,ware,n);a.transferTarget=slot and slot.transfer or nil
 a.transferSlot=slot and {group=group,index=slot.index,ware=ware,origin=slot.origin,rotation=slot.rotation,scale=slot.scale,prop=slot.prop,handL=slot.transfer.handL,handR=slot.transfer.handR,yawDeg=slot.transfer.yawDeg} or nil
 local fallback=group=='input' and profile(b).inputPoint or profile(b).outputPoint
 local ft=slot and slot.transfer.feet;local unit=Library.PixelsPerMetre()
 route(b,a,ft and {ft[1]*unit,ft[3]*unit,ft[2]} or fallback,after)
end
local function queueInputs(w,b,a,r)
 a.inputClaims={}
 for _,ware in ipairs(C.Keys(r.inputs))do
  for _=1,r.inputs[ware]-(w.normalVersion and Book.Available(w.book,work(b),ware)or 0) do
   a.inputClaims[#a.inputClaims+1]=assert(Book.Reserve(w.book,inside(b),work(b),ware,1))
  end
 end
 local c=w.book.claims[a.inputClaims[1]]
 if not c then a.inputClaims=nil;b.workflowInputAccount=work(b);route(b,a,profile(b).workFeet,'placeMaterial');return end
 goSlot(b,a,'input',c.ware,b.inventory[c.ware] or 0,'take')
end
local function deliverUnit(w,b,a)
 local claim=a.carryClaim
 assert(Book.Deliver(w.book,claim))
 w.book.claims[claim]=nil;a.carryClaim=nil;a.carryWare=nil;a.cargoVisual=nil
end
local function firstHeld(a,p)
 for i=#p.tools,1,-1 do if a.toolsHeld[i]then return i end end
end
local function firstMissing(a,p)
 for i in ipairs(p.tools)do if not a.toolsHeld[i]then return i end end
end
local startWork,prepareTools,request,dispatch
local function rest(w,b,a)
 local p=profile(b)
 a.carryWare=nil;a.activeTool=nil
 if p.rest=='none'then route(b,a,p.workFeet,'offDuty');return end
 if p.rest=='inside'then route(b,a,p.walkToWindow,'insidePortal')
 else route(b,a,p.restFeet,'restStart')end
 b.workflowVisits.rest=b.workflowVisits.rest+1
end
local function sendOutput(w,b,a)
 local p=profile(b);local goods=w.book.accounts[output(b)].stock
 if not next(goods)then rest(w,b,a);return end
 if b.type=='htSwine'or b.type=='htStables'then
  route(b,a,p.outputPoint,'livestockHandoff')
 else
  local ware=first(goods);a.outClaim=assert(Book.Reserve(w.book,output(b),inside(b),ware,1))
  route(b,a,p.workFeet,'collectOutput')
 end
end
dispatch=function(w,b,a)
 local action=a.pendingAction;a.pendingAction=nil;a.activeTool=nil
 if action=='output'then sendOutput(w,b,a)
 elseif action=='rest'then rest(w,b,a)
 elseif action=='outside'then a.mode='hidden';a.outside=true;a.route=nil;a.timer=0
 elseif action=='startTools'then prepareTools(w,b,a)
 else route(b,a,profile(b).workFeet,'work')end
end
request=function(w,b,a,action)
 local p=profile(b)
 if action=='output'or action=='rest'or action=='outside'then a.animalPlan=nil;a.noAnimalTarget=nil end
 a.pendingAction=action;a.carryWare=nil
 local held=firstHeld(a,p)
 if held then a.activeTool=held;route(b,a,p.tools[held].feet,'returnTool')
 elseif a.machineOn and p.machine then route(b,a,p.machine.feet,'machineOff')
 else dispatch(w,b,a)end
end
prepareTools=function(w,b,a)
 local p=profile(b)
 local missing=firstMissing(a,p)
 if missing then a.activeTool=missing;route(b,a,p.tools[missing].feet,'takeTool')
 elseif p.outdoor then a.mode='hidden';a.outside=true;a.route=nil;a.timer=0
 else a.activeTool=nil;route(b,a,p.workFeet,'work')end
end
local function staged(w,b,a)
 local p=profile(b)
 a.carryWare=nil;a.materialPlaced=true
 if b.enabled==false then request(w,b,a,'rest');return end
 if p.machine and not a.machineOn then
  a.pendingAction='startTools';route(b,a,p.machine.feet,'machineOn')
 else prepareTools(w,b,a)end
end
startWork=function(w,b,a,r)
 local p=profile(b)
 if p.outdoor and p.nursery and not a.nurseryReady then
  route(b,a,p.nursery.wateringCanFeet or p.nursery.work,'nurseryTake')
 elseif p.outdoor then prepareTools(w,b,a)
 elseif b.task or b.workflowInputAccount then
  if a.materialPlaced then staged(w,b,a)else route(b,a,p.workFeet,'placeMaterial')end
 elseif next(r and r.inputs or{})then queueInputs(w,b,a,r)
 else b.workflowInputAccount=work(b);staged(w,b,a)end
 b.workflowVisits.work=b.workflowVisits.work+1
end
function F.Initialize(w,b,u)
 local a=b.workflowActor;local p=profile(b)
 if a.equipmentVersion==2 then return end
 a.toolsHeld={};a.toolOwners={};a.equipmentVersion=2
 -- Old bundled saves can already have a real worker away in the forest.
 -- Inherit their existing equipment instead of spawning a second home copy.
 local away=p.outdoor and u and u.inBuildingId~=b.id and b.workerJob and b.workerJob.phase~='idle'
 for i in ipairs(p.tools)do a.toolsHeld[i]=not not away;if away then a.toolOwners[i]=u.id end end
 a.outside=not not away;a.departed=not not away
 if away then a.mode='hidden'end
end
function F.BeforeWork(w,b,u,r,speed)
 local p=profile(b);local a=b.workflowActor
 F.Initialize(w,b,u)
 if not u or not u.alive then a.shelfAccess=nil;return false end
 if u.inBuildingId~=b.id or u.inDoorway then a.shelfAccess=nil end
 if p.diningOnly then
  a.mode='hidden';a.route=nil;a.carryWare=nil
  b.phase='敞开餐廊用餐';return true
 end
 if outdoorPresentation(w,b,u,a,speed)then return true end
 if animalApproach(w,b,u,a)then return true end
 if p.nursery and a.carrySapling and u.action=='plant'then a.carrySapling=false end
 if u.inBuildingId~=b.id or u.inDoorway then
  if p.outdoor and a.outside then a.departed=true end
  return false
 end
 if a.outside and a.departed then
  a.outside=false;a.departed=false;a.x,a.y,a.floorY=p.door[1],p.door[2],p.door[3];a.mode='idle';a.route=nil
  a.nurseryReady=false;a.carrySapling=false
 elseif a.outside and a.mode=='hidden'and b.enabled~=false then
  -- The backend must get its turn to actually cross the door. Being hidden
  -- at the threshold does not mean that a worker has already come home.
  return false
 end
 if a.seenTrips<b.sceneTrips then a.seenTrips=b.sceneTrips;request(w,b,a,'rest')
 elseif a.seenCycles<(b.cycles or 0)and not p.outdoor then
  a.seenCycles=b.cycles;b.workflowInputAccount=nil;b.workflowInputsConsumed=nil;a.materialPlaced=false
  request(w,b,a,'output')
 end
 if a.mode=='walk' or a.mode=='waitShelf'then
  local scale=Library.PixelsPerMetre()
  local dest=a.transferTarget and a.transferTarget.feet
  if dest and (a.after=='take' or a.after=='put')then
   local dx,dz=dest[1]-a.x/scale,dest[3]-a.y/scale
   -- Check before a step can enter the occupied handling area.
   if dx*dx+dz*dz<=(.85+speed/scale)^2 and math.abs(dest[2]-(a.floorY or 0))<.28
       and not Shelf.Enter(w,b,u,a,dest)then
    a.mode='waitShelf';b.phase='等待货架空位';return true
   end
  end
  a.mode='walk';walk(a,speed);Shelf.Moved(a,a.x/scale,a.floorY or 0,a.y/scale)
  b.phase=a.carryWare and'场内搬运'or'前往岗位';return true
 end
 a.timer=(a.timer or 0)+1
 -- Legacy saves may resume halfway through a handoff.
 if (a.mode=='take' or a.mode=='put') and a.transferTarget and not (a.shelfAccess and a.shelfAccess.held)
     and not Shelf.Enter(w,b,u,a,a.transferTarget.feet)then
  a.timer=a.timer-1;b.phase='等待货架空位';return true
 end
 if a.mode=='nurseryTake'then
  b.phase='取育苗水壶'
  if a.timer>=6 then a.holdsNurseryCan=true end
  if a.timer>=12 then route(b,a,p.nursery.work,'nurseryCare')end
 elseif a.mode=='nurseryCare'then
  b.phase='所内育苗养树';a.direction=p.nursery.facing or p.facing
  b.nurseryCareTicks=(b.nurseryCareTicks or 0)+1
  if a.timer>=24 then route(b,a,p.nursery.wateringCanFeet or p.nursery.work,'nurseryReturn')end
 elseif a.mode=='nurseryReturn'then
  b.phase='归还育苗水壶'
  if a.timer>=6 then a.holdsNurseryCan=false end
  if a.timer>=12 then
   if b.enabled==false then request(w,b,a,'rest')
   else route(b,a,p.nursery.plantPickup or p.nursery.work,'nurseryPick')end
  end
 elseif a.mode=='nurseryPick'then
  b.phase='取可移栽苗木'
  if a.timer>=6 then
   a.nurseryReady=true;a.carrySapling=true;b.nurseryVisits=(b.nurseryVisits or 0)+1
   prepareTools(w,b,a)
  end
 elseif a.mode=='take'then
  b.phase='从原生料架取料'
  if a.timer>=6 and not a.carryClaim then
   if a.inputClaims then
    local id=a.inputClaims[1];local claim=assert(w.book.claims[id])
    assert(Book.Pickup(w.book,id,'u:'..u.id));a.carryClaim=id;a.carryWare=claim.ware
    a.cargoVisual=a.transferSlot
   else
    if not have(w,b,r)then request(w,b,a,'rest');return true end
    queueInputs(w,b,a,r);return true
   end
  end
  if a.timer>=12 then
   a.transferTarget=nil;a.transferSlot=nil
   route(b,a,p.workFeet,'placeMaterial')
  end
 elseif a.mode=='placeMaterial'then
  b.phase='把原料放上工作台'
  if a.timer>=6 then
   if a.carryClaim then
    deliverUnit(w,b,a);table.remove(a.inputClaims,1)
    local nextClaim=w.book.claims[a.inputClaims[1]]
    if nextClaim then
     goSlot(b,a,'input',nextClaim.ware,b.inventory[nextClaim.ware] or 0,'take')
     return true
    end
    a.inputClaims=nil;b.workflowInputAccount=work(b)
   end
   staged(w,b,a)
  end
 elseif a.mode=='collectOutput'then
  b.phase='从工作台取成品'
  if a.timer>=6 then
   local claim=assert(w.book.claims[a.outClaim])
   assert(Book.Pickup(w.book,a.outClaim,'u:'..u.id))
   a.carryWare=claim.ware;a.carryClaim=a.outClaim;a.outClaim=nil
   goSlot(b,a,'output',claim.ware,(b.inventory[claim.ware] or 0)+1,'put')
  end
 elseif a.mode=='takeTool'then
  local i=a.activeTool;local tool=p.tools[i]
  b.phase='取用'..(tool.name or tool.prop)
  if a.timer>=6 and not a.toolsHeld[i]then
   assert(not a.toolOwners[i],'work tool already belongs to another hand')
   a.toolsHeld[i]=true;a.toolOwners[i]=u.id
   a.toolPickups=(a.toolPickups or 0)+1
  end
  if a.timer>=12 then
   if b.enabled==false then request(w,b,a,'rest')else prepareTools(w,b,a)end
  end
 elseif a.mode=='returnTool'then
  local i=a.activeTool;local tool=p.tools[i]
  b.phase='归还'..(tool.name or tool.prop)
  if a.timer>=6 and a.toolsHeld[i]then
   assert(a.toolOwners[i]==u.id,'tool return owner mismatch')
   a.toolsHeld[i]=false;a.toolOwners[i]=nil;a.toolReturns=(a.toolReturns or 0)+1
  end
  if a.timer>=12 then request(w,b,a,a.pendingAction or'rest')end
 elseif a.mode=='machineOn'or a.mode=='machineOff'then
  b.phase=a.mode=='machineOn'and'接合工作机构'or'关闭工作机构'
  if a.timer>=6 then a.machineOn=a.mode=='machineOn'end
  if a.timer>=12 then
   if a.mode=='machineOn'then a.pendingAction=nil;prepareTools(w,b,a)
   else dispatch(w,b,a)end
  end
 elseif a.mode=='put'or a.mode=='livestockHandoff'then
  b.phase=a.mode=='put'and'成品放入原生货架'or'交接成畜与副产物'
  if a.carryClaim and a.timer>=6 then
   deliverUnit(w,b,a);a.finishingSlot=true
  end
  if a.finishingSlot then
   if a.timer>=12 then
    a.finishingSlot=nil;a.transferSlot=nil;a.transferTarget=nil;a.cargoVisual=nil
    if next(w.book.accounts[output(b)].stock)then sendOutput(w,b,a)else request(w,b,a,'rest')end
   end
  elseif a.timer>=6 then
   local wares={};for ware,n in pairs(w.book.accounts[output(b)].stock)do if n>0 then wares[ware]=n end end
   transfer(w,b,output(b),inside(b),wares,'成品入架');request(w,b,a,'rest')
  end
 elseif a.mode=='insidePortal'then
  b.phase='进入休息室'
  if a.timer>=6 then a.mode='insideRest';a.restUntil=w.tick+50;a.timer=0 end
 elseif a.mode=='insideRest'then
  b.phase='屋内休息'
  if w.tick>=a.restUntil and have(w,b,r)then a.mode='insideReturn';a.timer=0 end
 elseif a.mode=='insideReturn'then
  b.phase='从休息室返回'
  if a.timer>=6 then a.mode='idle';a.timer=0 end
 elseif a.mode=='restStart'then
  a.direction=p.restFacing;a.mode='rest';a.timer=0
  a.restUntil=w.tick+math.max(50,C.definitions.houses[b.type].workerRestTicks or 50)
 elseif a.mode=='rest'then
  b.phase='休息'
  if w.tick>=a.restUntil and have(w,b,r)then
   if p.seatedRest then a.mode='rise';a.timer=0 else startWork(w,b,a,r)end
  end
 elseif a.mode=='rise'then
  b.phase='起身返岗'
  if a.timer>=6 then startWork(w,b,a,r)end
 elseif a.mode=='offDuty'then
  b.phase='停工待命'
  if b.enabled~=false then startWork(w,b,a,r)end
 elseif a.mode=='work'then
  a.activeTool=nil;a.carryWare=nil;a.direction=p.facing
  if b.enabled==false then request(w,b,a,'rest');return true end
  if r then return false end
  b.phase='岗位值守';a.serviceTicks=(a.serviceTicks or 0)+1
  if a.serviceTicks%100==0 and p.rest~='none'then request(w,b,a,'rest')end
 elseif a.mode=='hidden'and p.outdoor then
  if b.enabled~=false then return false end
  request(w,b,a,'rest')
 else
  if have(w,b,r)then startWork(w,b,a,r)else request(w,b,a,'rest')end
 end
 return true
end
-- A trained guard leaves the post for a real meal through the usual tool-return sequence.
function F.ParkDuty(w,b)
 local a=b.workflowActor
 if a and a.mode=='work'and not C.Recipe(b)then request(w,b,a,'rest') end
end
return F
