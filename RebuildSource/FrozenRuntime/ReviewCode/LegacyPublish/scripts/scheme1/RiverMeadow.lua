-- Blender-authored forms are combined in a bounded ring around the camera.
-- Only one spatial chunk is rebuilt per settled frame. A drag never builds it.
local P=require('scheme1.RiverMeadowPlan')
local W=require('scheme1.World')
local Resources=require('scheme1.ViewResources')
local R={}
local dir='river-meadow-v2/'
local forms
local ring={{0,0},{-1,0},{1,0},{0,-1},{0,1},{-1,-1},{1,1},{-1,1},{1,-1}}
local function filtering(name,levels)
 local path=dir..name..'.png';local texture=cache:GetResource('Texture2D',path)
 if not texture then return end
 if texture:GetLevels()==1 then
  local image=cache:GetResource('Image',path)
  if image then texture:SetNumLevels(levels);texture:SetData(image,true);cache:ReleaseResource('Image',path,false)end
 end
 texture:SetFilterMode(FILTER_ANISOTROPIC);texture:SetAnisotropy(8)
end
local function loadForms()
 if forms then return forms end
 local file=cache:GetFile(dir..'forms.json');if not file then return nil end
 local raw=file:ReadString();file:Close()
 local data=cjson.decode(raw);assert(data.version==1,'Unsupported river meadow asset version')
 data.byId={}
 for _,f in ipairs(data.forms)do data.byId[f.id]=f end
 forms=data;return data
end
function R.PrepareTerrain(e)
 if not e.riverMeadowV2 then return end
 local ground=cache:GetResource('Material',dir..'MeadowTurf.xml')
 local water=cache:GetResource('Material',dir..'RiverWater.xml')
 local bank=cache:GetResource('Material',dir..'WetBankSurface.xml')
 if bank then e.terrainMaterials.bank=bank:Clone('RiverMeadowWetBankV2')end
 if ground then
  e.terrainMaterials.turf=ground:Clone('RiverMeadowTurfV2')
  e.terrainMaterials.turf:SetVertexShaderDefines('VERTEXCOLOR')
  e.terrainMaterials.turf:SetPixelShaderDefines('VERTEXCOLOR')
  e.turfUvScale=1/32
  filtering('MeadowGround',0)
 end
 filtering('WetBank',0);filtering('BankAtlas',0)
 if water and e.relief then
  e.terrainMaterials.water=water:Clone('RiverMeadowWaterV2');e.waterV2=true
 end
end
local function build(s,c,data,materials,quality)
 local e=s.environment
 local plan=P.Build(e.world,e.meadowOccupied,c.x,c.y,e.waterY,data.forms,quality)
 -- Spread a bounded geometry budget over the whole chunk. Iteration order
 -- must never fill just its north edge and leave a sharp empty southern strip.
 table.sort(plan,function(a,b)
  local priority={stone=0,reed=1,flower=2,meadow=2}
  local pa,pb=priority[a.kind],priority[b.kind]
  if pa~=pb then return pa<pb end
  local ha=math.sin(a.x*127.1+a.z*311.7)*43758.5453
  local hb=math.sin(b.x*127.1+b.z*311.7)*43758.5453
  return ha-math.floor(ha)<hb-math.floor(hb)
 end)
 for _,g in ipairs(c.geometry)do g:Clear();g:SetNumGeometries(1);g:BeginGeometry(0,TRIANGLE_LIST)end
 local counts={0,0};local objects={stone=0,reed=0,meadow=0,flower=0}
 local limit=quality=='low'and 9000 or quality=='balanced'and 27000 or 54000
 for _,at in ipairs(plan)do
  local f=data.byId[at.id];local slot=f.kind=='stone'and 1 or 2;local g=c.geometry[slot]
  if counts[1]+counts[2]+#f.indices<=limit then
   local ca,sa=math.cos(at.yaw),math.sin(at.yaw)
   for _,index in ipairs(f.indices)do
    local v=assert(f.vertices[index+1]);local p,n=v.p,v.n
    g:DefineVertex(Vector3(at.x+(p[1]*ca+p[3]*sa)*at.scale,at.y+p[2]*at.scale,at.z+(-p[1]*sa+p[3]*ca)*at.scale))
    g:DefineNormal(Vector3(n[1]*ca+n[3]*sa,n[2],-n[1]*sa+n[3]*ca))
    local col=v.c or{1,1,1,1};g:DefineColor(Color(col[1],col[2],col[3],col[4]or 1))
    g:DefineTexCoord(Vector2(v.uv[1],v.uv[2]))
    -- DiffVCol does not need tangent maps; keep a valid basis for all exports.
    g:DefineTangent(Vector4(ca,0,-sa,1))
   end
   counts[slot]=counts[slot]+#f.indices;objects[at.kind]=objects[at.kind]+1
  end
 end
 for i,g in ipairs(c.geometry)do g:Commit();g.material=materials[i]or materials[1];g.enabled=counts[i]>0;g.castShadows=i==1 and quality=='high'end
 c.counts=objects;c.vertices=counts[1]+counts[2];c.builds=(c.builds or 0)+1
