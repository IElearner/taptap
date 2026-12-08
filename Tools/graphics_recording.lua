-- SPDX-License-Identifier: AGPL-3.0-only
local nativeFloat32=rawget(_G,'__mk_float32');if type(nativeFloat32)~='function'then nativeFloat32=nil end
local colorFloat32=nativeFloat32 or function(n)return(string.unpack('<f',string.pack('<f',n)))end
-- Record the original procedural terrain into a binary vertex stream for Unity.
-- This is a command recorder, not an implementation of the old GPU or SDK.
local G={};local binaryEncoder
function G.Binary(encoder)assert(encoder==nil or type(encoder)=='function','Invalid projection encoder');binaryEncoder=encoder end
local function encodedProjection(value,binary)
 if binary then return assert(binaryEncoder,'Configure graphics binary encoder first')(value)end
 return require('platform.Codec').Encode(value,1)
end
local f32=function(v)return(string.unpack('<f',string.pack('<f',v or 0)))end
if nativeFloat32 then f32=function(v)return nativeFloat32(v or 0)end end
local V={}
V.__index=V
local function vector(x,y,z)return setmetatable({x=f32(x),y=f32(y),z=f32(z)},V)end
function V:Normalized()
 local length=f32(f32(f32(self.x*self.x)+f32(self.y*self.y))+f32(self.z*self.z))
 if length<=0 then return vector(0,0,0)end
 local inverse=f32(1/math.sqrt(length));return vector(self.x*inverse,self.y*inverse,self.z*inverse)
end
V.__add=function(a,b)return vector(a.x+b.x,a.y+b.y,a.z+b.z)end
V.__sub=function(a,b)return vector(a.x-b.x,a.y-b.y,a.z-b.z)end
V.__mul=function(a,b)if type(a)=='number'then a,b=b,a end;assert(type(b)=='number');return vector(a.x*b,a.y*b,a.z*b)end
V.__div=function(a,b)return vector(a.x/b,a.y/b,a.z/b)end
V.__unm=function(a)return vector(-a.x,-a.y,-a.z)end
Vector3=setmetatable({},{__call=function(_,x,y,z)return vector(x,y,z)end})
Vector3.UP=vector(0,1,0)
local Q={}
Q.__mul=function(a,b)
 assert(b.w==nil,'Recorded construction only multiplies quaternion by a vector')
 local cx=f32(a.y*b.z-a.z*b.y);local cy=f32(a.z*b.x-a.x*b.z);local cz=f32(a.x*b.y-a.y*b.x)
 local dx=f32(a.y*cz-a.z*cy);local dy=f32(a.z*cx-a.x*cz);local dz=f32(a.x*cy-a.y*cx)
 return vector(b.x+2*f32(a.w*cx+dx),b.y+2*f32(a.w*cy+dy),b.z+2*f32(a.w*cz+dz))
end
Quaternion=function(x,y,z)
 if x==nil then return setmetatable({x=0,y=0,z=0,w=1},Q)end
 assert(x==0 and z==0,'Only original environment yaw is supported by this recorder')
 return setmetatable({x=0,y=f32(math.sin(math.rad(y)*.5)),z=0,w=f32(math.cos(math.rad(y)*.5))},Q)
end
Vector2=function(x,y)return{x=f32(x),y=f32(y)}end
Vector4=function(x,y,z,w)return{x=f32(x),y=f32(y),z=f32(z),w=f32(w)}end
Color=function(r,g,b,a)return{r=f32(r),g=f32(g),b=f32(b),a=f32(a==nil and 1 or a)}end
Variant=function(value)return value end
TRIANGLE_LIST=0;LOCAL=0;FILTER_ANISOTROPIC=3
local function values(v)
 if type(v)~='table'then return v end
 if v.r then return{v.r,v.g,v.b,v.a}end
 if v.x then return{v.x,v.y,v.z,v.w}end
 return v
end
local function copy(source)local result={};for key,value in pairs(source)do result[key]=value end;return result end
local Material={};Material.__index=Material
function Material:Clone(name)
 return setmetatable({path=self.path,name=name,parameters=copy(self.parameters),technique=self.technique,vertexColor=self.vertexColor},Material)
