-- One static building has its own draw ranges. Sites share the source vertex and
-- index buffers, whose triangles the exporter sorts by installation sequence.
local R={}

local function wholeInstallation(indices,stageCount)
 local install
 for _,levels in ipairs(indices)do for _,counts in ipairs(levels)do
  if #counts~=stageCount then return nil end
  local full=counts[stageCount];local first
  for stage,count in ipairs(counts)do
   if count~=0 then
    if count~=full then return nil end
    first=first or stage
   elseif first then return nil end
  end
  if first then
   if install and install~=first then return nil end
   install=first
  end
 end end
 return install
end

local function sharedGeometry(source)
 local g=Geometry()
 assert(g:SetNumVertexBuffers(source.numVertexBuffers))
 for stream=0,source.numVertexBuffers-1 do
  assert(g:SetVertexBuffer(stream,source:GetVertexBuffer(stream)))
 end
 g:SetIndexBuffer(source:GetIndexBuffer())
 g:SetLodDistance(source.lodDistance)
 return g
end

function R.Bind(root,variant,stageCount)
 local parts={}
 local drawables=root:GetComponents('StaticModel',true)
 -- A rejected/obsolete range table must never leave later prefab nodes showing
 -- the finished building. Enable only validated private models via Install.
 for _,drawable in ipairs(drawables)do drawable.enabled=false end
 for _,drawable in ipairs(drawables)do
  local name=drawable.node==root and '$' or drawable.node.name
  local indices=assert(variant.ranges[name],'missing construction index ranges for '..name)
  local source=assert(drawable.model)
  assert(#indices==source.numGeometries,name)
  local model=Model()
  model:SetBoundingBox(source.boundingBox)
  model:SetNumGeometries(source.numGeometries)
  local temporary=variant.temporaryNodes and variant.temporaryNodes[name] or false
  local wholeStage=not temporary and wholeInstallation(indices,stageCount)or nil
  local part={drawable=drawable,source=source,model=model,ranges={},temporary=temporary,stageCount=stageCount}
  local materials={}
  for i=0,source.numGeometries-1 do
   materials[i]=drawable:GetMaterial(i)
   local levels=source:GetNumGeometryLodLevels(i)
   assert(#indices[i+1]==levels,name)
   assert(model:SetNumGeometryLodLevels(i,levels))
   assert(model:SetGeometryCenter(i,source:GetGeometryCenter(i)))
   for lod=0,levels-1 do
    local original=assert(source:GetGeometry(i,lod))
    local counts=indices[i+1][lod+1]
    assert(#counts==stageCount,name)
    if wholeStage and counts[stageCount]~=original.indexCount then
     -- An approved, wholly late-installed furnishing model can be refined
     -- without retaining obsolete per-material triangle counts. This never
     -- remaps genuinely staged structural triangles or temporary shells.
     counts={}
     for stage=1,stageCount do counts[stage]=stage>=wholeStage and original.indexCount or 0 end
     part.rebasedWholeModel=true;part.wholeInstallationStage=wholeStage
    end
    assert(counts[stageCount]==(temporary and 0 or original.indexCount),name)
    local g=sharedGeometry(original)
    assert(g:SetDrawRange(original.primitiveType,original.indexStart,0,original.vertexStart,0))
    assert(model:SetGeometry(i,lod,g))
    part.ranges[#part.ranges+1]={shape=g,source=original,counts=counts,count=0}
   end
  end
  drawable.model=model
  for i=0,source.numGeometries-1 do if materials[i] then drawable:SetMaterial(i,materials[i])end end
  part.materials=materials
  drawable.enabled=false
  parts[#parts+1]=part
 end
 return parts
end

function R.Install(parts,level)
 for _,part in ipairs(parts)do
  assert(level>=0 and level<=part.stageCount and level==math.floor(level),'invalid construction stage')
  -- A selection/quality refresh may reassign the cached complete source.
  -- This drawable is owned by the construction view until real completion.
  if part.drawable.model~=part.model then
   part.drawable.model=part.model
   for i=0,part.source.numGeometries-1 do
    if part.materials[i]then part.drawable:SetMaterial(i,part.materials[i])end
   end
  end
  local visible=false
  for _,range in ipairs(part.ranges)do
   local count=level>0 and range.counts[level] or 0
   if count~=range.count then
    local src=range.source
    -- The transparent pass can draw the vertices of an empty indexed material.
    local vertices=count>0 and src.vertexCount or 0
    assert(range.shape:SetDrawRange(src.primitiveType,src.indexStart,count,src.vertexStart,vertices))
    range.count=count
   end
   if count>0 then visible=true end
  end
  if part.drawable.enabled~=visible then part.drawable.enabled=visible end
 end
end
return R