end
function R.Update(s)
 local e=s.environment
 if not e or not e.riverMeadowV2 or not e.meadowOccupied then return end
 e.riverChunks=e.riverChunks or{}
 local visible=s.span<((s.options.quality=='low')and 44 or 62)
 if not visible then
  for _,c in pairs(e.riverChunks)do c.node.enabled=false end
  return
 end
 if s.cameraMoving then return end
 local data=loadForms();if not data then return end
 e.riverMaterials=e.riverMaterials or{}
 for i,path in ipairs(data.materials)do
  e.riverMaterials[i]=e.riverMaterials[i]or Resources.Request(s.viewResources,'Material',path,-1)
  if not e.riverMaterials[i]then return end
 end
 e.riverMaterials[2]=e.riverMaterials[2]or Resources.Request(s.viewResources,'Material',dir..'MeadowPlants.xml',-1)
 if not e.riverMaterials[2]then return end
 local cx,cy=math.floor((s.focusX/W.cell-.5)/P.chunkSize),math.floor((s.focusZ/W.cell-.5)/P.chunkSize)
 local w=e.world;local quality=s.options.quality or'high'
 local revision=table.concat({w.navigationRevision or 0,w.fogRevision or 0,w.heightRevision or 0,e.parcelClip.version,quality},':')
 for k,c in pairs(e.riverChunks)do
  if math.abs(c.x-cx)>1 or math.abs(c.y-cy)>1 then c.node:Remove();e.riverChunks[k]=nil
  else c.node.enabled=true end
 end
 for _,d in ipairs(ring)do
  local x,y=cx+d[1],cy+d[2]
  if x>=0 and y>=0 and x*P.chunkSize<w.width and y*P.chunkSize<w.height then
   local k=x..','..y;local c=e.riverChunks[k]
   if not c then
    local node=e.scene:CreateChild('RiverMeadow_'..k,LOCAL)
    c={node=node,x=x,y=y,geometry={node:CreateChild('BankStones',LOCAL):CreateComponent('CustomGeometry'),node:CreateChild('MeadowPlants',LOCAL):CreateComponent('CustomGeometry')}}
    -- Decorative meshes cannot intercept the game's building/ground pick ray.
    for _,g in ipairs(c.geometry)do g.viewMask=1073741824 end
    e.riverChunks[k]=c
   end
   if c.revision~=revision then build(s,c,data,e.riverMaterials,quality);c.revision=revision;return end
  end
 end
end
function R.Sample(e)
 local n,vertices,counts,builds=0,0,{stone=0,reed=0,meadow=0,flower=0},0
 for _,c in pairs(e.riverChunks or{})do
  n=n+1;vertices=vertices+(c.vertices or 0);builds=builds+(c.builds or 0)
  for k,v in pairs(c.counts or{})do counts[k]=counts[k]+v end
 end
 return {chunks=n,vertices=vertices,triangles=vertices/3,objects=counts,builds=builds,water=e.waterV2==true}
end
return R