end
function Material:SetTechnique(_,technique)self.technique=technique.path end
function Material:SetShaderParameter(name,value)self.parameters[name]=values(value)end
function Material:SetVertexShaderDefines(defines)self.vertexColor=defines:find('VERTEXCOLOR',1,true)~=nil end
function Material:SetPixelShaderDefines(defines)self.vertexColor=defines:find('VERTEXCOLOR',1,true)~=nil end
local function material(path)return setmetatable({path=path,parameters={}},Material)end
_G.Material={new=function()return material('')end}
local textures={}
local originalGetResource=cache.GetResource
cache.GetResource=function(self,kind,path)
 if kind=='Model'then return{path=path}end
 if kind=='Material'then return material(path)end
 if kind=='Technique'then return{path=path}end
 if kind=='Image'then return{path=path}end
 if kind=='Texture2D'then
  if not textures[path]then
   local t={path=path,levels=1}
   function t:GetLevels()return self.levels end
   function t:SetNumLevels(levels)self.levels=levels end
   function t:SetData(image)self.image=image.path;return true end
   function t:SetFilterMode(mode)self.filter=mode end
   function t:SetAnisotropy(value)self.anisotropy=value end
   textures[path]=t
  end
  return textures[path]
 end
 if originalGetResource then return originalGetResource(self,kind,path)end
 error('Unmapped graphics record resource '..kind..':'..path)
end
cache.ReleaseResource=function()end -- recorder stores resource identities; it has no GPU allocation
local Geometry={};Geometry.__index=Geometry
function Geometry:Clear()self.groups={};self.current=nil end
function Geometry:SetNumGeometries(count)self.count=count end
function Geometry:BeginGeometry(slot,primitive)
 assert(primitive==TRIANGLE_LIST)
 self.current={vertices={},count=0};self.groups[slot+1]=self.current
end
function Geometry:DefineVertex(p)
 local g=assert(self.current);g.count=g.count+1
 self.vertex={p.x,p.y,p.z,0,1,0,1,1,1,1,0,0,1,0,0,-1};g.vertices[g.count]=self.vertex
end
function Geometry:DefineNormal(n)local v=self.vertex;v[4],v[5],v[6]=n.x,n.y,n.z end
local function vertexColor(channel)
 local value=colorFloat32(channel);value=colorFloat32(value*255)
 return(colorFloat32(math.max(0,math.min(255,math.floor(value)))/255))
end
function Geometry:DefineColor(c)local v=self.vertex;v[7],v[8],v[9],v[10]=vertexColor(c.r or c[1]),vertexColor(c.g or c[2]),vertexColor(c.b or c[3]),vertexColor(c.a or c[4]or 1)end
function Geometry:DefineTexCoord(uv)local v=self.vertex;v[11],v[12]=uv.x,uv.y end
function Geometry:DefineTangent(t)local v=self.vertex;v[13],v[14],v[15],v[16]=t.x,t.y,t.z,t.w end
function Geometry:GenerateTangents()
 for _,group in ipairs(self.groups)do
  local vs=group.vertices
  for i=1,#vs,3 do
   local a,b,c=vs[i],vs[i+1],vs[i+2]
   local ux,uy,uz=b[1]-a[1],b[2]-a[2],b[3]-a[3]
   local vx,vy,vz=c[1]-a[1],c[2]-a[2],c[3]-a[3]
   local su,sv,tu,tv=b[11]-a[11],b[12]-a[12],c[11]-a[11],c[12]-a[12]
   local det=su*tv-tu*sv;assert(math.abs(det)>1e-12,'Degenerate original construction UVs')
   local tangent=vector((ux*tv-vx*sv)/det,(uy*tv-vy*sv)/det,(uz*tv-vz*sv)/det):Normalized()
   local bitangent=vector((vx*su-ux*tu)/det,(vy*su-uy*tu)/det,(vz*su-uz*tu)/det)
   for j=i,i+2 do local p=vs[j]
    local cx,cy,cz=p[5]*tangent.z-p[6]*tangent.y,p[6]*tangent.x-p[4]*tangent.z,p[4]*tangent.y-p[5]*tangent.x
    p[13],p[14],p[15],p[16]=tangent.x,tangent.y,tangent.z,(cx*bitangent.x+cy*bitangent.y+cz*bitangent.z)<0 and -1 or 1
   end
  end
 end
