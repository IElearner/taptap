-- KaM-style unrotated terrain plane:40px tiles, native height /33.333.
-- heightMap[i,j] is the NW vertex of cell(i,j), at world(i-.5,j-.5).
local P=require('art.Draw')
local Theme=require('art.MapTheme')
local Roads=require('art.RoadShape')
local Grass=require('art.GrassTerrain')
local Noise=require('art.GroundNoise')
local T={CELL=40,HEIGHT_DIV=33.333}
-- Immutable paints are shared; visible tiles and crop stems do not need
-- fresh color arrays every frame.
local paints={surface={245,248,232},grass={250,250,245},soil={87,73,48},post={131,99,55},wire={132,123,80},leaf={83,116,49},grape={99,75,105},ripe={201,174,76},growing={114,139,64},grain={225,194,93}}
local function key(x,y)return x..','..y end
-- Geography is immutable during play. Keep derived coefficients outside saved
-- worlds; replacing either map or bumping terrainRevision invalidates them.
-- Roads and crops remain live; only immutable geography is retained.
local terrainCaches=setmetatable({}, {__mode='k'})
local mineralCaches=setmetatable({}, {__mode='k'})
local mineralPalette={
 stone={tint={204,206,190},dark={103,111,105},light={203,207,188}},
 coal={tint={104,114,126},dark={38,43,51},light={105,117,131}},
 iron={tint={188,135,112},dark={110,68,52},light={211,151,112}},
 gold={tint={197,174,112},dark={134,100,45},light={239,205,104}},
 brine={tint={183,211,204},dark={116,154,151},light={222,235,214}},
}
local function minerals(w)
 local c=mineralCaches[w]
 if not c or c.source~=w.resources or c.revision~=(w.resourceRevision or 0)then
  c={source=w.resources,revision=w.resourceRevision or 0,tiles={}};mineralCaches[w]=c
  for _,r in pairs(w.resources or{})do
   if mineralPalette[r.kind]and not r.removed then c.tiles[key(r.x,r.y)]=r end
  end
 end
 return c.tiles
end
function T.MineralAt(w,x,y)return minerals(w)[key(x,y)]end
local function geometry(w)
 local c=terrainCaches[w]
 if not c or c.map~=w.heightMap or c.terrain~=w.terrain or c.revision~=w.terrainRevision then
  c={map=w.heightMap,terrain=w.terrain,revision=w.terrainRevision,heights={},lighting={},projected={},cells={},minHeight=0,maxHeight=0}
  for _,height in pairs(w.heightMap or{})do c.minHeight=math.min(c.minHeight,height/T.HEIGHT_DIV);c.maxHeight=math.max(c.maxHeight,height/T.HEIGHT_DIV)end
  terrainCaches[w]=c
 end
 return c
end
function T.HeightAt(w,x,y)
 if w and w.groundLevels then return require('reborn.Geography').HeightAt(w,x,y)end
 local h=w and w.heightMap
 if not h then return 0 end
 local gx,gy=x+.5,y+.5;local ix,iy=math.floor(gx),math.floor(gy);local fx,fy=gx-ix,gy-iy
 local rows=geometry(w).heights;local row=rows[iy];if not row then row={};rows[iy]=row end
 local c=row[ix]
 if not c then
  local a,b,d,e=h[key(ix,iy)]or 0,h[key(ix+1,iy)]or 0,h[key(ix,iy+1)]or 0,h[key(ix+1,iy+1)]or 0
  c={a/T.HEIGHT_DIV,(b-a)/T.HEIGHT_DIV,(d-a)/T.HEIGHT_DIV,(e-d-b+a)/T.HEIGHT_DIV};row[ix]=c
 end
 return c[1]+c[2]*fx+c[3]*fy+c[4]*fx*fy
end
function T.Kind(w,x,y)
 local t=w.terrain and w.terrain[key(x,y)]
 if type(t)=='table' then return t.kind or 'grass' end
 return t or 'grass'
end
local function quad(view,x1,y1,x2,y2)
 local a,b=view.project(x1,y1);local c,d=view.project(x2,y1);local e,f=view.project(x2,y2);local g,h=view.project(x1,y2)
 return {a,b,c,d,e,f,g,h}
