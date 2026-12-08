-- SPDX-License-Identifier: AGPL-3.0-only
local nativeFloat32=rawget(_G,'__mk_float32');if type(nativeFloat32)~='function'then nativeFloat32=nil end
local colorFloat32=nativeFloat32 or function(n)return(string.unpack('<f',string.pack('<f',n)))end
-- Shared read-only node/resource SDK for original production/dining/fixture calls.
-- All production phase/tool/model decisions execute the frozen original modules.
local M={};local data;local models,materials={},{};local serial=0;local registry=setmetatable({},{__mode="v"})
local function v(a)return Vector3(a[1],a[2],a[3])end
local function q(a)return Quaternion(a[4],a[1],a[2],a[3])end
local function xyz(a)return{a.x,a.y,a.z}end
local function xyzw(a)return{a.x,a.y,a.z,a.w}end
local Mat={};Mat.__index=Mat
function Mat:Clone(name)local n=setmetatable({path=self.path,name=name or self.name,parameters={}},Mat);for k,x in pairs(self.parameters)do n.parameters[k]=x end;n.technique=self.technique;n.vertexColor=self.vertexColor;n.cullMode=self.cullMode;return n end
function Mat:SetShaderParameter(k,value)self.parameters[k]=type(value)=='table'and(value.x and{value.x,value.y,value.z,value.w}or value.r and{value.r,value.g,value.b,value.a}or value)or value end
function Mat:SetTechnique(_,t)self.technique=t.path end
function Mat:SetVertexShaderDefines(s)self.vertexColor=s:find('VERTEXCOLOR',1,true)~=nil end
Mat.SetPixelShaderDefines=Mat.SetVertexShaderDefines
function M.Reference(kind,path)
 assert(data,'Configure production object resource data first')
 if kind=='Model'then
  if not models[path]then local metadata=assert(data.models[path],'Missing original model metadata '..tostring(path));models[path]={name=path,path=path,numGeometries=metadata.numGeometries}end
  return models[path]
 elseif kind=='Material'then
  assert(data.materials[path],'Missing original material '..tostring(path))
  if not materials[path]then materials[path]=setmetatable({name=path,path=path,parameters={}},Mat)end;return materials[path]
 elseif kind=='Animation'then
  local metadata=assert((data.animations or{})[path],'Missing original animation metadata '..tostring(path))
  return{name=path,path=path,length=metadata.duration,duration=metadata.duration}
 elseif kind=='Technique'then return{path=path}
 elseif kind=='XMLFile'then local source=assert(data.prefabs[path],'Missing original prefab XML '..path);return{GetRoot=function()return source end}end
 error('Unsupported SDK resource '..kind..':'..path)
end
local Draw={};Draw.__index=function(self,key)if key=='numGeometries'then return self.model and self.model.numGeometries or 0 end;return Draw[key]end
function Draw:GetMaterial(index)if index==0 and self.material then return self.material end;return self.materials[index+1]end
function Draw:SetMaterial(index,material)self.materials[index+1]=material;if index==0 then self.material=material end;return true end
local Node={}
Node.__index=function(n,key)
 if key=='worldRotation'then return type(n.parent)=='table'and n.parent.worldRotation*n.rotation or n.rotation end
 if key=='worldScale'then local p=type(n.parent)=='table'and n.parent.worldScale;if not p then return n.scale end;return Vector3(p.x*n.scale.x,p.y*n.scale.y,p.z*n.scale.z)end
 if key=='worldPosition'then return type(n.parent)=='table'and n.parent:LocalToWorld(n.position)or n.position end
 return Node[key]
end
Node.__newindex=function(n,key,value)
 if key=='worldRotation'then n.rotation=type(n.parent)=='table'and n.parent.worldRotation:Inverse()*value or value
 elseif key=='worldPosition'then n.position=type(n.parent)=='table'and n.parent:WorldToLocal(value)or value
 elseif key=='worldScale'then local p=type(n.parent)=='table'and n.parent.worldScale;n.scale=p and Vector3(value.x/p.x,value.y/p.y,value.z/p.z)or value
 else rawset(n,key,value)end
