-- One Blender relief per connected geological body. Tiles on that surface
-- remain owned by the saved resource; fog and extraction never move its ridge.
local Profiles=require('data.DepositsV1')
local World=require('scheme1.World')
local G={}
local cell=2.8
local resolution=8
local stride=resolution+1
local directory='deposit-outcrops-v1/'
local pigment={htQuarry='Limestone',htCoalMine='CoalShale',htIronMine='Hematite',htGoldMine='GoldQuartz'}
local sitesByWorld=setmetatable({},{__mode='k'})
local relief={}
local function key(x,z)return x..','..z end
local function clamp(a)return math.max(0,math.min(1,a))end
local function ease(t)t=clamp(t);return t*t*(3-2*t)end
local function lerp(a,b,t)return a+(b-a)*t end
local function field(kind)
 if relief[kind]then return relief[kind]end
 local xml=assert(cache:GetResource('XMLFile',directory..'GeologicalRelief.xml')):GetRoot()
 local elem=xml:GetChild(kind)
 local data=elem:GetAttribute('hex')
 local bytes=data:gsub('..',function(hex)return string.char(assert(tonumber(hex,16)))end)
 local n=assert(tonumber(xml:GetAttribute('resolution')))
 assert(#bytes==n*n,'incomplete Blender relief')
 local reference=elem:GetAttribute('reference'):gsub('..',function(hex)return string.char(assert(tonumber(hex,16)))end)
 assert(#reference==n*n)
 local fragments={}
 for i=0,2 do
  local coordinates,indices={},{}
  for value in elem:GetAttribute('positions'..i):gmatch('[^,]+')do coordinates[#coordinates+1]=assert(tonumber(value))end
  for value in elem:GetAttribute('faces'..i):gmatch('%d+')do indices[#indices+1]=assert(tonumber(value))end
  fragments[i+1]={positions=coordinates,indices=indices}
 end
 relief[kind]={bytes=bytes,n=n,reference={bytes=reference,n=n},fragments=fragments};return relief[kind]
end
local function scalar(f,u,v)
 local x,z=clamp(u)*(f.n-1),clamp(v)*(f.n-1)
 local i,j=math.min(f.n-2,math.floor(x)),math.min(f.n-2,math.floor(z))
 local a=j*f.n+i+1
 return lerp(lerp(f.bytes:byte(a),f.bytes:byte(a+1),x-i),
  lerp(f.bytes:byte(a+f.n),f.bytes:byte(a+f.n+1),x-i),z-j)/255
end
local function newGroup(w,kind,members)
 local p=Profiles[kind];local lo,hi=p.naturalBounds[1],p.naturalBounds[2]
 local g={world=w,kind=kind,members=members,tiles={},tileList={},solid={},byId={},lobes={},oldTop=hi[2],field=field(kind),version=0,models={}}
 local x0,z0,x1,z1=math.huge,math.huge,-math.huge,-math.huge
 for _,r in ipairs(members)do
  local x,z=r.x*cell+p.visualOrigin[1],r.y*cell+p.visualOrigin[3]
  local box={x+lo[1],z+lo[3],x+hi[1],z+hi[3],id=r.id,base=w.heightMap and World.Ground(w,r.x*cell,r.y*cell)or 0}
  g.lobes[#g.lobes+1]=box
  x0,z0,x1,z1=math.min(x0,box[1]),math.min(z0,box[2]),math.max(x1,box[3]),math.max(z1,box[4])
  g.byId[r.id]=r
  for _,c in ipairs(p.collisionCells)do g.solid[key(r.x+c.x,r.y+c.y)]=true end
 end
 x0,z0,x1,z1=x0-.22,z0-.22,x1+.22,z1+.22
 g.x0,g.z0,g.x1,g.z1=x0,z0,x1,z1
 local first=members[1]
 local salt=(w.seed or 1)*131+(tonumber(first.id) or 1)*79
 g.mirror=salt%2==1;g.reverse=salt%7<3
 g.vertical=z1-z0>x1-x0
 g.sections={}
 for _,r in ipairs(members)do for _,c in ipairs(p.collisionCells)do
  local ix,iz=r.x+c.x,r.y+c.y
  local long,side=ix,iz;if g.vertical then long,side=iz,ix end
  local row=g.sections[long] or {lo=side,hi=side}
  row.lo=math.min(row.lo,side);row.hi=math.max(row.hi,side);g.sections[long]=row
 end end
 g.gateX=first.x*cell
 g.gateZ=first.y*cell+((kind=='htQuarry' or kind=='htCoalMine')and cell or 0)
 for z=math.floor(z0/cell+.5),math.floor(z1/cell+.5)do for x=math.floor(x0/cell+.5),math.floor(x1/cell+.5)do
  local a,b,c,d=math.max((x-.5)*cell,x0),math.max((z-.5)*cell,z0),math.min((x+.5)*cell,x1),math.min((z+.5)*cell,z1)
  local chosen,best=nil,math.huge
  for _,l in ipairs(g.lobes)do
   if a<l[3]+.22 and c>l[1]-.22 and b<l[4]+.22 and d>l[2]-.22 then
    local r=g.byId[l.id]
    local dx,dz=x*cell-(l[1]+l[3])*.5,z*cell-(l[2]+l[4])*.5
    local score=dx*dx+dz*dz
    if x==r.x and z==r.y then score=-1 end
    if score<best then best=score;chosen=l.id end
   end
  end
  if chosen and c>a+.0001 and d>b+.0001 then
   local id=key(x,z);local tile={x=x,z=z,a=a,b=b,c=c,d=d,id=id,owner=chosen}
   g.tiles[id]=tile;g.tileList[#g.tileList+1]=tile
  end
 end end
 return g
end
local function membership(w,r,kind)
 local resources=w.resources or {[r.id]=r}
 local all=sitesByWorld[w]
 if all and all.resources==resources and all.groups[r.id]then return all.groups[r.id]end
 local classified={};local kindFor={}
 for k,p in pairs(Profiles)do kindFor[p.resourceKind]=k end
 for _,v in pairs(resources)do
  local k=kindFor[v.kind or v.type]
  if k then classified[k]=classified[k]or{};table.insert(classified[k],v)end
 end
 local results={}
 for k,list in pairs(classified)do
  table.sort(list,function(a,b)return a.id<b.id end)
  local buckets={};for _,v in ipairs(list)do buckets[key(v.x,v.y)]=v end
  local visited={}
  for _,start in ipairs(list)do if not visited[start.id]then
   local members={start};visited[start.id]=true;local cursor=1
   while members[cursor] do
    local base=members[cursor];cursor=cursor+1
    for dz=-3,3 do for dx=-3,3 do if dx*dx+dz*dz<=11 then
     local v=buckets[key(base.x+dx,base.y+dz)]
     if v and not visited[v.id]then visited[v.id]=true;members[#members+1]=v end
    end end end
   end
   table.sort(members,function(a,b)return a.id<b.id end)
   -- Unexplored mineral groups incur no geometry, sampling, or GPU allocation.
   local record={members=members,kind=k}
   for _,v in ipairs(members)do results[v.id]=record end
  end end
 end
 sitesByWorld[w]={resources=resources,groups=results}
 return results[r.id]or{members={r},kind=kind}
end
function G.For(w,r,kind)
 local record=membership(w,r,kind)
 if not record.group then record.group=newGroup(w,kind,record.members)end
 return record.group
end
local function ground(g,x,z)
 return g.world.heightMap and World.Ground(g.world,x,z)or 0
end
local function coverage(g,x,z)
 local u=(x-g.x0)/(g.x1-g.x0);local v=(z-g.z0)/(g.z1-g.z0)
 if g.vertical then u,v=v,u end
 local along,across=x,z;if g.vertical then along,across=z,x end
 local col=math.floor(along/cell+.5);local section=g.sections[col]
 if section then
  local lo=(section.lo-.5)*cell;local hi=(section.hi+.5)*cell
  local side=(along/cell-col);local other=g.sections[col+(side<0 and -1 or 1)]
  if other then
   local blend=ease(math.abs(side)*1.6)*.5
   lo=math.max(lo,lerp(lo,(other.lo-.5)*cell,blend))
   hi=math.min(hi,lerp(hi,(other.hi+.5)*cell,blend))
  end
  v=(across-lo)/math.max(.5,hi-lo)
 end
 if g.mirror then u=1-u end;if g.reverse then v=1-v end
 local rock=scalar(g.field,u,v)
 -- Only existing impassable rock cells carry height. Outside those cells the
 -- old overburden's extent is described by a thin walkable mineral scree.
 local ix,iz=math.floor(x/cell+.5),math.floor(z/cell+.5)
 local support,foot=0,0
 if g.solid[key(ix,iz)]then
  local d=cell*2
  for j=-2,2 do for i=-2,2 do
   if (i~=0 or j~=0)and not g.solid[key(ix+i,iz+j)]then
    local dx=math.max(0,math.abs(x-(ix+i)*cell)-cell*.5)
    local dz=math.max(0,math.abs(z-(iz+j)*cell)-cell*.5)
    d=math.min(d,math.sqrt(dx*dx+dz*dz))
   end
  end end
  -- Strike and bedding are chosen once per mountain. One end crumbles
  -- into a long talus fan; the opposite face exposes a shorter scarp.
  local edgeCut=.54+.22*math.sin(7*u+3*v)+.18*math.cos(11*v-5*u)
  local talus=.86+.93*clamp(.57+.44*math.sin(5.2*u-2.8*v)+.27*math.cos(8.4*v+1.8*u))
  support=math.min(1,math.max(0,(d-edgeCut*.22)/talus))^.88
  foot=ease((d-.10-.20*edgeCut)/(.98+.62*edgeCut))
 end
 local gapX=math.max(0,math.abs(x-g.gateX)-.79)
 local gapZ=math.max(0,g.gateZ-.73-z,z-(g.gateZ+3.05))
 local gate=ease(math.sqrt(gapX*gapX+gapZ*gapZ)/.54)
 local edge=-math.huge
 for _,l in ipairs(g.lobes)do
  edge=math.max(edge,math.min(x-l[1],l[3]-x,z-l[2],l[4]-z))
 end
 local envelope=ease((edge+.17)/.61)
 -- The ridge sits in a broad weathered plinth instead of a set of thin cones.
 local apron=ease((rock-.008)*7.2)
 local fracture=clamp((math.abs(u-.64+.135*math.sin(v*5.4))-.008)/.15)
 local body=(.20*apron+.80*rock^.61)*(.75+.25*ease(fracture))
 local back=ease(v/(.14+.19*math.exp(-((u-.31)/.15)^2)))
 local front=ease((1-v)/(.17+.37*math.exp(-((u-.61)/.19)^2)+.14*math.exp(-((u-.13)/.14)^2)))
 local fraction=math.min(body,support)*gate*envelope*math.min(back,front)
 -- Organic toe reaches the old mineral envelope only below an ankle.
 local rubble=clamp((rock-.025+.034*math.sin(13*u+8*v)*math.cos(12*v-3*u))/.12)
 local oldCover=0
 for _,l in ipairs(g.lobes)do
  if x>=l[1]-.22 and x<=l[3]+.22 and z>=l[2]-.22 and z<=l[4]+.22 then
   oldCover=math.max(oldCover,scalar(g.field.reference,(x-l[1])/(l[3]-l[1]),(z-l[2])/(l[4]-l[2])))
  end
 end
 local toe=(.069+.081*math.max(rubble,ease(oldCover*2))+.018*math.sin(x*2.65+z*.83)*math.sin(z*2.1-x*.83))*gate*ease((edge+.26)/.43)-.09
 local saddle=math.exp(-((u-.60-.10*math.sin(4.9*v))/.12)^2-((v-.58)/.39)^2)
 local notch=math.exp(-((u-.22-.16*v)/.12)^2-((v-.76)/.40)^2)
 local shoulders=.68+.32*rock
 local structure=shoulders*(1-.47*saddle)*(1-.35*notch)
 return fraction,toe,structure,foot*gate*envelope*(.66+.34*rock)*(.8+.20*structure)
end
local function sample(g,x,z)
 local f,toe,shape,foot=coverage(g,x,z)
 return {x=x,z=z,f=f,toe=toe,shape=shape,foot=foot,ground=ground(g,x,z)}
end
-- Select a handful of companion rocks over the complete exposed slope. Their
-- layer positions come from the same terrain; every finite solid stays inside
-- the geological collision cells and behind the public entry apron.
local function fragments(g)
 local rocks={}
 local minX,minZ,maxX,maxZ=math.huge,math.huge,-math.huge,-math.huge
 for _,t in ipairs(g.tileList)do if g.solid[t.id]then
  minX,minZ,maxX,maxZ=math.min(minX,t.a),math.min(minZ,t.b),math.max(maxX,t.c),math.max(maxZ,t.d)
 end end
 local length=g.vertical and maxZ-minZ or maxX-minX
 local width=g.vertical and maxX-minX or maxZ-minZ
 -- The principal bed, broken shoulder and apron have different dimensions
 -- and strikes. Their composition belongs to the group, never to a grid ID.
 local placements={
  {.35,.42,.31,.35,1.0,-.17},{.53,.62,.25,.35,.73,.26},{.14,.60,.15,.28,.52,.39},
  {.72,.36,.19,.32,.59,-.43},{.86,.61,.15,.27,.38,.57},{.46,.20,.18,.24,.62,.13},
  {.24,.76,.14,.21,.35,-.23},{.65,.78,.13,.24,.36,-.29},{.95,.42,.09,.19,.22,.18},
  {.05,.35,.08,.18,.22,-.14},{.67,.16,.10,.17,.31,.62},{.34,.87,.08,.15,.19,-.63},
 }
 local function contact(x,z)
  return g.solid[key(math.floor(x/cell+.5),math.floor(z/cell+.5))]
    and not(math.abs(x-g.gateX)<.82 and z>g.gateZ-.76 and z<g.gateZ+3.1)
 end
 for index,p in ipairs(placements)do
  local u,v=p[1],p[2]
  if g.mirror then u=1-u end;if g.reverse then v=1-v end
  local tx,tz=lerp(minX,maxX,g.vertical and v or u),lerp(minZ,maxZ,g.vertical and u or v)
  local ax=(g.vertical and math.pi/2 or 0)+p[6];local cos,sin=math.cos(ax),math.sin(ax)
  local rx=math.max(.35,length*p[3]);local rz=math.max(.35,width*p[4])
  local template=g.field.fragments[(index-1)%3+1];local better,best=nil,-math.huge
  for _,tile in ipairs(g.tileList)do if g.solid[tile.id]then
   for _,at in ipairs({21,23,39,41,43,57,61})do
    local q=tile.points[at];local dx,dz=q.x-tx,q.z-tz;local dist=math.sqrt(dx*dx+dz*dz)
    if dist<math.max(4.2,length*.27) and contact(q.x,q.z)then
     local scale=1
     local function safe(factor)
      -- Test the complete oriented bounding rectangle (including interior
      -- at concavities) before committing any substantial rock outside.
      for ix=-2,2 do for iz=-2,2 do
       local a,b=ix*.5*rx*factor,iz*.5*rz*factor
       if not contact(q.x+a*cos-b*sin,q.z+a*sin+b*cos)then return false end
      end end
      return true
     end
     while scale>.25 and not safe(scale)do scale=scale*.85 end
     local score=scale*3-dist*.61
     for _,r in ipairs(rocks)do
      local separation=math.sqrt((q.x-r.x)^2+(q.z-r.z)^2)
      score=score-math.max(0,(rx*scale+r.rx)*.42-separation)*1.05
     end
     if scale>.25 and score>best then best=score;better={q=q,tile=tile,scale=scale}end
    end
   end
  end end
  if better then
   local q,t,f=better.q,better.tile,better.scale;local hit={}
   local rock={x=q.x,z=q.z,y=q.ground+math.max(0,q.elevation*.96-.12),ground=q.ground,rx=rx*f,rz=rz*f,axis=ax,owner=t.owner,template=template,
    ry=math.min(g.oldTop*p[5]*(.77+.23*f),2.35*rz*f,1.95*rx*f),footprint=hit,world={}}
   for j=1,#template.positions,3 do
    local a,b=template.positions[j]*rock.rx,template.positions[j+2]*rock.rz
    local x,z=rock.x+a*cos-b*sin,rock.z+a*sin+b*cos
    hit[key(math.floor(x/cell+.5),math.floor(z/cell+.5))]=true
    rock.world[#rock.world+1]={x,rock.y+template.positions[j+1]*rock.ry,z}
   end
   rocks[#rocks+1]=rock
  end
 end
 g.fragments=rocks
end
local function prepare(g)
 if g.peak then return end
 local peak=0
 for _,t in ipairs(g.tileList)do
  t.points={}
  for j=0,resolution do for i=0,resolution do
   local q=sample(g,lerp(t.a,t.c,i/resolution),lerp(t.b,t.d,j/resolution))
   peak=math.max(peak,q.f);t.points[j*stride+i+1]=q
  end end
 end
 -- Calibrate the whole group's upper-surface volume against a ray bake of
 -- the installed original geometry. Shared old faces count once. Quantities
 -- and visibility are deliberately absent from this immutable calibration.
 local wanted=0
 for _,t in ipairs(g.tileList)do
  local area=(t.c-t.a)*(t.d-t.b)/64
  for j=0,7 do for i=0,7 do
   local x,z=lerp(t.a,t.c,(i+.5)/8),lerp(t.b,t.d,(j+.5)/8)
   local base=ground(g,x,z);local old=0
   for _,l in ipairs(g.lobes)do
    if x>=l[1] and x<=l[3] and z>=l[2] and z<=l[4]then
     local h=scalar(g.field.reference,(x-l[1])/(l[3]-l[1]),(z-l[2])/(l[4]-l[2]))
     if h>.005 then old=math.max(old,l.base+h*g.oldTop-base)end
    end
   end
   wanted=wanted+area*math.max(0,old)
  end end

 end
 -- Lower shattered bed and the actual rock solids form one surface envelope.
 -- Evaluate that envelope once for the saved group, including overlaps.
 for _,t in ipairs(g.tileList)do for _,q in ipairs(t.points)do
  q.elevation=q.foot>0 and g.oldTop*.99*(1-math.exp(-3.8*q.foot)) or -.10
 end end
 fragments(g)
 local step=.22;local cols=math.ceil((g.x1-g.x0)/step);local rows=math.ceil((g.z1-g.z0)/step)
 local heights={};local bed={};local caps={}
 for z=0,rows-1 do for x=0,cols-1 do
  local wx,wz=g.x0+(x+.5)*step,g.z0+(z+.5)*step
  local _,_,_,foot=coverage(g,wx,wz)
  heights[z*cols+x]=g.oldTop*.99*(1-math.exp(-3.8*foot))
 end end
 for _,r in ipairs(g.fragments)do
  local indices=r.template.indices
  for i=1,#indices,3 do
   local a,b,c=r.world[indices[i]],r.world[indices[i+1]],r.world[indices[i+2]]
   local den=(b[3]-c[3])*(a[1]-c[1])+(c[1]-b[1])*(a[3]-c[3])
   if math.abs(den)>.0001 then
    local x0=math.max(0,math.floor((math.min(a[1],b[1],c[1])-g.x0)/step))
    local x1=math.min(cols-1,math.ceil((math.max(a[1],b[1],c[1])-g.x0)/step))
    local z0=math.max(0,math.floor((math.min(a[3],b[3],c[3])-g.z0)/step))
    local z1=math.min(rows-1,math.ceil((math.max(a[3],b[3],c[3])-g.z0)/step))
    for zz=z0,z1 do for xx=x0,x1 do
     local wx,wz=g.x0+(xx+.5)*step,g.z0+(zz+.5)*step
     local u=((b[3]-c[3])*(wx-c[1])+(c[1]-b[1])*(wz-c[3]))/den
     local v=((c[3]-a[3])*(wx-c[1])+(a[1]-c[1])*(wz-c[3]))/den
     if u>=0 and v>=0 and u+v<=1 then
      local keyIndex=zz*cols+xx
      local base=r.y-r.ground
      local h=a[2]*u+b[2]*v+c[2]*(1-u-v)-base-ground(g,wx,wz)
      if not caps[keyIndex] or base+h>bed[keyIndex]+caps[keyIndex]then
       bed[keyIndex]=base;caps[keyIndex]=h
      end
     end
    end end
   end
  end
 end
 local function volume(scale)
  local total=0
  for index,h in pairs(heights)do
   local mount=bed[index]
   total=total+(mount and math.max(h*scale,mount*scale+caps[index])or h*scale)
  end
  return total*step*step
 end
 local low,high=.1,10
 for _=1,13 do local s=(low+high)*.5;if volume(s)<wanted*1.025 then low=s else high=s end end
 local scale=high
 g.peak=g.oldTop*scale
 for _,t in ipairs(g.tileList)do for _,q in ipairs(t.points)do if q.elevation>0 then q.elevation=q.elevation*scale end end end
 for _,r in ipairs(g.fragments)do r.y=r.ground+(r.y-r.ground)*scale end
end
local function refresh(g)
 local w=g.world
 if g.nav==w.navigationRevision and g.resource==w.resourceRevision and g.height==w.heightRevision and g.mask then return end
 local regraded=false
 if g.height~=w.heightRevision or not g.terrainSignature then
  local signature={}
  for z=math.floor(g.z0/cell)-1,math.ceil(g.z1/cell)+2 do
   for x=math.floor(g.x0/cell)-1,math.ceil(g.x1/cell)+2 do
    signature[#signature+1]=(w.heightMap and w.heightMap[key(x,z)])or 0
   end
  end
  local token=table.concat(signature,',')
  regraded=g.terrainSignature~=token;g.terrainSignature=token
  if regraded then g.peak=nil;g.stoneCuts=nil;for _,l in ipairs(g.lobes)do
   local r=g.byId[l.id];l.base=ground(g,r.x*cell,r.y*cell)
  end end
 end
 local forbidden={}
 for _,b in pairs(w.buildings or{})do
  local place=b.nativePlacement
  local interior=b.state=='complete' or b.state=='building' and (not b.site or b.site.stage=='build')
  if place and interior then
   for _,v in ipairs(place.footprint or{})do forbidden[key(v.x,v.y)]=true end
   for _,v in ipairs({place.door,place.entrance})do if v then forbidden[key(v.x,v.y)]=true end end
  end
 end
 local changes=regraded or not g.mask;local mask={}
 for k in pairs(g.tiles)do
  local owner=g.byId[g.tiles[k].owner]
  local mine=owner.boundBuildingId and w.buildings and w.buildings[owner.boundBuildingId]
  if forbidden[k] or (w.roads and w.roads[k]) or (mine and mine.boundDepositId~=owner.id and (mine.state=='complete' or mine.site and mine.site.stage=='build'))then mask[k]=true end
  if g.mask and mask[k]~=g.mask[k]then changes=true end
 end
 if changes then g.version=g.version+1;g.models={}end
 g.mask=mask;g.nav=w.navigationRevision;g.resource=w.resourceRevision;g.height=w.heightRevision
 prepare(g)
end
local function top(g,v,stage)
 local y=math.max(v.toe,v.elevation-.012)
 if stage=='cleared'then y=math.max(-.03,y*.76-.14)end
 return v.x,v.ground+y,v.z
end
local function clipSide(input,axis,limit,sign)
 local output={};local last=input[#input]
 for _,point in ipairs(input)do
  local d0,d1=(last[axis]-limit)*sign,(point[axis]-limit)*sign
  if (d0>=0)~=(d1>=0)then
   local t=d0/(d0-d1);output[#output+1]={lerp(last[1],point[1],t),lerp(last[2],point[2],t),lerp(last[3],point[3],t)}
  end
  if d1>=0 then output[#output+1]=point end;last=point
 end
 return output
end
-- Cut the authored solids into actual tile ownership, including when one
-- boulder crosses multiple IDs. Planning never changes this partition.
local function stoneSections(g,far,stage)
 g.stoneCuts=g.stoneCuts or {};local keyName=stage..(far and 'F' or 'N')
 if g.stoneCuts[keyName]then return g.stoneCuts[keyName]end
 local chunks={}
 for number,r in ipairs(g.fragments)do if stage=='natural' or number<=4 then
  local vertices={};local source=r.template.positions
  local heightScale=stage=='cleared'and .62 or 1
  for i=1,#source,3 do
   local a,b=source[i]*r.rx,source[i+2]*r.rz
   local y=r.y+source[i+1]*r.ry
   vertices[#vertices+1]={r.x+a*math.cos(r.axis)-b*math.sin(r.axis),r.ground+(y-r.ground)*heightScale,
     r.z+a*math.sin(r.axis)+b*math.cos(r.axis)}
  end
  local function partition(i,j,k)
   local a,b,c=vertices[i],vertices[j],vertices[k]
   for z=math.floor(math.min(a[3],b[3],c[3])/cell+.5),math.floor(math.max(a[3],b[3],c[3])/cell+.5)do
    for x=math.floor(math.min(a[1],b[1],c[1])/cell+.5),math.floor(math.max(a[1],b[1],c[1])/cell+.5)do
     local id=key(x,z);local tile=g.tiles[id]
     if tile and g.solid[id]then
      local q=clipSide({a,b,c},1,tile.a,1);q=clipSide(q,1,tile.c,-1)
      q=clipSide(q,3,tile.b,1);q=clipSide(q,3,tile.d,-1)
      if #q>=3 then
       local batch=chunks[id] or {};chunks[id]=batch
       for n=2,#q-1 do batch[#batch+1]=q[1];batch[#batch+1]=q[n];batch[#batch+1]=q[n+1]end
      end
     end
    end
   end
  end
  if far then
   local n=(#vertices-1)//4;local ring={1,1+n//4,1+n//2,1+3*n//4}
   for j,i in ipairs(ring)do
    local k=ring[j%4+1];partition(i,k+3*n,k);partition(i,i+3*n,k+3*n);partition(i+3*n,#vertices,k+3*n)
   end
  else
   local ids=r.template.indices;for i=1,#ids,3 do partition(ids[i],ids[i+1],ids[i+2])end
  end
 end end
 g.stoneCuts[keyName]=chunks;return chunks
end
-- Emit the exact triangles used by the native buffers and by the offline
-- volume/ray auditor. Adjacent owners share world samples along site boundaries.
function G.Triangles(g,r,stage,far,emit)
 refresh(g)
 local s=far and 4 or 1
 for _,t in ipairs(g.tileList)do if t.owner==r.id and not g.mask[t.id]then
  local function at(i,j)return t.points[j*stride+i+1]end
  for j=0,resolution-s,s do for i=0,resolution-s,s do
   local a,b,c,d=at(i,j),at(i+s,j),at(i,j+s),at(i+s,j+s)
   if math.max(a.foot,b.foot,c.foot,d.foot)>.003 or math.max(a.toe,b.toe,c.toe,d.toe)>.012 then
    emit({top(g,a,stage)},{top(g,c,stage)},{top(g,b,stage)})
    emit({top(g,b,stage)},{top(g,c,stage)},{top(g,d,stage)})
   end
  end end
  -- The fracture behind a claimed section is exposed when its neighbour is
  -- worked. Coincident underground interfaces do not add a rendered roof.
  local dirs={{-1,0,0,0,0,1},{1,0,resolution,resolution,0,-1},{0,-1,resolution,0,-1,0},{0,1,0,resolution,1,0}}
  for _,v in ipairs(dirs)do
   local other=g.tiles[key(t.x+v[1],t.z+v[2])]
   if not other or g.mask[other.id]then
    for k=0,resolution-s,s do
     local a,b=at(v[3]+k*v[5],v[4]+k*v[6]),at(v[3]+(k+s)*v[5],v[4]+(k+s)*v[6])
     if math.max(a.f,b.f)>.01 then
      local p,q={top(g,a,stage)},{top(g,b,stage)}
      local bottomA,bottomB={a.x,a.ground-.18,a.z},{b.x,b.ground-.18,b.z}
      emit(q,p,bottomA);emit(q,bottomA,bottomB)
     end
    end
   end
  end
 end end
 local cuts=stoneSections(g,far,stage)
 for _,t in ipairs(g.tileList)do
  local batch=cuts[t.id]
  if batch and t.owner==r.id and not g.mask[t.id]then
   for i=1,#batch,3 do emit(batch[i],batch[i+1],batch[i+2])end
  end
 end
end
function G.Model(g,r,stage,far)
 refresh(g)
 local name=pigment[g.kind]..'-ridge-'..g.members[1].id..'-'..r.id..'-'..stage..(far and '-far' or '-near')
 if g.models[name]then return g.models[name],name end
 local buffer,indexBuffer=VectorBuffer(),VectorBuffer()
 local bounds=BoundingBox();local count=0;local ox,oz=r.x*cell,r.y*cell;local oy=ground(g,ox,oz)
 local function triangle(a,b,c)
  local p=Vector3(a[1],a[2],a[3]);local q=Vector3(b[1],b[2],b[3]);local t=Vector3(c[1],c[2],c[3])
  local cross=(q-p):CrossProduct(t-p);if cross.lengthSquared<.000000001 then return end
  local n=cross:Normalized()
  local side=math.max(math.abs(n.x),math.abs(n.z))
  for _,v in ipairs({a,b,c})do
   local position=Vector3(v[1]-ox,v[2]-oy,v[3]-oz)
   buffer:WriteVector3(position);buffer:WriteVector3(n);buffer:WriteUInt(0xffffffff)
   local u,vv=v[1]*.26+.063*v[3],v[3]*.25-.085*v[1]
   if side>.70 then u=(math.abs(n.x)>math.abs(n.z) and v[3]or v[1])*.30;vv=v[2]*.29+v[3]*.056 end
   buffer:WriteVector2(Vector2(u,vv));indexBuffer:WriteUShort(count);count=count+1;bounds:Merge(position)
  end
 end
 G.Triangles(g,r,stage,far,triangle)
 if count==0 then return nil,name end
 assert(count<65536)
 local vb,ib=VertexBuffer(),IndexBuffer();vb:SetShadowed(true);ib:SetShadowed(true)
 assert(vb:SetSize(count,MASK_POSITION|MASK_NORMAL|MASK_COLOR|MASK_TEXCOORD1));assert(vb:SetData(buffer))
 assert(ib:SetSize(count,false));assert(ib:SetData(indexBuffer))
 local geo=Geometry();assert(geo:SetVertexBuffer(0,vb));geo:SetIndexBuffer(ib);assert(geo:SetDrawRange(TRIANGLE_LIST,0,count,true))
 local model=Model():Clone(name)
 assert(model:SetVertexBuffers({vb},{0},{0}));assert(model:SetIndexBuffers({ib}))
 model:SetNumGeometries(1);assert(model:SetGeometry(0,0,geo));model:SetBoundingBox(bounds)
 g.models[name]=model
 return model,name
end
return G
