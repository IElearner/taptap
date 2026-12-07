-- Spatial scene graph: real floor contacts, cardinal arm rigs, separate stock
-- slots and contour components. No character is clipped to a room rectangle.
local D=require('data.BuildingScenesV35')
local Legacy=require('data.BuildingInteractionsV34')
local Scene=require('reborn.BuildingScene')
local C=require('reborn.Catalog')
local Space=require('reborn.Space')
local P=require('art.Draw')
local A={}
local dirs={W=0,E=1,S=2,N=3}
local names={wtTrunk='原木',wtTimber='木材',wtRawStone='毛石',wtStone='石材',wtCorn='谷物',wtFlour='面粉',wtBread='面包',wtSalt='盐',wtPig='生猪',wtRawMeat='鲜肉',wtSkin='生皮',wtBrine='卤水',wtWine='酒',wtGrapes='葡萄',wtCoal='煤',wtIronOre='铁矿石',wtGoldOre='金矿石',wtIron='铁锭',wtGold='金锭',wtLeather='皮革',wtLeatherArmor='皮甲',wtAxe='斧',wtSword='剑',wtIronArmor='铁甲',wtHorse='马',wtCopper='铜钱'}
local function primary(r)
 for _,name in ipairs({'wtTrunk','wtRawStone','wtPig','wtSkin','wtLeather','wtTimber','wtCorn','wtFlour','wtGrapes','wtIron','wtGoldOre','wtIronOre','wtBrine'})do if r and r.inputs[name]then return name end end
end
local function atlas(v,path,sx,sy,sw,sh,iw,ih,x,y,z)
 local id=P.Image(v,path,false);if id<=0 then return end
 nvgBeginPath(v.vg);nvgRect(v.vg,x,y,sw*z,sh*z)
 nvgFillPaint(v.vg,nvgImagePattern(v.vg,x-sx*z,y-sy*z,iw*z,ih*z,0,id,1));nvgFill(v.vg)
end
local function item(v,name,x,y,z,scale)
 local d=D.props[name];if not d then return end;scale=scale or 1
 P.Sprite(v,d.path,x-d.w*z*scale*.5,y-d.h*z*scale,d.w*z*scale,d.h*z*scale)
end
local function shadow(v,x,y,z,w)
 P.Rect(v.vg,x-w*z*.5,y-2*z,w*z,3*z,{28,24,15,67})
 P.Rect(v.vg,x-w*z*.35,y+z,w*z*.7,z,{28,24,15,35})
end
local function oldProp(v,name,x,y,size,angle)
 local d=Legacy.props[name];if not d then return end
 nvgSave(v.vg);nvgTranslate(v.vg,x,y);nvgRotate(v.vg,angle or 0)
 P.Sprite(v,d.path,-size*.5,-size*.5,size,size);nvgRestore(v.vg)
end
local function fx(v,name,frame,x,y,size)
 local d=Legacy.effects[name];if not d then return end
 frame=frame%(d.columns*d.rows)
 atlas(v,d.path,frame%d.columns*d.cell,math.floor(frame/d.columns)*d.cell,d.cell,d.cell,d.columns*d.cell,d.rows*d.cell,x-size*.5,y-size*.5,size/d.cell)
end
local grips={saw={12,34},hammer={32,51},ladle={52,15},knife={12,32},tongs={17,18},scraper={34,17},needle={39,24},plane={43,25},bucket={32,18},crucible={24,20},tray={32,49},spear={28,36},spyglass={23,35},brush={35,21},mug={32,32}}
local function tool(v,name,x,y,z,size,angle)
 local d=Legacy.props[name];if not d then return end;local g=grips[name]or{32,32}
 nvgSave(v.vg);nvgTranslate(v.vg,x,y);nvgRotate(v.vg,angle or 0)
 P.Sprite(v,d.path,-g[1]*size*z/64,-g[2]*size*z/64,size*z,size*z);nvgRestore(v.vg)
end
local function rigArm(v,role,dir,px,py,z,right,angle)
 local row=dirs[dir]or 2;local shoulder=right and 8 or-9
 nvgSave(v.vg);nvgTranslate(v.vg,px+shoulder*z,py-23*z);nvgRotate(v.vg,angle)
 atlas(v,D.people[role].arms,(row+(right and 4 or 0))*7,0,7,12,56,12,-3*z,0,z)
 nvgRestore(v.vg)
 return px+(shoulder-math.sin(angle)*10)*z,py+(-23+math.cos(angle)*10)*z
