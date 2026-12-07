-- One painter contract for floor, contact-sorted objects, and authored fronts.
local A=require('pigsty.Assets')
local S=require('pigsty.Simulation')
local P=require('art.Draw')
local Seat=require('pigsty.Seat')
local Feed=require('pigsty.FeedAction')
local R={}
local function sprite(v,name,x,y)
 local d=assert(A.files[name],name)
 local anchor=d.anchor or{0,0}
 local px,py=math.floor(x-anchor[1]),math.floor(y-anchor[2])
 if d.atlas then local a=d.atlas;P.Slice(v,d.path,a[1],a[2],a[3],a[4],a[5],a[6],px,py,d.w,d.h)
 else P.Sprite(v,d.path,px,py,d.w,d.h)end
end
local function personPose(v,role,dir,pose,x,y,seatFrame)
 local name=role..'-'..dir..'-'..pose
 if pose:sub(1,3)=='tea'then
  sprite(v,role..'-'..pose,x,y)
 elseif seatFrame and seatFrame>0 then
  -- Complete authored frame: runtime never cuts a hole to replace an arm.
  sprite(v,role..'-seated-'..(pose=='drink'and'drink'or'sit')..'-'..seatFrame,x,y)
 else sprite(v,name,x,y)end
end
local function shadow(v,x,y,width)
 P.Rect(v.vg,x-width/2,y-1,width,2,{45,41,31,55})
 P.Rect(v.vg,x-width*.35,y+1,width*.7,1,{45,41,31,30})
end
local function person(v,w,a,role)
 local pose='idle';local frame=math.floor(a.distance/4)%4
 local seatFrame=role=='breeder'and Seat.Frame(a)or 0
 if a.moving then pose=(a.carry and'carry'or'walk')..frame
 elseif seatFrame>0 then
  local sipping=a.seated and(a.phase=='rest'or a.phase=='waitGrain'or a.phase=='waitCapacity'or a.phase=='disabled')
  if sipping then
   pose='tea'..(a.timer%65>=A.actions.tea.liftStart and a.timer%65<A.actions.tea.liftEnd and 1 or 0)
  else pose='sit0'end
 elseif a.phase=='feed'then pose=Feed.Pose(a.timer)end
 local dir=role=='breeder'and Seat.Facing(a)or a.direction
 shadow(v,a.x,a.y,18)
 personPose(v,role,dir,pose,a.x,a.y,seatFrame)
 if a.carry and a.phase~='feed'then
  local dx=a.direction=='W'and-7 or a.direction=='E'and 7 or 9
  local dy=12
  sprite(v,role=='breeder'and'feed-bowl'or'bucket',a.x+dx,a.y-dy)
 end
 if role=='porter'and a.claim then
  local claim=w.book.claims[a.claim]
  if claim and claim.state=='carried'then
   if claim.ware=='wtPig'then
    shadow(v,a.x+27,a.y-13,23);sprite(v,'pig-4-'..a.direction..'-'..(math.floor(a.distance/5)%2),a.x+27,a.y-13)
    P.Line(v.vg,a.x+7,a.y-18,a.x+20,a.y-22,{114,80,59},1)
   else sprite(v,claim.ware=='wtCorn'and'grain-unit'or'hide',a.x+11,a.y-18)end
  end
 end
