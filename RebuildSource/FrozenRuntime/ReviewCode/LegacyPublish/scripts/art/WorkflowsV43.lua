-- Pixel Tuoid-style state presentation: walk, hold a whole pose, small effects.
local D=require('data.WorkflowsV43')
local Art=require('data.WorkflowArtV43')
local P=require('art.Draw')
local Space=require('reborn.Space')
local Flow=require('reborn.Workflow43')
local C=require('reborn.Catalog')
local M={}
local Sawmill=require('art.SawmillV44')
Art.buildings.htSawmill.bounds=require('data.SawmillV44').bounds
local dirs={W=0,E=1,S=2,N=3}
local function doorOpen(w,b)
 local a=b.workflowActor
 if a and({restPortal=true,restReturn=true,insidePortal=true,insideReturn=true,workPortal=true,returnPortal=true,livestockHandoff=true})[a.mode]then return true end
 local worker=w.units[b.workerId or b.designPersonId]
 if worker and worker.inDoorway then return true end
 for _,id in ipairs(w.carriers or{})do local u=w.units[id];local d=u.job and u.job.door
  if d and d.buildingId==b.id then return true end
 end
 return false
end
function M.Applies(b)return Flow.Applies(b)end
function M.Items(b)return{{kind='building',entity=b,layer='workflow43',depth=b.entrance.y-.46}}end
local function projected(e,y)
 local p=e.projection;if not p or y>=p.pivot then return y end
 if y>=p.eave then return p.pivot+(y-p.pivot)*p.wall end
 return p.pivot+(p.eave-p.pivot)*p.wall+(y-p.eave)*p.roof
end
local function origin(v,b)
 local p=D.buildings[b.type];local door=Space.Door(v.world.spatial.buildings[b.id]);local x,y=v.project(door.x,door.y)
 return x-p.door[1]*v.zoom,y-p.door[2]*v.zoom
end
local function stock(w,b,ware)
 return(b.inventory or{})[ware]or 0
end
local function whole(v,p,e,a,state,x,y,z,w)
 local py=projected(e,a.y);local px=x+a.x*z;py=y+py*z
 if a.mode=='work'and p.workViaDoor then px=x+p.workFeet[1]*z;py=y+projected(e,p.workFeet[2])*z end
 if a.mode=='rest'and e.restPlacement then px=x+e.restPlacement.x*z;py=y+e.restPlacement.y*z end
 if a.mode=='walk'then
  local f=math.floor((a.distance or 0)/8)%4;local row=dirs[a.direction]or 2
  P.Slice(v,'art/people-clarity-v14/'..p.role..'.png',f*64,row*64,64,64,256,256,px-32*z,py-56*z,64*z,64*z)
 elseif a.mode=='work'or a.mode=='rest'then
  local which=a.mode=='work'and'work'or'rest';local clock=a.mode=='work'and(state.elapsed>0 and state.elapsed or state.clock)or a.timer or 0
  local f=math.floor(clock/6)%2+1
  local paths=e[which]
  if paths then P.Sprite(v,paths[f],px-32*z,py-56*z,64*z,64*z)end
 else
  P.Slice(v,'art/people-clarity-v14/'..p.role..'-idle.png',(dirs[a.direction]or 2)*64,0,64,64,256,64,px-32*z,py-56*z,64*z,64*z)
 end
 if a.carryWare then
  local prop=require('data.BuildingScenesV35').props[a.carryWare]
  if prop then P.Sprite(v,prop.path,px+3*z,py-20*z,prop.w*.4*z,prop.h*.4*z)end
 end
