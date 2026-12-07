-- Batch only opaque, motionless daylight exteriors. Keep one exact triangle
-- proxy under each Building-ID node for picking, and retain independent glass
-- sorting. Hinges, inspected rooms and shadowed views use the original models.
local M={}
local renderOnly=0x40000000
local pickOnly=0x80000000
local districtSize=34
local maxMembers=8
local maxVerticesPerFrame=2048
local glassModels=setmetatable({},{__mode='v'})

local function showIndividual(part)
 if not part.batched then return end
 part.draw.viewMask=part.initialMask
 part.draw.castShadows=part.shadows
 if part.glass then part.glass.enabled=false end
 part.batched=false
end
local function showBatched(part)
 if part.batched then return end
 local source=part.source
 if source.numGeometries>1 and not part.glass then
  local model=glassModels[source.name]
  if not model then
   model=Model();model:SetNumGeometries(source.numGeometries-1)
   model:SetBoundingBox(source.boundingBox)
   for i=1,source.numGeometries-1 do
    assert(model:SetGeometry(i-1,0,source:GetGeometry(i,0)))
    assert(model:SetGeometryCenter(i-1,source:GetGeometryCenter(i)))
   end
   glassModels[source.name]=model
  end
  local glass=part.draw.node:CreateComponent('StaticModel')
  glass.model=model;glass.viewMask=renderOnly;glass.castShadows=part.shadows
  for i=2,#part.materials do assert(glass:SetMaterial(i-2,part.materials[i]))end
  part.glass=glass
 end
 if part.glass then part.glass.enabled=true end
 part.draw.viewMask=pickOnly;part.draw.castShadows=false
 part.batched=true
end

-- Culling and destruction call this before touching the building's nodes.
-- The render thread gets the compacted range during this frame's final flush.
function M.Detach(view,remove)
 local part=view.batchPart
 local district=part and part.district
 if not district then return end
 showIndividual(part);part.active=false;district.dirty=true
 if remove then
  for i,p in ipairs(district.parts)do
   if p==part then table.remove(district.parts,i);break end
  end
  for i,entry in ipairs(district.blocks or {})do
   if entry.part==part then table.remove(district.blocks,i);break end
  end
  part.district=nil;district.version=district.version+1
 end
end

