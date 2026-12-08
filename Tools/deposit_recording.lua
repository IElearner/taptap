-- SPDX-License-Identifier: AGPL-3.0-only
local nativeFloat32=rawget(_G,'__mk_float32');if type(nativeFloat32)~='function'then nativeFloat32=nil end
-- SDK command recording only. All selection, coordinates and geometry builders
-- run from the unchanged frozen Environment/DepositView/ConstructionView modules.
local M={};local binaryEncoder
function M.Binary(encoder)assert(encoder==nil or type(encoder)=='function','Invalid projection encoder');binaryEncoder=encoder end
local function encodedProjection(value,binary)
 if binary then return assert(binaryEncoder,'Configure deposits binary encoder first')(value)end
 return require('platform.Codec').Encode(value,1)
end
local xmlData;local states=setmetatable({},{__mode='k'})
local function f(v)return(string.unpack('<f',string.pack('<f',v or 0)))end
if nativeFloat32 then f=function(v)return nativeFloat32(v or 0)end end
local V={};V.__index=function(a,k)if k=='lengthSquared'then return f(f(f(a.x*a.x)+f(a.y*a.y))+f(a.z*a.z))end;return V[k]end
local function vec(x,y,z)return setmetatable({x=f(x),y=f(y),z=f(z)},V)end
V.__add=function(a,b)return vec(a.x+b.x,a.y+b.y,a.z+b.z)end
V.__sub=function(a,b)return vec(a.x-b.x,a.y-b.y,a.z-b.z)end
V.__mul=function(a,b)if type(a)=='number'then a,b=b,a end;return vec(a.x*b,a.y*b,a.z*b)end
V.__div=function(a,b)return vec(a.x/b,a.y/b,a.z/b)end
V.__unm=function(a)return vec(-a.x,-a.y,-a.z)end
function V:CrossProduct(b)return vec(f(self.y*b.z)-f(self.z*b.y),f(self.z*b.x)-f(self.x*b.z),f(self.x*b.y)-f(self.y*b.x))end
function V:Normalized()local n=self.lengthSquared;if n<=0 then return vec()end;return self*f(1/math.sqrt(n))end
local Q={};Q.__index=Q
local function quat(x,y,z,w)return setmetatable({x=f(x),y=f(y),z=f(z),w=f(w or 1)},Q)end
Q.__mul=function(a,b)
 if getmetatable(b)==V then local q=vec(a.x,a.y,a.z);local t=q:CrossProduct(b)*2;return b+t*a.w+q:CrossProduct(t)end
 return quat(a.w*b.x+a.x*b.w+a.y*b.z-a.z*b.y,a.w*b.y-a.x*b.z+a.y*b.w+a.z*b.x,a.w*b.z+a.x*b.y-a.y*b.x+a.z*b.w,a.w*b.w-a.x*b.x-a.y*b.y-a.z*b.z)
