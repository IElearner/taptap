-- Per-instance cutaway for real working foresters. Wood and foliage use the original
-- indexed surfaces. Only foreground foliage inside a work silhouette is clipped.
local Parts=require('data.TreeCanopyParts')
local V={}
local axes={N={0,-1},E={1,0},S={0,1},W={-1,0}}
local cell=require('scheme1.Library').cellSize
local searchRadius,workerLimit=5,4
local headings={S=0,E=1,N=2,W=3}
local function key(x,z)return x..','..z end

function V.New()
 return {buckets={},nodes={},active={},source={},workers={},neighbours={},revision=0,
  stats={activeTrees=0,keptWoodTriangles=0,removedLeafClusters=0,partialLeafClusters=0,restoredTrees=0,batchRestored=true}}
end
function V.Register(state,node,kind,x,z,yaw)
 if not Parts[kind]then return end
 local k=key(math.floor(x/cell+.5),math.floor(z/cell+.5))
 local bucket=state.buckets[k]or{};state.buckets[k]=bucket
 local angle=math.rad(yaw)
 local t={node=node,kind=kind,x=x,z=z,bucket=k,cos=math.cos(angle),sin=math.sin(angle)}
 state.nodes[node]=t;bucket[t]=true;state.revision=state.revision+1
end
function V.Forget(state,node)
 local t=state.nodes[node];if not t then return end
 local bucket=state.buckets[t.bucket];bucket[t]=nil
 if not next(bucket)then state.buckets[t.bucket]=nil end
 state.active[t]=nil;state.nodes[node]=nil;state.revision=state.revision+1
end
function V.Begin(state)
 for i=#state.workers,1,-1 do state.workers[i]=nil end
end
function V.Consider(state,id,p,focusX,focusZ,selected)
 if p.inView and p.mode=='work' and p.work=='chop' and p.outdoorPlan and p.outdoorPlan.action=='chop' then
  state.workers[#state.workers+1]={id=id,feet=p.position,facing=p.outdoorPlan.facing,
   selected=id==selected,distance=(p.position[1]-focusX)^2+(p.position[3]-focusZ)^2}
 end
end

-- A work box extruded toward an orthographic camera has three rear planes
-- and up to six silhouette planes. Test the actual authored hull against them.
local function workVolume(t,back,feet,facing,box,scale,baseY)
 local d=axes[facing];local fx,fz=d[1],d[2]
 local dx,dz=feet[1]-t.x,feet[3]-t.z
 local centre={dx+(box[1]+box[2])*.5*fz+(box[5]+box[6])*.5*fx,
  feet[2]-baseY+(box[3]+box[4])*.5,dz-(box[1]+box[2])*.5*fx+(box[5]+box[6])*.5*fz}
 local ex=(math.abs(fz)*(box[2]-box[1])+math.abs(fx)*(box[6]-box[5]))*.5
 local ey=(box[4]-box[3])*.5
 local ez=(math.abs(fx)*(box[2]-box[1])+math.abs(fz)*(box[6]-box[5]))*.5
 local planes={}
 local function plane(x,y,z)
  if x*x+y*y+z*z<1e-10 then return end
  local extent=math.abs(x)*ex+math.abs(y)*ey+math.abs(z)*ez
  -- n·point >= n·centre-extent. Rotate n into the original tree's model space.
  planes[#planes+1]={scale*(t.cos*x-t.sin*z),scale*y,scale*(t.sin*x+t.cos*z),
   x*centre[1]+y*centre[2]+z*centre[3]-extent-.001}
 end
 local bx,by,bz=back[1],back[2],back[3]
 plane(bx<0 and -1 or 1,0,0);plane(0,by<0 and -1 or 1,0);plane(0,0,bz<0 and -1 or 1)
 plane(0,bz,-by);plane(0,-bz,by)
 plane(-bz,0,bx);plane(bz,0,-bx)
 plane(by,-bx,0);plane(-by,bx,0)
 return planes
end
-- Six numbers describe a cluster's original local AABB (centre and extents).
local function intersects(box,planes)
 for _,p in ipairs(planes)do
  if p[1]*box[1]+p[2]*box[2]+p[3]*box[3]+math.abs(p[1])*box[4]+math.abs(p[2])*box[5]+math.abs(p[3])*box[6]<p[4]then return false end
 end
 return true
end
local workBounds={-0.43,0.53,0.02,1.88,-0.33,1.07}
function V.Mask(tree,back,feet,facing,scale,baseY)
 local planes=workVolume(tree,back,feet,facing,workBounds,scale,baseY)
 local part=Parts[tree.kind]
 if not intersects(part.bounds,planes)then return 0 end
 local bits=0
 for i,box in ipairs(part.clusters)do
  if intersects(box,planes)then bits=bits | (1 << (i-1))end
 end
 return bits
end