local function join(manager,view)
 local part=view.batchPart
 local p=view.container.worldPosition
 local x,z=math.floor(p.x/districtSize),math.floor(p.z/districtSize)
 -- Mesh UVs belong to their own atlas. Renovated roofs and original
 -- buildings may share a district, but cannot share one material draw.
 local family=x..':'..z..':'..tostring(part.shadows)..':'..part.materials[1].name
 local key=family
 local suffix=1
 while manager.groups[key] and #manager.groups[key].parts>=maxMembers do
  suffix=suffix+1;key=family..':'..suffix
 end
 local g=manager.groups[key]
 if not g then
  g={key=key,parts={},version=0,origin=Vector3(x*districtSize,0,z*districtSize)}
  manager.groups[key]=g
 end
 part.offset=p-g.origin;part.district=g
 g.parts[#g.parts+1]=part;g.version=g.version+1;g.dirty=true
end

local function discard(g)
 if g.node then g.node:Remove()end
 for _,p in ipairs(g.parts)do showIndividual(p)end
 g.node=nil;g.draw=nil;g.geometry=nil;g.index=nil;g.blocks=nil;g.builtVersion=nil
end

local function flush(g)
 if not g.dirty then return end
 g.dirty=false
 if not g.draw then return end
 local count=0
 for _,entry in ipairs(g.blocks)do
  if entry.part.district==g and entry.part.active then count=count+1 end
 end
 local data=VectorBuffer()
 for _,entry in ipairs(g.blocks)do
  local part=entry.part
  if count>=2 and part.district==g and part.active then
   data:Write(entry.indices)
   showBatched(part)
  else showIndividual(part)end
 end
 local length=data.size//4
 if length>0 then
  assert(g.index:SetDataRange(data,0,length,true))
  assert(g.geometry:SetDrawRange(TRIANGLE_LIST,0,length,0,g.vertexCount))
 end
 g.draw.enabled=length>0
end

local function start(g)
 return {group=g,version=g.version,vertices=VectorBuffer(),blocks={},vertexCount=0,indexCount=0,
  min=Vector3(1e7,1e7,1e7),max=Vector3(-1e7,-1e7,-1e7),member=1}
end
local function nextStream(job,part)
 local source=part.source:GetGeometry(0,0)
 local vb,ib=source:GetVertexBuffer(0),source:GetIndexBuffer()
 local vertices,indices=vb:GetData(),ib:GetData()
 -- The project's exported UMD2s have a position-first, 60-byte shadowed
 -- vertex stream. Individual meshes remain available on other layouts.
 if vb.vertexSize~=60 or not vertices or vertices.size~=vb.vertexCount*vb.vertexSize
  or not indices or indices.size~=ib.indexCount*ib.indexSize then return false end
 job.elements=job.elements or vb:GetElements()
 local box=part.source.boundingBox
 local lo,hi=box.min+part.offset,box.max+part.offset
 job.min=Vector3(math.min(job.min.x,lo.x),math.min(job.min.y,lo.y),math.min(job.min.z,lo.z))
 job.max=Vector3(math.max(job.max.x,hi.x),math.max(job.max.y,hi.y),math.max(job.max.z,hi.z))
 indices:Seek(source.indexStart*ib.indexSize)
 local block={part=part,indices=VectorBuffer()}
 job.blocks[#job.blocks+1]=block
 local cursor=job.vertices.size
 job.vertices:Seek(cursor);job.vertices:Write(vertices)
 job.stream={indices=indices,block=block,cursor=cursor,dx=part.offset.x,dy=part.offset.y,dz=part.offset.z,
  verticesLeft=vb.vertexCount,indicesLeft=source.indexCount,indexSize=ib.indexSize,base=job.vertexCount}
 job.vertexCount=job.vertexCount+vb.vertexCount
 job.indexCount=job.indexCount+source.indexCount
 return true
end

-- Yield during vertex translation and index rebasing. No building disappears
-- while the replacement's buffers are being prepared.
local function advance(job)
 local g=job.group
 local clock=GetTime()
 local deadline=clock:GetElapsedTime()+.002
 local budget=maxVerticesPerFrame
 while budget>0 and clock:GetElapsedTime()<deadline do
  if not job.stream then
   local part=g.parts[job.member]
   if not part then return true end
   if not nextStream(job,part)then g.failedVersion=g.version;return false end
  end
  local stream=job.stream
  if stream.verticesLeft>0 then
   local n=math.min(stream.verticesLeft,budget,128)
   -- Copy all packed attributes once per house and patch just XYZ in place.
   -- This avoids creating/discarding Vector3 and VectorBuffer userdata for
   -- every source vertex during a long tour of a large town.
   local out,cursor=job.vertices,stream.cursor
   for _=1,n do
    out:Seek(cursor)
    local x,y,z=out:ReadFloat(),out:ReadFloat(),out:ReadFloat()
    out:Seek(cursor);out:WriteFloat(x+stream.dx);out:WriteFloat(y+stream.dy);out:WriteFloat(z+stream.dz)
    cursor=cursor+60
   end
   stream.cursor=cursor;stream.verticesLeft=stream.verticesLeft-n;budget=budget-n
  elseif stream.indicesLeft>0 then
   local n=math.min(stream.indicesLeft,budget*4,512)
   local read=stream.indexSize==2 and stream.indices.ReadUShort or stream.indices.ReadUInt
   for _=1,n do stream.block.indices:WriteUInt(stream.base+read(stream.indices))end
   stream.indicesLeft=stream.indicesLeft-n;budget=budget-math.ceil(n/4)
  else
   job.member=job.member+1;job.stream=nil
  end
 end
 return nil
end
local function publish(scene,job)
 local g=job.group
 local vb,ib=VertexBuffer(),IndexBuffer()
 vb.shadowed=true -- Preserve generated world-space positions through a GPU device reset.
 assert(vb:SetSize(job.vertexCount,job.elements));assert(vb:SetData(job.vertices))
 ib.shadowed=true
 assert(ib:SetSize(job.indexCount,true,true))
 local geometry=Geometry()
 assert(geometry:SetVertexBuffer(0,vb));geometry:SetIndexBuffer(ib)
 assert(geometry:SetDrawRange(TRIANGLE_LIST,0,0,0,0))
 local model=Model();model:SetNumGeometries(1);assert(model:SetGeometry(0,0,geometry))
 model:SetBoundingBox(BoundingBox(job.min,job.max));assert(model:SetGeometryCenter(0,(job.min+job.max)*.5))
 if not g.node then
  g.node=scene:CreateChild('BuildingDistrict-'..g.key,LOCAL);g.node.position=g.origin
  g.draw=g.node:CreateComponent('StaticModel');g.draw.viewMask=renderOnly;g.draw.castShadows=g.parts[1].shadows
 end
 g.draw.model=model;g.draw.material=g.parts[1].materials[1]
 g.index=ib;g.geometry=geometry;g.blocks=job.blocks;g.vertexCount=job.vertexCount
 g.builtVersion=job.version;g.dirty=true;flush(g)
end

function M.Update(s,moving)
 if not s.native then return false end
 local manager=s.exteriorDistricts
 if not manager or manager.views~=s.buildings then
  manager={views=s.buildings,groups={}};s.exteriorDistricts=manager
 end
 local daylight=not s.cutaway and (s.daylight or 1)>=.99 and not s.sun.castShadows
 for _,view in pairs(s.buildings)do
  local part=view.batchPart
  if part then
   local active=daylight and view.renderVisible~=false and view.renderDistant==true and view.batchFar==true
    and not(view.exterior and view.exterior.split)
   if active and not part.district then join(manager,view)end
   if part.district and part.active~=active then part.active=active;part.district.dirty=true end
  end
 end
 local candidate,best
 local now=s.inputClock or 0
 for key,g in pairs(manager.groups)do
  flush(g)
  local count=0
  for _,part in ipairs(g.parts)do if part.active then count=count+1 end end
  g.wantsBuild=count>=2 and g.builtVersion~=g.version and g.failedVersion~=g.version
  if #g.parts==0 then
   discard(g);manager.groups[key]=nil
  elseif count==0 and g.node and now-(g.lastVisible or now)>10 then
   discard(g)
  elseif count>0 then
   g.lastVisible=now
   if g.wantsBuild then
    local distance=(g.origin.x+districtSize*.5-s.focusX)^2+(g.origin.z+districtSize*.5-s.focusZ)^2
    if not best or distance<best then candidate=g;best=distance end
   end
  end
 end
 local job=manager.job
 if job and (job.group.version~=job.version or not job.group.wantsBuild or not daylight)then manager.job=nil;job=nil end
 if not candidate then return false end
 if moving or s.cameraMoving then return true end
 if not job then job=start(candidate);manager.job=job end
 local done=advance(job)
 if done~=nil then
  if done then publish(s.scene,job)end
  manager.job=nil
 end
 return true
end
return M
