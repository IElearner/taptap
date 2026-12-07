-- Logical roads remain cardinal grid cells. Only their interior paint meanders.
local Space=require('reborn.Space')
local R={directions={{0,-1,1},{1,0,2},{0,1,4},{-1,0,8}}}
local caches=setmetatable({},{__mode='k'})
local function key(x,y)return x..','..y end
function R.Complete(v)return v==true or v=='complete'or type(v)=='table'and v.state=='complete'end
local function hash(w,x,y,tag)return((w.seed or 1)+x*7381+y*19349+tag*8349)%2147483647 end
function R.Mask(w,x,y)
 local mask=0
 for _,d in ipairs(R.directions)do
  if R.Complete(w.roads[key(x+d[1],y+d[2])])and(not w.groundLevels or Space.CanStep(w.spatial,{x=x,y=y},{x=x+d[1],y=y+d[2]}))then mask=mask+d[3]end
 end
 return mask
end
function R.Edge(w,x,y,dx,dy)
 local ax,ay=math.min(x,x+dx),math.min(y,y+dy);local h=hash(w,ax,ay,dx==0 and 1 or 2)
 local jitter=((h%3)-1)/40;local halfWidth=17/40
 return x+dx*.5+(dy~=0 and jitter or 0),y+dy*.5+(dx~=0 and jitter or 0),halfWidth
end
local function make(w,x,y,knownMask)
 local h=hash(w,x,y,3);local cx=x+((h%3)-1)/40;local cy=y+((math.floor(h/5)%3)-1)/40
 local r=17/40;local mask=knownMask or R.Mask(w,x,y);local points={}
 local function add(xx,yy)local p=points[#points];if not p or math.abs(xx-p.x)+math.abs(yy-p.y)>1e-8 then points[#points+1]={x=xx,y=yy}end end
 add(cx-r,cy-r)
 if mask&1~=0 then local ex,ey,ew=R.Edge(w,x,y,0,-1);add(ex-ew,ey);add(ex+ew,ey)end;add(cx+r,cy-r)
 if mask&2~=0 then local ex,ey,ew=R.Edge(w,x,y,1,0);add(ex,ey-ew);add(ex,ey+ew)end;add(cx+r,cy+r)
 if mask&4~=0 then local ex,ey,ew=R.Edge(w,x,y,0,1);add(ex+ew,ey);add(ex-ew,ey)end;add(cx-r,cy+r)
 if mask&8~=0 then local ex,ey,ew=R.Edge(w,x,y,-1,0);add(ex,ey+ew);add(ex,ey-ew)end
 local corners={}
 for i,p in ipairs(points)do local a,b=points[(i-2)%#points+1],points[i%#points+1]
  if math.abs((p.x-a.x)*(b.y-p.y)-(p.y-a.y)*(b.x-p.x))>1e-8 then corners[#corners+1]=p end
 end
 local outline={}
 for i,p in ipairs(corners)do
  local a,b=corners[(i-2)%#corners+1],corners[i%#corners+1]
  local border=math.abs(math.abs(p.x-x)-.5)<1e-8 or math.abs(math.abs(p.y-y)-.5)<1e-8
  if border then outline[#outline+1]=p
  else
   local dx,dy=p.x-a.x,p.y-a.y;local ex,ey=b.x-p.x,b.y-p.y
   local d,f=math.sqrt(dx*dx+dy*dy),math.sqrt(ex*ex+ey*ey);local cut=math.min(.11,d/3,f/3)
   outline[#outline+1]={x=p.x-dx/d*cut,y=p.y-dy/d*cut};outline[#outline+1]={x=p.x+ex/f*cut,y=p.y+ey/f*cut}
  end
 end
 local poly,edges={},{}
 for i,p in ipairs(outline)do local q=outline[i%#outline+1];poly[#poly+1]=p.x;poly[#poly+1]=p.y
  local shared=(math.abs(p.x-q.x)<1e-8 and math.abs(math.abs(p.x-x)-.5)<1e-8)or(math.abs(p.y-q.y)<1e-8 and math.abs(math.abs(p.y-y)-.5)<1e-8)
  if not shared then edges[#edges+1]={p.x,p.y,q.x,q.y}end
 end
 return {mask=mask,polygons={poly},outlineSegments=edges,center={cx,cy}}
end
function R.Get(w,x,y)
 local c=caches[w]
 if not c or c.source~=w.roads or c.seed~=w.seed then c={source=w.roads,seed=w.seed,tiles={}};caches[w]=c end
 local k=key(x,y);local mask=R.Mask(w,x,y)
 if not c.tiles[k]or c.tiles[k].mask~=mask then c.tiles[k]=make(w,x,y,mask)end
 return c.tiles[k]
end
return R
