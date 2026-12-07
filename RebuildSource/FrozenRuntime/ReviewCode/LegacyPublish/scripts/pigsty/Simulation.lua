-- Engine-free interaction demo. Real project recipe/growth rules and StockBook.
-- The demo owns an isolated ledger; it never reads/writes a player's save.
local Book=require('reborn.StockBook')
local Definitions=require('data.Definitions')
local A=require('pigsty.Assets')
local Seat=require('pigsty.Seat')
local Feed=require('pigsty.FeedAction')
local S={tickSeconds=.1}
local feedX=A.anchors.feed[1]
local feedY=A.anchors.feed[2]
local seat=Seat.Definition()
local house=Definitions.houses.htSwine
local recipe=house.recipes[1]
local names={approach='走向正门',enter='进入小屋',load='屋内取粮',exitSide='从侧门进入畜栏',
 feed='向食槽添粮',tend='巡视 · 猪群进食',collect='牵引成熟生猪',returnSide='返回侧门',
 process='屋内整理出栏物资',exitFront='走出正门',restWalk='走向檐下长凳',rest='坐下喝水',
 waitGrain='休息 · 等待粮食',waitCapacity='休息 · 等待脚夫取货',disabled='休息 · 已停工',
 seatTurn='座前转身',seatBack='面向前方退到座边',seatLower='屈膝 · 坐下',seatRise='起身',seatLeave='离开座位'}
