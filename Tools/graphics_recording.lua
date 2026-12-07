-- SPDX-License-Identifier: AGPL-3.0-only
-- Record the original procedural terrain into a binary vertex stream for Unity.
-- This is a command recorder, not an implementation of the old GPU or SDK.
local G={}
local f32=function(v)return(string.unpack('<f',string.pack('<f',v or 0)))end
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
Quaternion=function(x,y,z)
 if x==nil then return{x=0,y=0,z=0,w=1}end
 assert(x==0 and z==0,'Only original environment yaw is supported by this recorder')
 return{x=0,y=f32(math.sin(math.rad(y)*.5)),z=0,w=f32(math.cos(math.rad(y)*.5))}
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
function Geometry:DefineColor(c)local v=self.vertex;v[7],v[8],v[9],v[10]=c.r or c[1],c.g or c[2],c.b or c[3],c.a or c[4]or 1 end
function Geometry:DefineTexCoord(uv)local v=self.vertex;v[11],v[12]=uv.x,uv.y end
function Geometry:DefineTangent(t)local v=self.vertex;v[13],v[14],v[15],v[16]=t.x,t.y,t.z,t.w end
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
local Node={};Node.__index=Node
function Node:SetEnabled(value)self.enabled=value end
function Node:Remove()
 self.removed=true
 for _,geometry in ipairs(self.geometry)do geometry.enabled=false;geometry.dirty=true end
 for _,child in ipairs(self.children)do child:Remove()end
end
function Node:CreateChild(name)
 nextNode=nextNode+1
 local child=setmetatable({id=nextNode,position=vector(0,0,0),scale=vector(1,1,1),rotation=Quaternion(),name=name,path=self.path==''and name or self.path..'/'..name,children={},geometry={},enabled=true},Node)
 self.children[#self.children+1]=child;return child
end
function Node:CreateComponent(kind)
 if kind=='StaticModelGroup'then return setmetatable({node=self,instances={},materials={},enabled=true},Group)end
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
function G.Instances(world)
 local view=foliage and foliage.source==world and foliage.view or setmetatable({},{__index=world})
 -- This read-only rendering projection omits geological resources; no authority data is edited.
 view.resources={};for id,r in pairs(world.resources)do if r.kind=='tree'then view.resources[id]=r end end
 if not foliage or foliage.source~=world then
  local scene=setmetatable({path='OriginalEnvironment',children={},geometry={},enabled=true},Node)
  local state=scopedEnvironment(function()return require('scheme1.Environment').Create(scene,view,true,true)end)
  foliage={source=world,view=view,scene=scene,state=state}
 else scopedEnvironment(function()require('scheme1.Environment').Update(foliage.state)end)end
 local rows={}
 for _,entry in pairs(foliage.state.groups)do
  local group=entry.drawable
  for node in pairs(group.instances)do if not node.removed and node.enabled~=false and math.max(node.scale.x,node.scale.y,node.scale.z)>0 then
   local p,q,s=node.position,node.rotation,node.scale
   rows[node.id]={kind=entry.kind,model=group.model.path,position={p.x,p.y,p.z},rotation={q.x,q.y,q.z,q.w},scale={s.x,s.y,s.z},castShadows=group.castShadows==true}
  end end
 end
 return require('platform.Codec').Encode({instances=rows},1)
end
return G