end
function R.Draw(v,w)
 sprite(v,'ground',0,0);sprite(v,'floor',0,0);sprite(v,'loading-floor',0,0)
 local objects={};local order=0
 local function add(depth,fn)order=order+1;objects[#objects+1]={depth=depth,order=order,draw=fn}end
 add(132,function()sprite(v,'fence-rear',0,0)end)
 add(207,function()
  sprite(v,'cabin',0,0)
  local doorOpen=(w.worker.phase=='enter'or w.worker.phase=='load'or w.worker.phase=='exitFront')or w.courier.phase=='inside'or w.courier.phase=='leave'
  sprite(v,doorOpen and'door-open'or'door-closed',0,0)
  local n=math.min(S.Stock(w,'house','wtCorn'),A.storage.grain.capacity)
  sprite(v,A.storage.grain.prefix..n,0,0)
  n=math.min(S.Stock(w,'house','wtSkin'),A.storage.hide.capacity)
  sprite(v,A.storage.hide.prefix..n,0,0)
 end)
 add(180,function()sprite(v,'trough',0,0);if w.feed>0 then sprite(v,'feed-'..w.feed,0,0)end end)
 add(Seat.Definition().sortRow-.2,function()sprite(v,'bench-back',0,0)end)
 for _,p in ipairs(A.staticProps or{})do local prop=p;add(prop.depth,function()sprite(v,prop.name,prop.feet[1],prop.feet[2])end)end
 for i,p in ipairs(w.pigs)do
  if not p.harvested then
   local pig,index=p,i
   add(pig.y,function()
    shadow(v,pig.x,pig.y,20+pig.age*2)
    local f=pig.eating and math.floor((w.tick+index*3)/6)%2 or math.floor(pig.distance/3)%2
    sprite(v,'pig-'..pig.age..'-'..pig.direction..'-'..f,pig.x,pig.y)
   end)
  end
 end
 local worker=w.worker
 if worker.visible then
  add(worker.phase=='feed'and A.actions.feed.sortRow or Seat.SortRow(worker),function()
   person(v,w,worker,'breeder')
   if worker.target and w.pigs[worker.target].harvested then
    local pig=w.pigs[worker.target];local px,py=pig.x,pig.y
    shadow(v,px,py,26)
    sprite(v,'pig-4-'..pig.direction..'-'..math.floor(pig.distance/5)%2,px,py)
    P.Line(v.vg,worker.x+7,worker.y-15,px-10,py-14,{114,80,59},1)
   end
  end)
  if worker.phase=='feed'and Feed.IsPouring(worker.timer)then
   add(A.actions.feed.sortRow+.1,function()
    local f=A.actions.feed;local sign=worker.direction=='W'and-1 or 1
    for i=0,2 do
     local t=((worker.timer+i*2)%8)/7
     local x=worker.x+sign*(f.emitter[1]+(f.landing[1]-f.emitter[1])*t)
     local y=worker.y+f.emitter[2]+(f.landing[2]-f.emitter[2])*t-math.sin(t*math.pi)*2
     P.Rect(v.vg,x,y,1,1,i==1 and{234,204,127}or{190,147,72})
    end
   end)
  end
 end
 if S.Stock(w,'house','wtPig')>0 then
  add(239,function()
   for i=1,math.min(2,S.Stock(w,'house','wtPig'))do
    sprite(v,'pig-4-'..(i==1 and'W'or'E')..'-0',202+(i-1)*12,237-(i-1)*11)
   end
  end)
 end
 if w.courier.visible then add(w.courier.y,function()person(v,w,w.courier,'porter')end)end
 add(Seat.Definition().sortRow+.2,function()sprite(v,'bench-front',0,0)end)
 add(247,function()sprite(v,'loading-front',0,0)end)
 add(256,function()sprite(v,'fence-front-closed',0,0)end)
 table.sort(objects,function(a,b)return a.depth==b.depth and a.order<b.order or a.depth<b.depth end)
 for _,o in ipairs(objects)do o.draw()end
 if v.debug then
  for name,point in pairs(A.anchors)do
   P.Rect(v.vg,point[1]-2,point[2]-2,5,5,{236,199,109})
   P.Text(v,point[1],point[2]+7,name,6,{255,236,175})
  end
  local s=Seat.Definition();local r=s.seatTop
  P.Line(v.vg,r[1],r[2],r[3],r[2],{225,204,124},1)
  P.Line(v.vg,r[1],r[4],r[3],r[4],{225,204,124},1)
  P.Rect(v.vg,s.hip[1]-1,s.hip[2]-1,3,3,{240,176,95})
 end
end
return R