local function event(w,kind,text)
 w.events[#w.events+1]={tick=w.tick,kind=kind,text=text}
 if #w.events>100 then table.remove(w.events,1)end
end
local function stock(w,account,ware)return w.book.accounts[account].stock[ware]or 0 end
S.Stock=stock
local function setPhase(w,phase)
 w.worker.phase=phase;w.worker.timer=0
 event(w,'phase',names[phase]or phase)
end
local function route(a,points,after)
 a.route={};for _,p in ipairs(points)do a.route[#a.route+1]={p[1],p[2]}end
 a.after=after;a.moving=true;a.visible=true
end
local function advance(a)
 if not a.route or #a.route==0 then a.moving=false;return true end
 local p=a.route[1];local dx,dy=p[1]-a.x,p[2]-a.y
 local speed=a.phase=='seatBack'and seat.backSpeed or a.speed
 if math.abs(dx)>.001 then
  local step=math.min(math.abs(dx),speed)*(dx>0 and 1 or-1)
  a.x=a.x+step;a.distance=a.distance+math.abs(step);a.direction=dx>0 and'E'or'W'
 elseif math.abs(dy)>.001 then
  local step=math.min(math.abs(dy),speed)*(dy>0 and 1 or-1)
  a.y=a.y+step;a.distance=a.distance+math.abs(step);a.direction=dy>0 and'S'or'N'
 end
 if math.abs(a.x-p[1])+math.abs(a.y-p[2])<.001 then
  a.x,a.y=p[1],p[2];table.remove(a.route,1)
 end
 a.moving=#a.route>0
 if Seat.IsArc(a)then a.direction=seat.facing end
 return not a.moving
end
local function workerRoute(w,phase,points,after)
 setPhase(w,phase);route(w.worker,points,after)
end
local function walkToSeat(w)
 local a=w.worker
 workerRoute(w,'restWalk',{{a.x,seat.approach[2]},seat.approach},'seatTurn')
end
local function rest(w)
 if not w.worker.visible then w.worker.x,w.worker.y=160,205 end
 w.worker.visible=true;w.worker.carry=false;w.worker.leading=nil
 workerRoute(w,'exitFront',{{160,205},{160,231}},'restWalk')
end
local function available(w)
 if not w.enabled then return'disabled'end
 for ware,count in pairs(recipe.outputs)do
  if stock(w,'house',ware)+count>5 then return'waitCapacity'end
 end
 if Book.Available(w.book,'house','wtCorn')<recipe.inputs.wtCorn then return'waitGrain'end
 return nil
end
local function begin(w)
 local why=available(w)
 if why then
  if w.worker.seated then setPhase(w,why)else walkToSeat(w)end
  return
 end
 if w.worker.seated then setPhase(w,'seatRise');return end
 w.worker.target=nil;w.workTicks=0;w.feed=0
 workerRoute(w,'approach',{{160,w.worker.y},{160,231}},'enter')
end
local function finishProduction(w)
 -- Output is created once, only after the complete recipe and a mature animal.
 local target=w.worker.target
 if target and w.pigs[target].age>=house.beastGrowth.readyAge then
  for ware,count in pairs(recipe.outputs)do
   assert(Book.Introduce(w.book,'house',ware,count,'猪圈成熟牲畜完成出栏整理'))
  end
  w.pigs[target].age=0;w.pigs[target].harvested=false
  w.batches=w.batches+1;event(w,'output','出栏完成：生猪 +1，生皮 +1')
 end
 w.worker.target=nil;rest(w)
end
function S.New(options)
 options=options or{}
 local w={tick=0,book=Book.New(),worker={x=160,y=254,direction='N',distance=0,speed=1.6,visible=true,
  phase='approach',timer=0,moving=false,carry=false,route={},seated=false},
  courier={x=160,y=310,direction='N',distance=0,speed=1.6,visible=false,phase='idle',timer=0,route={}},
  enabled=true,transport=true,paused=false,feed=0,workTicks=0,batches=0,rng=5,events={},pigs={},
  delivered=0,exported=0,consumed=0,selected=1,seatOwner=false}
 for id,kind in pairs({house='building',warehouse='warehouse',worker='cargo',porter='cargo',trough='storage'})do assert(Book.Open(w.book,id,kind))end
 if (options.grain or 3)>0 then assert(Book.Introduce(w.book,'house','wtCorn',options.grain or 3,'猪圈检阅初始存粮'))end
 if (options.warehouseGrain or 8)>0 then assert(Book.Introduce(w.book,'warehouse','wtCorn',options.warehouseGrain or 8,'检阅仓库初始存粮'))end
 for i,p in ipairs(A.pigHomes)do
  w.pigs[i]={x=p[1],y=p[2],homeX=p[1],homeY=p[2],direction=i%2==0 and'W'or'E',
   age=(options.ages or{3,2,1,0,2})[i],distance=0,eating=false,harvested=false}
 end
 event(w,'start','独立检阅档：5 个生长槽，粮食由脚夫补给')
 begin(w);return w
end
local function walkPigs(w)
 local eating=w.worker.phase=='feed'or w.worker.phase=='tend'
 for i,p in ipairs(w.pigs)do
  if p.harvested and w.worker.target==i and w.worker.visible then
   local dx,dy=w.worker.x-p.x,w.worker.y-p.y
   if math.abs(dx)>17 then
    local delta=math.min(math.abs(dx)-17,1.5)*(dx>0 and 1 or-1)
    p.x=p.x+delta;p.distance=p.distance+math.abs(delta);p.direction=dx>0 and'E'or'W'
   elseif math.abs(dy)>16 then
    local delta=math.min(math.abs(dy)-16,1.5)*(dy>0 and 1 or-1)
    p.y=p.y+delta;p.distance=p.distance+math.abs(delta);p.direction=dy>0 and'S'or'N'
   end
  elseif not p.harvested then
   local targetX,targetY=p.homeX,p.homeY
   if eating then targetX=280+(i-1)%3*35;targetY=i<=3 and 190 or 230 end
   local dx,dy=targetX-p.x,targetY-p.y;p.eating=false
   if math.abs(dx)>.2 then
    local delta=math.min(math.abs(dx),.65)*(dx>0 and 1 or-1);p.x=p.x+delta;p.distance=p.distance+math.abs(delta);p.direction=dx>0 and'E'or'W'
   elseif math.abs(dy)>.2 then
    local delta=math.min(math.abs(dy),.65)*(dy>0 and 1 or-1);p.y=p.y+delta;p.distance=p.distance+math.abs(delta);p.direction=dy>0 and'S'or'N'
   elseif eating then p.direction='N';p.eating=true
   elseif w.tick%80==i*8 then p.direction=p.direction=='W'and'E'or'W'end
  end
 end
end
local function moveWorker(w)
 local a=w.worker
 if a.moving then
  if advance(a)then
   local nextPhase=a.after;setPhase(w,nextPhase)
   if nextPhase=='enter'then route(a,{{160,205}},'load')
   elseif nextPhase=='load'then a.visible=false
   elseif nextPhase=='feed'then a.direction='E';w.workTicks=0
   elseif nextPhase=='returnSide'then
    if a.target then w.pigs[a.target].harvested=true end
    route(a,{{feedX,a.y},{242,a.y},{242,194}},'process')
   elseif nextPhase=='process'then a.visible=false
   elseif nextPhase=='restWalk'then walkToSeat(w)
   elseif nextPhase=='seatTurn'then
    assert(not w.seatOwner or w.seatOwner=='worker');w.seatOwner='worker';a.direction=seat.facing
   elseif nextPhase=='seatLower'then a.direction=seat.facing
   elseif nextPhase=='resume'then w.seatOwner=false;begin(w)
   end
  end
  return
 end
 a.timer=a.timer+1
 if a.phase=='seatTurn'and a.timer>=seat.turnTicks then
  workerRoute(w,'seatBack',{seat.align},'seatLower');a.direction=seat.facing
 elseif a.phase=='seatLower'and a.timer>=seat.lowerTicks then
  a.seated=true;setPhase(w,'rest');a.direction=seat.facing
 elseif a.phase=='seatRise'and a.timer>=seat.riseTicks then
  a.seated=false;workerRoute(w,'seatLeave',{seat.approach},'resume');a.direction=seat.facing
 elseif a.phase=='load'and a.timer>=12 then
  local claim=Book.Reserve(w.book,'house','trough','wtCorn',recipe.inputs.wtCorn)
  if not claim then rest(w);return end
  assert(Book.Pickup(w.book,claim,'worker'));a.claim=claim;a.carry=true
  a.x,a.y=232,194
  workerRoute(w,'exitSide',{{242,194},{feedX,194},{feedX,feedY}},'feed')
 elseif a.phase=='feed'then
  w.workTicks=w.workTicks+1;w.feed=Feed.Fill(a.timer)
  if a.timer==Feed.FullTick()then
   assert(Book.Deliver(w.book,a.claim));a.claim=nil;a.carry=false
   assert(Book.Consume(w.book,'trough','wtCorn',recipe.inputs.wtCorn,'按原配方喂养一次'))
   w.consumed=w.consumed+recipe.inputs.wtCorn
   -- Force a floating multiplication before modulo: identical in 32/64-bit Lua.
   w.rng=math.floor((w.rng*48271.0)%2147483647);local target=w.rng%house.beastGrowth.slots+1
   w.pigs[target].age=math.min(house.beastGrowth.readyAge,w.pigs[target].age+house.beastGrowth.feedIncrement)
   event(w,'feed','粮食 -1；第 '..target..' 槽成长一级')
  end
  if a.timer>=Feed.EndTick()then setPhase(w,'tend')end
 elseif a.phase=='tend'then
  w.workTicks=w.workTicks+1;w.feed=math.max(0,4-math.floor(a.timer/55))
  if w.workTicks>=recipe.ticks then
   local ready
   for i,p in ipairs(w.pigs)do if p.age>=house.beastGrowth.readyAge then ready=i;break end end
   w.feed=0
   if ready then
    a.target=ready;local p=w.pigs[ready]
    workerRoute(w,'collect',{{feedX,218},{p.x,218}},'returnSide')
   else workerRoute(w,'returnSide',{{242,194}},'process')end
  end
 elseif a.phase=='process'and a.timer>=18 then finishProduction(w)
 elseif a.phase=='rest'and a.timer>=(house.workerRestTicks or 50)then begin(w)
 elseif (a.phase=='waitGrain'or a.phase=='waitCapacity'or a.phase=='disabled')and a.timer%10==0 then
  if not available(w)then begin(w)else a.phase=available(w)end
 end
end
local function courier(w)
 local a=w.courier
 if a.moving then
  if advance(a)then
   a.phase=a.after;a.timer=0
   if a.phase=='inside'then a.visible=false
   elseif a.phase=='arrived'then
    if a.job=='export'then assert(Book.Deliver(w.book,a.claim));w.exported=w.exported+1;event(w,'export','物资已送达仓库')end
    a.phase='idle';a.visible=false;a.claim=nil;a.job=nil
   end
  end
  return
 end
 a.timer=a.timer+1
 if a.phase=='inside'and a.timer>=10 then
  a.phase='leave';a.visible=true
  if a.job=='supply'then
   assert(Book.Deliver(w.book,a.claim));w.delivered=w.delivered+1;event(w,'delivery','脚夫进屋交付粮食 +1')
  else
   assert(Book.Pickup(w.book,a.claim,'porter'));event(w,'pickup','脚夫进屋取货 '..a.ware)
  end
  route(a,{{160,231},{160,310}},'arrived')
 elseif a.phase=='idle'and w.transport and w.tick%10==0 then
  local ware
  for _,item in ipairs({'wtPig','wtSkin'})do if Book.Available(w.book,'house',item)>0 then ware=item;break end end
  local claim
  if ware then
   claim=Book.Reserve(w.book,'house','warehouse',ware,1);a.job='export'
  elseif Book.Available(w.book,'warehouse','wtCorn')>0 and stock(w,'house','wtCorn')+(w.book.accounts.house.incoming.wtCorn or 0)<5 then
   ware='wtCorn';claim=Book.Reserve(w.book,'warehouse','house',ware,1);a.job='supply'
   assert(Book.Pickup(w.book,claim,'porter'))
  end
  if claim then
   a.claim=claim;a.ware=ware;a.x,a.y=160,310;a.phase='approach';a.visible=true
   route(a,{{160,231},{160,205}},'inside')
  end
 end
end
function S.Step(w)
 w.tick=w.tick+1;moveWorker(w);walkPigs(w);courier(w)
 assert(Book.Check(w.book))
end
function S.Status(w)return names[w.worker.phase]or w.worker.phase end
function S.Progress(w)return math.min(1,w.workTicks/recipe.ticks)end
function S.Seek(w,phase,maxTicks)
 for _=1,maxTicks or 4000 do
  if w.worker.phase==phase then return true end
  S.Step(w)
 end
 return false
end
function S.Action(w,kind)
 if kind=='pause'then w.paused=not w.paused
 elseif kind=='step'then w.paused=true;S.Step(w)
 elseif kind=='work'then w.enabled=not w.enabled;event(w,'control',w.enabled and'恢复接单'or'本轮完成后停工')
 elseif kind=='transport'then w.transport=not w.transport;event(w,'control',w.transport and'脚夫恢复运输'or'脚夫完成在途任务后停运')
 elseif kind=='grain'then assert(Book.Introduce(w.book,'warehouse','wtCorn',5,'检阅按钮补充仓库粮食'));event(w,'supply','仓库增加 5 粮，等待脚夫搬运')end
end
function S.Check(w)return Book.Check(w.book)end
return S