end
local function whole(v,role,dir,px,py,z)
 atlas(v,'art/people-clarity-v14/'..role..'-idle.png',(dirs[dir]or 2)*64,0,64,64,256,64,px-32*z,py-56*z,z)
end
local function workBody(v,d,s,px,py,z)
 local right=d.facing~='W';local far=right and-.15 or .15
 rigArm(v,d.role,d.facing,px,py,z,not right,far)
 atlas(v,D.people[d.role].body,dirs[d.facing]*64,0,64,64,256,64,px-32*z,py-56*z,z)
end
local function workHands(v,d,s,px,py,z)
 local t=s.workTicks;local beat=t%12;local hit=beat>=5 and beat<=7
 local right=d.facing~='W';local armAngle=(d.work=='watch'and-2.4 or right and-1.1 or 1.1)+math.sin(t*.4)*.06
 local hx,hy=rigArm(v,d.role,d.facing,px,py,z,right,armAngle)
 local name=d.legacy.tool;local size=26;local angle=0
 if d.work=='saw'then size=48;hx=hx+math.sin(t*.8)*3*z
 elseif d.work=='chisel'or d.work=='hammer'or d.work=='assemble'then angle=hit and .45 or-.45;size=27
 elseif d.work=='cut'then angle=hit and-.65 or-1.25;size=25
 elseif d.work=='stir'then angle=d.facing=='W'and-2.4 or-1.2;size=22;hy=hy+math.sin(t*.5)*z
 elseif d.work=='scrape'or d.work=='plane'then angle=-1.2;hx=hx+math.sin(t*.7)*2*z;size=24
 elseif d.work=='sew'or d.work=='write'then name='needle';size=16;angle=-.8;hy=hy+math.sin(t*.6)*z
 elseif d.work=='feed'then angle=hit and-.45 or 0;size=23
 elseif d.work=='pour'then angle=hit and-.65 or-.2;size=24
 elseif d.work=='train'then size=52;angle=d.facing=='W'and-1.4 or 1.4;hx=hx+(hit and-3 or 0)*z
 elseif d.work=='brush'then size=20;angle=d.facing=='W'and 1.4 or-1.4;hy=hy+math.sin(t*.6)*2*z
 elseif d.work=='watch'then size=21;angle=-.15;hy=py-30*z
 elseif d.work=='knead'then size=20;hy=hy+math.sin(t*.6)*z
 elseif d.work=='count'or d.work=='weigh'then name='coins';size=16;hx=hx+math.sin(t*.4)*z
 elseif d.work=='mill'then name='grain';size=19;angle=-.4
 elseif d.work=='bellows'then name='tongs';size=23;angle=-1.2
 elseif d.work=='crank'then name='spindle';size=18;angle=t*.1
 elseif d.work=='sort'then name='crate';size=22
 end
 tool(v,name,hx,hy,z,size,angle)
 if hit and(d.work=='saw'or d.work=='chisel'or d.work=='cut'or d.work=='plane'or d.work=='scrape')then
  local cx,cy=px+(d.contact[1]-d.workFeet[1])*z,py+(d.contact[2]-d.workFeet[2])*z
  for i=1,3 do P.Rect(v.vg,cx+(i*3-5)*z,cy-(i%2*3+beat-5)*z,z,z,d.work=='chisel'and{185,178,151}or{178,127,76})end
 end
