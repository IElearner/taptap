-- Data-driven terrain. Static geometry is retained; only visible paths are sent.
-- A cliff uses an upright 128x32 strip, never a square crushed into a wall.
local P=require('art.Draw')
local Geo=require('reborn.Geography')
local Space=require('reborn.Space')
local Contours=require('art.LandContours')
local Roads=require('art.RoadShape')
local Theme=require('art.MapTheme')
local Definitions=require('data.Definitions')
local Noise=require('art.GroundNoise')
local A=require('art.MapAssetsV7')
local Previous=require('art.MapAssetsV6')
local M={}
local caches=setmetatable({},{__mode='k'})
local warps=setmetatable({},{__mode='k'})
local function key(x,y)return x..','..y end
local function warped(w,x,y)
 local nodes=warps[w];if not nodes then nodes={};warps[w]=nodes end
 local gx,gy=(x+.5)/4,(y+.5)/4;local ix,iy=math.floor(gx),math.floor(gy);local fx,fy=gx-ix,gy-iy
 local function node(xx,yy)
  local k=key(xx,yy);local p=nodes[k]
  if not p then p={(Noise.Hash(w.seed,xx,yy,47)/4294967295-.5)*7,(Noise.Hash(w.seed,xx,yy,53)/4294967295-.5)*7};nodes[k]=p end
  return p
 end
 local a,b,c,d=node(ix,iy),node(ix+1,iy),node(ix,iy+1),node(ix+1,iy+1)
 local function value(index)return(a[index]*(1-fx)+b[index]*fx)*(1-fy)+(c[index]*(1-fx)+d[index]*fx)*fy end
 return x*40+value(1),y*40+value(2)
end
local function append(vg,p)
 nvgMoveTo(vg,p[1],p[2]);for i=3,#p,2 do nvgLineTo(vg,p[i],p[i+1])end;nvgClosePath(vg)
end
local function paint(v,asset,ox,oy,pw,ph)
 local image=P.Image(v,asset.path);if image<=0 then return end
 nvgFillPaint(v.vg,nvgImagePattern(v.vg,ox or 0,oy or 0,pw or asset.width,ph or asset.height,0,image,1));nvgFill(v.vg)