end
local Mat={};Mat.__index=Mat
local function mat(path)return setmetatable({path=path or'',name=path or'',parameters={}},Mat)end
function Mat:Clone(name)local n=mat(self.path);n.name=name or self.name;n.technique=self.technique;n.vertexColor=self.vertexColor;for k,v in pairs(self.parameters)do n.parameters[k]=v end;return n end
function Mat:SetTechnique(_,t)self.technique=t.path end
function Mat:SetShaderParameter(k,v)if type(v)~='table'then self.parameters[k]=v;return end;self.parameters[k]=v.r and{v.r,v.g,v.b,v.a}or v.x and{v.x,v.y,v.z,v.w}or v end
function Mat:SetVertexShaderDefines(s)self.vertexColor=s:find('VERTEXCOLOR',1,true)~=nil end
Mat.SetPixelShaderDefines=Mat.SetVertexShaderDefines
local Buf={};Buf.__index=Buf
local function buffer()return setmetatable({parts={}},Buf)end
function Buf:WriteVector3(v)self.parts[#self.parts+1]=string.pack('<fff',v.x,v.y,v.z)end
function Buf:WriteVector2(v)self.parts[#self.parts+1]=string.pack('<ff',v.x,v.y)end
function Buf:WriteUInt(v)self.parts[#self.parts+1]=string.pack('<I4',v)end
function Buf:WriteUShort(v)self.parts[#self.parts+1]=string.pack('<I2',v)end
function Buf:Write(v)self.parts[#self.parts+1]=v.bytes or v end
local VB={};VB.__index=VB
local function vb()return setmetatable({},VB)end
function VB:SetShadowed()end
function VB:SetSize(count,mask)self.vertexCount=count;self.mask=mask;return true end
function VB:SetData(b)self.bytes=table.concat(b.parts);return true end
local Shape={};Shape.__index=Shape
local function shape()return setmetatable({},Shape)end
function Shape:SetVertexBuffer(_,v)self.vb=v;return true end
function Shape:SetIndexBuffer(v)self.ib=v end
function Shape:SetDrawRange(_,start,count)self.first=start;self.count=count;return true end
local ModelType={};ModelType.__index=ModelType
local function model(path)return setmetatable({path=path,shapes={}},ModelType)end
function ModelType:Clone(name)return model(name)end
function ModelType:SetVertexBuffers(v)self.vbs=v;return true end
function ModelType:SetIndexBuffers(v)self.ibs=v;return true end
function ModelType:SetNumGeometries(n)self.numGeometries=n end
function ModelType:SetGeometry(i,_,g)self.shapes[i+1]=g;return true end
function ModelType:SetBoundingBox()end
local Geom={};Geom.__index=Geom
function Geom:BeginGeometry(i,primitive)assert(primitive==0);self.active={vertices={}};self.groups[i+1]=self.active end
function Geom:DefineVertex(p)local v={p.x,p.y,p.z,0,1,0,1,1,1,1,0,0,1,0,0,-1};self.active.vertices[#self.active.vertices+1]=v;self.vertex=v end
function Geom:DefineNormal(v)self.vertex[4],self.vertex[5],self.vertex[6]=v.x,v.y,v.z end
function Geom:DefineTexCoord(v)self.vertex[11],self.vertex[12]=v.x,v.y end
function Geom:DefineColor(v)self.vertex[7],self.vertex[8],self.vertex[9],self.vertex[10]=v.r,v.g,v.b,v.a end
function Geom:DefineTangent(v)self.vertex[13],self.vertex[14],self.vertex[15],self.vertex[16]=v.x,v.y,v.z,v.w end
function Geom:GenerateTangents()
 for _,g in ipairs(self.groups)do for i=1,#g.vertices,3 do
  local a,b,c=g.vertices[i],g.vertices[i+1],g.vertices[i+2]
  local p,q=vec(b[1]-a[1],b[2]-a[2],b[3]-a[3]),vec(c[1]-a[1],c[2]-a[2],c[3]-a[3])
  local u,v,s,t=b[11]-a[11],b[12]-a[12],c[11]-a[11],c[12]-a[12];local d=u*t-s*v
  if math.abs(d)>1e-12 then
   local tan=(p*t-q*v)/d;local bit=(q*u-p*s)/d
   for j=i,i+2 do local x=g.vertices[j];local n=vec(x[4],x[5],x[6]);local dot=n.x*tan.x+n.y*tan.y+n.z*tan.z
    local z=(tan-n*dot):Normalized();local cross=n:CrossProduct(z);local sign=cross.x*bit.x+cross.y*bit.y+cross.z*bit.z<0 and -1 or 1
    x[13],x[14],x[15],x[16]=z.x,z.y,z.z,sign
   end
  end
 end end
end
function Geom:Commit()end
function Geom:SetMaterial(i,m)self.groups[i+1].material=m end
function Geom:Clear()self.groups={}end
function Geom:SetNumGeometries()end
local Draw={};Draw.__index=Draw
function Draw:SetMaterial(i,m)self.materials[i+1]=m;if i==0 then self.material=m end;return true end
function Draw:GetMaterial(i)return self.materials[i+1]or self.material end
local Node={};Node.__index=Node
local serial=0
local function node(name,parent)serial=serial+1;local n=setmetatable({name=name or'',parent=parent,id=serial,children={},drawables={},geometries={},position=vec(),rotation=quat(),scale=vec(1,1,1),enabled=true,worldTransform={}},Node);if parent then parent.children[#parent.children+1]=n end;return n end
function Node:CreateChild(name)return node(name,self)end
function Node:SetParent(parent)if self.parent then for i,n in ipairs(self.parent.children)do if n==self then table.remove(self.parent.children,i);break end end end;self.parent=parent;parent.children[#parent.children+1]=self end
function Node:SetEnabled(v)self.enabled=v end
function Node:SetDeepEnabled(v)self.enabled=v end
function Node:GetID()return self.id end
function Node:Remove()self.removed=true end
function Node:GetChildren()return self.children end
function Node:GetChild(name,deep)for _,n in ipairs(self.children)do if n.name==name then return n end;if deep then local found=n:GetChild(name,true);if found then return found end end end end
function Node:GetComponent(kind)return kind=='StaticModel'and self.drawables[1]or nil end
function Node:GetComponents(kind,deep)local all={};for _,d in ipairs(self.drawables)do all[#all+1]=d end;if deep then for _,c in ipairs(self.children)do for _,d in ipairs(c:GetComponents(kind,true))do all[#all+1]=d end end end;return all end
function Node:CreateComponent(kind)
 if kind=='CustomGeometry'then local g=setmetatable({groups={},node=self},Geom);self.geometries[#self.geometries+1]=g;return g end
 assert(kind=='StaticModel',kind);local d=setmetatable({node=self,materials={}},Draw);self.drawables[#self.drawables+1]=d;return d
end
local X={};X.__index=X
local function xml(x)return setmetatable(x,X)end
function X:GetAttribute(k)return self.attributes[k]or''end
function X:GetChild(name)for _,c in ipairs(self.children)do if c.tag==name then return xml(c)end end;error('Missing original XML child '..name)end
local function numbers(value)local a={};for v in value:gmatch('[^ ]+')do a[#a+1]=assert(tonumber(v))end;return a end
local function instantiate(data,parent)
 local n=node('',parent)
 for _,child in ipairs(data.children)do if child.tag=='attribute'then
  local k,v=child.attributes.name,child.attributes.value
  if k=='Name'then n.name=v elseif k=='Is Enabled'then n.enabled=v=='true' elseif k=='Position'then local a=numbers(v);n.position=vec(table.unpack(a))elseif k=='Scale'then local a=numbers(v);n.scale=vec(table.unpack(a))elseif k=='Rotation'then local a=numbers(v);n.rotation=quat(a[2],a[3],a[4],a[1])end
 elseif child.tag=='node'then instantiate(child,n)
 elseif child.tag=='component'then
  assert(child.attributes.type=='StaticModel','Unexpected geological prefab component '..child.attributes.type)
  local d=n:CreateComponent('StaticModel')
  for _,a in ipairs(child.children)do if a.tag=='attribute'then local k,v=a.attributes.name,a.attributes.value
   if k=='Model'then d.model=model(v:match('^[^;]+;(.+)$'))elseif k=='Material'then for path in v:gmatch('[^;]+')do if path~='Material'then d:SetMaterial(#d.materials,mat(path))end end elseif k=='Cast Shadows'then d.castShadows=v=='true'end
  end end
 end end
 return n
end
function Node:InstantiateXML(data)return instantiate(data,self)end
local function originalUpvalue(fn,name)
 for i=1,100 do local key,value=debug.getupvalue(fn,i);if not key then break end;if key==name then return value end end
 error('Frozen closure missing: '..name)
end
local globals={'Vector3','Vector2','Vector4','Quaternion','Color','Variant','Material','VectorBuffer','VertexBuffer','IndexBuffer','Geometry','Model','BoundingBox','TRIANGLE_LIST','LOCAL','MASK_POSITION','MASK_NORMAL','MASK_COLOR','MASK_TEXCOORD1'}
local function scoped(fn)
 local old={};for _,k in ipairs(globals)do old[k]=rawget(_G,k)end;local resource=cache.GetResource
 Vector3=setmetatable({UP=vec(0,1,0)},{__call=function(_,x,y,z)return vec(x,y,z)end});Vector2=function(x,y)return{x=f(x),y=f(y)}end;Vector4=function(x,y,z,w)return{x=f(x),y=f(y),z=f(z),w=f(w)}end
 Quaternion=function(x,y,z)assert((x or 0)==0 and(z or 0)==0);local a=math.rad(y or 0)*.5;return quat(0,math.sin(a),0,math.cos(a))end
 Color=function(r,g,b,a)return{r=f(r),g=f(g),b=f(b),a=f(a or 1)}end;Variant=function(v)return v end
 Material={new=function()return mat()end};VectorBuffer=buffer;VertexBuffer=vb;IndexBuffer=vb;Geometry=shape;Model=model;BoundingBox=function()return{Merge=function()end}end
 TRIANGLE_LIST=0;LOCAL=0;MASK_POSITION=1;MASK_NORMAL=2;MASK_COLOR=8;MASK_TEXCOORD1=16
 cache.GetResource=function(_,kind,path)
  if kind=='XMLFile'then local data=assert(xmlData[path],'Unstaged original XML '..path);return{GetRoot=function()return xml(data)end}end
  if kind=='Material'then return mat(path)elseif kind=='Model'then return model(path)elseif kind=='Technique'then return{path=path}end
  error('Unsupported original environment resource '..kind..':'..path)
 end
 local result={pcall(fn)};cache.GetResource=resource;for _,k in ipairs(globals)do rawset(_G,k,old[k])end
 if not result[1]then error(result[2],0)end;return table.unpack(result,2)
end
function M.Configure(data)xmlData=data end
local lastGeometry={};local cachedChunks={};local stream='MKG2'..string.pack('<I4',0)
local function descriptor(m,color)return cjson.encode{path=m.path,technique=m.technique,parameters=m.parameters,vertexColor=color or m.vertexColor}end
local function text(s)return string.pack('<I4',#s)..s end
local function geometryVertices(g)
 if g.recordedVertices then return g.recordedVertices end
 local rows={};local raw=g.vb.bytes
 for i=g.first,g.first+g.count-1 do
  local index=string.unpack('<I2',g.ib.bytes,i*2+1);local p=index*36+1
  local x,y,z,nx,ny,nz,c,u,v=string.unpack('<ffffffI4ff',raw,p)
  rows[#rows+1]={x,y,z,nx,ny,nz,(c&255)/255,((c>>8)&255)/255,((c>>16)&255)/255,((c>>24)&255)/255,u,v,1,0,0,-1}
 end
 g.recordedVertices=rows;return rows
end
-- Private render-node cache only. Local TRS remains engine float32; the exact
-- input-number comparisons also invalidate an unusual direct float64 mutation.
local worldRevision=0
local function worldTRS(n,p,q,s,parentRevision)
 local a,b,c=n.position,n.rotation,n.scale
 local signature=string.pack('<ffffffffff',a.x,a.y,a.z,b.x,b.y,b.z,b.w,c.x,c.y,c.z)
 local old=n.exportTransform
 if old and old.parentRevision==parentRevision and old.signature==signature
  and old.ax==a.x and old.ay==a.y and old.az==a.z
  and old.bx==b.x and old.by==b.y and old.bz==b.z and old.bw==b.w
  and old.cx==c.x and old.cy==c.y and old.cz==c.z then
  return old.p,old.q,old.s,old.revision
 end
 -- These are precisely the original operations and float32 boundaries. Do not
 -- normalize, approximate, derive bounds or change multiplication order.
 p=p+q*vec(n.position.x*s.x,n.position.y*s.y,n.position.z*s.z);q=q*n.rotation;s=vec(s.x*n.scale.x,s.y*n.scale.y,s.z*n.scale.z)
 worldRevision=worldRevision+1
 n.exportTransform={signature=signature,parentRevision=parentRevision,revision=worldRevision,p=p,q=q,s=s,
  ax=a.x,ay=a.y,az=a.z,bx=b.x,by=b.y,bz=b.z,bw=b.w,cx=c.x,cy=c.y,cz=c.z}
 return p,q,s,worldRevision
end
local function export(state,binary)
 local models,geometry={},{}
 local function emit(path,vertices,material,position,rotation,scale,shadow,color)
  if #vertices==0 then return end
  local desc=descriptor(assert(material),color)
  local signature=tostring(vertices)..desc..string.pack('<'..string.rep('f',10),position.x,position.y,position.z,rotation.x,rotation.y,rotation.z,rotation.w,scale.x,scale.y,scale.z)..tostring(shadow)
  local cached=cachedChunks[path]
  if cached and cached.signature==signature then geometry[path]=cached.body;return end
  local packed={} 
  for i,a in ipairs(vertices)do local p=rotation*vec(a[1]*scale.x,a[2]*scale.y,a[3]*scale.z)+position;local n=rotation*vec(a[4],a[5],a[6]);local t=rotation*vec(a[13],a[14],a[15]);packed[i]=string.pack('<'..string.rep('f',16),p.x,p.y,p.z,n.x,n.y,n.z,a[7],a[8],a[9],a[10],a[11],a[12],t.x,t.y,t.z,a[16])end
  geometry[path]=text(path)..string.pack('<I4I4',1+(shadow and 2 or 0),1)..text(desc)..string.pack('<I4',#vertices)..table.concat(packed)
  cachedChunks[path]={signature=signature,body=geometry[path]}
 end
 local function visit(n,path,p,q,s,enabled,parentRevision)
  if not enabled or n.enabled==false or n.removed then return end
  local revision;p,q,s,revision=worldTRS(n,p,q,s,parentRevision)
  path=path..'/'..n.name
  for i,d in ipairs(n.drawables)do if d.enabled~=false then
   if #d.model.shapes>0 then for j,g in ipairs(d.model.shapes)do emit(path..'/Generated'..i..'-'..j,geometryVertices(g),d.material or d.materials[j],p,q,s,d.castShadows,true)end
   else local materials={};for j,m in ipairs(d.materials)do materials[j]=descriptor(m)end;if d.material then materials[1]=descriptor(d.material)end
    models[path..'/Model'..i]={model=d.model.path,materials=materials,position={p.x,p.y,p.z},rotation={q.x,q.y,q.z,q.w},scale={s.x,s.y,s.z},castShadows=d.castShadows==true}
   end
  end end
  for i,g in ipairs(n.geometries)do if g.enabled~=false then for j,group in ipairs(g.groups)do emit(path..'/Custom'..i..'-'..j,group.vertices,group.material or g.material,p,q,s,g.castShadows)end end end
  for _,c in ipairs(n.children)do visit(c,path,p,q,s,enabled,revision)end
 end
 visit(state.scene,'',vec(),quat(),vec(1,1,1),true,0)
 local chunks={};for path,body in pairs(geometry)do if lastGeometry[path]~=body then chunks[#chunks+1]=body end end
 for path in pairs(lastGeometry)do if not geometry[path]then chunks[#chunks+1]=text(path)..string.pack('<I4I4',0,0);cachedChunks[path]=nil end end
 table.sort(chunks);stream='MKG2'..string.pack('<I4',#chunks)..table.concat(chunks);lastGeometry=geometry
 return encodedProjection({models=models,audit=state.audit},binary)
end
-- The original groundwork can leave a bank cell against an occupied mining
-- terrace. Rebuild the displayed bank so the source builder supplies its own
-- wall and neighbouring slopes, independently of the excavation ledger.
local World = require('scheme1.World')
local Ground = require('sim.DepositGround')
local terraceExtent = {
 htCoalMine = {-.55, 0},
 htGoldMine = {0, .55},
}
local function depositWorld(state, world)
 local authority = rawget(world, '_navigationWorld') or world
 local ground = authority.depositGround
 if not ground then return world end

 local cells = {}
 for _, building in pairs(world.buildings) do
  local extent = terraceExtent[building.type]
  if extent and building.state == 'complete' and building.boundDepositId then
   local group = Ground.Group(world, building.boundDepositId)
   if group then
    local x, z = World.Center(building)
    local feet = World.Definition(building).anchors.work
    local tx = math.floor((x + feet[1]) / World.cell + .5)
    local first = math.floor((z + feet[3] + extent[1]) / World.cell + .5)
    local last = math.floor((z + feet[3] + extent[2]) / World.cell + .5)
    -- The crouch and the end of the pick swing can extend past the work tile.
    for tz = first, last do
     local key = tx .. ',' .. tz
     if group.ownerByCell[key] and not ground.excavated[key] then cells[#cells + 1] = key end
    end
   end
  end
 end
 table.sort(cells)
 local signature = table.concat(cells, ';')
 if not state.displayWorld then
  state.displayAuthority = setmetatable({}, {__index = authority})
  state.displayWorld = setmetatable({_navigationWorld = state.displayAuthority}, {__index = world})
 end
 if ground ~= state.groundSource or ground.revision ~= state.groundRevision or signature ~= state.terraceSignature then
  local excavated = {}
  for key, value in pairs(ground.excavated) do excavated[key] = value end
  for _, key in ipairs(cells) do excavated[key] = true end
  state.displayGroundRevision = (state.displayGroundRevision or 0) + 1
  local display = setmetatable({excavated = excavated, revision = state.displayGroundRevision}, {__index = ground})
  state.displayAuthority.depositGround = display
  state.displayWorld.depositGround = display
  state.groundSource, state.groundRevision, state.terraceSignature = ground, ground.revision, signature
 end
 return state.displayWorld
end

function M.Frame(world,options,binary)
 assert(xmlData,'Configure original parsed XML first');options=options or{}
 return scoped(function()
  local E=require('scheme1.Environment');local D=require('scheme1.DepositView')
  local show=originalUpvalue(E.Update,'showDeposit');local updateRoads=originalUpvalue(E.Update,'updateRoads')
  local roadView=originalUpvalue(updateRoads,'roadView')
  local state=states[world]
  if not state then state={world=world,scene=node('OriginalDeposits'),resources={},roads={},audit={}};states[world]=state end
  state.world=depositWorld(state,world)
  state.distant=options.distant==true;state.cutawayId=options.cutawayId
  state.audit={deposits={},roads={}}
  for id,r in pairs(world.resources)do if world.nativeFlow and r.depositGeometryVersion==1 and D.Profile(r)then
   state.resources[id]=show(state,r,state.resources[id]);if state.resources[id]then state.audit.deposits[id]=state.resources[id].audit end
  end end
  for id,v in pairs(state.resources)do if not world.resources[id]then D.Destroy(v);state.resources[id]=nil end end
  -- Obtain the *original* special-road classification without reproducing it.
  -- Draw normal paving into an unused recorder subtree; primary terrain owns it.
  local R=require('scheme1.KamStoneRoad');local Clip=require('scheme1.ParcelClip')
  if not state.classification then state.classification=R.Create(node('ClassificationOnly'),require('scheme1.World').cell);state.clip=Clip.New()end
  local changed=Clip.Update(state.clip,world);local roadState=state.classification;R.Update(roadState,world,state.clip,changed)
  for key in pairs(roadState.specials)do local r=world.roads[key];if r and(r.roadType~='bridge'or not world.explored or world.explored[key])then roadView(state,key,r);state.audit.roads[key]=state.roads[key].audit end end
  for key,v in pairs(state.roads)do if not roadState.specials[key]then v.root:Remove();state.roads[key]=nil end end
  return export(state,binary)
 end)
end
function M.Geometry()return stream end
-- A new renderer has no publication history. Call only when replacing that
-- renderer; retain the original read-only world/node graphs and authority.
function M.Reset()
 lastGeometry={};cachedChunks={};stream='MKG2'..string.pack('<I4',0)
end
return M
