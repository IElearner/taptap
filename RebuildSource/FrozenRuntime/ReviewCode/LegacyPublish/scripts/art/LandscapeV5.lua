-- Raised land is painted by logical row among actors, so cliffs also occlude.
-- One world-space grass bake keeps authored blades upright and avoids tile seams.
local P=require('art.Draw')
local Geo=require('reborn.Geography')
local Contours=require('art.LandContours')
local Assets=require('art.MapAssetsV5')
local Old=require('art.MapAssetsV3')
local New=require('art.MapAssetsV6')
local Roads=require('art.RoadShape')
local Space=require('reborn.Space')
local L={}
local caches=setmetatable({},{__mode='k'})
local function key(x,y)return x..','..y end
local function clip(points,bound,above)
 local result={}
 for i,p in ipairs(points)do local q=points[i%#points+1]
  local inside=above and p.y>=bound or not above and p.y<=bound
  local nextInside=above and q.y>=bound or not above and q.y<=bound
  if inside then result[#result+1]=p end
  if inside~=nextInside then local t=(bound-p.y)/(q.y-p.y);result[#result+1]={x=p.x+(q.x-p.x)*t,y=bound}end
 end
 return result
end
local function cache(w)
 local c=caches[w];if c and c.revision==w.terrainRevision then return c end
 c={revision=w.terrainRevision,groups={},rows={},faces={}};caches[w]=c
 for y=1,w.height do c.rows[y]={};c.faces[y]={}end
 local groups={}
 for y=1,w.height do for x=1,w.width do
  local level=Geo.Level(w,x,y);local ramp=w.spatial.rampCells[x..':'..y]
  if level and level>=0 and not ramp then
   local material=w.terrain[key(x,y)]=='grass'and'grass_world'or'rock_top';local id=level..material
   if not groups[id]then groups[id]={level=level,material=material,cells={}};c.groups[#c.groups+1]=groups[id]end
   groups[id].cells[key(x,y)]={x=x,y=y}
  end
 end end
 for _,g in ipairs(c.groups)do
  g.loops=Contours.Build(g.cells);g.height=Geo.HeightForLevel(g.level)
  for _,loop in ipairs(g.loops)do
   local lo,hi=w.height,1
   for _,p in ipairs(loop.points)do lo=math.min(lo,math.floor(p.y+.5));hi=math.max(hi,math.ceil(p.y+.5))end
   for row=math.max(1,lo),math.min(w.height,hi)do
    local pts=clip(clip(loop.points,row-.5,true),row+.5,false)
    if #pts>=3 then
     local rowGroups=c.rows[row];local item=rowGroups[g]
     if not item then item={group=g,loops={}};rowGroups[g]=item end
     item.loops[#item.loops+1]={points=pts,hole=loop.hole}
    end
   end
   for i,p in ipairs(loop.points)do local q=loop.points[i%#loop.points+1]
    local dx,dy=q.x-p.x,q.y-p.y;local len=math.sqrt(dx*dx+dy*dy)
    if dx<-.001 and len>0 then
     local mx,my=(p.x+q.x)/2,(p.y+q.y)/2
     local nx,ny=math.floor(mx+dy/len*.65+.5),math.floor(my-dx/len*.65+.5)
     local rank=Geo.Level(w,nx,ny);local bottom=Geo.HeightForLevel(rank)
     local ramp=w.spatial.rampCells[nx..':'..ny]
     for _,s in ipairs({p,q})do
      local cx,cy=math.floor(s.x+.5),math.floor(s.y+.5)
      ramp=ramp or w.spatial.rampCells[cx..':'..cy]
     end
     if bottom<g.height-.01 and not ramp then
      local row=math.max(1,math.min(w.height,math.floor(my+.5-1e-6)))
      c.faces[row][#c.faces[row]+1]={p=p,q=q,top=g.height,bottom=bottom,wet=not rank or rank<0,grass=g.material=='grass_world'}
     end
    end
   end
  end
 end
 return c
end
local function native(view,fn)
 local ox,oy=view.flatProject(0,0);local z=view.zoom
 local v={vg=view.vg,zoom=1,fontId=view.fontId,artImages=view.artImages,mapArtVersion=view.world.mapArtVersion}
 v.flatProject=function(x,y,h)return x*40,(y-(h or 0))*40 end
 v.project=function(x,y)return x*40,(y-Geo.HeightAt(view.world,x,y))*40 end
 nvgSave(view.vg);nvgTranslate(view.vg,ox,oy);nvgScale(view.vg,z,z);fn(v,ox,oy);nvgRestore(view.vg)
 view.artImages=v.artImages
end
local function surface(v,item)
 local g=item.group;local a=(v.mapArtVersion==6 and New or Assets)[g.material];local vg=v.vg
 local id=P.Image(v,a.path);if id<=0 then return end
 nvgBeginPath(vg)
 for _,loop in ipairs(item.loops)do
  for i,p in ipairs(loop.points)do
   if i==1 then nvgMoveTo(vg,p.x*40,(p.y-g.height)*40)else nvgLineTo(vg,p.x*40,(p.y-g.height)*40)end
  end
  nvgClosePath(vg)
  if nvgPathWinding then nvgPathWinding(vg,loop.hole and NVG_HOLE or NVG_SOLID)end
 end
 nvgFillPaint(vg,nvgImagePattern(vg,0,-g.height*40,a.size,a.size,0,id,1));nvgFill(vg)
end
local function face(v,f)
 local a=f.p;local b=f.q;local top,low=f.top*40,f.bottom*40
 local bank=v.mapArtVersion==6 and New or Assets
 local variant=v.mapArtVersion==6 and math.floor((a.x+b.x)/7)%2==1 and'_2'or''
 local material=bank[(f.wet and'wet_cliff'or'cliff_face')..variant]
 P.TexturePoly(v,{a.x*40,a.y*40-top,b.x*40,b.y*40-top,b.x*40,b.y*40-low,a.x*40,a.y*40-low},material.path,0,a.y*40-top,120,math.max(24,top-low))
 P.Line(v.vg,a.x*40,a.y*40-top,b.x*40,b.y*40-top,f.grass and{72,103,49}or{110,98,78},2)
 if f.wet then P.Line(v.vg,a.x*40,a.y*40-low+1,b.x*40,b.y*40-low+1,{138,185,185,200},2)end
end
local function projectPoly(w,cx,cy,worldPoly)
 local pts={}
 for i=1,#worldPoly,2 do local x,y=worldPoly[i],worldPoly[i+1]
  pts[#pts+1]=x*40;pts[#pts+1]=(y-Geo.CellHeight(w,cx,cy,x,y))*40
 end
 return pts
end
local function tile(w,x,y,inset)return projectPoly(w,x,y,{x-inset,y-inset,x+inset,y-inset,x+inset,y+inset,x-inset,y+inset})end
local function overlays(v,w,row,minX,maxX,grid)
 local bank=w.mapArtVersion==6 and New or Assets
 for x=minX,maxX do local sk=x..':'..row;local k=key(x,row);local h=Geo.CellHeight(w,x,row,x,row)
  if w.spatial.rampCells[sk]then P.TexturePoly(v,tile(w,x,row,.5),bank.ramp.path,0,-h*40,80,80)end
  local road=w.roads[k]
  if Roads.Complete(road)and not(type(road)=='table'and road.bridgeId)then
   local a=(w.mapArtVersion==6 and New or Old)['cobble']
   for _,poly in ipairs(Roads.Get(w,x,row).polygons)do P.TexturePoly(v,projectPoly(w,x,row,poly),a.path,0,-h*40,80,80)end
  end
  local field=w.fields[k]
  if field then
   P.TexturePoly(v,tile(w,x,row,.47),(w.mapArtVersion==6 and New.earth or Old.earth).path,0,-h*40,80,80)
   local stage=field.stage or field.state;local mature=stage=='ripe'or stage=='grown'or stage=='harvest'
   local planted=(field.age and field.age>0)or stage=='growing'or mature
   local function pos(xx,yy)return xx*40,(yy-Geo.CellHeight(w,x,row,xx,yy))*40 end
   for i=0,4 do local yy=row-.36+i*.17;local ax,ay=pos(x-.4,yy);local bx,by=pos(x+.4,yy)
    P.Line(v.vg,ax,ay,bx,by,{129,90,54},1)
    if field.kind=='wine'and field.state=='complete'then
     P.Line(v.vg,ax,ay,ax,ay-13,{110,77,45},2);P.Line(v.vg,bx,by,bx,by-13,{110,77,45},2)
     P.Line(v.vg,ax,ay-9,bx,by-9,{139,126,92},1)
     if planted then for j=0,4 do local px,py=pos(x-.32+j*.16,yy)
      P.Rect(v.vg,px,py-12,5,7,{70,106,49});if mature then P.Rect(v.vg,px+1,py-7,2,3,{114,71,108})end
     end end
    elseif planted then for j=0,6 do local px,py=pos(x-.36+j*.12,yy)
     local hh=mature and 11 or 3+math.min(7,(field.age or field.growth or 0)*7/255)
     P.Line(v.vg,px,py,px+1,py-hh,mature and{192,155,67}or{107,144,59},1)
     if mature then P.Rect(v.vg,px,py-hh,2,3,{232,191,84})end
    end end
   end
  end
  if grid and Geo.Level(w,x,row)>=0 then
   local p=tile(w,x,row,.5);P.Line(v.vg,p[1],p[2],p[3],p[4],{221,217,179,80},1);P.Line(v.vg,p[1],p[2],p[7],p[8],{221,217,179,80},1)
  end
 end
end
function L.Draw(view,w)
 local c=cache(w)
 c.occupied=Space.Occupancy(w.spatial)
 native(view,function(v,ox,oy)
  local z=view.zoom;local x=((view.left or 0)-ox)/z;local y=((view.top or 0)-oy)/z
  local width=(view.viewportWidth or view.width)/z;local height=(view.viewportHeight or view.height)/z
  local water=w.mapArtVersion==6 and New.water or Old.water
  local drift=w.mapArtVersion==6 and math.floor((w.tick or 0)/8)%128 or 0
  P.TexturePoly(v,{x,y,x+width,y,x+width,y+height,x,y+height},water.path,0,drift,w.mapArtVersion==6 and 128 or 80,w.mapArtVersion==6 and 128 or 80)
  -- Continuous underpaint removes fractional-zoom AA seams between row slices.
  -- The later row passes still provide the correct actor/cliff occlusion.
  for _,g in ipairs(c.groups)do surface(v,{group=g,loops=g.loops})end
 end)
end
function L.Items(w,minY,maxY)
 local out={}
 for row=minY,maxY do
  out[#out+1]={kind='terrain',entity={id='land-'..row,y=row},layer='top',depth=row-.495,row=row}
  out[#out+1]={kind='terrain',entity={id='face-'..row,y=row},layer='face',depth=row+.495,row=row}
 end
 return out
end
function L.DrawRow(view,w,row,layer,minX,maxX,grid)
 local c=cache(w)
 native(view,function(v)
  if layer=='top'then
   -- Flat underpaint is already present below buildings. Do not repaint a
   -- building's own occupied floor tiles over its rear walls/inn furniture.
   local start
   for x=minX,maxX+1 do
    local free=x<=maxX and not c.occupied[Space.Key(x,row)]
    if free and not start then start=x end
    if start and not free then
     nvgSave(v.vg);nvgIntersectScissor(v.vg,(start-.5)*40,-10000,(x-start)*40,30000)
     for _,item in pairs(c.rows[row]or{})do surface(v,item)end
     nvgRestore(v.vg);start=nil
    end
   end
   overlays(v,w,row,minX,maxX,grid)
  else for _,f in ipairs(c.faces[row]or{})do face(v,f)end end
 end)
end
return L
