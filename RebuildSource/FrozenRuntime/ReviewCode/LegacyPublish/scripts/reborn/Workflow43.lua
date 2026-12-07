-- A local floor actor is another view of the real worker inside their own door.
-- Real inputs move building -> workbench; real outputs move staging -> shelf.
local Data=require('data.WorkflowsV43')
require('data.SawmillV44').Configure(Data)
local Book=require('reborn.StockBook')
local C=require('reborn.Catalog')
local Resources=require('reborn.Resources')
local Movement=require('reborn.Movement')
local M={speed=Movement.PixelsPerSecond()*.1,version=43}
-- Three-dimensional test worlds supply their own measured floor/portal plan.
-- The frozen 2D building definitions continue to be the default everywhere else.
local function definition(b)return b.workflow3dProfile or Data.buildings[b.type]end
local rests={inside='屋内休息',idle='门外透气',none='无休息动画',window='窗边出神',balcony='凭栏小憩',lean='倚门歇脚',wipe='擦汗',tea='坐下喝茶',wash='洗手',stretch='活动肩膀',smell='闻麦酒香',towel='擦拭双手',check='检查样品',sharpen='磨工具',drink='站着喝一口',ledger='翻阅库存账',read='读书',talk='与来客交谈',map='查看地图',fence='靠栏休息',blueprint='研究图纸',rock='石上歇脚',rail='凭栏望水',basket='整理采收篮',recline='躺椅小憩'}
local duties={sort='整理货物',serve='餐厅值守',write='登记文书',weigh='称量货物',count='点算钱币',train='操练',watch='瞭望',assemble='检视器械'}
local function stock(w,id,ware)return(w.book.accounts[id].stock[ware]or 0)end
local function inside(b)return'b:'..b.id end
local function work(b)return'work:'..b.id end
local function output(b)return'output:'..b.id end
local function first(t)for _,k in ipairs(C.Keys(t or{}))do return k end end
function M.Applies(b)return b.type~='htStore' and b.geometryVersion==43 and Data.buildings[b.type]~=nil end
function M.Ensure(w,b)
 if not M.Applies(b)then return end
 for _,id in ipairs({work(b),output(b)})do if not w.book.accounts[id]then Book.Open(w.book,id,'ground')end end
 b.sceneTrips=b.sceneTrips or 0
 local p=definition(b)
 if not b.workflowActor or b.workflowPresentationVersion~=p.presentationVersion then
  local pending=next(w.book.accounts[output(b)].stock)~=nil
  b.workflowActor={x=p.door[1],y=p.door[2],floorY=p.door[3],direction='S',mode='idle',seenCycles=math.max(0,(b.cycles or 0)-(pending and 1 or 0)),seenTrips=b.sceneTrips,distance=0,anchorKey=p.routes and'door'or nil}
  b.workflowPresentationVersion=p.presentationVersion
 end
 b.workflowVisits=b.workflowVisits or{work=0,rest=0}
 if p.flowVersion==2 then require('scheme1.Workflows').Initialize(w,b,w.units[b.workerId or b.designPersonId])end
 if(b.type=='htSwine'or b.type=='htStables')and not b.beasts then
  b.beasts={};local d=C.definitions.houses[b.type].beastGrowth or{slots=5}
  local reviewAges={3,2,1,0,2}
  for i=1,d.slots or 5 do b.beasts[i]={age=w.normalVersion and 0 or reviewAges[i]or 0}end
  b.beastCursor=0
 end
end
function M.OutputAccount(w,b)
 if not M.Applies(b)then return nil end
 M.Ensure(w,b);return output(b)