end
function Geometry:Commit()
 for _,g in ipairs(self.groups)do
  local packed={};for i,v in ipairs(g.vertices)do packed[i]=string.pack('<'..string.rep('f',16),table.unpack(v))end
  g.packed=table.concat(packed);g.vertices=nil
 end
 self.vertex=nil
 self.dirty=true
end
function Geometry:SetMaterial(slot,value)self.groups[slot+1].material=value end
local Group={};Group.__index=Group
function Group:SetMaterial(slot,value)self.materials[slot+1]=value;return true end
function Group:GetMaterial(slot)return self.materials[slot+1]end
function Group:AddInstanceNode(node)self.instances[node]=true end
function Group:RemoveInstanceNode(node)self.instances[node]=nil end
local nextNode=0
local Node={}
Node.__index=function(self,key)
 if key=='worldPosition'then
  local p=rawget(self,'position')or vector(0,0,0);local parent=rawget(self,'parent')
  return parent and parent.worldPosition+p or p
 end
 return Node[key]
end
function Node:RemoveAllChildren()for _,child in ipairs(self.children)do child:Remove()end end
function Node:SetEnabled(value)self.enabled=value end
function Node:Remove()
 self.removed=true
 for _,geometry in ipairs(self.geometry)do geometry.enabled=false;geometry.dirty=true end
 for _,child in ipairs(self.children)do child:Remove()end