end
local function stock(v,b,d,which,x,y,z)
 local point=d[which..'Stock'];if not point then return end
 local r=C.Recipe(b);local wares={}
 if r then for w in pairs(r[which=='input'and'inputs'or'outputs']or{})do wares[#wares+1]=w end
 elseif which=='input'then for w,n in pairs(b.inventory or{})do if n>0 and D.props[w]then wares[#wares+1]=w end end end
 table.sort(wares)
 local sc=d.stockScale or 1
 for row,w in ipairs(wares)do
  local total=(b.inventory or{})[w]or 0
  local onTable=which=='input'and b.task and not b.task.done and primary(r)==w and math.min(total,r.inputs[w])or 0
  local n=total-onTable;local px=x+point[1]*z;local py=y+(point[2]-(row-1)*44*sc)*z
  local kind=d[which..'Kind'];shadow(v,px,py,z,50*sc);item(v,kind,px,py,z,sc)
  if w=='wtTimber'then
   for i=1,math.min(n,4)do item(v,w,px,py-(8+(i-1)*6)*z*sc,z,sc)end
  elseif w=='wtTrunk'then
   local slots={{-15,-8},{15,-8},{0,-21},{0,-34}}
   for i=1,math.min(n,4)do item(v,w,px+slots[i][1]*z*sc,py+slots[i][2]*z*sc,z,sc)end
  else
   local slots={{-13,-12},{13,-12},{-13,-25},{13,-25}}
   for i=1,math.min(n,4)do item(v,w,px+slots[i][1]*z*sc,py+slots[i][2]*z*sc,z,sc*.8)end
  end
  local suffix=onTable>0 and(' +台上'..onTable)or''
  P.Text(v,px,py+9*z,(names[w]or(C.wares[w]and C.wares[w].name)or w)..' '..n..suffix,10*z,{242,219,167})
 end
end
local function diners(v,w,b,d,s,x,y,z)
 if not d.legacy.seats then return end
 local seats=d.legacy.seats
 for _,seat in ipairs(seats)do oldProp(v,'stool',x+seat[1]*z,y+(seat[2]-4)*z,32*z)end
 local function guest(i)
  local u=b.eaters and w.units[b.eaters[i]];if not u or not u.alive then return end
  local seat=seats[i];local row=dirs[seat[3]];local px,py=x+seat[1]*z,y+seat[2]*z
  local path='art/people-clarity-v14/'..u.type..'-idle.png';local left,top=px-32*z,py-56*z
  local function bowl()if(b.inventory.wtBread or 0)>0 then oldProp(v,'bowl',px,py-(seat[3]=='N'and 23 or 9)*z,14*z)end end
  if seat[3]=='N'then bowl()end
  atlas(v,path,row*64,44,64,20,256,64,left,top+40*z,z)
  atlas(v,path,row*64,0,64,44,256,64,left,top+4*z,z)
  if seat[3]~='N'then bowl()end
 end
 for i=1,3 do guest(i)end
 local t=d.legacy.diningTable;local a=Legacy.props.table;P.Sprite(v,a.path,x+t[1]*z,y+t[2]*z,t[3]*z,t[4]*z)
 for i=4,6 do guest(i)end
end
function A.Draw(v,b,w)
 local d=D.scenes[b.type];local s=Scene.Resolve(w,b);local door=Space.Door(w.spatial.buildings[b.id]);local ax,ay=v.project(door.x,door.y);local z=v.zoom
 local x,y=math.floor(ax-d.legacy.siteEntrance[1]*z+.5),math.floor(ay-d.legacy.siteEntrance[2]*z+.5)
 local function floor(r,edges)
  if not r then return end
  local x0,y0,x1,y1=r[1],r[2],edges and r[3]or r[1]+r[3],edges and r[4]or r[2]+r[4]
  P.TexturePoly(v,{x+x0*z,y+y0*z,x+x1*z,y+y0*z,x+x1*z,y+y1*z,x+x0*z,y+y1*z},D.props.woodFloor.path,x+x0*z,y+y0*z,64*z,32*z)
 end
 floor(d.apron,true);floor(d.floor);for _,r in ipairs(d.extraClear or{})do floor(r)end
 P.Sprite(v,d.rear,x,y,384*z,384*z)
 local nodes={};local seq=0
 local function add(depth,fn)seq=seq+1;nodes[#nodes+1]={depth=depth,fn=fn,order=seq}end
 for _,p in ipairs(d.parts)do local part=p
  add(part.depth,function()local r=part.rect;P.Sprite(v,part.path,x+r[1]*z,y+r[2]*z,r[3]*z,r[4]*z)end)
 end
 local a=s.actor
 if s.present and a then
  local px,py=x+a.x*z,y+a.y*z
  add(a.y-.1,function()shadow(v,px,py,z,16)end)
  if a.mode=='walk'then
   add(a.y,function()atlas(v,'art/people-clarity-v14/'..d.role..'.png',math.floor(s.clock*.8)%4*64,dirs[a.direction]*64,64,64,256,256,px-32*z,py-56*z,z)end)
  elseif s.active then
   add(a.y,function()workBody(v,d,s,px,py,z)end)
   local depth=d.station and d.station[2]+d.station[4]+.1 or a.y+.1
   add(math.max(a.y+.1,depth),function()workHands(v,d,s,px,py,z)end)
  else
   add(a.y,function()
    if s.rest and(d.restPose=='drink'or d.restPose=='read')then
     rigArm(v,d.role,'S',px,py,z,false,d.restPose=='read'and-1.1 or 0)
     atlas(v,D.people[d.role].body,dirs.S*64,0,64,64,256,64,px-32*z,py-56*z,z)
     local raised=s.clock%72<20 and 2 or s.clock%72<27 and 1.2 or 0
     local hx,hy=rigArm(v,d.role,'S',px,py,z,true,d.restPose=='read'and 1.1 or raised)
     if d.restPose=='drink'then tool(v,'mug',hx,hy,z,13,0)
     else
      oldProp(v,'restBook',px,py-18*z,22*z)
      if s.clock%24<6 then P.Rect(v.vg,px+2*z,py-22*z,z,5*z,{217,203,156})end
     end
    elseif s.rest and d.restPose=='lean'then
     local path='art/people-clarity-v14/'..d.role..'-idle.png';local dx=math.floor(s.clock/12)%2
     atlas(v,path,dirs.S*64,44,64,20,256,64,px-32*z,py-12*z,z)
     atlas(v,path,dirs.S*64,0,64,44,256,64,px+(-32+dx)*z,py-56*z,z)
    else whole(v,d.role,a.direction,px,py,z)end
   end)
  end
 end
 local recipe=C.Recipe(b)
 if s.inProcess or(s.active and not recipe)then
  local ware=primary(recipe)
  if ware=='wtPig'then ware='wtRawMeat'end
  ware=ware or(d.work=='write'and'ledger'or d.work=='count'and'wtCopper'or nil)
  if ware then local name=ware;local depth=d.station and d.station[2]+d.station[4]+.01 or d.workFeet[2]-.2
   add(depth,function()
    local count=recipe and recipe.inputs[primary(recipe)]or 1
    for i=1,math.min(count or 1,3)do item(v,name,x+d.contact[1]*z,y+(d.contact[2]+3-(i-1)*4)*z,z,name=='wtTrunk'and 1 or .8)end
   end)
  end
 end
 if d.inputStock then add(d.inputStock[2],function()stock(v,b,d,'input',x,y,z)end)end
 if d.outputStock then add(d.outputStock[2],function()stock(v,b,d,'output',x,y,z)end)end
 if d.legacy.animals then
  for i,p in ipairs(d.legacy.animals)do local index,point=i,p;add(point[2],function()
   local pig=b.type=='htSwine';local frame=s.active and math.floor((s.workTicks+index*3)/5)%2 or 0
   shadow(v,x+point[1]*z,y+point[2]*z,z,pig and 20 or 30)
   item(v,(pig and'pig'or'horse')..(index%2==0 and'E'or'W')..frame,x+point[1]*z,y+point[2]*z,z)
  end)end
 end
 if b.type=='htInn'then add(312,function()diners(v,w,b,d,s,x,y,z)end)end
 if s.active then
  local fires={};if d.legacy.fire then fires[1]=d.legacy.fire end
  for _,p in ipairs(d.legacy.additionalFires or{})do fires[#fires+1]=p end
  for _,f in ipairs(fires)do local point=f;add(point[2]+12,function()fx(v,'fire',12+s.workTicks%24,x+point[1]*z,y+(point[2]-4)*z,(d.legacy.fireSize or 20)*z)end)end
  if d.legacy.bellows then local p=d.legacy.bellows;add(p[2]+10,function()oldProp(v,'bellows'..math.floor(s.workTicks/3)%2,x+p[1]*z,y+p[2]*z,42*z)end)end
 end
 if d.legacy.rotor then local p=d.legacy.rotor;add(1002,function()oldProp(v,'rotor'..math.floor((b.visualWorkTicks or 0)/2)%4,x+p[1]*z,y+p[2]*z,d.legacy.rotorSize*z)end)end
 if d.legacy.bucket then local p=d.legacy.bucket;local pulley=d.legacy.pulley;add(p[2]+15,function()
  local by=p[2]+(s.active and math.sin(s.workTicks*.2)*12 or 0)
  P.Line(v.vg,x+pulley[1]*z,y+pulley[2]*z,x+p[1]*z,y+(by-8)*z,{91,65,41},z);oldProp(v,'bucket',x+p[1]*z,y+by*z,22*z)
 end)end
 table.sort(nodes,function(a0,b0)return a0.depth<b0.depth or(a0.depth==b0.depth and a0.order<b0.order)end)
 for _,node in ipairs(nodes)do node.fn()end
 if w.buildingAnimationReview and not w.buildingAnimationReview.hideLabels then
  P.Text(v,x+192*z,y+397*z,d.name..' · '..(s.active and'工作'or a and a.mode=='walk'and'场内步行'or'休息'),12*z,{244,222,175})
 end
end
return A