end
local function decorate(n,parent)
 if getmetatable(n)==Node then if parent then n:SetParent(parent)end;return n end
 serial=serial+1;n.key=n.key or('sdk:'..serial);n.name=n.name or n.prop or n.key
 n.position=n.position or Vector3();n.rotation=n.rotation or Quaternion();n.scale=n.scale or Vector3(1,1,1)
 if n.enabled==nil then n.enabled=true end;n.children=n.children or{};n.components=n.components or{};setmetatable(n,Node)
 if parent then n:SetParent(parent)end;registry[n.key]=n;return n
end
function M.FindNode(key)
 local found=registry[key];if found and found.key==key and not found.removed then return found end
 for _,node in pairs(registry)do if node.key==key and not node.removed then registry[key]=node;return node end end
end
function M.CreateNode(name,parent)return decorate({name=name},parent)end
function Node:CreateChild(name)return M.CreateNode(name,self)end
function Node:SetParent(parent)
 if type(self.parent)=='table'and self.parent.children then for i,c in ipairs(self.parent.children)do if c==self then table.remove(self.parent.children,i);break end end end
 self.parent=parent;if parent then self.removed=nil end;if type(parent)=='table'then parent.children[#parent.children+1]=self end
end
function Node:Remove()self:SetParent(nil);self.enabled=false;self.removed=true end
function Node:GetChildren()return self.children end
function Node:GetChild(name,recursive)for _,c in ipairs(self.children)do if c.name==name then return c end;if recursive then local found=c:GetChild(name,true);if found then return found end end end end
function Node:GetComponent(kind)for _,c in ipairs(self.components)do if c.kind==kind then return c end end end
function Node:GetComponents(kind,recursive)local all={};for _,c in ipairs(self.components)do if c.kind==kind then all[#all+1]=c end end;if recursive then for _,n in ipairs(self.children)do for _,c in ipairs(n:GetComponents(kind,true))do all[#all+1]=c end end end;return all end
local Geometry={};Geometry.__index=Geometry
function Geometry:BeginGeometry(index,primitive)assert(primitive==0);self.active={vertices={}};self.groups[index+1]=self.active end
function Geometry:DefineVertex(p)local a={p.x,p.y,p.z,0,1,0,1,1,1,1,0,0,1,0,0,-1};self.active.vertices[#self.active.vertices+1]=a;self.vertex=a end
function Geometry:DefineNormal(p)self.vertex[4],self.vertex[5],self.vertex[6]=p.x,p.y,p.z end
function Geometry:DefineTexCoord(p)self.vertex[11],self.vertex[12]=p.x,p.y end
local function vertexColor(channel)
 -- Original CustomGeometry::DefineColor -> Color::ToUInt -> UBYTE4_NORM.
 -- Both the incoming channel and the product use native float32 precision.
 local value=colorFloat32(channel);value=colorFloat32(value*255)
 local byte=math.max(0,math.min(255,math.floor(value)))
 return(colorFloat32(byte/255))
end
function Geometry:DefineColor(p)self.vertex[7],self.vertex[8],self.vertex[9],self.vertex[10]=vertexColor(p.r),vertexColor(p.g),vertexColor(p.b),vertexColor(p.a)end
function Geometry:DefineTangent(p)self.vertex[13],self.vertex[14],self.vertex[15],self.vertex[16]=p.x,p.y,p.z,p.w end
function Geometry:Clear()self.groups={}end
function Geometry:SetNumGeometries()end
function Geometry:SetMaterial(index,m)self.groups[index+1].material=m end
function Geometry:GenerateTangents()
 for _,group in ipairs(self.groups)do for i=1,#group.vertices,3 do local a,b,c=group.vertices[i],group.vertices[i+1],group.vertices[i+2]
  local p,t=Vector3(b[1]-a[1],b[2]-a[2],b[3]-a[3]),Vector3(c[1]-a[1],c[2]-a[2],c[3]-a[3]);local u,v,x,y=b[11]-a[11],b[12]-a[12],c[11]-a[11],c[12]-a[12];local d=u*y-x*v
  if math.abs(d)>1e-12 then local tangent,bitangent=(p*y-t*v)/d,(t*u-p*x)/d
   for j=i,i+2 do local row=group.vertices[j];local n=Vector3(row[4],row[5],row[6]);local dot=n.x*tangent.x+n.y*tangent.y+n.z*tangent.z;local h=(tangent-n*dot):Normalized()
    local cx,cy,cz=n.y*h.z-n.z*h.y,n.z*h.x-n.x*h.z,n.x*h.y-n.y*h.x
    row[13],row[14],row[15],row[16]=h.x,h.y,h.z,cx*bitangent.x+cy*bitangent.y+cz*bitangent.z<0 and -1 or 1
   end
  end
 end end
end
function Geometry:Commit()self.version=(self.version or 0)+1 end
function Draw:AddInstanceNode(node)node.instanceDraws=node.instanceDraws or{};node.instanceDraws[self]=true end
function Draw:RemoveInstanceNode(node)if node.instanceDraws then node.instanceDraws[self]=nil end end
function Node:CreateComponent(kind)
 local part
 if kind=='CustomGeometry'then part=setmetatable({kind=kind,node=self,groups={},enabled=true},Geometry)
 elseif kind=='StaticModel'or kind=='StaticModelGroup'or kind=='AnimatedModel'then part=setmetatable({kind=kind,materials={},castShadows=false,node=self},Draw)
 else part={kind=kind,node=self,enabled=true}end
 self.components[#self.components+1]=part;return part
end
function Node:RemoveAllChildren()local children=self.children;self.children={};for _,n in ipairs(children)do n.parent=nil;n.enabled=false;n.removed=true end end
function Node:SetEnabled(value)self.enabled=not not value end
function Node:SetDeepEnabled(value)
 local saved=self.deepSaved or{};self.deepSaved=saved
 local function visit(n)if saved[n]==nil then saved[n]=n.enabled end;n.enabled=not not value;for _,c in ipairs(n.children)do visit(c)end end;visit(self)
end
function Node:ResetDeepEnabled()for n,value in pairs(self.deepSaved or{})do n.enabled=value end;self.deepSaved=nil end
function Node:LocalToWorld(point)local p=self.worldScale;return self.worldPosition+self.worldRotation*Vector3(point.x*p.x,point.y*p.y,point.z*p.z)end
function Node:WorldToLocal(point)local p=self.worldScale;local localPoint=self.worldRotation:Inverse()*(point-self.worldPosition);return Vector3(localPoint.x/p.x,localPoint.y/p.y,localPoint.z/p.z)end
local function numbers(text)local a={};for x in text:gmatch('[^ ]+')do a[#a+1]=assert(tonumber(x))end;return a end
local function xmlNode(source,parent)
 local n=M.CreateNode('',parent)
 for _,item in ipairs(source.children)do
  if item.tag=='attribute'then local key,value=item.attributes.name,item.attributes.value
   if key=='Name'then n.name=value elseif key=='Position'then n.position=v(numbers(value))elseif key=='Scale'then n.scale=v(numbers(value))elseif key=='Rotation'then local a=numbers(value);n.rotation=Quaternion(table.unpack(a))elseif key=='Is Enabled'then n.enabled=value=='true'end
  elseif item.tag=='node'then xmlNode(item,n)
  elseif item.tag=='component'then
   local part=n:CreateComponent(item.attributes.type)
   for _,a in ipairs(item.children)do if a.tag=='attribute'then local key,value=a.attributes.name,a.attributes.value
    if key=='Model'then part.model=M.Reference('Model',assert(value:match('^[^;]+;(.+)$')))
    elseif key=='Material'then for path in value:gmatch('[^;]+')do if path~='Material'then part:SetMaterial(#part.materials,M.Reference('Material',path))end end
    elseif key=='Cast Shadows'then part.castShadows=value=='true'elseif key=='Is Enabled'then part.enabled=value=='true'elseif key=='Color'then local a=numbers(value);part.color={r=a[1],g=a[2],b=a[3]}elseif key=='Range'then part.range=assert(tonumber(value))elseif key=='Brightness'then part.brightness=assert(tonumber(value))elseif key=='Light Type'then part.lightType=({Point=2,Spot=1,Directional=0})[value]end
   end end
  end
 end
 return n
end
function Node:InstantiateXML(source)return xmlNode(source,self)end
function Node:LoadXML(file)for _,n in ipairs(file.recordedXml.children)do if n.tag=='node'then xmlNode(n,self)end end;return true end
function Node:Clone()
 local n=M.CreateNode(self.name);n.position=self.position;n.rotation=self.rotation;n.scale=self.scale;n.enabled=self.enabled
 for _,part in ipairs(self.components)do local c=n:CreateComponent(part.kind);c.model=part.model;c.castShadows=part.castShadows;c.color=part.color;c.range=part.range;c.brightness=part.brightness;c.lightType=part.lightType;c.enabled=part.enabled;for i=0,(part.model and part.model.numGeometries or 0)-1 do c:SetMaterial(i,part:GetMaterial(i))end end
 for _,child in ipairs(self.children)do child:Clone():SetParent(n)end;return n
end
function M.WithSDK(fn)
 local oldResource,oldFile=cache.GetResource,cache.GetFile;local oldExisting,oldAsync,oldRelease=cache.GetExistingResource,cache.GetResourceAsync,cache.ReleaseResource;local oldMaterial,oldScene=Material,Scene
 local oldVariant,oldColor,oldLocal=Variant,Color,LOCAL;local oldVector2,oldVector4,oldTriangle,oldPoint,oldCull=Vector2,Vector4,TRIANGLE_LIST,LIGHT_POINT,CULL_NONE
 cache.GetResource=function(_,kind,path)return M.Reference(kind,path)end
 cache.GetExistingResource=cache.GetResource;cache.GetResourceAsync=function(_,kind,path,callback)local value=M.Reference(kind,path);callback(value);return true end;cache.ReleaseResource=function()end
 cache.GetFile=function(self,path)if data.prefabs[path]then return{recordedXml=data.prefabs[path]}end;return oldFile(self,path)end
 Material={new=function()return setmetatable({path='',name='',parameters={}},Mat)end};Scene=function()return M.CreateNode('Scene')end
 Variant=function(x)return x end;Color=function(r,g,b,a)return{r=r,g=g,b=b,a=a or 1}end;LOCAL=0
 Vector2=function(x,y)return{x=x,y=y}end;Vector4=function(x,y,z,w)return{x=x,y=y,z=z,w=w}end;TRIANGLE_LIST=0;LIGHT_POINT=2;CULL_NONE=0
 local result={pcall(fn)};cache.GetResource=oldResource;cache.GetFile=oldFile;cache.GetExistingResource,cache.GetResourceAsync,cache.ReleaseResource=oldExisting,oldAsync,oldRelease;Material,Scene=oldMaterial,oldScene;Variant,Color,LOCAL=oldVariant,oldColor,oldLocal;Vector2,Vector4,TRIANGLE_LIST,LIGHT_POINT,CULL_NONE=oldVector2,oldVector4,oldTriangle,oldPoint,oldCull
 if not result[1]then error(result[2],0)end;return table.unpack(result,2)
end
local function baseline(node)
 if not node.sdkOriginalModels then
  node.sdkOriginalModels={}
  for i,part in ipairs(node.components or{})do if part.model then local mats={};for j=0,part.model.numGeometries-1 do local m=part:GetMaterial(j);mats[#mats+1]=m and m.path end;node.sdkOriginalModels[i]={model=part.model.name,materials=mats}end end
 end
 for _,child in ipairs(node.children or{})do baseline(child)end
end
function M.HasOverride(node)
 if not node.sdkOriginalModels then return true end
 for i,part in ipairs(node.components or{})do if part.model then
  local old=node.sdkOriginalModels[i];if not old or old.model~=part.model.name then return true end
  for j=0,part.model.numGeometries-1 do local material=part:GetMaterial(j);if not material or old.materials[j+1]~=material.path or next(material.parameters or{})~=nil then return true end end
 end end
 for _,child in ipairs(node.children or{})do if M.HasOverride(child)then return true end end
 return false
end
function M.CreateProp(prop,parent)return M.WithSDK(function()local scene=M.CreateNode('PropSource');local n=assert(require('scheme1.Assets').Prop(scene,prop,parent or scene),'Missing original prop '..prop);n.prop=prop;baseline(n);return n end)end
function M.Adopt(record,prop,parent)
 local n=decorate(record,parent);n.node=n;n.prop=prop or n.prop
 if n.prop and #n.components==0 and #n.children==0 then
  local imported=M.CreateProp(n.prop)
  n.components=imported.components;for _,p in ipairs(n.components)do p.node=n end
  n.children=imported.children;for _,child in ipairs(n.children)do child.parent=n end
 end
 baseline(n);return n
end
local function materialRow(material)return{path=material.path,parameters=material.parameters,technique=material.technique,vertexColor=material.vertexColor,cullMode=material.cullMode}end
local pendingGeometry,publishedGeometry={},{}
local function text(value)return string.pack('<I4',#value)..value end
local function exportGeometry(g,index)
 local key='/OriginalSDK/'..g.node.key..'/Geometry'..index
 local descriptors={};for _,group in ipairs(g.groups)do descriptors[#descriptors+1]=cjson.encode(materialRow(assert(group.material or g.material)))end
 local signature=tostring(g.version)..table.concat(descriptors)..tostring(g.enabled)..tostring(g.castShadows)
 if publishedGeometry[key]~=signature then
  local groups={}
  if g.enabled~=false then for i,group in ipairs(g.groups)do if #group.vertices>0 then
   local vertices={};for j,row in ipairs(group.vertices)do vertices[j]=string.pack('<'..string.rep('f',16),table.unpack(row))end
   groups[#groups+1]=text(descriptors[i])..string.pack('<I4',#vertices)..table.concat(vertices)
  end end end
  pendingGeometry[key]=text(key)..string.pack('<I4I4',(g.enabled~=false and 1 or 0)+(g.castShadows and 2 or 0),#groups)..table.concat(groups);publishedGeometry[key]=signature
 end
 return key
end
function M.Geometry()local chunks={};for _,body in pairs(pendingGeometry)do chunks[#chunks+1]=body end;table.sort(chunks);pendingGeometry={};return'MKG2'..string.pack('<I4',#chunks)..table.concat(chunks)end
function M.ResetGeometry()pendingGeometry={};publishedGeometry={}end
function M.Export(n)
 local rows,lights,geometry={},{},{}
 local function drawable(part)
  if not part.model or part.enabled==false then return end
  local mats={};for i=0,part.model.numGeometries-1 do mats[#mats+1]=materialRow(assert(part:GetMaterial(i),'Original model material missing '..part.model.name))end
  rows[#rows+1]={model=part.model.name,materials=mats,castShadows=part.castShadows==true}
 end
 for index,part in ipairs(n.components or{})do
  if part.kind=='StaticModel'or part.kind=='AnimatedModel'then drawable(part)
  elseif part.kind=='CustomGeometry'then geometry[#geometry+1]=exportGeometry(part,index)
  elseif part.kind=='Light'then local color=part.color or{r=1,g=1,b=1};lights[#lights+1]={type=part.lightType or 2,color={color.r or color[1],color.g or color[2],color.b or color[3]},range=part.range or 10,brightness=part.brightness or 1,castShadows=part.castShadows==true,enabled=part.enabled~=false}end
 end
 for group in pairs(n.instanceDraws or{})do drawable(group)end
 return{key=n.key,parentKey=type(n.parent)=='table'and n.parent.key or nil,prop=n.prop,name=n.name,enabled=n.enabled~=false and not n.removed,position=xyz(n.position),rotationXYZW=xyzw(n.rotation),scale=xyz(n.scale),models=rows,lights=lights,geometryKeys=geometry}
end
function M.ExportGraph(roots)local rows={};local function visit(n)if rows[n.key]then return end;rows[n.key]=M.Export(n);for _,child in ipairs(n.children or{})do visit(child)end end;for _,n in pairs(roots)do visit(n)end;return rows end
function M.AddResources(value)
 assert(data,'Configure shared SDK before adding selected resources')
 for _,kind in ipairs({'models','materials','prefabs','animations'})do data[kind]=data[kind]or{};for path,row in pairs(value[kind]or{})do
  local old=data[kind][path];if old and kind=='models'then assert(old.numGeometries==row.numGeometries,'Conflicting original geometry metadata '..path)end
  if not old then data[kind][path]=row end
 end end
end
function M.Configure(value)data=value;models={};materials={}end
M.SDKNode=Node
local function original(fn,wanted)
 for i=1,100 do local name,value=debug.getupvalue(fn,i);if name==wanted then return value end;if not name then break end end
 error('Frozen production object call chain changed: '..wanted)
end
local function allNodes(root,fn)fn(root);for _,n in ipairs(root.children or{})do allNodes(n,fn)end end
local function flowFor(world,b)
 local flow=require('reborn.Workflow43').Resolve(world,b)
 -- Same projection adjustment as original Buildings.Update and current P.Prepare.
 if world.nativeFlow and b.presentationWorkerId then
  local u=world.units[b.presentationWorkerId];flow.person=u;flow.present=u and u.alive and u.inBuildingId==b.id and not u.inDoorway
  flow.active=flow.present and flow.actor and flow.actor.mode=='work'and b.enabled~=false
  flow.rest=flow.present and flow.actor and flow.actor.mode=='rest'
 end
 return flow
end
function M.Prepare(state)
 return M.WithSDK(function()
  local Phase=original(require('scheme1.Buildings').Update,'updatePhasePieces')
  local Objects=require('scheme1.ProductionObjectMotion');local Motion=require('scheme1.ProductionMotion');local Resources=require('scheme1.ViewResources')
  for id,view in pairs(state.buildings)do
   local bank=Motion.Bank(view.building.type)
   -- The source MachineGrip reads the real container's world TRS. Quality
   -- selection may have created a position-only view placeholder before this.
   local World=require('scheme1.World');local x,z=World.Center(view.building)
   view.container=M.Adopt(view.container or{},nil);view.container.key='container:'..id;view.container.position=Vector3(x,World.BaseY(state.world,view.building),z)
   view.root=M.Adopt(view.root or{},nil,view.container);view.root.key='building:'..id
   view.detail=view.detail and M.Adopt(view.detail,nil,view.root)or M.CreateNode('ProductionDetail',view.root)
   view.detail.key='detail:'..id
   for name,item in pairs(view.motion or{})do item.node=M.Adopt(item.node,nil,view.root);item.node.name=name end
   for _,item in pairs(view.phaseNodes or{})do M.Adopt(item.node,item.prop,view.detail)end
   if view.originalPiece then M.Adopt(view.originalPiece,view.originalPiece.prop,view.detail)end
   view.detailWarmRefs=view.detailWarmRefs or{}
   local request=Resources.Request;Resources.Request=function(_,kind,path)return M.Reference(kind,path)end
   local ok,why=pcall(Objects.Warm,view,{},bank);Resources.Request=request;if not ok then error(why,0)end
   if view.building.state=='complete'and view.definition.castRecipe and view.definition.castRecipe.phaseStates then
    local flow=view.recordedProductionFlow or flowFor(state.world,view.building)
    view.phaseNodes=view.phaseNodes or{};Phase(view,view.root,state.world,flow,false)
   elseif view.productionObjectResources then Objects.PhaseVisibility(view,bank,nil,{})end
  end
 end)
end
function M.Actor(actor,pose,records,id)
 actor.objectActorId=id or actor.objectActorId
 return M.WithSDK(function()
  local previous=pose.inView;pose.inView=true -- near-detail projection; Unity applies visibility/LOD.
  actor.pose=pose;actor.visible=pose.visible~=false
  actor.objectAttachmentNodes=actor.objectAttachmentNodes or{};actor.objectAttachmentShared=actor.objectAttachmentShared or{}
  local live={};local attachments={}
  for key,row in pairs(records or{})do
   local sourceKey=row.SourceNodeKey or row.sourceNodeKey
   local shared=sourceKey and assert(M.FindNode(sourceKey),'Original shared attachment node missing '..sourceKey)
   local old=actor.objectAttachmentNodes[key]
   if old and((shared and old~=shared)or old.prop~=row.prop)then if not actor.objectAttachmentShared[key]then old:Remove()end;old=nil end
   local node=shared or old or M.CreateProp(row.prop);node.parent=node.parent or true
   if not shared then node.key='attachment:'..tostring(actor.objectActorId or pose.id or actor)..':'..key;registry[node.key]=node end
   actor.objectAttachmentNodes[key]=node;actor.objectAttachmentShared[key]=shared~=nil;live[key]=true
   attachments[#attachments+1]={key=key,prop=row.prop,socket=row.socket,node=node}
  end
  for key,node in pairs(actor.objectAttachmentNodes)do if not live[key]then if not actor.objectAttachmentShared[key]then node:Remove()end;actor.objectAttachmentNodes[key]=nil;actor.objectAttachmentShared[key]=nil end end
  actor.attachments=attachments
  -- Frozen SkinnedActors.Attach restores held toolN visibility after the
  -- room toolsHeld pass hides the parked draw. Borrow that same source node.
  if actor.visible then
   local A=require('scheme1.Assets')
   for _,item in ipairs(actor.attachments)do
    if item.key:match('^tool%d+$')then A.SetCompositeEnabled(item.node,true)end
   end
  end
  require('scheme1.ProductionMotion').UpdateTools(actor)
  require('scheme1.ProductionObjectMotion').Update(actor)
  pose.inView=previous
  local result={};for key,node in pairs(actor.objectAttachmentNodes)do if actor.objectAttachmentShared[key]or M.HasOverride(node)then result[key]={nodeKey=node.key,graph=M.ExportGraph({node})}end end
  actor.objectAttachmentExport=result
  return result
 end)
end
function M.ReleaseActor(actor)
 return M.WithSDK(function()
  require('scheme1.SkinnedActors').Release(actor)
  for key,node in pairs(actor.objectAttachmentNodes or{})do if not(actor.objectAttachmentShared or{})[key]then node:Remove()end end
  actor.objectAttachmentNodes={};actor.objectAttachmentShared={};actor.objectAttachmentExport={};actor.attachments={}
 end)
end
function M.Frame(state)
 local result={workpieces={},extras={}}
 for id,view in pairs(state.buildings)do
  local function add(node,target)
   if node and(target=='extras'or M.HasOverride(node))then result[target][node.key]={building=id,nodeKey=node.key,graph=M.ExportGraph({node})}end
  end
  for _,item in pairs(view.phaseNodes or{})do add(item.node,'workpieces')end
  if view.originalPiece then add(view.originalPiece,'workpieces')end
  for _,node in pairs(view.productionObjectNodes or{})do add(node,'extras')end
 end
 return result
end
return M
