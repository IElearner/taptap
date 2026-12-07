-- Original layered architecture. Shared world footprint/doors from Definitions;
-- no imported KaM sprites. Surfaces use independently generated pixel materials.
local D=require('data.Definitions')
local P=require('art.Draw')
local S=require('art.Style')
local Labels=require('ui.Labels')
local B={}
local Sawmill=require('art.SawmillV30')
local Designs=require('art.BuildingsV31')
local function color(c,k)return {c[1]*k,c[2]*k,c[3]*k}end
local function point(view,x,y,z)return view.project(x,y,z or 0)end
local function face(view,world,material,tint)
 local pts={};for _,v in ipairs(world)do local x,y=point(view,v[1],v[2],v[3]);pts[#pts+1]=x;pts[#pts+1]=y end
 local ox,oy=point(view,world[1][1],world[1][2],world[1][3])
 P.TexturePoly(view,pts,'art/buildings/'..material..'.png',ox,oy,64*view.zoom,64*view.zoom,tint)
end
local function flat(view,x1,y1,x2,y2,z,material,tint)
 face(view,{{x1,y1,z},{x2,y1,z},{x2,y2,z},{x1,y2,z}},material,tint)
end
local function beam(view,x1,y1,z1,x2,y2,z2,width,c)
 local x,y=point(view,x1,y1,z1);local a,b=point(view,x2,y2,z2);P.Line(view.vg,x,y,a,b,c or {96,68,40},width*view.zoom)
end
local function post(view,x,y,height,width,c)beam(view,x,y,0,x,y,height,width,c)end
local function wall(view,x1,x2,y,bottom,top,material,tint)
 face(view,{{x1,y,top},{x2,y,top},{x2,y,bottom},{x1,y,bottom}},material,tint)
end
local function window(view,x,y,z,ww,hh)
 local sx,sy=point(view,x,y,z);local k=view.zoom
 P.Rect(view.vg,sx-ww*k/2-2*k,sy-hh*k-2*k,(ww+4)*k,(hh+4)*k,{101,77,48})
 P.Rect(view.vg,sx-ww*k/2,sy-hh*k,ww*k,hh*k,{46,57,54})
 P.Rect(view.vg,sx-ww*k/2,sy-hh*k,ww*.45*k,hh*.5*k,{108,133,125})
 P.Rect(view.vg,sx-k/2,sy-hh*k,k,hh*k,{178,150,91})
end
local function roof(view,g,mat,c,ridge)
 local x1,x2,y1,y2,h=g.x1-.12,g.x2+.12,g.y1-.14,g.y2+.12,g.h+.08
 local mid=(x1+x2)*.5;local rise=ridge or .65
 if g.axis=='x' then
  local yy=(y1+y2)*.5
  face(view,{{x1,y1,h},{x2,y1,h},{x2,yy,h+rise},{x1,yy,h+rise}},mat,color(c,.72))
  face(view,{{x1,yy,h+rise},{x2,yy,h+rise},{x2,y2,h},{x1,y2,h}},mat,color(c,1.02))
  beam(view,x1,yy,h+rise,x2,yy,h+rise,3,{205,173,111})
  beam(view,x1,y2,h,x2,y2,h,3,{92,68,41})
  return
 end
 face(view,{{x1,y1,h},{mid,y1,h+rise},{mid,y2,h+rise},{x1,y2,h}},mat,color(c,1.03))
 face(view,{{mid,y1,h+rise},{x2,y1,h},{x2,y2,h},{mid,y2,h+rise}},mat,color(c,.74))
 face(view,{{x1,y2,h},{mid,y2,h+rise},{x2,y2,h}},'plaster',{225,218,195})
 beam(view,x1,y2,h,mid,y2,h+rise,3,{111,78,43});beam(view,mid,y2,h+rise,x2,y2,h,3,{111,78,43})
 beam(view,mid,y1,h+rise,mid,y2,h+rise,3,{202,169,104})
 beam(view,x1,y2,h,x2,y2,h,3,{100,74,45})
end
local function geom(b)
 local d=D.houses[b.type] or {};local ww,dd=d.width or 3,d.height or 3
 if b.type=='htSawmill'and(Sawmill.Applies(b)or not b.id)then
  ww,dd=6,2;d=setmetatable({width=6,height=2,entrance={x=2,y=2}},{__index=d})
 end
 if b.type=='htWoodcutters'and(b.geometryVersion==18 or b.geometryVersion==23 or not b.id)then
  local doorX=b.geometryVersion==18 and 3 or 2
  ww,dd=6,3;d=setmetatable({width=6,height=3,entrance={x=doorX,y=3}},{__index=d})
 end
 local s=S.houses[b.type] or {form='hut',roof={142,105,62}}
 local arch=S.architecture[b.type] or {};local fy=b.y+dd-.5;local depth=math.min(arch.depth or 1.3,dd-.2);local h=1.0
 if s.form=='watch' then h=2.5;depth=math.min(1.3,dd-.2)elseif s.form=='tower' then h=1.65;depth=math.min(1.5,dd-.2)elseif s.form=='mine' then h=.7;depth=math.min(.85,dd-.15)elseif s.form=='fort' then h=1.25 end
 return {x1=b.x-.3,x2=b.x+ww-.7,y1=fy-depth,y2=fy,h=h,width=ww,depth=dd,style=s,def=d,arch=arch,axis=arch.roofAxis}
end
local function clock(b)
 local p=b.production;if not p then return 0 end
 local a=p.animation
 if a then return (a.frameIndex0 or 0)/math.max(1,a.frameCount or 1) end
 return (p.stageTicks or 0)/math.max(1,p.stageDuration or 1)
end
local function working(b)
 local p=b.production
 return b.enabled~=false and p and not p.paused and p.action~='idle' and p.stage~='waiting' and p.stage~='input'
end
-- Original six-seat scene, separate from the actual navigation door.
function B.InnSeat(b,index)
 if b.type~='htInn' or index<1 or index>6 then return nil end
 local d=D.houses[b.type];local column=(index-1)%3;local offset=column==0 and .35 or column==1 and 1.75 or 2.8;local row=index<=3 and 0 or 1
 local y=b.y+d.height+(row==0 and -.95 or -.05)
 return {x=b.x+offset,y=y,z=0,direction=row==0 and 'S' or 'N',depth=y+.0001,buildingId=b.id,index=index,version='inn-six-original-v1'}
end
local function innScene(view,b,w,layer,g)
 local height=g.def.height;local top=b.y+height;local k=view.zoom
 if layer=='back' then
  flat(view,g.x1-.1,top-2.6,g.x2+.1,top+.12,.01,'wood',{182,174,136})
  wall(view,g.x1,g.x2,top-1.5,0,1.1,'plaster',{241,231,203})
  for x=g.x1+.35,g.x2-.1,.7 do window(view,x,top-1.5,.85,12,15)end
 elseif layer=='roof' then
  local gg={x1=g.x1,x2=g.x2,y1=top-2.6,y2=top-1.5,h=1.1,axis='x'};roof(view,gg,'tile_red',{255,255,249},.85)
  wall(view,g.x2-.5,g.x2-.2,top-2.2,1.25,2.3,'stone',{187,182,160})
 elseif layer=='benchRear' or layer=='benchFront' then
  local first=layer=='benchRear' and 1 or 4
  for i=first,first+2 do local seat=B.InnSeat(b,i)
   local x,y=seat.x,seat.y
   wall(view,x-.27,x+.27,y,.18,.23,'wood',{240,219,169})
   post(view,x-.21,y,.2,2);post(view,x+.21,y,.2,2)
  end
 elseif layer=='tables' then
  for i=1,3 do
   local seat=B.InnSeat(b,i);local x=seat.x;local y=top-.5
   for _,xx in ipairs({x-.25,x+.25})do post(view,xx,y-.2,.35,3,{105,76,43});post(view,xx,y+.38,.35,3,{105,76,43})end
   flat(view,x-.33,top-.95,x+.33,top+.15,.35,'wood_light',{255,249,229})
   for row=0,1 do
    local slot=i+row*3;local uid=b.eaters and b.eaters[slot];local u=uid and w.units[uid]
    if u and u.alive and u.inBuildingId==b.id and u.hungerTask and u.hungerTask.seat==slot and (u.hungerTask.phase=='select'or u.hungerTask.phase=='eat')then
     local xx,yy=point(view,x,row==0 and top-.70 or top+.02,.36)
     P.Rect(view.vg,xx-5*k,yy-2*k,10*k,4*k,{218,212,181});P.Rect(view.vg,xx-3*k,yy-k,6*k,2*k,{161,155,126})
     if u.hungerTask.phase=='eat' and u.hungerTask.foodWare then P.Rect(view.vg,xx-2*k,yy-2*k,4*k,2*k,{182,128,64})end
    end
   end
  end
 elseif layer=='tableRims' then
  for i=1,3 do local x=B.InnSeat(b,i).x;wall(view,x-.33,x+.33,top+.15,.29,.35,'wood_light',{211,190,143})end
 elseif layer=='front' then
  post(view,g.x1,top-.5,1.35,4);post(view,g.x2,top-.5,1.35,4)
  beam(view,g.x1,top-.5,1.35,g.x2,top-.5,1.35,4,{139,100,53})
  local e=g.def.entrance;local door=b.x+e.x
  post(view,door-.29,top-.5,1.35,3);post(view,door+.29,top-.5,1.35,3)
  local x,y=point(view,g.x2-.12,top-.5,.76)
  P.Rect(view.vg,x-7*k,y-8*k,14*k,14*k,{106,76,43});P.Rect(view.vg,x-4*k,y-5*k,8*k,8*k,{212,187,116})
 end
end
function B.Items(b)
 if b.geometryVersion==43 and b.state=='complete'then return require('art.WorkflowsV43').Items(b)end
 if require('art.BuildingInteractionsV34').Applies(b)and b.state=='complete'then return require('art.BuildingInteractionsV34').Items(b)end
 if Designs.Applies(b)and b.state=='complete'then return Designs.Items(b)end
 if Sawmill.Applies(b)and b.state=='complete'then return Sawmill.Items(b)end
 if b.type=='htWoodcutters'and b.state=='complete'then return require('art.Woodcutters').Items(b)end
 local g=geom(b)
 if b.type=='htInn' and b.state=='complete' then
  local top=b.y+g.def.height;local out={}
  for _,item in ipairs({{'back',top-2.7},{'roof',top-1.45},{'benchRear',top-.96},{'tables',top-.5},{'front',top-.49},{'benchFront',top-.06},{'tableRims',top+.151},{'overlay',top+.16}})do out[#out+1]={kind='building',entity=b,layer=item[1],depth=item[2]}end
  return out
 end
 return {{kind='building',entity=b,layer='back',depth=g.y1-.01},
 {kind='building',entity=b,layer='front',depth=g.y2+.001},
 {kind='building',entity=b,layer='roof',depth=g.y2+.002},
 {kind='building',entity=b,layer='overlay',depth=g.y2+.004}}
end
local function plan(view,b,g)
 local k=view.zoom
 flat(view,g.x1,g.y1,g.x2,g.y2,.03,'stone',{166,155,121})
 for x=g.x1,g.x2,.48 do post(view,x,g.y2,1.1,3,{141,108,62})end
 beam(view,g.x1,g.y2,.65,g.x2,g.y2,.65,3,{151,119,70})
 if b.state=='building' then
  local h=.15+math.max(0,math.min(1,b.progress or 0))*.8
  wall(view,g.x1,g.x2,g.y2,.06,h,'stone',{217,205,169})
 end
 local x,y=point(view,(g.x1+g.x2)*.5,g.y2,1.4)
 P.Text(view,x,y,Labels.houses[b.type]or g.def.name or b.type,11*k,{238,218,165})
end
function B.Draw(view,b,w,state,layer)
 if b.geometryVersion==43 and b.state=='complete'then return require('art.WorkflowsV43').Draw(view,b,w)end
 if require('art.BuildingInteractionsV34').Applies(b)and b.state=='complete'then return require('art.BuildingInteractionsV34').Draw(view,b,w)end
 if Designs.Applies(b)and b.state=='complete'then return Designs.Draw(view,b,w)end
 if Sawmill.Applies(b)and b.state=='complete'then return Sawmill.Draw(view,b,w,state,layer)end
 if b.type=='htWoodcutters'and b.state=='complete'then return require('art.Woodcutters').Draw(view,b,w,state,layer)end
 local g=geom(b);local s=g.style;local k=view.zoom;local form=s.form
 if b.state=='planned' or b.state=='building' then if layer=='front'then plan(view,b,g)end;return end
 if b.type=='htInn' and layer~='overlay'then innScene(view,b,w,layer,g);return end
 local mat=(form=='fort' or form=='watch' or form=='furnace' or form=='mine') and 'stone' or 'plaster'
 local roofMat=(b.type=='htSchool' or b.type=='htBarracks' or b.type=='htTownHall') and 'tile_blue' or (form=='hut' or form=='barn' or form=='pen' or form=='pergola') and 'thatch' or 'tile_red'
 if layer=='back' then
  local shadow={};for _,p in ipairs({{g.x1+.18,g.y1+.25},{g.x2+.32,g.y1+.25},{g.x2+.32,g.y2+.35},{g.x1+.18,g.y2+.35}})do local x,y=point(view,p[1],p[2],0);shadow[#shadow+1]=x;shadow[#shadow+1]=y end
  P.Poly(view.vg,shadow,{34,48,26,72})
  flat(view,g.x1-.16,g.y1-.1,g.x2+.16,g.y2+.08,.015,'stone',{154,157,134})
  wall(view,g.x1,g.x2,g.y1,0,g.h,mat,{190,187,161})
  if form=='pen' then
   local penY=g.y2-.05;for x=g.x1,g.x2,.35 do post(view,x,penY,.48,3,{131,96,55})end
   beam(view,g.x1,penY,.15,g.x2,penY,.15,2);beam(view,g.x1,penY,.36,g.x2,penY,.36,2)
  end
 elseif layer=='front' then
  if form=='pen' then
   wall(view,g.x1,g.x1+(g.x2-g.x1)*.5,g.y1+.5,0,.85,'wood',{231,216,177})
   for i,beast in pairs(b.beasts or {})do
    local x,y=point(view,g.x1+.35+(i%3)*.5,g.y2-.36-math.floor(i/3)*.3,.1);local scale=.65+math.min(3,beast.age or 0)*.12
    P.Rect(view.vg,x-8*k*scale,y-7*k*scale,16*k*scale,8*k*scale,b.type=='htSwine' and {191,141,119} or {135,100,65})
    P.Rect(view.vg,x+5*k*scale,y-10*k*scale,5*k*scale,6*k*scale,b.type=='htSwine' and {210,158,136} or {151,112,71})
   end
  elseif form=='pergola' then
   for x=g.x1,g.x2,.6 do post(view,x,g.y2,1.1,4,{125,91,52})end
   beam(view,g.x1,g.y2,1.08,g.x2,g.y2,1.08,4,{137,104,62})
   if b.type=='htTannery' then for x=g.x1+.2,g.x2-.1,.45 do
    local a,c=point(view,x,g.y2,.95);P.Rect(view.vg,a,c,10*k,20*k,{174,126,72});P.Rect(view.vg,a+2*k,c+3*k,6*k,14*k,{191,145,87})
   end end
  else
   face(view,{{g.x2,g.y2,0},{g.x2+.16,g.y2-.42,0},{g.x2+.16,g.y2-.42,g.h},{g.x2,g.y2,g.h}},mat,{171,169,143})
   wall(view,g.x1,g.x2,g.y2,0,g.h,mat,{244,234,204})
   beam(view,g.x1,g.y2,.07,g.x2,g.y2,.07,4,{119,107,77})
   for _,x in ipairs({g.x1,g.x2})do post(view,x,g.y2,g.h,4,{93,70,42})end
   beam(view,g.x1,g.y2,g.h*.54,g.x2,g.y2,g.h*.54,3,{117,85,45})
   local e=g.def.entrance or {};local doorX=b.x+(e.x or math.floor(g.width/2))
   local dx,dy=point(view,doorX,g.y2,0)
   local doorHeight=math.min(g.h*40-2,38)
   P.Rect(view.vg,dx-11*k,dy-doorHeight*k,22*k,doorHeight*k,{57,53,40})
   P.Rect(view.vg,dx-9*k,dy-(doorHeight-2)*k,18*k,(doorHeight-2)*k,{118,85,45})
   for j=-4,4,4 do P.Rect(view.vg,dx+j*k,dy-(doorHeight-3)*k,k,(doorHeight-4)*k,{81,65,40})end
   P.Rect(view.vg,dx+4*k,dy-16*k,2*k,2*k,{205,170,93})
   for x=g.x1+.35,g.x2-.15,.75 do if math.abs(x-doorX)>.4 then window(view,x,g.y2,g.h*.75,12,13)end end
   if form=='workshop' or form=='shed' then
    local wx=math.abs(doorX-g.x1)<.8 and g.x2-.6 or g.x1+.6
    local a,c=point(view,wx,g.y2,.52);P.Rect(view.vg,a-13*k,c,26*k,4*k,{98,70,42});P.Rect(view.vg,a-11*k,c+4*k,3*k,13*k,{80,61,40});P.Rect(view.vg,a+8*k,c+4*k,3*k,13*k,{80,61,40})
    if working(b)then local phase=math.floor(clock(b)*4)%4
     P.Line(view.vg,a+6*k,c-4*k,a+(phase<2 and 9 or 4)*k,c-(phase<2 and 18 or 8)*k,{196,161,98},3*k);P.Rect(view.vg,a-5*k,c-5*k,12*k,5*k,{124,130,122})
    end
   end
   if form=='mine' then
    P.Rect(view.vg,dx-15*k,dy-25*k,30*k,25*k,{36,42,36});post(view,doorX-.4,g.y2,.78,6);post(view,doorX+.4,g.y2,.78,6);beam(view,doorX-.45,g.y2,.78,doorX+.45,g.y2,.78,6)
    local a,c=point(view,doorX,g.y2+.25,.04);P.Line(view.vg,a-8*k,c,a-8*k,c+14*k,{92,87,64},2*k);P.Line(view.vg,a+8*k,c,a+8*k,c+14*k,{92,87,64},2*k)
   end
  end
 elseif layer=='roof' then
  if form=='pen' then
   local gg={x1=g.x1,x2=g.x1+(g.x2-g.x1)*.55,y1=g.y1,y2=g.y1+.65,h=.85};roof(view,gg,'thatch',{243,233,202},.35)
  elseif form=='pergola' then
   for y=g.y1,g.y2,.25 do beam(view,g.x1,y,1.2,g.x2,y,1.2,3,{132,103,61})end
  else
   roof(view,g,roofMat,(g.arch.saplings or g.arch.stoneBench or g.arch.well or g.arch.saltPan or g.arch.jars or g.arch.coinSign)and color(s.roof,1.65)or{255,255,255},form=='watch' and .7 or g.axis=='x' and .9 or .65)
   if g.arch.dormer then
    local mid=(g.x1+g.x2)*.5;wall(view,mid-.26,mid+.26,g.y1+.6,g.h+.3,g.h+1.05,'stone',{226,222,191});window(view,mid,g.y1+.6,g.h+.91,7,10)
    local gg={x1=mid-.32,x2=mid+.32,y1=g.y1+.1,y2=g.y1+.65,h=g.h+1.05};roof(view,gg,'tile_blue',{253,253,239},.28)
   end
   if b.type=='htStore' then
    for j=0,2 do local x,y=point(view,g.x1+.35+j*.35,g.y2+.14,.09);P.Rect(view.vg,x-5*k,y-8*k,10*k,8*k,{155,112,64});P.Rect(view.vg,x-5*k,y-7*k,10*k,k,{200,156,89})end
   end
   if form=='fort' or form=='watch' then
    for x=g.x1,g.x2,.35 do wall(view,x,x+.15,g.y2,g.h,g.h+.21,'stone',{233,231,213})end
   end
  end
  if form=='oven' or form=='furnace' or b.type=='htInn' then
   local x=g.x2-.23;wall(view,x-.16,x+.16,g.y1+.45,g.h+.25,g.h+1.04,'stone',{180,178,158})
   if working(b)then for j=0,2 do local f=(clock(b)+j/3)%1;local a,c=point(view,x,g.y1+.45,g.h+1.04+f*.65)
    P.Rect(view.vg,a+math.sin(f*4)*5*k,c,(4+f*7)*k,5*k,{154,155,139,math.floor(125*(1-f))})end end
  end
  if form=='tower' then
   local x,y=point(view,(g.x1+g.x2)*.5,g.y2,g.h+.17);local angle=.6+clock(b)*math.pi*2
   for j=0,3 do
    local a=angle+j*math.pi*.5;local dx,dy=math.cos(a),math.sin(a);local nx,ny=-dy,dx
    local tx,ty=x+dx*39*k,y+dy*39*k;local bx,by=x+dx*17*k,y+dy*17*k
    P.Line(view.vg,x,y,tx,ty,{91,66,37},3*k)
    P.Poly(view.vg,{bx+nx*4*k,by+ny*4*k,tx+nx*4*k,ty+ny*4*k,tx-nx*4*k,ty-ny*4*k,bx-nx*4*k,by-ny*4*k},{202,184,133})
    for t=19,37,6 do P.Line(view.vg,x+dx*t*k+nx*4*k,y+dy*t*k+ny*4*k,x+dx*t*k-nx*4*k,y+dy*t*k-ny*4*k,{133,105,61},k)end
   end
   P.Rect(view.vg,x-4*k,y-4*k,8*k,8*k,{113,80,43});P.Rect(view.vg,x-2*k,y-2*k,3*k,3*k,{204,168,91})
  end
  if b.type=='htFishermans' then local x,y=point(view,g.x2+.1,g.y2,.25);P.Poly(view.vg,{x,y,x+7*k,y-3*k,x+16*k,y,x+7*k,y+4*k},{125,159,153})end
  if b.type=='htMarket' then
   local x,y=point(view,(g.x1+g.x2)*.5,g.y2,.8);for j=0,7 do P.Rect(view.vg,x+(-32+j*8)*k,y,8*k,7*k,j%2==0 and {181,75,53}or{216,196,140})end
  end
  if g.arch.awning then
   local y=g.y2+.08;local z=.83;local mid=(g.x1+g.x2)*.5
   face(view,{{mid-.68,y-.16,z+.22},{mid+.68,y-.16,z+.22},{mid+.68,y+.28,z},{mid-.68,y+.28,z}},'thatch',{244,223,170})
   post(view,mid-.65,y+.28,z,3);post(view,mid+.65,y+.28,z,3)
  end
  if g.arch.flag then
   local fx,fy=point(view,g.x2-.15,g.y1+.3,g.h+1.0)
   P.Line(view.vg,fx,fy,fx,fy-23*k,{104,75,41},2*k)
   P.Poly(view.vg,{fx,fy-23*k,fx+18*k,fy-20*k,fx+14*k,fy-14*k,fx,fy-16*k},{177,57,43})
   P.Line(view.vg,fx+2*k,fy-21*k,fx+14*k,fy-19*k,{228,161,73},k)
  end
  if g.arch.logFrame then
   local xx=g.x1+.35;local yy=g.y2+.08
   post(view,xx-.25,yy,.5,3);post(view,xx+.25,yy,.5,3)
   beam(view,xx-.25,yy,.4,xx+.25,yy,.4,3,{116,85,48})
  end
  if g.arch.sawBench then
   local ax,ay=point(view,g.x2-.5,g.y2+.05,.45)
   P.Rect(view.vg,ax-15*k,ay,30*k,4*k,{141,100,54});P.Line(view.vg,ax-12*k,ay-10*k,ax+12*k,ay-10*k,{171,175,164},2*k)
   P.Line(view.vg,ax-12*k,ay-10*k,ax-12*k,ay+3*k,{111,79,43},2*k);P.Line(view.vg,ax+12*k,ay-10*k,ax+12*k,ay+3*k,{111,79,43},2*k)
  end
  if g.arch.weaponRack then
   for j=0,2 do local xx=g.x2-.5+j*.12;beam(view,xx,g.y2+.08,.05,xx+.05,g.y2+.08,.7,2,{143,108,59})end
  end
  if g.arch.shieldRack then
   local x,y=point(view,g.x2-.45,g.y2+.05,.6);P.Poly(view.vg,{x-6*k,y-9*k,x+6*k,y-9*k,x+5*k,y+2*k,x,y+8*k,x-5*k,y+2*k},{124,141,135});P.Line(view.vg,x,y-7*k,x,y+5*k,{194,183,128},k)
  end
  if g.arch.oven or g.arch.furnace then
   local x,y=point(view,g.x2-.4,g.y2+.04,.12)
   P.Rect(view.vg,x-11*k,y-20*k,22*k,20*k,{112,112,96});P.Rect(view.vg,x-7*k,y-12*k,14*k,12*k,{44,45,35})
   if working(b)then P.Rect(view.vg,x-5*k,y-8*k,10*k,7*k,{208,101,38});P.Rect(view.vg,x-2*k,y-9*k,4*k,7*k,{244,174,54})end
  end
  if g.arch.net then
   local x,y=point(view,g.x1+.2,g.y2+.08,.65)
   for j=0,4 do P.Line(view.vg,x+j*3*k,y,x+(j+1)*3*k,y+16*k,{155,151,109},k)end
   for j=0,4 do P.Line(view.vg,x,y+j*3*k,x+15*k,y+(j+1)*3*k,{155,151,109},k)end
  end
  -- New trades retain the shared door and depth layers; props identify their work.
  if g.arch.saplings then
   for j=0,2 do local x,y=point(view,g.x1+.3+j*.27,g.y2+.12,.04);P.Rect(view.vg,x-4*k,y-4*k,8*k,4*k,{124,88,51});P.Line(view.vg,x,y-4*k,x,y-18*k,{113,96,54},k);P.Poly(view.vg,{x,y-22*k,x-6*k,y-12*k,x+5*k,y-12*k},{73,137,69})end
  elseif g.arch.stoneBench then
   local x,y=point(view,g.x2-.55,g.y2+.18,.05);P.Rect(view.vg,x-15*k,y-9*k,30*k,9*k,{117,128,135});P.Rect(view.vg,x-12*k,y-12*k,24*k,4*k,{192,199,186});P.Line(view.vg,x-7*k,y-10*k,x+3*k,y-4*k,{80,92,98},k)
  elseif g.arch.well then
   local mid=(g.x1+g.x2)/2;local yy=g.y2+.05
   wall(view,mid-.36,mid+.36,yy,0,.4,'stone',{194,207,198});post(view,mid-.43,yy,1.5,4);post(view,mid+.43,yy,1.5,4);beam(view,mid-.48,yy,1.4,mid+.48,yy,1.4,4,{118,88,52});beam(view,mid,yy,1.4,mid,yy,.45,1,{191,177,117})
   local x,y=point(view,mid,yy,.65);P.Rect(view.vg,x-5*k,y-7*k,10*k,8*k,{89,139,151})
  elseif g.arch.saltPan then
   local x,y=point(view,(g.x1+g.x2)/2,g.y2+.15,.1);P.Rect(view.vg,x-23*k,y-7*k,46*k,9*k,{79,91,91});P.Rect(view.vg,x-20*k,y-6*k,40*k,5*k,{191,215,205});for j=0,4 do P.Rect(view.vg,x+(-16+j*8)*k,y-5*k,4*k,3*k,{242,244,219})end
  elseif g.arch.jars then
   for j=0,2 do local x,y=point(view,g.x1+.35+j*.36,g.y2+.15,.04);P.Poly(view.vg,{x-7*k,y-12*k,x-5*k,y-17*k,x+5*k,y-17*k,x+7*k,y-12*k,x+6*k,y,x-6*k,y},{133,89,64});P.Rect(view.vg,x-5*k,y-18*k,10*k,3*k,{167,69,60});P.Rect(view.vg,x-3*k,y-10*k,6*k,6*k,{215,192,133})end
  elseif g.arch.coinSign then
   local x,y=point(view,g.x2-.3,g.y2+.09,.8);P.Rect(view.vg,x-10*k,y-14*k,20*k,23*k,{64,91,91});P.Rect(view.vg,x-6*k,y-10*k,12*k,12*k,{219,168,67});P.Rect(view.vg,x-2*k,y-6*k,4*k,4*k,{66,78,63})
  end
  if g.arch.twinStack then wall(view,g.x1+.3,g.x1+.56,g.y1+.5,g.h+.2,g.h+1.15,'stone',{196,190,162})end
 elseif layer=='overlay' then
  local x,y=point(view,(g.x1+g.x2)*.5,g.y2+.18,0)
  if state.selectedId==b.id then P.Text(view,x,y+16*k,Labels.houses[b.type]or g.def.name or b.type,12*k,{255,231,156})end
  if b.enabled==false then P.Text(view,x,y+5*k,'暂停',10*k,{245,189,108})elseif b.waitReason then P.Text(view,x,y+5*k,'!',12*k,{255,220,112})end
  if b.production then P.Rect(view.vg,x-18*k,y+8*k,36*k,3*k,{48,56,43});P.Rect(view.vg,x-18*k,y+8*k,36*k*math.max(0,math.min(1,b.progress or 0)),3*k,{207,182,92})end
 end
end
return B