end
local function target(b,a,p,after)
 local d=definition(b)
 local planned=d.routes and d.routes[after]
 if d.routes then
  -- Return along the measured aisle before taking the next branch. A direct
  -- workstation-to-front line could otherwise cross a wall or a workbench.
  a.route={}
  local previous=d.routes[a.anchorKey or'door']
  local common=0
  if previous and planned then
   for i=1,math.min(#previous,#planned)do
    if math.abs(previous[i][1]-planned[i][1])<1e-6 and math.abs(previous[i][2]-planned[i][2])<1e-6 then common=i else break end
   end
  end
  if previous then for i=#previous,math.max(1,common),-1 do a.route[#a.route+1]={previous[i][1],previous[i][2],previous[i][3]}end
  else a.route[#a.route+1]={a.x,d.laneY}end
  if planned then for i=math.max(1,common),#planned do a.route[#a.route+1]={planned[i][1],planned[i][2],planned[i][3]}end
  else a.route[#a.route+1]={p[1],d.laneY}end
  a.nextAnchor=after
 else a.route={{a.x,d.laneY},{p[1],d.laneY}}end
 a.route[#a.route+1]={p[1],p[2],p[3]};a.routeIndex=1;a.after=after;a.mode='walk'
end
local function walk(a)
 local budget=M.speed
 while a.route and budget>0 do
  local p=a.route[a.routeIndex]
  if not p then a.route=nil;break end
  local dx,dy=p[1]-a.x,p[2]-a.y;local n=math.abs(dx)+math.abs(dy)
  if n==0 then if p[3]then a.floorY=p[3]end;a.routeIndex=a.routeIndex+1
  else
   local step=math.min(n,budget);a.direction=dx~=0 and(dx>0 and'E'or'W')or(dy>0 and'S'or'N')
   if p[3]then a.floorY=(a.floorY or p[3])+(p[3]-(a.floorY or p[3]))*step/n end
   if dx~=0 then a.x=a.x+step*(dx>0 and 1 or-1)else a.y=a.y+step*(dy>0 and 1 or-1)end
   a.distance=a.distance+step;budget=budget-step
   if step==n then a.x,a.y=p[1],p[2];a.routeIndex=a.routeIndex+1 end
  end
 end
 if not a.route then a.mode=a.after;a.anchorKey=a.nextAnchor or a.anchorKey;a.nextAnchor=nil;a.timer=0;return true end
 return false
end
local function transfer(w,b,from,to,wares,reason)
 for _,ware in ipairs(C.Keys(wares))do local n=wares[ware]
  if n>0 then
   local claim=assert(Book.Reserve(w.book,from,to,ware,n),reason..' reserve')
   assert(Book.Pickup(w.book,claim,'u:'..(b.workerId or b.designPersonId)))
   assert(Book.Deliver(w.book,claim));w.book.claims[claim]=nil
  end
 end
end
local function have(w,b,r)
 if b.enabled==false then return false end
 if b.task then return true end
 for ware,n in pairs(r and r.inputs or{})do if Book.Available(w.book,inside(b),ware)<n then return false end end
 for ware in pairs(r and r.outputs or{})do if stock(w,inside(b),ware)>=12 then return false end end
 if C.buildings[b.type].source and not Resources.Bind(w,b)then return false end
 return true
end
local function rest(w,b,a,fromPortal)
 local p=definition(b)
 a.carryWare=nil;a.materialActive=false
 if p.rest=='none'then
  if p.workViaDoor then a.x,a.y=p.door[1],p.door[2];a.mode='offDuty';a.timer=0
  else target(b,a,p.walkToWindow,'offDuty')end
  return
 end
 if p.workViaDoor and not fromPortal then a.mode='returnPortal';a.timer=0;return end
 if p.rest=='inside'then target(b,a,p.walkToWindow,'insidePortal')
 else target(b,a,p.restAperture and p.walkToWindow or p.restFeet,p.restAperture and'restPortal'or'restStart')end
 b.workflowVisits.rest=b.workflowVisits.rest+1
end
local function beginWork(w,b,a,r)
 local p=definition(b)
 local point=p.workViaDoor and p.walkToWindow or p.workFeet
 local after=p.workViaDoor and'workPortal'or'work'
 if b.task or b.workflowInputAccount then target(b,a,point,after)
 elseif next(r and r.inputs or{})then target(b,a,p.inputPoint,'take')
 else b.workflowInputAccount=work(b);target(b,a,point,after)end
 b.workflowVisits.work=b.workflowVisits.work+1
end
function M.BeforeWork(w,b,u,r)
 if not M.Applies(b)then return false end
 M.Ensure(w,b)
 local p=definition(b);local a=b.workflowActor
 if p.flowVersion==2 then return require('scheme1.Workflows').BeforeWork(w,b,u,r,M.speed)end
 if not u or not u.alive or u.inBuildingId~=b.id or u.inDoorway then return false end
 local outdoors=p.outdoor
 if a.mode=='hidden'then a.x,a.y=p.door[1],p.door[2];a.mode='idle';if p.routes then a.anchorKey='door';a.floorY=p.door[3]end end
 if a.seenTrips<b.sceneTrips then a.seenTrips=b.sceneTrips;rest(w,b,a)
 elseif a.seenCycles<(b.cycles or 0)and not outdoors then
  a.seenCycles=b.cycles;b.workflowInputAccount=nil;b.workflowInputsConsumed=nil
  local goods=w.book.accounts[output(b)].stock
  if next(goods)then
   if b.type=='htStables'or b.type=='htSwine'then a.mode='livestockHandoff';a.timer=0;a.carryWare=nil
   else a.carryWare=first(goods);target(b,a,p.outputPoint,'put')end
  else rest(w,b,a)end
 end
 if a.mode=='walk'then
  if walk(a)and a.mode=='work'then a.direction=p.facing;a.carryWare=nil end
  b.phase=a.carryWare and'场内搬运'or'场内步行';return true
 end
 a.timer=(a.timer or 0)+1
 if a.mode=='take'then
  b.phase='从料架取料'
  if a.timer>=6 then
   if not have(w,b,r)then rest(w,b,a);return true end
   transfer(w,b,inside(b),work(b),r.inputs,'工人取料')
   b.workflowInputAccount=work(b);a.carryWare=first(r.inputs)
   target(b,a,p.workViaDoor and p.walkToWindow or p.workFeet,p.workViaDoor and'workPortal'or'work')
  end
  return true
 elseif a.mode=='put'then
  b.phase='把成品放回架上'
  if a.timer>=6 then
   local wares={};for ware,n in pairs(w.book.accounts[output(b)].stock)do if n>0 then wares[ware]=n end end
   transfer(w,b,output(b),inside(b),wares,'成品入架');rest(w,b,a)
  end
  return true
 elseif a.mode=='livestockHandoff'then
  b.phase='屋内交接成畜与副产物'
  if a.timer>=6 then
   local wares={};for ware,n in pairs(w.book.accounts[output(b)].stock)do if n>0 then wares[ware]=n end end
   transfer(w,b,output(b),inside(b),wares,'成畜移入转运栏')
   a.x,a.y=p.door[1],p.door[2];if p.routes then a.anchorKey='door';a.floorY=p.door[3]end;rest(w,b,a,true)
  end
  return true
 elseif a.mode=='restPortal'then
  b.phase='走入屋内'
  if a.timer>=6 then a.x,a.y=p.restFeet[1],p.restFeet[2];a.mode='restStart';a.timer=0;if p.routes then a.anchorKey='restStart'end end
  return true
 elseif a.mode=='insidePortal'then
  b.phase='走进屋内'
  if a.timer>=6 then a.mode='insideRest';a.timer=0;a.restUntil=w.tick+50 end
  return true
 elseif a.mode=='insideRest'then
  b.phase='屋内休息'
  if w.tick>=a.restUntil and have(w,b,r)then a.mode='insideReturn';a.timer=0 end
  return true
 elseif a.mode=='insideReturn'then
  b.phase='从屋内返回'
  if a.timer>=6 then a.x,a.y=p.door[1],p.door[2];a.mode='idle';a.timer=0;if p.routes then a.anchorKey='door'end end
  return true
 elseif a.mode=='workPortal'then
  b.phase='经屋内楼梯前往岗位'
  if a.timer>=6 then a.x,a.y=p.workFeet[1],p.workFeet[2];a.mode='work';a.timer=0;if p.routes then a.anchorKey='work'end end
  return true
 elseif a.mode=='returnPortal'then
  b.phase='经屋内返回门前'
  if a.timer>=6 then a.x,a.y=p.door[1],p.door[2];if p.routes then a.anchorKey='door'end;rest(w,b,a,true)end
  return true
 elseif a.mode=='offDuty'then
  b.phase='停工待命'
  if b.enabled~=false then beginWork(w,b,a,r)end
  return true
 elseif a.mode=='restStart'then
  a.direction=p.restFacing
  if b.type=='htSwine'and a.timer<9 then b.phase='檐下落座';return true end
  a.mode='rest';a.direction=p.restFacing;a.restUntil=w.tick+math.max(50,C.definitions.houses[b.type].workerRestTicks or 50);a.timer=0
  return true
 elseif a.mode=='rest'then
  b.phase='休息 · '..(rests[p.rest]or p.rest)
  if w.tick>=a.restUntil and have(w,b,r)then
   if p.restAperture then a.mode='restReturn';a.timer=0
   elseif outdoors then a.mode='hidden';return false
   elseif b.type=='htSwine'then a.mode='rise';a.timer=0
   else beginWork(w,b,a,r)end
  end
  return true
 elseif a.mode=='rise'then
  b.phase='起身返回料架'
  if a.timer>=9 then beginWork(w,b,a,r)end
  return true
 elseif a.mode=='restReturn'then
  b.phase='屋内返回作业间'
  if a.timer>=6 then a.x,a.y=p.walkToWindow[1],p.walkToWindow[2];a.mode='idle';if p.routes then a.anchorKey='door'end end
  return true
 elseif a.mode=='work'then
  a.carryWare=nil;a.direction=p.facing
  if b.enabled==false then rest(w,b,a);return true end
  if not r then
   b.phase='值守 · '..(duties[p.work]or p.work);a.serviceTicks=(a.serviceTicks or 0)+1
   if a.serviceTicks%100==0 and p.rest~='none'then rest(w,b,a)end
   return true
  end
  return false
 end
 if outdoors then
  if have(w,b,r)then a.mode='hidden';return false end
  rest(w,b,a);return true
 end
 if have(w,b,r)then beginWork(w,b,a,r)else rest(w,b,a)end
 return true
end
function M.Process(w,b,u,elapsed)
 if not M.Applies(b)then return end
 if(b.type=='htSwine'or b.type=='htStables')and elapsed==30 and not b.workflowInputsConsumed then
  local r=C.Recipe(b)
  for ware,n in pairs(r.inputs)do assert(Book.Consume(w.book,b.workflowInputAccount or inside(b),ware,n,'畜栏喂养'))end
  b.workflowInputsConsumed=true
  b.beastCursor=b.beastCursor%#b.beasts+1;local beast=b.beasts[b.beastCursor]
  beast.age=math.min(4,beast.age+1);if beast.age>=4 then b.readyBeast=b.beastCursor end
  w.metrics.feeds=(w.metrics.feeds or 0)+1
 end
end
function M.Service(w,b)
 local u=w.units[b.designPersonId];M.BeforeWork(w,b,u,nil)
end
function M.Resolve(w,b)
 local u=w.units[b.workerId or b.designPersonId];local a=b.workflowActor
 local present=u and u.alive and u.inBuildingId==b.id and not u.inDoorway
 return{definition=definition(b),actor=a,person=u,present=not not present,
  active=present and a and a.mode=='work'and b.enabled~=false,
  rest=present and a and(a.mode=='rest'or a.mode=='insideRest'),clock=w.tick,elapsed=b.task and b.task.elapsed or 0}
end
function M.ActorVisible(a)
 return a and not({hidden=true,restPortal=true,restReturn=true,insidePortal=true,insideRest=true,insideReturn=true,workPortal=true,returnPortal=true,livestockHandoff=true,offDuty=true})[a.mode]
end
return M