end
local Legacy=require('data.BuildingInteractionsV34')
local fireKinds={htBakery=true,htIronSmithy=true,htMetallurgists=true,htWeaponSmithy=true,htArmorSmithy=true,htSaltWorks=true,htBrewery=true}
local function effect(v,p,e,s,x,y,z)
 if not s.active then return end
 local cx,cy=x+p.contact[1]*z,y+projected(e,p.contact[2])*z;local tick=s.elapsed
 local chips=p.work=='saw'or p.work=='chisel'or p.work=='hammer'or p.work=='plane'or p.work=='scrape'or p.work=='pick'
 if chips and tick%12>=5 and tick%12<=8 then
  for i=1,3 do P.Rect(v.vg,cx+(i*3-6)*z,cy-(tick%12-5+i%2*2)*z,z,z,p.work=='hammer'and{240,186,81}or{188,148,87})end
 end
 if fireKinds[p.id]then
  local fires={};if p.legacy.fire then fires[#fires+1]=p.legacy.fire end
  for _,fp in ipairs(p.legacy.additionalFires or{})do fires[#fires+1]=fp end
  local image=Legacy.effects.fire;local f=12+math.floor(s.elapsed/2)%24;local size=p.legacy.fireSize or 18
  for _,fp in ipairs(fires)do
   local fx,fy=x+fp[1]*z,y+projected(e,fp[2])*z
   P.Slice(v,image.path,f%image.columns*image.cell,math.floor(f/image.columns)*image.cell,image.cell,image.cell,
    image.columns*image.cell,image.rows*image.cell,fx-size*z/2,fy-size*z,size*z,size*z)
  end
  local chimney=p.legacy.chimney or p.legacy.fire or p.contact
  local smokeX,smokeY=x+chimney[1]*z,y+projected(e,chimney[2])*z
  for i=0,2 do local t=(s.clock+i*13)%36/36
   P.Rect(v.vg,smokeX+(i*2-2)*z,smokeY-(6+t*20)*z,2*z,2*z,{170,169,149,math.floor(100*(1-t))})
  end
 end
 if(p.work=='stir'or p.work=='knead')and tick%12<5 then
  for i=1,2 do P.Rect(v.vg,cx+(i*4-6)*z,cy-(tick%12+i)*z,z,z,{224,209,160})end
 end
end
local function pigsty(v,b,w,x,y,z,s)
 local e=Art.buildings[b.type]
 local A=require('pigsty.Assets');local function sprite(name)
  local replacement=e.pigstyStatic and e.pigstyStatic[name]
  if replacement then P.Sprite(v,replacement.path,x,y+replacement.offsetY*z,replacement.w*z,replacement.h*z);return end
  local a=A.files[name];if not a then return end;local anchor=a.anchor or{0,0}
  if a.atlas then local r=a.atlas;P.Slice(v,a.path,r[1],r[2],r[3],r[4],r[5],r[6],x-anchor[1]*z,y-anchor[2]*z,a.w*z,a.h*z)
  else P.Sprite(v,a.path,x-anchor[1]*z,y-anchor[2]*z,a.w*z,a.h*z)end
 end
 sprite('floor');sprite('loading-floor');sprite('fence-rear');sprite('cabin')
 sprite(doorOpen(w,b)and'door-open'or'door-closed');sprite('grain-stock-'..math.min(5,b.inventory.wtCorn or 0))
 sprite('hide-stock-'..math.min(5,b.inventory.wtSkin or 0));sprite('trough')
 local feed=b.task and math.min(4,math.floor(math.max(0,s.elapsed-6)/6))or 0;if feed>0 then sprite('feed-'..feed)end
 sprite('bench-back')
 local nodes={};local function add(d,fn)nodes[#nodes+1]={d=d,fn=fn}end
 for i,beast in ipairs(b.beasts or{})do local bi=i;local age=math.min(4,beast.age)
  local px=244+(bi%3)*27;local py=projected(e,201+math.floor(bi/3)*24)
  add(py,function()local a=A.files['pig-'..age..'-W-'..(math.floor(w.tick/12+bi)%2)]
   if a then local at=a.anchor or{0,0};local r=a.atlas
    if r then P.Slice(v,a.path,r[1],r[2],r[3],r[4],r[5],r[6],x+(px-at[1])*z,y+(py-at[2])*z,a.w*z,a.h*z)
    else P.Sprite(v,a.path,x+(px-at[1])*z,y+(py-at[2])*z,a.w*z,a.h*z)end
   end
  end)
 end
 local a=s.actor
 if s.present and Flow.ActorVisible(a)then
  add(a.mode=='work'and 180.2 or a.y,function()
   local name
   if a.mode=='work'then name=s.elapsed<40 and('breeder-E-feed-'..require('pigsty.FeedAction').Stage(s.elapsed))or'breeder-E-idle'
   elseif a.mode=='rest'then name='breeder-tea'..((a.timer or 0)%65>=10 and(a.timer or 0)%65<24 and 1 or 0)
   elseif a.mode=='restStart'or a.mode=='rise'then
    local f=a.mode=='restStart'and math.min(8,math.floor((a.timer or 0)/3)*3+2)or math.max(1,8-math.floor((a.timer or 0)/3)*3)
    name='breeder-seated-sit-'..f
   else name='breeder-'..(a.direction or'S')..'-'..(a.mode=='walk'and('walk'..math.floor(a.distance/4)%4)or'idle')end
   local d=A.files[name];if not d then d=A.files['breeder-E-feed-pour']end
   local at=d.anchor or{32,56};local r=d.atlas
   local py=projected(e,a.y)
   if r then P.Slice(v,d.path,r[1],r[2],r[3],r[4],r[5],r[6],x+(a.x-at[1])*z,y+(py-at[2])*z,d.w*z,d.h*z)
   else P.Sprite(v,d.path,x+(a.x-at[1])*z,y+(py-at[2])*z,d.w*z,d.h*z)end
  end)
 end
 for i=1,math.min(2,b.inventory.wtPig or 0)do
  local index=i;add(239+index,function()
   local d=A.files['pig-4-W-0'];local at=d.anchor or{0,0}
   local px,py=202+(index-1)*12,237-(index-1)*11
   P.Sprite(v,d.path,x+(px-at[1])*z,y+(py-at[2])*z,d.w*z,d.h*z)
  end)
 end
 table.sort(nodes,function(a,b)return a.d<b.d end);for _,n in ipairs(nodes)do n.fn()end
 if s.active and require('pigsty.FeedAction').IsPouring(s.elapsed)then
  local f=A.actions.feed
  for i=0,2 do local t=((s.elapsed+i*2)%8)/7
   P.Rect(v.vg,x+(252+f.emitter[1]+(f.landing[1]-f.emitter[1])*t)*z,
    y+projected(e,176+f.emitter[2]+(f.landing[2]-f.emitter[2])*t-math.sin(t*math.pi)*2)*z,z,z,{223,188,107})
  end
 end
 sprite('bench-front');sprite('loading-front');sprite('fence-front-closed')
end
local function dining(v,b,w,p,e,x,y,z)
 local tableArt=Art.diningTable;if not tableArt or not b.diners then return end
 local function guest(i)
  local u=w.units[b.diners[i]];if not u or not u.alive then return end
  local slot=p.legacy.seats[i];local direction=slot[3];local feet=direction=='N'and 282 or 254
  local px,py=x+slot[1]*z,y+projected(e,feet)*z
  local served=(b.diningServed or{})[i];local eating=served and w.tick-served.tick<50
  local f=eating and math.floor((w.tick-served.tick)/7)%2+1 or 1
  local pose=Art.diners[u.type]and Art.diners[u.type][direction]
  if pose then P.Sprite(v,pose[f],px-32*z,py-56*z,64*z,64*z)end
 end
 local function bench(y0)
  local yy=y+projected(e,y0)*z
  P.Rect(v.vg,x+210*z,yy-8*z,126*z,3*z,{155,107,56})
  P.Rect(v.vg,x+214*z,yy-5*z,3*z,9*z,{83,59,37});P.Rect(v.vg,x+329*z,yy-5*z,3*z,9*z,{83,59,37})
 end
 bench(254);for i=1,3 do guest(i)end
 P.Sprite(v,tableArt.path,x+tableArt.position[1]*z,y+projected(e,tableArt.position[2])*z,tableArt.w*z,tableArt.h*z)
 bench(282);for i=4,6 do guest(i)end
 for i,served in pairs(b.diningServed or{})do if w.tick-served.tick<50 then
  local slot=p.legacy.seats[i];local yy=slot[3]=='S'and 251 or 260
  local px,py=x+slot[1]*z,y+projected(e,yy)*z
  P.Rect(v.vg,px-4*z,py-z,8*z,2*z,{215,194,145});P.Rect(v.vg,px-3*z,py-2*z,6*z,z,{154,110,58})
 end end
end
function M.Draw(v,b,w)
 local p=D.buildings[b.type];local e=Art.buildings[b.type];local s=Flow.Resolve(w,b);local x,y=origin(v,b);local z=v.zoom
 if b.type=='htSwine'then pigsty(v,b,w,x,y,z,s);return end
 if b.type=='htSawmill'then Sawmill.Draw(v,b,w,x,y,z,s,doorOpen(w,b));return end
 P.Sprite(v,e.base,x,y,p.canvas[1]*z,p.canvas[2]*z)
 if e.doorOpen and doorOpen(w,b)then P.Sprite(v,e.doorOpen,x,y,p.canvas[1]*z,p.canvas[2]*z)end
 for _,slot in ipairs(e.storage or{})do local paths=slot.levels
  local count=stock(w,b,slot.ware)
  if paths and #paths>0 and count>0 then P.Sprite(v,paths[math.min(#paths,count)],x,y,p.canvas[1]*z,p.canvas[2]*z)end
 end
 local bench=w.book.accounts['work:'..b.id];local ware
 if bench and s.active then for k,n in pairs(bench.stock)do if n>0 then ware=k;break end end end
 if ware and b.type~='htStables'then
  if ware=='wtPig'then ware='wtRawMeat'end
  local prop=require('data.BuildingScenesV35').props[ware]
  if prop then P.Sprite(v,prop.path,x+(p.contact[1]-prop.w*.4)*z,y+(projected(e,p.contact[2]+6)-prop.h*.8)*z,prop.w*.8*z,prop.h*.8*z)end
 end
 local a=s.actor
 if s.present and Flow.ActorVisible(a)then whole(v,p,e,a,s,x,y,z,w)end
 effect(v,p,e,s,x,y,z)
 if p.legacy.rotor then
  local fp=p.legacy.rotor;local rotor=Legacy.props['rotor'..math.floor((b.visualWorkTicks or 0)/2)%4]
  local size=p.legacy.rotorSize or 72
  if rotor then P.Sprite(v,rotor.path,x+(fp[1]-size/2)*z,y+(projected(e,fp[2])-size/2)*z,size*z,size*z)end
 end
 if p.legacy.bucket then
  local fp=p.legacy.bucket;local pulley=p.legacy.pulley;local by=fp[2]+(s.active and math.sin(s.elapsed*.2)*8 or 0)
  local bucket=Legacy.props.bucket
  if pulley then P.Line(v.vg,x+pulley[1]*z,y+projected(e,pulley[2])*z,x+fp[1]*z,y+projected(e,by-8)*z,{91,65,41},z)end
  if bucket then P.Sprite(v,bucket.path,x+(fp[1]-11)*z,y+(projected(e,by)-11)*z,22*z,22*z)end
 end
 if s.rest and e.windowFront then P.Sprite(v,e.windowFront,x,y,p.canvas[1]*z,p.canvas[2]*z)end
 if e.workFront then P.Sprite(v,e.workFront,x,y,p.canvas[1]*z,p.canvas[2]*z)end
 if b.type=='htInn'then dining(v,b,w,p,e,x,y,z)end
 if b.type=='htStables'then
  local props=require('data.BuildingScenesV35').props
  local stalls={{203,296},{199,323},{197,347},{233,347},{269,347}}
  for i,point in ipairs(stalls)do
   local beast=(b.beasts or{})[i];local prop=props['horse'..(i%2==0 and'E'or'W')..(math.floor(w.tick/14+i)%2)]
   if prop and beast then
    local scale=.65+beast.age*.075
    P.Sprite(v,prop.path,x+(point[1]-prop.w*scale/2)*z,y+(projected(e,point[2])-prop.h*scale)*z,prop.w*scale*z,prop.h*scale*z)
   end
  end
  if e.frontFence then P.Sprite(v,e.frontFence,x,y,p.canvas[1]*z,p.canvas[2]*z)end
  for i=1,math.min(2,b.inventory.wtHorse or 0)do
   local prop=props.horseW0
   if prop then P.Sprite(v,prop.path,x+(238-(i-1)*35-prop.w*.5)*z,y+(projected(e,374)-prop.h)*z,prop.w*z,prop.h*z)end
  end
 end
end
function M.Outdoor(v,u,w,resolved,x,y,z)
 local b=u.workplaceId and w.buildings[u.workplaceId]
 if not b or not M.Applies(b)or resolved.action=='walk'or resolved.action=='carry'or(u.action~='work'and u.action~='plant')then return false end
 local e=Art.buildings[b.type];if not e or not e.work then return false end
 local p=D.buildings[b.type];local reverse=(u.direction=='W'and p.facing=='E')or(u.direction=='E'and p.facing=='W')
 local frame=math.floor((b.task and b.task.elapsed or w.tick)/6)%2+1
 local path=reverse and e.oppositeWork and e.oppositeWork[frame]or e.work[frame]
 P.Sprite(v,path,x-32*z,y-56*z,64*z,64*z)
 local tick=b.task and b.task.elapsed or w.tick
 if b.type=='htWoodcutters'or b.type=='htQuarry'then
  local p0=b.workerJob and b.workerJob.treePlan
  if tick%12>=5 and tick%12<=8 then
   local cx,cy=p0 and x+(p0.contactX-u.x)*40*z or x+(u.direction=='W'and-18 or 18)*z,
    p0 and y+(p0.contactY-u.y)*40*z or y-18*z
   for i=1,3 do P.Rect(v.vg,cx+(i-2)*3*z,cy-(tick%12-5+i%2*2)*z,z,z,{188,148,87})end
  end
 elseif b.type=='htFishermans'and b.sourceId then
  local source=w.resources[b.sourceId];local sign=u.direction=='W'and-1 or 1
  local tipX,tipY=x+sign*51*z,y-33*z
  P.Line(v.vg,x+sign*14*z,y-18*z,tipX,tipY,{123,84,47},z)
  local fx,fy=x+(source.x-u.x)*40*z,y+(source.y-u.y)*40*z
  P.Line(v.vg,tipX,tipY,fx,fy,{198,190,151},z);P.Rect(v.vg,fx-z,fy-z,2*z,2*z,{195,104,65})
 end
 return true
end
return M
