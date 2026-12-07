-- Cosmetic placements follow the actual terrain triangles and never touch
-- simulation RNG, navigation, resources, field state or the persisted world.
local Terrain=require('sim.Terrain')
local W=require('scheme1.World')
local P={chunkSize=6}
local function clamp(t)return math.max(0,math.min(1,t))end
local function noise(x,z,s)
 local v=math.sin(x*127.1+z*311.7+s*43.7)*43758.5453
 return v-math.floor(v)
end
local function smooth(t)t=clamp(t);return t*t*(3-2*t)end
function P.Field(x,z,period,s)
 local u,v=x/period,z/period;local i,j=math.floor(u),math.floor(v)
 u,v=smooth(u-i),smooth(v-j)
 local a=noise(i,j,s)*(1-u)+noise(i+1,j,s)*u
 local b=noise(i,j+1,s)*(1-u)+noise(i+1,j+1,s)*u
 return a*(1-v)+b*v
end
local function ground(w,x,z)return Terrain.Sample(w,x/W.cell+.5,z/W.cell+.5)end
P.Ground=ground
local function kind(w,x,y)return w.terrain[x..','..y]end
function P.Allowed(w,occupied,x,z,radius)
 local r=(radius or 0)+.12
 -- Include the footprint, rather than only the centre of a reed or a rock.
 for _,o in ipairs({{0,0},{r,0},{-r,0},{0,r},{0,-r},{r*.71,r*.71},{-r*.71,r*.71},{r*.71,-r*.71},{-r*.71,-r*.71}})do
  local i,j=math.floor((x+o[1])/W.cell+.5),math.floor((z+o[2])/W.cell+.5)
  if i<1 or j<1 or i>w.width or j>w.height then return false end
  local k=i..','..j
  if w.explored and not w.explored[k]or occupied[i..':'..j]or w.roads[k]or w.fields[k]then return false end
  -- Leave the full building apron clear, including gates and fishing access.
  if occupied[(i-1)..':'..j]or occupied[(i+1)..':'..j]or occupied[i..':'..(j-1)]or occupied[i..':'..(j+1)]then return false end
 end
 return true
end
local corner={{0,0},{1,0},{0,1},{1,1}}
local triangles={{1,3,2},{2,3,4}}
function P.Shore(w,x,y,waterY)
 local points={}
 for i,o in ipairs(corner)do points[i]={(x-.5+o[1])*W.cell,Terrain.Height(w,x+o[1],y+o[2])*Terrain.metresPerHeight,(y-.5+o[2])*W.cell}end
 local segments={}
 for _,tri in ipairs(triangles)do
  local crossings={};local a=points[tri[3]]
  for _,index in ipairs(tri)do
   local b=points[index]
   if (a[2]<waterY)~=(b[2]<waterY)then
    local t=(waterY-a[2])/(b[2]-a[2])
    crossings[#crossings+1]={a[1]+(b[1]-a[1])*t,a[3]+(b[3]-a[3])*t}
   end
   a=b
  end
  if #crossings==2 then
   local from,to=crossings[1],crossings[2]
   local dx,dz=to[1]-from[1],to[2]-from[2];local length=math.sqrt(dx*dx+dz*dz)
   if length>.08 then
    local nx,nz=-dz/length,dx/length;local mx,mz=(from[1]+to[1])*.5,(from[2]+to[2])*.5
    if ground(w,mx+nx*.18,mz+nz*.18)<ground(w,mx-nx*.18,mz-nz*.18)then nx,nz=-nx,-nz end
    segments[#segments+1]={a=from,b=to,length=length,nx=nx,nz=nz}
   end
  end
 end
 return segments
end
function P.Build(w,occupied,cx,cy,waterY,forms,quality)
 local byKind={stone={},reed={},meadow={},flower={}}
 for _,f in ipairs(forms)do if byKind[f.kind]then byKind[f.kind][#byKind[f.kind]+1]=f end end
 local result={};local budget=quality=='low'and 90 or quality=='balanced'and 180 or 360
 local function add(which,x,z,scale,yaw,seed)
  local variants=byKind[which];if #variants==0 or #result>=budget then return end
  local f=variants[math.min(#variants,1+math.floor(noise(x,z,seed)*#variants))]
  if not P.Allowed(w,occupied,x,z,f.radius*scale)then return end
  local h=ground(w,x,z)
  if which=='stone'then
   if h<waterY-.25 or h>waterY+.65 then return end
  elseif which=='reed'then
   if h<waterY-.14 or h>waterY+.32 then return end
  elseif h<waterY+.045 then return end
  result[#result+1]={id=f.id,kind=which,x=x,z=z,y=h-(which=='stone'and .08 or .015),scale=scale,yaw=yaw}
 end
 local size=P.chunkSize
 for y=math.max(1,cy*size+1),math.min(w.height,(cy+1)*size)do
  for x=math.max(1,cx*size+1),math.min(w.width,(cx+1)*size)do
   local k=kind(w,x,y);local wx,wz=x*W.cell,y*W.cell
   if k=='water'or k=='sand'then
    for n,seg in ipairs(P.Shore(w,x,y,waterY))do
     local density=P.Field(wx,wz,12.7,7)
     -- Clusters, gaps and secondary stones break the necklace-like repetition.
     local count=math.ceil(seg.length/1.15)
     for i=1,count do
      local t=(i-.82+noise(x+i,y+n,4)*.57)/count
      local sx,sz=seg.a[1]+(seg.b[1]-seg.a[1])*t,seg.a[2]+(seg.b[2]-seg.a[2])*t
      local r=noise(sx,sz,8)
      if density>.31 and r<.28+density*.57 then
       local offset=-.10+noise(sx,sz,14)*.46
       add('stone',sx+seg.nx*offset,sz+seg.nz*offset,.67+noise(sx,sz,19)*.66,noise(sx,sz,21)*6.283,23)
       if r<.23 then add('stone',sx-seg.nx*.24+.24,sz-seg.nz*.24-.18,.33+noise(sx,sz,32)*.24,r*21,24)end
      end
      if P.Field(sx,sz,9.4,14)>.39 and r>.35 then
       local offset=.35+noise(sx,sz,25)*.63
       add('reed',sx+seg.nx*offset,sz+seg.nz*offset,.72+noise(sx,sz,29)*.48,r*17,26)
      end
     end
    end
   end
   -- Sand supports both shoreline forms and low vegetation on its dry side.
   -- Keeping this independent lets grasses overlap the shingle transition.
   if k=='grass'or k=='meadow'or k=='dirt'or k=='sand'then
    local density=P.Field(wx,wz,15.8,36)
    local count=density>.32 and(quality=='low'and 2 or quality=='balanced'and 3+math.floor(density*3)or 4+math.floor(density*5))or 0
    for i=1,count do
     local sx,sz=wx+(noise(x+i,y,38)-.5)*W.cell,wz+(noise(x,y+i,41)-.5)*W.cell
     local h=ground(w,sx,sz)
     local slope=math.max(math.abs(ground(w,sx+.32,sz)-h),math.abs(ground(w,sx,sz+.32)-h))
     if slope<.16 then
      local floral=P.Field(sx,sz,8.7,48)>.61 and noise(sx,sz,43)<.28
      add(floral and'flower'or'meadow',sx,sz,.94+noise(sx,sz,44)*.83,noise(sx,sz,47)*6.283,49)
     end
    end
   end
  end
 end
 return result
end
return P