end
local function blended(view,w,x,y,kind)
 local function same(dx,dy)
  local k=T.Kind(w,x+dx,y+dy)
  return k==kind or kind=='sand' and k=='water'
 end
 local function cut(ax,ay,bx,by)
  if not same(ax,ay) and not same(bx,by) then return kind=='mountain' and .24 or .34 end
  return 0
 end
 local a,b,c,d=cut(-1,0,0,-1),cut(1,0,0,-1),cut(1,0,0,1),cut(-1,0,0,1)
 local out={}
 for _,p in ipairs({{x-.5+a,y-.5},{x+.5-b,y-.5},{x+.5,y-.5+b},{x+.5,y+.5-c},{x+.5-c,y+.5},{x-.5+d,y+.5},{x-.5,y+.5-d},{x-.5,y-.5+a}})do
  local sx,sy=view.project(p[1],p[2]);out[#out+1]=sx;out[#out+1]=sy
 end
 return out
end
local function texture(view,poly,name,color)
 local ox,oy=view.flatProject(0,0)
 local path,pixels=Theme.Material(view.world,name)
 local base,alpha=Theme.Surface(view.world,name)
 if base then P.Poly(view.vg,poly,base)end
 if alpha==0 then return end
 P.TexturePoly(view,poly,path,ox,oy,pixels*view.zoom,pixels*view.zoom,Theme.Active(view.world)and{255,255,255,alpha or 255}or color)
end
local function coastal(w,x,y)
 for dy=-2,2 do for dx=-2,2 do if T.Kind(w,x+dx,y+dy)=='water' then return true end end end
 return false
end
local function shore(view,w,x,y)
 local native=Theme.Active(w)
 local function width(wx,wy)
  if native then return .18+.36*Noise.Value(w.seed,wx*40,wy*40,116,7)end
  local n=(math.floor(wx*8+.5)*73+math.floor(wy*8+.5)*149)%17;return .10+n*.0035
 end
 for _,side in ipairs({{0,-1},{1,0},{0,1},{-1,0}})do
  if T.Kind(w,x+side[1],y+side[2])=='water' then
   local vertices={}
   local horizontal=side[2]~=0;local sign=horizontal and side[2]or side[1]
   local function vertex(t,inside)
    local wx,wy=x-.5+t,y+sign*.5
    if not horizontal then wx,wy=x+sign*.5,y-.5+t end
    if native then
     local jitter=Noise.Hash(w.seed,math.floor(wx*8+.5),math.floor(wy*8+.5),8)%4/40
     if horizontal then wy=wy+sign*jitter else wx=wx+sign*jitter end
    end
    if inside then if horizontal then wy=wy-sign*width(wx,wy)else wx=wx-sign*width(wx,wy)end end
    local sx,sy=view.project(wx,wy);vertices[#vertices+1]=sx;vertices[#vertices+1]=sy
   end
   for j=0,8 do vertex(j/8,false)end;for j=8,0,-1 do vertex(j/8,true)end
   texture(view,vertices,'sand',{236,235,211})
  end
 end
 -- Sparse mineral grains soften the outer bank, without turning a 40px cell yellow.
 for j=0,native and-1 or 7 do
  local xx=x-.4+((j*7+x*3)%13)/16;local yy=y-.4+((j*5+y*7)%11)/14
  local sx,sy=view.project(xx,yy);P.Rect(view.vg,sx,sy,view.zoom,view.zoom,{157,150,99,95})
 end
end
local function complete(road)return road==true or (type(road)=='table' and road.state=='complete')end
-- Ore belongs to the shared terrain surface, rather than a standing rock icon.
-- Adjacent vein cells join; only the outer corners taper back into the ground.
local function mineralGround(view,w,cell,veins,rect)
 local x,y=cell.x,cell.y;local r=veins[key(x,y)];if not r then return end
 if Theme.Node(w,r)then return end
 local palette=mineralPalette[r.kind];if not palette then return end
 local function same(dx,dy)local other=veins[key(x+dx,y+dy)];return other and other.kind==r.kind end
 local a=not same(-1,0)and not same(0,-1)and .16 or 0
 local b=not same(1,0)and not same(0,-1)and .16 or 0
 local c=not same(1,0)and not same(0,1)and .16 or 0
 local d=not same(-1,0)and not same(0,1)and .16 or 0
 local polygon={}
 for _,p in ipairs({{x-.5+a,y-.5},{x+.5-b,y-.5},{x+.5,y-.5+b},{x+.5,y+.5-c},{x+.5-c,y+.5},{x-.5+d,y+.5},{x-.5,y+.5-d},{x-.5,y-.5+a}})do
  local sx,sy=view.project(p[1],p[2]);polygon[#polygon+1]=sx;polygon[#polygon+1]=sy
 end
 local full=math.max(1,r.initialQuantity or r.maxQuantity or r.quantity or 1)
 local fraction=math.max(0,math.min(1,(r.quantity or 0)/full))
 local richness=r.kind=='brine'and 1 or fraction
 local tint={};for i=1,3 do tint[i]=math.floor(157+(palette.tint[i]-157)*(.3+.7*richness))end
 texture(view,polygon,r.kind=='brine'and'sand'or'rock',tint)
 -- Stable two-tone pixel clusters: mining removes grains gradually without
 -- flickering or changing the underlying surface's scale and lighting.
 local count=math.ceil(14*fraction)
 for j=1,count do
  local h=(x*73856093+y*19349663+j*83492791)%2147483647
  local xx=x-.36+(h%71)/100;local yy=y-.36+(math.floor(h/71)%71)/100
  local sx,sy=view.project(xx,yy)
  rect(view.vg,sx,sy,2+(j%3==0 and 1 or 0),1+(j%4==0 and 1 or 0),palette.dark)
  rect(view.vg,sx,sy-1,1+(j%2),1,palette.light)
 end
end
local function shadeTriangle(view,x0,y0,x1,y1,x2,y2,a,b,c)
 local lo=math.min(a,b,c);local hi=math.max(a,b,c)
 if hi<.1 then return end
 nvgBeginPath(view.vg);nvgMoveTo(view.vg,x0,y0);nvgLineTo(view.vg,x1,y1);nvgLineTo(view.vg,x2,y2);nvgClosePath(view.vg)
 local det=(x1-x0)*(y2-y0)-(x2-x0)*(y1-y0)
 if math.abs(det)<1e-8 or hi-lo<.1 then nvgFillColor(view.vg,nvgRGBA(0,0,0,math.floor(lo+.5)))
 else
  local gx=((b-a)*(y2-y0)-(c-a)*(y1-y0))/det;local gy=((x1-x0)*(c-a)-(x2-x0)*(b-a))/det;local norm=gx*gx+gy*gy
  if norm<1e-12 then nvgFillColor(view.vg,nvgRGBA(0,0,0,math.floor(lo+.5)))
  else nvgFillPaint(view.vg,nvgLinearGradient(view.vg,x0+gx*(lo-a)/norm,y0+gy*(lo-a)/norm,x0+gx*(hi-a)/norm,y0+gy*(hi-a)/norm,nvgRGBA(0,0,0,math.floor(lo+.5)),nvgRGBA(0,0,0,math.floor(hi+.5))))end
 end
 nvgFill(view.vg)
end
local function drawTerrain(view,w,minX,maxX,minY,maxY,visibleBounds)
 local cache=geometry(w);local lighting=cache.lighting
 local function vertexLight(i,j)
  local id=key(i,j);if lighting[id]~=nil then return lighting[id]end
  local x,y=i-.5,j-.5
  local dx=T.HeightAt(w,x+.5,y)-T.HeightAt(w,x-.5,y);local dy=T.HeightAt(w,x,y+.5)-T.HeightAt(w,x,y-.5)
  local light=math.max(.35,math.min(1,1+dx*.65-dy*.95))
  local alpha=(1-light)*180;lighting[id]=alpha;return alpha
 end
 local groups={};local order={};local tiles={};local fieldLines={};local fieldRects={};local veins=minerals(w)
 local function fieldLine(v,x,y,xx,yy,color,width)
  local id=table.concat(color,',')..':'..width;local g=fieldLines[id]
  if not g then g={color=color,width=width,lines={}};fieldLines[id]=g end
  local lines=g.lines;local n=#lines;lines[n+1]=x;lines[n+2]=y;lines[n+3]=xx;lines[n+4]=yy
 end
 local function fieldRect(v,x,y,width,height,color)
  local id=table.concat(color,',');local g=fieldRects[id]
  if not g then g={color=color,rects={}};fieldRects[id]=g end
  local rects=g.rects;local n=#rects
  rects[n+1]=math.floor(x+.5);rects[n+2]=math.floor(y+.5)
  rects[n+3]=math.max(1,math.floor(width+.5));rects[n+4]=math.max(1,math.floor(height+.5))
 end
 local function enqueue(poly,name,tint)
  local id=name..':'..table.concat(tint,',');local group=groups[id]
  if not group then group={name=name,tint=tint,polys={}};groups[id]=group;order[#order+1]=group end
  group.polys[#group.polys+1]=poly
 end
 for y=minY,maxY do for x=minX,maxX do
  local id=key(x,y);local cell=cache.cells[id]
  if not cell then
   local kind=T.Kind(w,x,y);local material='grass'
   if kind=='water' then material='water' elseif kind=='mountain' or kind=='blocked' then material='rock' elseif kind=='sand' then material='sand' elseif kind=='dirt' or kind=='earth' then material='earth' elseif kind=='meadow' then material='meadow' end
   cell={x=x,y=y,kind=kind,material=material,polygon=quad(view,x-.5,y-.5,x+.5,y+.5)}
   cell.coastal=kind=='sand' and coastal(w,x,y)
   if kind=='water' or kind=='mountain' or kind=='sand' then cell.blended=blended(view,w,x,y,kind)end
   cache.cells[id]=cell
  end
  local kind,material,polygon=cell.kind,cell.material,cell.polygon
  local tint=paints.surface
  if cell.coastal then
   enqueue(polygon,'grass',paints.grass)
  elseif kind=='water' or kind=='mountain' or kind=='sand' then
   enqueue(polygon,'grass',paints.grass)
   enqueue(Theme.Active(w)and kind=='water'and polygon or cell.blended,material,tint)
  else enqueue(polygon,material,tint)end
  tiles[#tiles+1]=cell
 end end
 -- One texture paint/fill per material, rather than one per visible tile.
 -- Background grass goes first; coast/rock/water shapes lie within their tile.
 table.sort(order,function(a,b)return a.name=='grass'and b.name~='grass'end)
 local ox,oy=view.flatProject(0,0)
 for _,group in ipairs(order)do
  if Theme.Active(w)and group.name=='grass'and not w.heightMap then
   -- A single flat land fill also removes NanoVG antialias fringes along
   -- the old per-cell subpaths; grass decals supply all surface detail.
   local base=Theme.Surface(w,'grass')
   P.Poly(view.vg,quad(view,minX-.5,minY-.5,maxX+.5,maxY+.5),base)
   Grass.Draw(view,w,minX,maxX,minY,maxY)
  else
  local path,pixels=Theme.Material(w,group.name);local image=P.Image(view,path)
  if image>0 then
   nvgBeginPath(view.vg)
   for _,poly in ipairs(group.polys)do
    nvgMoveTo(view.vg,poly[1],poly[2]);for i=3,#poly,2 do nvgLineTo(view.vg,poly[i],poly[i+1])end;nvgClosePath(view.vg)
   end
   local base,alpha=Theme.Surface(w,group.name)
   if base then nvgFillColor(view.vg,P.Color(base));nvgFill(view.vg)end
   if alpha~=0 then nvgFillPaint(view.vg,nvgImagePatternTinted(view.vg,ox,oy,pixels*view.zoom,pixels*view.zoom,0,image,P.Color(Theme.Active(w)and{255,255,255,alpha or 255}or group.tint)));nvgFill(view.vg)end
   if Theme.Active(w)and group.name=='grass'then Grass.Draw(view,w,minX,maxX,minY,maxY)end
  else for _,poly in ipairs(group.polys)do P.Poly(view.vg,poly,group.tint)end end
  end
 end
 if Theme.Active(w)then
  for _,r in pairs(w.resources or{})do
   if r.kind=='tree'and not r.removed and(r.quantity or 0)>0 and r.x>=minX-1 and r.x<=maxX+1 and r.y>=minY-1 and r.y<=maxY+1 then
    local x,y=Theme.Position(r);local poly={}
    for _,p in ipairs({{-.60,-.17},{-.25,-.29},{.45,-.22},{.77,-.04},{.54,.21},{.12,.30},{-.54,.20},{-.72,.03}})do local a,b=view.project(x+p[1],y+p[2]);poly[#poly+1]=a;poly[#poly+1]=b end
    texture(view,poly,'grass_shade',{255,255,255})
   end
  end
 end
 for _,cell in ipairs(tiles)do
  local x,y,kind,polygon=cell.x,cell.y,cell.kind,cell.polygon
  if cell.coastal then shore(view,w,x,y)end
  mineralGround(view,w,cell,veins,fieldRect)
  -- Shared corner lighting removes per-cell constant shading boundaries.
  if not visibleBounds or x>=visibleBounds[1]and x<=visibleBounds[2]and y>=visibleBounds[3]and y<=visibleBounds[4]then
   local a,b,c,d=vertexLight(x,y),vertexLight(x+1,y),vertexLight(x+1,y+1),vertexLight(x,y+1)
   shadeTriangle(view,polygon[1],polygon[2],polygon[3],polygon[4],polygon[5],polygon[6],a,b,c)
   shadeTriangle(view,polygon[1],polygon[2],polygon[5],polygon[6],polygon[7],polygon[8],a,c,d)
  end
  local road=w.roads and w.roads[key(x,y)]
  if not w.workflowTown and Roads.Complete(road)and(type(road)~='table'or road.roadType~='bridge')then
   for _,worldPoly in ipairs(Roads.Get(w,x,y).polygons)do
    local poly={};for i=1,#worldPoly,2 do local sx,sy=view.project(worldPoly[i],worldPoly[i+1]);poly[#poly+1]=sx;poly[#poly+1]=sy end
    texture(view,poly,'cobble',{248,243,220})
   end
   if type(road)=='table'and road.upgrading then
    local sx,sy=view.project(x+.28,y-.28);P.Rect(view.vg,sx,sy,3*view.zoom,3*view.zoom,{196,168,91})
   end
  end
  local field=w.fields and w.fields[key(x,y)]
  if field then
   texture(view,quad(view,x-.47,y-.47,x+.47,y+.47),'earth',{218,204,158})
   local stage=field.stage or field.state;local progress=field.age or field.growth or field.progress or 0
   local mature=stage=='ripe' or stage=='grown' or stage=='harvest'
   local planted=(field.age and field.age>0) or stage=='growing' or mature
   for row=0,4 do
    local sx,sy=view.project(x-.4,y-.36+row*.17);local ex,ey=view.project(x+.4,y-.36+row*.17)
    fieldLine(view.vg,sx,sy,ex,ey,paints.soil,math.max(view.pixelMin or 1,view.zoom))
    if field.kind=='wine' and field.state=='complete' then
     fieldLine(view.vg,sx,sy,sx,sy-13*view.zoom,paints.post,2*view.zoom)
     fieldLine(view.vg,ex,ey,ex,ey-13*view.zoom,paints.post,2*view.zoom)
     fieldLine(view.vg,sx,sy-9*view.zoom,ex,ey-9*view.zoom,paints.wire,view.zoom)
     if planted then for j=0,4 do local ax,ay=view.project(x-.32+j*.16,y-.34+row*.17);fieldRect(view.vg,ax,ay-12*view.zoom,5*view.zoom,7*view.zoom,paints.leaf);if mature then fieldRect(view.vg,ax+view.zoom,ay-7*view.zoom,2*view.zoom,3*view.zoom,paints.grape)end end end
    elseif planted then for stalk=0,6 do
     local ax,ay=view.project(x-.36+stalk*.12,y-.34+row*.17);local hh=(mature and 11 or 3+math.min(7,progress*7/255))*view.zoom
     fieldLine(view.vg,ax,ay,ax+view.zoom,ay-hh,mature and paints.ripe or paints.growing,math.max(view.pixelMin or 1,view.zoom))
     if mature then fieldRect(view.vg,ax,ay-hh,2*view.zoom,3*view.zoom,paints.grain)end
    end end
   end
  end
 end
 -- All crop stems/trellises share a few paints. Emit their independent
 -- subpaths together, then their leaves/grains, preserving the layer order.
 for _,g in pairs(fieldLines)do
  nvgBeginPath(view.vg);for i=1,#g.lines,4 do nvgMoveTo(view.vg,g.lines[i],g.lines[i+1]);nvgLineTo(view.vg,g.lines[i+2],g.lines[i+3])end
  nvgStrokeColor(view.vg,P.Color(g.color));nvgStrokeWidth(view.vg,g.width);nvgStroke(view.vg)
 end
 for _,g in pairs(fieldRects)do
  nvgBeginPath(view.vg);for i=1,#g.rects,4 do nvgRect(view.vg,g.rects[i],g.rects[i+1],g.rects[i+2],g.rects[i+3])end
  nvgFillColor(view.vg,P.Color(g.color));nvgFill(view.vg)
 end
end
-- Terrain geography projects into a persistent world plane. Apply the camera
-- once through NanoVG rather than reprojecting every corner of every tile.
function T.VisibleBounds(view,w)
 if not(view.left and view.top and view.viewportWidth and view.viewportHeight)then return nil end
 local cache=geometry(w);local ox,oy=view.flatProject(0,0);local z=view.zoom;local aa=2/z
 local left=(view.left-ox)/z-aa;local right=(view.left+view.viewportWidth-ox)/z+aa
 local top=(view.top-oy)/z-aa;local bottom=(view.top+view.viewportHeight-oy)/z+aa
 return math.floor(left/40-.5),math.ceil(right/40+.5),
  math.floor(top/40+cache.minHeight-.5),math.ceil(bottom/40+cache.maxHeight+.5+14/40)
end
function T.Draw(view,w,minX,maxX,minY,maxY)
 if w.fixedMap then return require('art.FixedLandscapeV8').Draw(view,w,minX,maxX,minY,maxY)end
 if w.groundLevels then return require((w.mapArtVersion or 0)>=6 and'art.LandscapeV7'or'art.LandscapeV5').Draw(view,w,minX,maxX,minY,maxY)end
 local cache=geometry(w);local points=cache.projected
 local visibleBounds
 -- Keep batched ground silhouettes intact: NanoVG's antialiasing at shared
 -- tile edges depends on the whole batch. Cull only per-cell light gradients
 -- outside the viewport, including geography height and a generous margin.
 local x1,x2,y1,y2=T.VisibleBounds(view,w)
 if x1 then
  visibleBounds={x1,x2,y1,y2}
  -- The renderer's world picking bounds include extra rows for ray inversion.
  -- Ground is projected without that ambiguity, so clip the expensive terrain
  -- paint to the actual screen footprint plus the height and crop margins.
  minX=math.max(minX,visibleBounds[1]);maxX=math.min(maxX,visibleBounds[2])
  minY=math.max(minY,visibleBounds[3]);maxY=math.min(maxY,visibleBounds[4])
 end
 local proxy={vg=view.vg,world=w,zoom=1,pixelMin=1/view.zoom,artImages=view.artImages,artMissing=view.artMissing}
 proxy.project=function(x,y)
  local row=points[y];if not row then row={};points[y]=row end
  local p=row[x];if not p then p={x*40,(y-T.HeightAt(w,x,y))*40};row[x]=p end
  return p[1],p[2]
 end
 proxy.flatProject=function(x,y)return x*40,y*40 end
 local ox,oy=view.flatProject(0,0)
 nvgSave(view.vg);nvgTranslate(view.vg,ox,oy);nvgScale(view.vg,view.zoom,view.zoom)
 drawTerrain(proxy,w,minX,maxX,minY,maxY,visibleBounds)
 if w.workflowTown then require('art.StoneRoadSurface').Draw(proxy,w,minX,maxX,minY,maxY)end
 nvgRestore(view.vg)
 view.artMissing=proxy.artMissing
end
return T