end
local function simplify(points)
 local out={}
 for i,p in ipairs(points)do
  local a,b=points[(i-2)%#points+1],points[i%#points+1]
  if math.abs((p.x-a.x)*(b.y-p.y)-(p.y-a.y)*(b.x-p.x))>1e-7 then out[#out+1]=p end
 end
 return #out>=3 and out or points
end
local function clipped(points,axis,bound,above)
 local out={}
 for i=1,#points,2 do local j=i+2;if j>#points then j=1 end
  local inside=above and points[i+axis]>=bound or not above and points[i+axis]<=bound
  local nextInside=above and points[j+axis]>=bound or not above and points[j+axis]<=bound
  if inside then out[#out+1]=points[i];out[#out+1]=points[i+1]end
  if inside~=nextInside then
   local t=(bound-points[i+axis])/(points[j+axis]-points[i+axis])
   out[#out+1]=points[i]+(points[j]-points[i])*t;out[#out+1]=points[i+1]+(points[j+1]-points[i+1])*t
  end
 end
 return out
end
local function visibleLoops(g,minX,maxX,minY,maxY)
 local id=minX..':'..maxX..':'..minY..':'..maxY
 if g.clipKey==id then return g.clipped end
 g.clipKey=id;g.clipped={}
 for _,loop in ipairs(g.loops)do
  local p=clipped(loop.points,0,(minX-.6)*40,true);p=clipped(p,0,(maxX+.6)*40,false)
  p=clipped(p,1,(minY-.6-g.height)*40,true);p=clipped(p,1,(maxY+.6-g.height)*40,false)
  local reduced={}
  for i=1,#p,2 do
   local a=i-2;if a<1 then a=#p-1 end;local b=i+2;if b>#p then b=1 end
   if math.abs((p[i]-p[a])*(p[b+1]-p[i+1])-(p[i+1]-p[a+1])*(p[b]-p[i]))>1e-7 then reduced[#reduced+1]=p[i];reduced[#reduced+1]=p[i+1]end
  end
  if #reduced>=6 then g.clipped[#g.clipped+1]={points=reduced,hole=loop.hole}end
 end
 return g.clipped
end
local function poly(w,x,y)
 local level=Geo.Level(w,x,y)
 local function equal(dx,dy)return Geo.Level(w,x+dx,y+dy)==level end
 local a=not equal(-1,0)and not equal(0,-1)and .22 or 0
 local b=not equal(1,0)and not equal(0,-1)and .22 or 0
 local c=not equal(1,0)and not equal(0,1)and .22 or 0
 local d=not equal(-1,0)and not equal(0,1)and .22 or 0
 local pts={x-.5+a,y-.5,x+.5-b,y-.5,x+.5,y-.5+b,x+.5,y+.5-c,x+.5-c,y+.5,x-.5+d,y+.5,x-.5,y+.5-d,x-.5,y-.5+a}
 for i=1,#pts,2 do local height=Geo.CellHeight(w,x,y,pts[i],pts[i+1]);local xx,yy=warped(w,pts[i],pts[i+1]);pts[i],pts[i+1]=xx,yy-height*40 end
 return pts
end
local function geometry(w)
 local c=caches[w]
 if c and c.revision==w.terrainRevision and c.levels==w.groundLevels then return c end
 c={revision=w.terrainRevision,levels=w.groundLevels,groups={},rows={},tiles={},roadRows={},roadRevision=-1};caches[w]=c
 local groups={}
 for y=1,w.height do c.rows[y]={cover={},faces={},rims={}};c.tiles[y]={}
  for x=1,w.width do local level=Geo.Level(w,x,y)
   if level and level>=0 then
    local material=w.terrain[key(x,y)]=='grass'and'grass'or'rock_top';local id=level..material
    local g=groups[id]
    if not g then g={level=level,height=Geo.HeightForLevel(level),material=material,cells={},loops={},minX=x,maxX=x,minY=y,maxY=y};groups[id]=g;c.groups[#c.groups+1]=g end
    g.minX=math.min(g.minX,x);g.maxX=math.max(g.maxX,x);g.minY=math.min(g.minY,y);g.maxY=math.max(g.maxY,y)
    local tile={x=x,material=material,height=g.height,points=poly(w,x,y)};c.tiles[y][x]=tile
    if not w.spatial.rampCells[Space.Key(x,y)]then
     g.cells[key(x,y)]={x=x,y=y}
     -- Flat terrain cannot cover a person on the preceding row. Only the
     -- narrow raised edge needs to be repainted among the actors.
     for behind=1,3 do
      local prior=Geo.HeightForLevel(Geo.Level(w,x,y-behind))
      if g.height-prior>behind-.5 then c.rows[y].cover[#c.rows[y].cover+1]=tile;break end
     end
    end
   end
  end
 end
 for _,g in ipairs(c.groups)do
  for _,loop in ipairs(Contours.Build(g.cells))do
   for i,p in ipairs(loop.points)do local xx,yy=warped(w,p.x,p.y);loop.points[i]={x=xx/40,y=yy/40,logicalX=p.x,logicalY=p.y}end
   local retained={points={},hole=loop.hole}
   for _,p in ipairs(simplify(loop.points))do retained.points[#retained.points+1]=p.x*40;retained.points[#retained.points+1]=(p.y-g.height)*40 end
   g.loops[#g.loops+1]=retained
   for i,p in ipairs(loop.points)do local q=loop.points[i%#loop.points+1]
    local dx,dy=q.x-p.x,q.y-p.y;local len=math.sqrt(dx*dx+dy*dy)
    local rx,ry=q.logicalX-p.logicalX,q.logicalY-p.logicalY;local rawLen=math.sqrt(rx*rx+ry*ry)
    local mx,my=(p.logicalX+q.logicalX)/2,(p.logicalY+q.logicalY)/2
    local nx,ny=math.floor(mx+ry/rawLen*.65+.5),math.floor(my-rx/rawLen*.65+.5)
    local rank=Geo.Level(w,nx,ny);local bottom=Geo.HeightForLevel(rank)
    local ramp=w.spatial.rampCells[Space.Key(nx,ny)]
    for _,s in ipairs({p,q})do ramp=ramp or w.spatial.rampCells[Space.Key(math.floor(s.logicalX+.5),math.floor(s.logicalY+.5))]end
    if bottom<g.height-.01 and not ramp then
     local row=math.max(1,math.min(w.height,math.floor(my+.5-1e-6)))
     local f={minX=math.min(p.x,q.x),maxX=math.max(p.x,q.x),wet=not rank or rank<0,grass=g.material=='grass',top=g.height,bottom=bottom}
     local ax,ay,bx,by=p.x*40,(p.y-g.height)*40,q.x*40,(q.y-g.height)*40
     f.body={ax,ay,bx,by,bx,(q.y-bottom)*40,ax,(p.y-bottom)*40}
     local ix,iy=-dy/len,dx/len
     local before,after=loop.points[(i-2)%#loop.points+1],loop.points[(i+1)%#loop.points+1]
     local function joint(a,b,c)
      local ux,uy=b.x-a.x,b.y-a.y;local vx,vy=c.x-b.x,c.y-b.y
      local ul,vl=math.sqrt(ux*ux+uy*uy),math.sqrt(vx*vx+vy*vy)
      local nx,ny=-uy/ul-vy/vl,ux/ul+vx/vl;local dot=nx*(-vy/vl)+ny*(vx/vl)
      if math.abs(dot)<.1 then return -vy/vl,vx/vl end
      return nx/dot,ny/dot
     end
     local px,py=joint(before,p,q);local qx,qy=joint(p,q,after)
     local function outside(dx)return dx<-.001 and 1 or 12 end
     local function inside(dx)return dx<-.001 and 3 or 4 end
     local pa=(outside(p.logicalX-before.logicalX)+outside(rx))*.5;local qa=(outside(rx)+outside(after.logicalX-q.logicalX))*.5
     local pi=(inside(p.logicalX-before.logicalX)+inside(rx))*.5;local qi=(inside(rx)+inside(after.logicalX-q.logicalX))*.5
     f.rim={ax-px*pa,ay-py*pa,bx-qx*qa,by-qy*qa,bx+qx*qi,by+qy*qi,ax+px*pi,ay+py*pi}
     f.grassLine={ax+px*pi,ay+py*pi,bx+qx*qi,by+qy*qi}
     f.lip={ax,ay-2,bx,by-2,bx,by+9,ax,ay+9}
     local salt=(math.floor(mx*80)+math.floor(my*80)*31)%17
     local t0=.05+salt*.012;local t1=math.min(.95,t0+.42+salt*.009)
     f.foam={p.x*40+dx*40*t0-ix*3,(p.y-bottom)*40+dy*40*t0-iy*3+1,p.x*40+dx*40*t1-ix*3,(p.y-bottom)*40+dy*40*t1-iy*3+1}
     f.foams={}
     local line=f.foam;local pieces=math.max(1,math.ceil(math.sqrt((line[3]-line[1])^2+(line[4]-line[2])^2)/8))
     for piece=0,pieces-1 do
      local t=(piece+.5)/pieces;local xx=(line[1]+(line[3]-line[1])*t)/40;local yy=(line[2]+(line[4]-line[2])*t)/40
      local wy=Geo.UnprojectY(w,xx,yy)
      if Geo.Water(w,math.floor(xx+.5),math.floor(wy+.5))then
       local a,b=piece/pieces,(piece+1)/pieces
       f.foams[#f.foams+1]={line[1]+(line[3]-line[1])*a,line[2]+(line[4]-line[2])*a,line[1]+(line[3]-line[1])*b,line[2]+(line[4]-line[2])*b}
      end
     end
     if rx<-.001 then c.rows[row].faces[#c.rows[row].faces+1]=f else c.rows[row].rims[#c.rows[row].rims+1]=f end
    end
   end
  end
 end
 local function merge(list)
  local out={}
  for _,f in ipairs(list)do local p=out[#out];local a=p and p.body;local b=f.body
   if p and p.top==f.top and p.bottom==f.bottom and p.wet==f.wet and p.grass==f.grass
    and math.abs(a[3]-b[1])+math.abs(a[4]-b[2])<1e-6
    and math.abs((a[3]-a[1])*(b[4]-b[2])-(a[4]-a[2])*(b[3]-b[1]))<1e-6 then
    for _,name in ipairs({'body','rim','lip'})do local first,last=p[name],f[name];p[name]={first[1],first[2],last[3],last[4],last[5],last[6],first[7],first[8]}end
    p.grassLine[3],p.grassLine[4]=f.grassLine[3],f.grassLine[4]
    p.minX,p.maxX=math.min(p.minX,f.minX),math.max(p.maxX,f.maxX)
    for _,foam in ipairs(f.foams)do p.foams[#p.foams+1]=foam end
   else out[#out+1]=f end
  end
  return out
 end
 for _,row in ipairs(c.rows)do
  row.faces=merge(row.faces);row.rims=merge(row.rims);row.faceBatches={};row.lipBatches={};row.coverBatches={}
  local faces,lips,covers={},{},{}
  for _,f in ipairs(row.faces)do
   local id=f.top..':'..f.bottom..':'..tostring(f.wet);local batch=faces[id]
   if not batch then batch={top=f.top,bottom=f.bottom,wet=f.wet,items={}};faces[id]=batch;row.faceBatches[#row.faceBatches+1]=batch end
   batch.items[#batch.items+1]=f
   if f.grass then local b=lips[f.top];if not b then b={top=f.top,items={}};lips[f.top]=b;row.lipBatches[#row.lipBatches+1]=b end;b.items[#b.items+1]=f end
  end
  for _,t in ipairs(row.cover)do local id=t.height..':'..t.material;local batch=covers[id]
   if not batch then batch={height=t.height,material=t.material,items={}};covers[id]=batch;row.coverBatches[#row.coverBatches+1]=batch end
   batch.items[#batch.items+1]=t
  end
 end
 return c
end
local function native(view,w,fn)
 local v=view.landNative
 if not v then
  v={zoom=1};view.landNative=v
  v.flatProject=function(x,y,h)return x*40,(y-(h or 0))*40 end
  v.project=function(x,y)return x*40,(y-Geo.HeightAt(v.world,x,y))*40 end
 end
 v.vg,v.world,v.fontId,v.artImages=view.vg,w,view.fontId,view.artImages
 local ox,oy=view.flatProject(0,0)
 nvgSave(view.vg);nvgTranslate(view.vg,ox,oy);nvgScale(view.vg,view.zoom,view.zoom);fn(v);nvgRestore(view.vg)
 view.artImages=v.artImages
end
local function roads(w,c)
 if c.roadRevision==(w.roadRevision or 0)and c.roadSource==w.roads then return end
 c.roadRevision=w.roadRevision or 0;c.roadSource=w.roads;c.roadRows={};c.roadItems=c.roadItems or{}
 local items={}
 for y=1,w.height do c.roadRows[y]={}end
 for roadKey,r in pairs(w.roads)do if type(r)=='table'and Roads.Complete(r)and not r.bridgeId then
  local x,y=r.x,r.y;local item={x=x,material='cobble',polygons={},edges={}}
  local shape=Roads.Get(w,x,y)
  local old=c.roadItems[roadKey]
  if old and old.source==r and old.shape==shape then item=old
  else
  for _,p in ipairs(shape.polygons)do local pts={}
   for i=1,#p,2 do local xx,yy=warped(w,p[i],p[i+1]);pts[#pts+1]=xx;pts[#pts+1]=yy-Geo.CellHeight(w,x,y,p[i],p[i+1])*40 end
   local area=0
   for i=1,#pts,2 do local j=i+2;if j>#pts then j=1 end;area=area+pts[i]*pts[j+1]-pts[j]*pts[i+1]end
   if area<0 then local ordered={};for i=#pts-1,1,-2 do ordered[#ordered+1]=pts[i];ordered[#ordered+1]=pts[i+1]end;pts=ordered end
   item.polygons[#item.polygons+1]=pts
  end
  for _,line in ipairs(shape.outlineSegments or{})do local p={}
   for i=1,4,2 do local xx,yy=warped(w,line[i],line[i+1]);p[#p+1]=xx;p[#p+1]=yy-Geo.CellHeight(w,x,y,line[i],line[i+1])*40 end
   item.edges[#item.edges+1]=p
  end
  item.source,item.shape=r,shape
  end
  items[roadKey]=item
  c.roadRows[y][#c.roadRows[y]+1]=item
 end end
 c.roadItems=items
end
local function roadPaint(v,c,minX,maxX,minY,maxY,cover)
 for _,material in ipairs({'earth','cobble'})do local begun=false
  for row=minY,maxY do for _,r in ipairs(c.roadRows[row]or{})do
   if r.x>=minX and r.x<=maxX and r.material==material and(not cover or cover[r.x])then
    if not begun then nvgBeginPath(v.vg);begun=true end
    for _,p in ipairs(r.polygons)do append(v.vg,p)end
   end
  end end
  if begun then
   local asset=material=='earth'and A.earth or Previous.cobble;paint(v,asset,0,0,asset.width or asset.size,asset.height or asset.size)
   nvgBeginPath(v.vg)
   for row=minY,maxY do for _,r in ipairs(c.roadRows[row]or{})do
    if r.x>=minX and r.x<=maxX and r.material==material and(not cover or cover[r.x])then
     for _,p in ipairs(r.edges)do nvgMoveTo(v.vg,p[1],p[2]);nvgLineTo(v.vg,p[3],p[4])end
    end
   end end
   nvgStrokeColor(v.vg,P.Color(material=='earth'and{161,126,71,115}or{99,101,86,110}));nvgStrokeWidth(v.vg,1.2);nvgStroke(v.vg)
  end
 end
end
local function field(v,w,x,y,f)
 local pts={};for _,p in ipairs({{x-.47,y-.47},{x+.47,y-.47},{x+.47,y+.47},{x-.47,y+.47}})do pts[#pts+1]=p[1]*40;pts[#pts+1]=(p[2]-Geo.CellHeight(w,x,y,p[1],p[2]))*40 end
 nvgBeginPath(v.vg);append(v.vg,pts);paint(v,A.earth)
 local mature=f.stage=='ripe'or f.stage=='grown'or f.stage=='harvest';local planted=(f.age and f.age>0)or f.stage=='growing'or mature
 for i=0,4 do local yy=y-.36+i*.17;local ax,ay=v.project(x-.4,yy);local bx,by=v.project(x+.4,yy)
  P.Line(v.vg,ax,ay,bx,by,{129,90,54},1)
  if f.kind=='wine'and f.state=='complete'then
   P.Line(v.vg,ax,ay,ax,ay-13,{110,77,45},2);P.Line(v.vg,bx,by,bx,by-13,{110,77,45},2)
   P.Line(v.vg,ax,ay-9,bx,by-9,{139,126,92},1)
   if planted then for j=0,4 do local px,py=v.project(x-.32+j*.16,yy)
    P.Rect(v.vg,px,py-12,5,7,{70,106,49});if mature then P.Rect(v.vg,px+1,py-7,2,3,{114,71,108})end
   end end
  elseif planted then for j=0,6 do local px,py=v.project(x-.36+j*.12,yy)
   local hh=mature and 11 or 3+math.min(7,(f.age or f.growth or 0)*7/255)
   P.Line(v.vg,px,py,px+1,py-hh,mature and{192,155,67}or{107,144,59},1)
   if mature then P.Rect(v.vg,px,py-hh,2,3,{232,191,84})end
  end end
 end
end
local function visible(f,minX,maxX)return f.maxX>=minX-.6 and f.minX<=maxX+.6 end
local function edges(v,list,row,minX,maxX,body,faceBatches,lipBatches)
 if body then
  for _,batch in ipairs(faceBatches)do
   local begun=false
   for _,f in ipairs(batch.items)do if visible(f,minX,maxX)then
    if not begun then nvgBeginPath(v.vg);begun=true end;append(v.vg,f.body)
   end end
   if begun then
    local asset=batch.wet and(row%3==1 and A.wet_cliff_alt or A.wet_cliff)or(row%3==1 and A.cliff_alt or A.cliff)
    paint(v,asset,0,(row+.5-batch.top)*40,128,math.max(32,(batch.top-batch.bottom)*40))
   end
  end
 end
 local begun=false
 for _,f in ipairs(list)do if visible(f,minX,maxX)then if not begun then nvgBeginPath(v.vg);begun=true end;append(v.vg,f.rim)end end
 if begun then paint(v,A.rock_top)end
 if body then
  for _,batch in ipairs(lipBatches)do begun=false
   for _,f in ipairs(batch.items)do if visible(f,minX,maxX)then if not begun then nvgBeginPath(v.vg);begun=true end;append(v.vg,f.lip)end end
   if begun then paint(v,A.grass_lip,0,(row+.5-batch.top)*40-2,128,16)end
  end
 else
  begun=false
  for _,f in ipairs(list)do if f.grass and visible(f,minX,maxX)then
   if not begun then nvgBeginPath(v.vg);begun=true end;local p=f.grassLine;nvgMoveTo(v.vg,p[1],p[2]);nvgLineTo(v.vg,p[3],p[4])
  end end
  if begun then nvgStrokeColor(v.vg,P.Color({131,170,43}));nvgStrokeWidth(v.vg,2);nvgStroke(v.vg)end
 end
 begun=false
 for _,f in ipairs(list)do if f.wet and visible(f,minX,maxX)then
  for _,p in ipairs(f.foams)do if not begun then nvgBeginPath(v.vg);begun=true end;nvgMoveTo(v.vg,p[1],p[2]);nvgLineTo(v.vg,p[3],p[4])end
 end end
 if begun then nvgStrokeColor(v.vg,P.Color({141,218,231,190}));nvgStrokeWidth(v.vg,1.5);nvgStroke(v.vg)end
end
function M.Draw(view,w,minX,maxX,minY,maxY)
 local c=geometry(w);c.occupied=Space.Occupancy(w.spatial);roads(w,c)
 native(view,w,function(v)
  local ox,oy=view.flatProject(0,0);local z=view.zoom
  local x=((view.left or 0)-ox)/z;local y=((view.top or 0)-oy)/z
  P.TexturePoly(v,{x,y,x+view.viewportWidth/z,y,x+view.viewportWidth/z,y+view.viewportHeight/z,x,y+view.viewportHeight/z},A.water.path,0,math.floor((w.tick or 0)/12)%128,128,128)
  for _,g in ipairs(c.groups)do if g.maxX>=minX and g.minX<=maxX and g.maxY>=minY and g.minY<=maxY then
   nvgBeginPath(v.vg)
   for _,loop in ipairs(visibleLoops(g,minX,maxX,minY,maxY))do append(v.vg,loop.points);nvgPathWinding(v.vg,loop.hole and NVG_HOLE or NVG_SOLID)end
   paint(v,A[g.material],0,-g.height*40)
  end end
  for row=minY,maxY do for x=minX,maxX do if w.spatial.rampCells[Space.Key(x,row)]then
   nvgBeginPath(v.vg);append(v.vg,c.tiles[row][x].points);paint(v,Previous.ramp,0,0,80,80)
  end end end
  roadPaint(v,c,minX,maxX,minY,maxY)
  for _,f in pairs(w.fields)do if f.x>=minX and f.x<=maxX and f.y>=minY and f.y<=maxY then field(v,w,f.x,f.y,f)end end
  if view.terrainGrid then
   nvgBeginPath(v.vg)
   for row=minY,maxY do for x=minX,maxX do local tile=c.tiles[row][x]
    if tile then local p=tile.points;nvgMoveTo(v.vg,p[1],p[2]);nvgLineTo(v.vg,p[3],p[4]);nvgMoveTo(v.vg,p[1],p[2]);nvgLineTo(v.vg,p[13],p[14])end
   end end
   nvgStrokeColor(v.vg,P.Color({221,217,179,90}));nvgStrokeWidth(v.vg,1);nvgStroke(v.vg)
  end
 end)
end
function M.Prepare(view,w,draw,minX,maxX,minY,maxY)
 local signature=table.concat({minX,maxX,minY,maxY,w.nextId,w.resourceRevision or 0,w.roadRevision or 0},':')
 local dynamic={};view.landCoverUnits=dynamic
 for _,item in ipairs(draw)do if item.kind=='unit'then
  local p=item.position or item.entity;local y=(p.y-Geo.HeightAt(w,p.x,p.y))*40
  local o={x1=p.x*40-30,y1=y-64,x2=p.x*40+30,y2=y+8,minDepth=item.depth}
  for row=math.max(1,math.floor(item.depth+.495)+1),math.min(w.height,math.ceil(item.depth+4.5))do
   if not dynamic[row]then dynamic[row]={}end;dynamic[row][#dynamic[row]+1]=o
  end
 end end
 if view.landCoverWorld==w and view.landCoverSignature==signature then return end
 view.landCoverWorld,view.landCoverSignature=w,signature
 local rows={};view.landCoverObjects=rows
 local objects={}
 for _,item in ipairs(draw)do if item.kind~='terrain'and item.kind~='unit'then
  local e=item.entity;local id=item.kind..':'..tostring(e.id);local o=objects[id]
  if o then o.minDepth=math.min(o.minDepth,item.depth);o.maxDepth=math.max(o.maxDepth,item.depth)
  else
   local pos=item.position or e;local x,y=pos.x or e.x,pos.y or e.y
   local bx,by,bw,bh
   if item.kind=='building'then
    local d=Definitions.houses[e.type];local h=Geo.HeightAt(w,e.x,e.y)
    bx=(e.x-.7)*40;by=(e.y-h-4)*40;bw=(d.width+1.4)*40;bh=(d.height+5)*40
   elseif item.kind=='resource'or item.kind=='decoration'then
    local a=item.kind=='resource'and Theme.Node(w,e)or Theme.Decoration(w,e)
    if a and a.bbox then
     x=x+(e.artOffsetX or e.offsetX or 0)/40;y=y+(e.artOffsetY or e.offsetY or 0)/40
     bx=x*40-64+a.bbox[1];by=(y-Geo.HeightAt(w,x,y))*40-120+a.bbox[2]
     bw=a.bbox[3]-a.bbox[1];bh=a.bbox[4]-a.bbox[2]
    end
   elseif item.kind=='bridge'then
    bx=((e.x0 or e.x)-2)*40;by=((e.y0 or e.y)-4)*40
    bw=((e.x1 or e.x)-(e.x0 or e.x)+5)*40;bh=((e.y1 or e.y)-(e.y0 or e.y)+6)*40
   else bx=x*40-30;by=(y-Geo.HeightAt(w,x,y))*40-64;bw,bh=60,72 end
   if bx then objects[id]={x1=bx,y1=by,x2=bx+bw,y2=by+bh,minDepth=item.depth,maxDepth=item.depth}end
  end
 end end
 for sourceRow=math.max(1,minY-4),maxY do
  for index,f in ipairs(geometry(w).rows[sourceRow].faces)do if visible(f,minX,maxX)then
   local x1,y1,x2,y2=math.huge,math.huge,-math.huge,-math.huge
   for i=1,#f.body,2 do x1=math.min(x1,f.body[i]);x2=math.max(x2,f.body[i]);y1=math.min(y1,f.body[i+1]);y2=math.max(y2,f.body[i+1])end
   objects['cliff-'..sourceRow..':'..index]={x1=x1,y1=y1,x2=x2,y2=y2,minDepth=sourceRow+.495,maxDepth=sourceRow+.495}
  end end
 end
 for _,o in pairs(objects)do
  for row=math.max(1,math.floor(o.minDepth+.495)+1),math.min(w.height,math.ceil(o.maxDepth+4.5))do
   if not rows[row]then rows[row]={}end;rows[row][#rows[row]+1]=o
  end
 end
 local covered={};view.landStaticCovered=covered
 for row=minY,maxY do local cells={};covered[row]=cells
  for _,t in ipairs(geometry(w).rows[row].cover)do if t.x>=minX and t.x<=maxX then
   local x1,x2=(t.x-.5)*40,(t.x+.5)*40;local y1,y2=(row-.5-t.height)*40,(row+.5-t.height)*40
   for _,o in ipairs(rows[row]or{})do
    if o.minDepth<row-.495 and o.x1<x2 and o.x2>x1 and o.y1<y2 and o.y2>y1 then cells[t.x]=true;break end
   end
  end end
 end
end
local function needsCover(view,row,t)
 if view.landStaticCovered and view.landStaticCovered[row]and view.landStaticCovered[row][t.x]then return true end
 local x1,x2=(t.x-.5)*40,(t.x+.5)*40;local y1,y2=(row-.5-t.height)*40,(row+.5-t.height)*40
 for _,o in ipairs(view.landCoverUnits and view.landCoverUnits[row]or{})do
  if o.minDepth<row-.495 and o.x1<x2 and o.x2>x1 and o.y1<y2 and o.y2>y1 then return true end
 end
 return false
end
function M.Items(w,minY,maxY)
 local c=geometry(w);local out={}
 for row=minY,maxY do local r=c.rows[row]
  if #r.cover>0 or #r.rims>0 then out[#out+1]={kind='terrain',entity={id='top-'..row,y=row},layer='top',depth=row-.495,row=row}end
  if #r.faces>0 then out[#out+1]={kind='terrain',entity={id='face-'..row,y=row},layer='face',depth=row+.495,row=row}end
 end
 return out
end
function M.DrawRow(view,w,row,layer,minX,maxX)
 local c=geometry(w);local r=c.rows[row]
 native(view,w,function(v)
  if layer=='face'then edges(v,r.faces,row,minX,maxX,true,r.faceBatches,r.lipBatches);return end
  local covered={}
  for _,batch in ipairs(r.coverBatches)do local begun=false
    for _,t in ipairs(batch.items)do if t.x>=minX and t.x<=maxX and not c.occupied[Space.Key(t.x,row)]and needsCover(view,row,t)then
     if not begun then nvgBeginPath(v.vg);begun=true end;append(v.vg,t.points);covered[t.x]=true
    end end
    if begun then paint(v,A[batch.material],0,-batch.height*40)end
  end
  if next(covered)then
   roadPaint(v,c,minX,maxX,row,row,covered)
   for x in pairs(covered)do local f=w.fields[key(x,row)];if f then field(v,w,x,row,f)end end
  end
  edges(v,r.rims,row,minX,maxX,false)
 end)
end
return M
