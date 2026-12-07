-- One solid, continuous coal formation. The authority supplies the complete
-- district ownership and the exact individual cells removed by ground work.
local Ground=require('sim.DepositGround')
local Terrain=require('sim.Terrain')
local M={}
local cell=2.8
local localGroups=setmetatable({},{__mode='k'})
local banks={coal='coal-bank/CoalBank',stone='stone-bank/District',iron='iron-bank/District',gold='gold-bank-v2/District'}
local baked={}
function M.Material(kind)return banks[kind] and banks[kind]..'.xml' end
local function key(x,z)return x..','..z end
local function clamp(v)return math.min(1,math.max(0,v))end
local function smooth(t)t=clamp(t);return t*t*(3-2*t)end
local function lerp(a,b,t)return a+(b-a)*t end
local function source(kind)
 if baked[kind] then return baked[kind] end
 local directory=kind=='gold' and 'gold-bank-v2' or kind..'-bank'
 local xml=assert(cache:GetResource('XMLFile','deposit-outcrops-v1/'..directory..'/Relief.xml')):GetRoot()
 local bytes=xml:GetAttribute('height'):gsub('....',function(h)return string.pack('>I2',assert(tonumber(h,16)))end)
 local w=assert(tonumber(xml:GetAttribute('columns')));local h=assert(tonumber(xml:GetAttribute('rows')))
 assert(#bytes==w*h*2)
 local pixel={};for i=1,w*h do local a,b=bytes:byte(i*2-1,i*2);pixel[i]=(a*256+b)/65535 end
 baked[kind]={w=w,h=h,peak=assert(tonumber(xml:GetAttribute('referencePeak'))),pixels=pixel}
 return baked[kind]
end
local function relief(s,u,v)
 local x,z=clamp(u)*(s.w-1),clamp(v)*(s.h-1);local i,j=math.min(s.w-2,math.floor(x)),math.min(s.h-2,math.floor(z))
 local n=j*s.w+i+1
 return lerp(lerp(s.pixels[n],s.pixels[n+1],x-i),lerp(s.pixels[n+s.w],s.pixels[n+s.w+1],x-i),z-j)
end
function M.For(w,id)
 local saved=w and Ground.Group(w,id)
 if not saved or not banks[saved.kind]then return nil end
 local old=localGroups[saved]
 if old and old.world==w then return old end
 local g={world=w,saved=saved,root=saved.rootId,byOwner={},tiles={},models={},cells={},source=source(saved.kind)}
 local minX,minZ,maxX,maxZ=math.huge,math.huge,-math.huge,-math.huge
 for _,rid in ipairs(saved.memberIds)do
  local rows=assert(Ground.Cells(w,rid));g.byOwner[rid]={}
  for _,c in ipairs(rows)do
   local slot={x=c.x,z=c.y,id=key(c.x,c.y),owner=rid};g.tiles[slot.id]=slot
   g.cells[#g.cells+1]=slot;local targets=g.byOwner[rid];targets[#targets+1]=slot
   minX,minZ,maxX,maxZ=math.min(minX,c.x),math.min(minZ,c.y),math.max(maxX,c.x),math.max(maxZ,c.y)
  end
 end
 g.left,g.rear=(minX-.5)*cell,(minZ-.5)*cell
 g.width,g.depth=(maxX-minX+1)*cell,(maxZ-minZ+1)*cell
 g.flip=(saved.rootId+(w.seed or 0))%2==1;g.south=(maxZ+.5)*cell
 g.minX,g.minZ,g.maxX,g.maxZ=minX,minZ,maxX,maxZ
 localGroups[saved]=g
 return g
end
function M.HasUnworked(w,r)
 local cells=Ground.Cells(w,r.id)
 if not cells then return false end
 for _,p in ipairs(cells)do if not Ground.IsExcavated(w,p.x,p.y)then return true end end
 return false
end
local function ground(w,x,z)return Terrain.Sample(w,x/cell+.5,z/cell+.5)end
local function refresh(g)
 local w=g.world;local h=w.heightRevision or 0
 local excavation=w.depositGround and w.depositGround.revision or 0
 if g.heights==h and g.excavation==excavation then return end
 local changed=false
 if g.heights~=h then
  local sample={}
  for z=g.minZ,g.maxZ+1 do for x=g.minX,g.maxX+1 do sample[#sample+1]=Terrain.Height(w,x,z)end end
  local sig=table.concat(sample,',');if sig~=g.heightSignature then changed=true;g.heightSignature=sig end
 end
 if g.excavation~=excavation then
  local signs={};g.anyCut=false
  for i,t in ipairs(g.cells)do
   t.removed=Ground.IsExcavated(w,t.x,t.z)
   signs[i]=t.removed and '1' or '0';if t.removed then g.anyCut=true end
  end
  local sig=table.concat(signs)
  if sig~=g.cutSignature then changed=true;g.cutSignature=sig end
 end
 if changed then g.models={};g.points={}end
 g.heights,g.excavation=h,excavation
end
function M.Stage(g,r)
 refresh(g)
 for _,t in ipairs(g.byOwner[r.id])do if not t.removed then return g.anyCut and 'cut' or 'natural' end end
 return nil
end
local function sample(g,x,z)
 local u=(x-g.left)/g.width;local v=(z-g.rear)/g.depth
 if g.flip then u=1-u end
 -- The hand-sculpted apron has its own silhouette. Its roots cross the real
 -- ground and no part of the rectangle carrying this height field is drawn.
 local h=relief(g.source,u,v)*g.source.peak-.045
 local ix,iz=math.floor(x/cell+.5),math.floor(z/cell+.5)
 local edge,cut=1.4,1.4
 for j=-1,1 do for i=-1,1 do
  local other=g.tiles[key(ix+i,iz+j)]
  if not other or other.removed then
   local dx=math.max(0,math.abs(x-(ix+i)*cell)-cell*.5)
   local dz=math.max(0,math.abs(z-(iz+j)*cell)-cell*.5)
   local d=math.sqrt(dx*dx+dz*dz)
   if other then cut=math.min(cut,d)else edge=math.min(edge,d)end
  end
 end end
 if h>0 then h=h*smooth(edge/1.18)*(.73+.27*smooth(cut/.72))end
 return {x=x,z=z,h=h,y=ground(g.world,x,z)+h,u=.003+.994*u,v=.003+.741*v,edge=h}
end
local function mixPoint(a,b,t)
 return {x=lerp(a.x,b.x,t),z=lerp(a.z,b.z,t),y=lerp(a.y,b.y,t),h=lerp(a.h,b.h,t),u=lerp(a.u,b.u,t),v=lerp(a.v,b.v,t)}
end
local function surface(a,b,c,emit)
 local points={a,b,c};local clipped={};local prev=c
 for _,p in ipairs(points)do
  local before,after=prev.h>=.004,p.h>=.004
  if before~=after then
   local q=mixPoint(prev,p,(.004-prev.h)/(p.h-prev.h));q.y=q.y-.014;clipped[#clipped+1]=q
  end
  if after then clipped[#clipped+1]=p end;prev=p
 end
 for i=2,#clipped-1 do emit(clipped[1],clipped[i],clipped[i+1],false)end
end
local function wall(a,b,normalX,normalZ,emit)
 if a.h<=.004 and b.h<=.004 then return end
 if a.h<.004 then a=mixPoint(a,b,(.004-a.h)/(b.h-a.h))
 elseif b.h<.004 then b=mixPoint(b,a,(.004-b.h)/(a.h-b.h))end
 -- The new working face is filled all the way down to the same terrain the
 -- worker walks on. UVs are continuous in metres, including the two strata.
 local function vertex(p,f)
  return {x=p.x,z=p.z,y=p.y-p.h-.09+(p.h+.09)*f,
   h=p.h*f,u=(math.abs(normalX)>.5 and p.z or p.x)*.105,
   v=.753+.241*(1-f)}
 end
 for _,band in ipairs({{0,.39},{.39,1}})do
  local p,q,s,t=vertex(a,band[1]),vertex(b,band[1]),vertex(a,band[2]),vertex(b,band[2])
  if (b.z-a.z)*normalX-(b.x-a.x)*normalZ>0 then emit(p,s,q,true);emit(q,s,t,true)
  else emit(p,q,s,true);emit(q,t,s,true)end
 end
end
function M.Triangles(g,r,distant,emit)
 refresh(g)
 local cells=g.byOwner[r.id];local n=6;local skip=distant and 2 or 1
 local function at(t,i,j)
  local gx,gz=(t.x-1)*n+i,(t.z-1)*n+j;local id=key(gx,gz);local p=g.points[id]
  if not p then p=sample(g,(gx/n+.5)*cell,(gz/n+.5)*cell);g.points[id]=p end
  return p
 end
 for _,t in ipairs(cells)do if not t.removed then
  for j=0,n-skip,skip do for i=0,n-skip,skip do
   local a,b,c,d=at(t,i,j),at(t,i+skip,j),at(t,i,j+skip),at(t,i+skip,j+skip)
   if (i//skip+j//skip+t.x+t.z)%2==0 then surface(a,c,b,emit);surface(b,c,d,emit)
   else surface(a,c,d,emit);surface(a,d,b,emit)end
  end end
  for _,v in ipairs({{-1,0,0,0,0,1},{1,0,n,0,0,1},{0,-1,0,0,1,0},{0,1,0,n,1,0}})do
   local nextTile=g.tiles[key(t.x+v[1],t.z+v[2])]
   if nextTile and nextTile.removed then for i=0,n-skip,skip do
    wall(at(t,v[3]+i*v[5],v[4]+i*v[6]),at(t,v[3]+(i+skip)*v[5],v[4]+(i+skip)*v[6]),v[1],v[2],emit)
   end end
  end
 end end
end
function M.Model(g,r,_,far)
 refresh(g)
 local name=(g.saved.kind=='coal' and 'CoalBank-' or g.saved.kind..'Bank-')..g.root..'-'..r.id..(far and '-far' or '-near')
 if g.models[name]~=nil then return g.models[name] or nil,name end
 local vb,ib=VectorBuffer(),VectorBuffer();local count=0;local bounds=BoundingBox()
 local ox,oz=r.x*cell,r.y*cell;local oy=ground(g.world,ox,oz)
 local function put(a,b,c,cut)
  local p,q,t=Vector3(a.x,a.y,a.z),Vector3(b.x,b.y,b.z),Vector3(c.x,c.y,c.z)
  local cross=(q-p):CrossProduct(t-p);if cross.lengthSquared<.000000001 then return end
  local normal=cross:Normalized()
  for _,v in ipairs({a,b,c})do
   local pos=Vector3(v.x-ox,v.y-oy,v.z-oz);bounds:Merge(pos)
   vb:WriteVector3(pos);vb:WriteVector3(normal)
   local rim=cut and 1 or .86+.14*smooth(v.h/.40);local shade=math.floor(rim*255+.5)
   vb:WriteUInt(0xff000000|shade<<16|shade<<8|shade)
   vb:WriteVector2(Vector2(v.u,v.v));ib:WriteUShort(count);count=count+1
  end
 end
 M.Triangles(g,r,far,put)
 if count==0 then g.models[name]=false;return nil,name end
 assert(count<65536)
 local vertices,indices=VertexBuffer(),IndexBuffer();vertices:SetShadowed(true);indices:SetShadowed(true)
 assert(vertices:SetSize(count,MASK_POSITION|MASK_NORMAL|MASK_COLOR|MASK_TEXCOORD1));assert(vertices:SetData(vb))
 assert(indices:SetSize(count,false));assert(indices:SetData(ib))
 local shape=Geometry();assert(shape:SetVertexBuffer(0,vertices));shape:SetIndexBuffer(indices);assert(shape:SetDrawRange(TRIANGLE_LIST,0,count,true))
 local model=Model():Clone(name);assert(model:SetVertexBuffers({vertices},{0},{0}));assert(model:SetIndexBuffers({indices}))
 model:SetNumGeometries(1);assert(model:SetGeometry(0,0,shape));model:SetBoundingBox(bounds);g.models[name]=model
 return model,name
end
return M