end
function Node:CreateChild(name)
 nextNode=nextNode+1
 local suffix=self.uniquePaths and('@'..nextNode)or''
 local child=setmetatable({parent=self,uniquePaths=self.uniquePaths,id=nextNode,position=vector(0,0,0),scale=vector(1,1,1),rotation=Quaternion(),name=name,path=(self.path==''and name or self.path..'/'..name)..suffix,children={},geometry={},enabled=true},Node)
 self.children[#self.children+1]=child;return child
end
function Node:CreateComponent(kind)
 if kind=='StaticModelGroup'then return setmetatable({node=self,instances={},materials={},enabled=true},Group)end
 if kind=='StaticModel'then local model={node=self};self.models=self.models or{};self.models[#self.models+1]=model;return model end
 assert(kind=='CustomGeometry','Unsupported recorded component '..kind)
 local geometry=setmetatable({node=self,groups={},enabled=true},Geometry);self.geometry[#self.geometry+1]=geometry;return geometry
end
local environment,foliage
function G.Terrain(world)
 if environment and environment.world==world then
  require('scheme1.HeightView').Update(environment);require('scheme1.HeightView').Fog(environment)
  local changed=require('scheme1.ParcelClip').Update(environment.clip,world)
  require('scheme1.KamStoneRoad').Update(environment.roads,world,environment.clip,changed);return G.Export()
 end
 local scene=setmetatable({path='',children={},geometry={},enabled=true},Node)
 environment={scene=scene,world=world,heightOffsets={},atmosphereStyle=true,riverMeadowV2=true}
 require('scheme1.HeightView').Create(environment)
 require('scheme1.HeightView').Fog(environment)
 environment.clip=require('scheme1.ParcelClip').New()
 environment.roads=require('scheme1.KamStoneRoad').Create(scene,require('scheme1.World').cell)
 local changed=require('scheme1.ParcelClip').Update(environment.clip,world)
 require('scheme1.KamStoneRoad').Update(environment.roads,world,environment.clip,changed)
 return G.Export()
end
-- This is the actual HeightView.Create environment used by terrain/water export.
-- The foliage-only Environment scope deliberately omits HeightView, so it must
-- never supply the fishing-line surface level.
function G.WaterY(world)
 assert(environment and (not world or environment.world==world),'Render source terrain before reading its water level')
 return assert(environment.waterY,'Original HeightView has no water level')
end
function G.Environment(world)return environment and environment.world==world and environment or nil end
function G.FoliageEnvironment(world)return foliage and foliage.source==world and foliage.state or nil end
local function text(value)return string.pack('<I4',#value)..value end
function G.Export()
 local chunks={}
 local function visit(node)
  if node.enabled==false then return end
  for _,geometry in ipairs(node.geometry)do
   local enabled=geometry.enabled~=false
   if geometry.dirty or geometry.publishedEnabled~=enabled then
    local flags=(enabled and 1 or 0)+(geometry.castShadows and 2 or 0)
    local parts={text(node.path),string.pack('<I4I4',flags,enabled and #geometry.groups or 0)}
    if enabled then
    for _,group in ipairs(geometry.groups)do
     local m=group.material or geometry.material
     assert(m,'Recorded terrain material missing')
     local descriptor=cjson.encode({path=m.path,technique=m.technique,parameters=m.parameters,vertexColor=m.vertexColor})
     parts[#parts+1]=text(descriptor)..string.pack('<I4',group.count)..group.packed
    end
    end
    chunks[#chunks+1]=table.concat(parts)
    geometry.dirty=false;geometry.publishedEnabled=enabled
   end
  end
  for _,child in ipairs(node.children)do visit(child)end
 end
 visit(assert(environment).scene)
 if foliage and foliage.source==environment.world then visit(foliage.scene)end
 return 'MKG2'..string.pack('<I4',#chunks)..table.concat(chunks)
end
-- The unchanged Environment module owns tree selection, stumps, growth, fog visibility,
-- crop stage models and parcel beds. Terrain/roads use the primary recorder above;
-- geology, bridges, roadwork, meadow blades and canopy cutaways are still separate stages.
local function scopedEnvironment(fn)
 local H=require('scheme1.HeightView');local R=require('scheme1.KamStoneRoad')
 local old={H.Create,H.Update,H.Fog,R.Create,R.Update}
 H.Create=function(e)e.relief=e.world.mapStyle=='river-valley-relief-v1'end
 H.Update=function()end;H.Fog=function()end
 R.Create=function()return{specials={}}end;R.Update=function()end
 local ok,value=pcall(fn)
 H.Create,H.Update,H.Fog,R.Create,R.Update=table.unpack(old)
 if not ok then error(value)end;return value
end
function G.Instances(world,selection,binary)
 local view=foliage and foliage.source==world and foliage.view or setmetatable({},{__index=world})
 -- This read-only rendering projection omits geological resources; no authority data is edited.
 view.resources={};for id,r in pairs(world.resources)do if r.kind=='tree'then view.resources[id]=r end end
 if not foliage or foliage.source~=world then
  local scene=setmetatable({path='OriginalEnvironment',children={},geometry={},enabled=true},Node)
  local state=scopedEnvironment(function()return require('scheme1.Environment').Create(scene,view,true,true)end)
  foliage={source=world,view=view,scene=scene,state=state}
 else scopedEnvironment(function()require('scheme1.Environment').Update(foliage.state)end)end
 if selection then require('scheme1.Environment').SetDetail(foliage.state,selection.environmentDistant==true)end
 local rows={}
 for _,entry in pairs(foliage.state.groups)do
  local group=entry.drawable
  if group.enabled~=false then
  for node in pairs(group.instances)do if not node.removed and node.enabled~=false and math.max(node.scale.x,node.scale.y,node.scale.z)>0 then
   local p,q,s=node.position,node.rotation,node.scale
   rows[node.id]={kind=entry.kind,model=group.model.path,position={p.x,p.y,p.z},rotation={q.x,q.y,q.z,q.w},scale={s.x,s.y,s.z},castShadows=group.castShadows==true}
  end end
 end end
 for kind,group in pairs(foliage.state.farGroups)do
  if group.enabled~=false then
   for node in pairs(group.instances)do if not node.removed and node.enabled~=false and math.max(node.scale.x,node.scale.y,node.scale.z)>0 then
    local p,q,s=node.position,node.rotation,node.scale
    -- Each original near/far group shares exactly the same instance nodes.
    rows[node.id]={kind='@far:'..kind,model=group.model.path,position={p.x,p.y,p.z},rotation={q.x,q.y,q.z,q.w},scale={s.x,s.y,s.z},castShadows=group.castShadows==true}
   end end
  end
 end
 return encodedProjection({instances=rows},binary)
end
-- NormalPlay's unchanged preview/stroke geometry, kept separate from terrain deltas.
local interaction
function G.InteractionScene()
 if interaction then interaction:Remove()end
 interaction=setmetatable({path='OriginalInteraction',uniquePaths=true,children={},geometry={},enabled=true},Node)
 return interaction
end
local function descriptor(m)
 return cjson.encode({path=m.path,technique=m.technique,parameters=m.parameters,vertexColor=m.vertexColor})
end
function G.InteractionGeometry(root)
 local chunks={}
 local function visit(node,px,py,pz,sx,sy,sz,removed)
  local p,q=node.position or vector(0,0,0),node.scale or vector(1,1,1)
  px,py,pz=px+p.x*sx,py+p.y*sy,pz+p.z*sz;sx,sy,sz=sx*q.x,sy*q.y,sz*q.z
  removed=removed or node.removed or node.enabled==false
  local signature=table.concat({px,py,pz,sx,sy,sz},':');local transformed=node.exportTransform~=signature;node.exportTransform=signature
  for _,geometry in ipairs(node.geometry)do
   local enabled=not removed and geometry.enabled~=false
   if transformed or geometry.dirty or geometry.publishedEnabled~=enabled then
    local parts={text(node.path),string.pack('<I4I4',(enabled and 1 or 0)+(geometry.castShadows and 2 or 0),enabled and #geometry.groups or 0)}
    if enabled then for _,group in ipairs(geometry.groups)do
     local vertices={}
     for i=1,group.count do
      local v={string.unpack('<'..string.rep('f',16),group.packed,(i-1)*64+1)};v[17]=nil
      v[1],v[2],v[3]=v[1]*sx+px,v[2]*sy+py,v[3]*sz+pz
      vertices[i]=string.pack('<'..string.rep('f',16),table.unpack(v))
     end
     parts[#parts+1]=text(descriptor(group.material or geometry.material))..string.pack('<I4',group.count)..table.concat(vertices)
    end end
    chunks[#chunks+1]=table.concat(parts);geometry.dirty=false;geometry.publishedEnabled=enabled
   end
  end
  for _,model in ipairs(node.models or{})do
   if transformed or model.publishedEnabled~=(not removed)then
    assert(model.model.path=='Models/Box.mdl','Unmapped interaction model '..model.model.path)
    local parts={text(node.path),string.pack('<I4I4',(removed and 0 or 1)+(model.castShadows and 2 or 0),removed and 0 or 1)}
    if not removed then
     local vertices={}
     -- Urho Models/Box.mdl is the original unit cube used by Assets.Box.
     local corners={}
     for j=0,7 do corners[j+1]={j%2-.5,math.floor(j/2)%2-.5,math.floor(j/4)-.5}end
     for _,face in ipairs({{1,4,2,1,3,4},{5,8,7,5,6,8},{1,6,5,1,2,6},{3,8,4,3,7,8},{1,7,3,1,5,7},{2,8,6,2,4,8}})do
      local a,b,c=corners[face[1]],corners[face[2]],corners[face[3]]
      local ux,uy,uz=b[1]-a[1],b[2]-a[2],b[3]-a[3]
      local vx,vy,vz=c[1]-a[1],c[2]-a[2],c[3]-a[3]
      local nx,ny,nz=uy*vz-uz*vy,uz*vx-ux*vz,ux*vy-uy*vx
      for _,index in ipairs(face)do
       local q=corners[index]
       vertices[#vertices+1]=string.pack('<'..string.rep('f',16),q[1]*sx+px,q[2]*sy+py,q[3]*sz+pz,nx,ny,nz,1,1,1,1,0,0,1,0,0,-1)
      end
     end
     parts[#parts+1]=text(descriptor(model.material))..string.pack('<I4',36)..table.concat(vertices)
    end
    chunks[#chunks+1]=table.concat(parts);model.publishedEnabled=not removed
   end
  end
  for _,child in ipairs(node.children)do visit(child,px,py,pz,sx,sy,sz,removed)end
 end
 root=root or interaction
 if root then
  visit(root,0,0,0,1,1,1,false)
  -- Removed drawables have now published their disabled delta. Retaining every
  -- historical preview/groundwork mesh would make future exports grow forever.
  local function prune(node)
   for i=#node.children,1,-1 do local child=node.children[i]
    if child.removed then table.remove(node.children,i)else prune(child)end
   end
  end
  prune(root)
 end
 return 'MKG2'..string.pack('<I4',#chunks)..table.concat(chunks)
end
-- Execute the adopted ConstructionView presentation. Engine prefab/range calls
-- become explicit render commands; placement, inventory, stage and dressing
-- selection continue to be evaluated by the original Lua without rule changes.
local construction
local function scopedConstruction(fn)
 local A=require('scheme1.Assets');local R=require('scheme1.ConstructionRanges')
 local saved={A.Prefab,A.Prop,R.Bind,R.Install}
 A.Prefab=function(scene,path,parent,name)
  local node=(parent or scene):CreateChild(name or path)
  node.assembly={prefab=path};return node
 end
 A.Prop=function(scene,name,parent)
  assert(A.PropDefinition(name),'Missing original construction prop '..name)
  local node=(parent or scene):CreateChild(name);node.prop=name;return node
 end
 R.Bind=function(root,variant,stageCount)
  root.assembly.variant=variant;root.assembly.stageCount=stageCount
  return{{source={name=root.assembly.prefab},assembly=root}}
 end
 R.Install=function(parts,level)
  for _,part in ipairs(parts)do
   assert(level>=0 and level<=part.assembly.assembly.stageCount and level%1==0)
   part.assembly.assembly.stage=level
  end
 end
 local ok,value=pcall(fn)
 A.Prefab,A.Prop,R.Bind,R.Install=table.unpack(saved)
 if not ok then error(value)end;return value
end
function G.ResetConstruction()
 if construction then
  local V=require('scheme1.ConstructionView')
  for _,view in pairs(construction.views)do V.Destroy(view);view.parent:Remove()end
 end
 construction=nil
end
function G.ConstructionFrame(world,time,distant,binary)
 local W=require('scheme1.World');local V=require('scheme1.ConstructionView')
 if not construction then construction={scene=setmetatable({path='OriginalConstruction',uniquePaths=true,children={},geometry={},enabled=true},Node),views={}}end
 if construction.world~=world then
  for _,view in pairs(construction.views)do V.Destroy(view);view.parent:Remove()end
  construction.world=world;construction.views={}
 end
 local live={}
 scopedConstruction(function()
  for id,b in pairs(world.buildings)do if b.state~='complete'and b.state~='destroyed'then
   live[id]=true
   local view=construction.views[id]
   if not view then
    local parent=construction.scene:CreateChild('Building-'..id);parent.buildingId=id
    local x,z=W.Center(b);parent.position=Vector3(x,W.BaseY(world,b),z)
    view=V.Create(construction.scene,world,b,parent);construction.views[id]=view
   else local x,z=W.Center(b);view.parent.position=Vector3(x,W.BaseY(world,b),z)end
   V.Update(view,world,b,time,type(distant)=='table'and distant[id]==true or distant==true)
  end end
  for id,view in pairs(construction.views)do if not live[id]then V.Destroy(view);view.parent:Remove();construction.views[id]=nil end end
 end)
 local result={assemblies={},props={},sites={}}
 local function visit(node,x,y,z,building)
  if node.removed or node.enabled==false then return end
  local p=node.position or vector(0,0,0);x,y,z=x+p.x,y+p.y,z+p.z;building=node.buildingId or building
  if node.assembly then
   result.assemblies[node.path]={buildingId=building,prefab=node.assembly.prefab,stage=node.assembly.stage,stageCount=node.assembly.stageCount,
    variant=V.AssemblyVariant(world.buildings[building]),position={x,y,z}}
  end
  if node.prop then local q,s=node.rotation,node.scale
   result.props[node.path]={buildingId=building,prop=node.prop,position={x,y,z},rotation={q.x,q.y,q.z,q.w},scale={s.x,s.y,s.z}}
  end
  for _,child in ipairs(node.children)do visit(child,x,y,z,building)end
 end
 visit(construction.scene,0,0,0)
 for id,view in pairs(construction.views)do
  local state=view.audit;local x,z=W.Center(world.buildings[id])
  result.sites[id]={kind=world.buildings[id].type,stage=state.stage,assemblyStage=state.assemblyStage,position={x,W.BaseY(world,world.buildings[id]),z},contacts=state.contacts}
 end
 return encodedProjection(result,binary)
end
function G.ConstructionGeometry()
 return G.InteractionGeometry(construction and construction.scene or setmetatable({children={},geometry={},enabled=true},Node))
end
return G