-- Split wood and leaves once per species. No mesh/buffer gets rebuilt while
-- dragging the camera. The two replacement draws share the original vertex stream.
local function splitModel(state,tree,group)
 local src=state.source[tree.kind]
 if src then return src end
 local base=group.model;local geom=base:GetGeometry(0,0)
 local expected=Parts[tree.kind]
 assert(geom.indexCount==expected.triangles*3,'unexpected tree mesh for cutaway')
 local old=geom:GetIndexBuffer();local input=old:GetData();input:Seek(geom.indexStart*old.indexSize)
 local wood,leaves=VectorBuffer(),VectorBuffer()
 for _,run in ipairs(expected.ranges)do
  local target=run[1]==0 and wood or leaves
  target:Write(input:Read(run[2]*old.indexSize))
 end
 local first=wood.size//old.indexSize
 wood:Write(leaves)
 local ib=IndexBuffer();ib.shadowed=true
 assert(ib:SetSize(geom.indexCount,old.indexSize==4,false));assert(ib:SetData(wood))
 local model=Model();model:SetBoundingBox(base.boundingBox);model:SetNumGeometries(2)
 for i=0,1 do
  local g=Geometry();assert(g:SetNumVertexBuffers(geom.numVertexBuffers))
  for j=0,geom.numVertexBuffers-1 do assert(g:SetVertexBuffer(j,geom:GetVertexBuffer(j)))end
  g:SetIndexBuffer(ib)
  assert(g:SetDrawRange(TRIANGLE_LIST,i==0 and 0 or first,i==0 and first or geom.indexCount-first,geom.vertexStart,geom.vertexCount))
  assert(model:SetGeometry(i,0,g));assert(model:SetGeometryCenter(i,base:GetGeometryCenter(0)))
 end
 state.source[tree.kind]=model
 return model
end
local function cut(state,e,tree,users,back)
 local old=state.active[tree]
 if not old then
  local group=e.instanceOwners[tree.node]
  local model=splitModel(state,tree,group)
  local mat=assert(cache:GetResource('Material','scheme1/environment/WorkCanopy.xml')):Clone()
  local draw=tree.node:CreateComponent('StaticModel',LOCAL);draw.model=model
  assert(draw:SetMaterial(0,group:GetMaterial(0)));assert(draw:SetMaterial(1,mat))
  draw.castShadows=group.castShadows;group:RemoveInstanceNode(tree.node)
  old={draw=draw,material=mat};state.active[tree]=old
 end
 old.material:SetShaderParameter('viewer_back',Variant(Vector3(back[1],back[2],back[3])))
 for i=1,math.max(#users,old.count or 0)do
  local w=users[i];local pos=w and w.feet
  local value=w and Vector4(pos[1],pos[2],pos[3],headings[w.facing])or Vector4(0,0,0,-1)
  old.material:SetShaderParameter('cutter'..(i-1),Variant(value))
 end
 old.count=#users
end
local function priority(a,b)
 if a.selected~=b.selected then return a.selected end
 if a.distance~=b.distance then return a.distance<b.distance end
 return a.id<b.id
end
local function neighbours(state,w)
 local x,z=math.floor(w.feet[1]/cell+.5),math.floor(w.feet[3]/cell+.5)
 local list=state.neighbours[w.id]
 if list and list.x==x and list.z==z and list.revision==state.revision then return list end
 list={x=x,z=z,revision=state.revision}
 for iz=z-searchRadius,z+searchRadius do for ix=x-searchRadius,x+searchRadius do
  local bucket=state.buckets[key(ix,iz)]
  if bucket then for tree in pairs(bucket)do list[#list+1]=tree end end
 end end
 return list
end
function V.Flush(e,frame,span)
 local state=e.treeWork;local stats=state.stats
 if e.distant or span>36 then V.Begin(state)end
 stats.eligibleWorkers=#state.workers
 if #state.workers>1 then table.sort(state.workers,priority)end
 local count=math.min(#state.workers,workerLimit);stats.processedWorkers=count
 if count==0 and not next(state.active)then
  state.signature=nil;stats.activeTrees=0;stats.keptWoodTriangles=0;stats.partialLeafClusters=0
  stats.batchRestored=true;stats.testedTrees=0
  if next(state.neighbours)then state.neighbours={}end
  return
 end
 local back=frame.back
 local signature={state.revision,e.world.heightRevision or 0,back[1],back[2],back[3]}
 for i=1,count do
  local w=state.workers[i]
  signature[#signature+1]=w.id;signature[#signature+1]=w.facing
  for _,v in ipairs(w.feet)do signature[#signature+1]=v end
 end
 signature=table.concat(signature,'|')
 if signature==state.signature then return end
 state.signature=signature
 local affected,lists={},{};stats.testedTrees=0
 for i=1,count do
  local w=state.workers[i];local list=neighbours(state,w);lists[w.id]=list
  for _,tree in ipairs(list)do
   local scale=tree.node.scale.x
   if scale>.001 then
    stats.testedTrees=stats.testedTrees+1
    local bits=V.Mask(tree,back,w.feet,w.facing,scale,tree.node.position.y)
    if bits~=0 then
     local a=affected[tree]or{bits=0};affected[tree]=a;a.bits=a.bits|bits;a[#a+1]=w
    end
   end
  end
 end
 state.neighbours=lists
 stats.activeTrees,stats.keptWoodTriangles,stats.partialLeafClusters,stats.restoredTrees=0,0,0,0
 for tree,old in pairs(state.active)do if not affected[tree]then
  old.draw:Remove();e.instanceOwners[tree.node]:AddInstanceNode(tree.node);state.active[tree]=nil
  stats.restoredTrees=stats.restoredTrees+1
 end end
 for tree,a in pairs(affected)do
  cut(state,e,tree,a,back)
  stats.activeTrees=stats.activeTrees+1;stats.keptWoodTriangles=stats.keptWoodTriangles+Parts[tree.kind].wood
  for i=1,#Parts[tree.kind].clusters do if (a.bits & (1 << (i-1)))~=0 then stats.partialLeafClusters=stats.partialLeafClusters+1 end end
 end
 stats.batchRestored=not next(state.active)
end
return V
