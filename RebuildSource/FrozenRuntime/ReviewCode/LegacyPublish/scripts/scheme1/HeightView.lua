-- Traversable land retains the two simulation planes. Adjacent cliff faces
-- share their subdivided edges and use bounded relief on inaccessible rock.
local W=require('scheme1.World')
local T=require('sim.Terrain')
local A=require('scheme1.Assets')
local H={}
local size=16
local metre=T.metresPerHeight
local function key(x,y)return x..','..y end
local function chunkKey(x,y)return key(math.floor((x-1)/size),math.floor((y-1)/size))end
local function height(e,x,y)
 local row=e.heights[math.max(1,math.min(e.world.height+1,y))]
 return row[math.max(1,math.min(e.world.width+1,x))]*metre
end
local function vertex(e,x,y)
 return Vector3((x-.5)*W.cell,height(e,x,y),(y-.5)*W.cell)
end
local function softNormal(e,x,y)
 local n=Vector3(height(e,x-1,y)-height(e,x+1,y),2*W.cell,height(e,x,y-1)-height(e,x,y+1))
 return n:Normalized()
end
local function clamp(x)return math.max(0,math.min(1,x))end
local function materialSet(e)
 local earth,water,cliff
 if e.relief then
  earth=cache:GetResource('Material','scheme1/environment/alluvium-v1/Soil.xml')
  water=assert(cache:GetResource('Material','scheme1-v5/shared/Materials/scheme1-v4-TimberAndStone.xml')):Clone('ValleyWater')
  water:SetTechnique(0,assert(cache:GetResource('Technique','Techniques/DiffVCol.xml')))
  water:SetShaderParameter('MatDiffColor',Variant(Color(1,1,1,1)))
  water:SetShaderParameter('MatSpecColor',Variant(Vector4(.02,.02,.02,8)))
  cliff=cache:GetResource('Material','scheme1/environment/cliff-v1/Bedrock.xml')
  cliff:SetVertexShaderDefines('VERTEXCOLOR');cliff:SetPixelShaderDefines('VERTEXCOLOR')
 else earth=A.Material({.37,.35,.24});water=A.Material({.12,.36,.48})end
 local turf=cache:GetResource('Material','scheme1/environment/MeadowTurfMaterial.xml')
 turf:SetVertexShaderDefines('VERTEXCOLOR');turf:SetPixelShaderDefines('VERTEXCOLOR')
 return {land=earth,turf=turf,cliff=cliff,water=water,bank=earth}
end
local faces={{1,3,2},{2,3,4}}
local corners={{0,0},{1,0},{0,1},{1,1}}
local edges={{0,-1,1,2},{1,0,2,4},{0,1,4,3},{-1,0,3,1}}
local white=Color(1,1,1,1)
local up=Vector3(0,1,0)
local function surfaceVertex(g,p,n,color,u,v)
 g:DefineVertex(p);g:DefineNormal(n);g:DefineColor(color);g:DefineTexCoord(Vector2(u,v))
 local length=math.sqrt(n.y*n.y+n.x*n.x)
 if length<.001 then g:DefineTangent(Vector4(1,0,0,-1))
 else g:DefineTangent(Vector4(n.y/length,-n.x/length,0,-1))end
end
-- Share the meadow/cliff criterion with the near-field blade batches.
function H.MeadowGrade(e,x,y)
 local kind=e.world.terrain[key(x,y)]
 if kind~='grass' and kind~='meadow' then return 0 end
 local a,b=height(e,x,y),height(e,x+1,y)
 local c,d=height(e,x,y+1),height(e,x+1,y+1)
 return clamp(1.65-(math.max(a,b,c,d)-math.min(a,b,c,d))/(W.cell*.42))
end
local function smooth(t)t=clamp(t);return t*t*(3-2*t)end
-- Dry soil can support patches of the same turf as its neighbours. A field
-- in landscape coordinates breaks up the regular ovals of the saved dirt mask.
local function soilGrain(x,y)
 local n=math.sin(x*127.1+y*311.7)*43758.5453
 return n-math.floor(n)
end
local function dryTurf(x,y)
 local u,v=(x*.89+y*.46)/4.8,(y*.89-x*.46)/6.4
 local i,j=math.floor(u),math.floor(v)
 local a,b=smooth(u-i),smooth(v-j)
 local upper=soilGrain(i,j)*(1-a)+soilGrain(i+1,j)*a
 local lower=soilGrain(i,j+1)*(1-a)+soilGrain(i+1,j+1)*a
 return .43+.55*smooth((upper*(1-b)+lower*b-.14)/.47)
end
-- The class controls mesh resolution only. Rock colour and grass cover use
-- a continuous vertex field, including the transition in neighbouring cells.
local function cliffCell(e,x,y)
 if not e.relief or x<1 or y<1 or x>e.world.width or y>e.world.height then return false end
 local id=key(x,y);local cached=e.cliffCells[id]
 if cached~=nil then return cached end
 local kind=e.world.terrain[id]
 local a,b,c,d=height(e,x,y),height(e,x+1,y),height(e,x,y+1),height(e,x+1,y+1)
 local rough=kind~='water' and kind~='sand' and (kind=='mountain'
  or math.max(a,b,c,d)-math.min(a,b,c,d)>W.cell*.56)
 e.cliffCells[id]=rough
 return rough
end
---@class CliffCorner
---@field point Vector3
---@field normal Vector3
---@field color Color
---@field turf number
---@field stone number
---@field exposure number
---@return CliffCorner
local function groundVertex(e,x,y)
 local id=key(x,y);local old=e.landVertices[id];if old then return old end
 local p=vertex(e,x,y);local n=softNormal(e,x,y)
 local shade=math.sin(x*.21+y*.12)*.5+math.cos(y*.18-x*.09)*.5
 local coast,turf,dry,grass,hill,exposure=0.0,0.0,0.0,0.0,0.0,0.0
 for yy=y-1,y do for xx=x-1,x do
  local kind=e.world.terrain[key(xx,yy)]
  turf=turf+H.MeadowGrade(e,xx,yy)*.25
  if kind=='grass' or kind=='meadow' then grass=grass+.25 end
  if kind=='mountain' then hill=hill+.25 end
  if kind=='dirt' or kind=='earth' then dry=dry+.25 end
  if cliffCell(e,xx,yy) then exposure=exposure+.25 end
  coast=coast+(kind=='water' and .25 or kind=='sand' and .18 or 0)
 end end
 local dryGrass=e.relief and dry>0 and dry*dryTurf(x,y) or 0
 local rock=clamp((.93-n.y)/.27)
 turf=clamp((turf+dryGrass)*(1-rock)*(1-coast))
 local r,g,b=.22+.045*shade+.072*dry,.40+.035*shade-.070*dry,.16+.025*shade+.014*dry
 local stone=0.0
 if exposure>0 then
  local gradient=math.sqrt(n.x*n.x+n.z*n.z)/math.max(.05,n.y)
  stone=exposure*clamp((gradient-.17)/.66+.31*hill)*(1-coast)
  -- Weathered earth remains visible wherever the rock face loses exposure.
  local soil=clamp(.54*exposure+.42*stone)
  r=r+(.57-r)*soil;g=g+(.46-g)*soil;b=b+(.32-b)*soil
  turf=clamp((grass+dryGrass+hill*.68)*(1-coast)*(1-stone*.87))
 end
 if e.riverMeadowV2 and e.relief and coast>0 then
  -- Grass returns gradually over the dry bank instead of stopping at the
  -- square boundary of the sand biome. The waterline still uses exact heights.
  local growth=smooth((p.y-e.waterY-.025)/.33)
  turf=math.max(turf,clamp(coast*6.8*growth*(.92+.08*dryTurf(x,y))*(1-rock)))
 end
 local bankR,bankG,bankB=.74,.69,.54
 if e.riverMeadowV2 then
  local wet=1-smooth((p.y-e.waterY+.025)/.37)
  bankR,bankG,bankB=.53-.17*wet,.53-.15*wet,.39-.12*wet
 end
 local v={point=p,normal=n,turf=turf,stone=stone,exposure=exposure,
  color=Color(r+(bankR-r)*coast,g+(bankG-g)*coast,b+(bankB-b)*coast,1)}
 e.landVertices[id]=v;return v
end
-- One rotated metric projection for ordinary land and the subdivided cliff apron.
-- Its 14 m period crosses tile and chunk boundaries without reflecting the grain.
local function soilUV(x,z)
 return (x*.96+z*.28)/14,(z*.96-x*.28)/14
end
local function groundTile(e,g,x,y,bank)
 local values={}
 for i,o in ipairs(corners)do values[i]=groundVertex(e,x+o[1],y+o[2])end
 for _,tri in ipairs(faces)do
  for _,i in ipairs(tri)do
   local v=values[i];local p=v.point;local u,z=p.x/32,p.z/32;local color=e.relief and v.color or white
   if e.relief then u,z=soilUV(p.x,p.z)end
   if bank then u,z=(p.x*.96+p.z*.28)/4.8,(p.z*.96-p.x*.28)/4.8 end
   if bank then
    -- The bank bake already contains its silt/mineral pigment. Multiplying
    -- it by the old green biome tint creates a dark rectangular strip.
    local wet=1-smooth((p.y-e.waterY+.03)/.40)
    local level=.98-.22*wet
    color=Color(level,level,level,1)
   end
   surfaceVertex(g,p,v.normal,color,u,z)
  end
 end
end
local function turfTile(e,g,x,y)
 local uvScale=e.turfUvScale or (1/8.3)
 for _,tri in ipairs(faces)do
  for _,i in ipairs(tri)do
   local o=corners[i]
   ---@cast o [number, number]
   local v=groundVertex(e,x+o[1],y+o[2]);local p=v.point
   local shade=.92+.026*math.sin(p.x*.17+p.z*.13)+.034*math.cos(p.z*.21-p.x*.12)
   surfaceVertex(g,e.relief and p or Vector3(p.x,p.y+.003,p.z),v.normal,Color(shade,shade,shade,v.turf),p.x*uvScale,p.z*uvScale)
  end
 end
end
-- Sample positions are integer thirds of a global cell, so separate chunks
-- produce identical boundary points. The recess and its derivative vanish
-- on the tile perimeter. Feet, roads and placement rays retain the exact
-- source plane anywhere the terrain height pass allows travel.
local function erosion(u,v,wx,wz,h)
 local gate=smooth(4*math.min(u,1-u))*smooth(4*math.min(v,1-v))
 local bedding=h*6.8+.44*math.sin(wx*.68+wz*.26)+.64*math.sin(wz*.82-wx*.13)
 local joint=smooth(.5+.69*math.sin(bedding))
 local pocket=.5+.5*math.sin(wx*1.37+wz*.73)*math.cos(wz*1.17-wx*.34)
 return -gate*(.018+.081*joint+.049*pocket)
end
local function cliffMesh(e,x,y,detail,adj)
 local nw,ne=groundVertex(e,x,y),groundVertex(e,x+1,y)
 local sw,se=groundVertex(e,x,y+1),groundVertex(e,x+1,y+1)
 local w=e.world;local id=key(x,y)
 local erode=detail and w.terrain[id]=='mountain' and not T.Pass(w,x,y,25)
  and not (w.roads and w.roads[id]) and not (w.fields and w.fields[id])
 local hNW,hNE,hSW,hSE=nw.point.y,ne.point.y,sw.point.y,se.point.y
 local slope=clamp(((math.max(hNW,hNE,hSW,hSE)-math.min(hNW,hNE,hSW,hSE))/W.cell-.20)/.69)
 local mesh={vertices={},stone=false,turf=false}
 ---@class CliffPaintVertex
 ---@field pos Vector3
 ---@field normal Vector3
 ---@field soil Color
 ---@field cover number
 ---@field rock number
 ---@field eu number
 ---@field ev number
 ---@type table<integer, CliffPaintVertex|nil>
 local points={}
 ---@param i integer
 ---@param j integer
 ---@return CliffPaintVertex
 local function sample(i,j)
  local index=i+4*j;local old=points[index];if old then return old end
  local u,v=i/3,j/3
  local a,b,c,wa,wb,wc
  if i+j<=3 then a,b,c=nw,ne,sw;wa,wb,wc=(3-i-j)/3,u,v
  else a,b,c=se,sw,ne;wa,wb,wc=(i+j-3)/3,(3-i)/3,(3-j)/3 end
  local wx,wz=(x-.5+u)*W.cell,(y-.5+v)*W.cell
  local h=a.point.y*wa+b.point.y*wb+c.point.y*wc
  local n=Vector3(a.normal.x*wa+b.normal.x*wb+c.normal.x*wc,a.normal.y*wa+b.normal.y*wb+c.normal.y*wc,a.normal.z*wa+b.normal.z*wb+c.normal.z*wc)
  local gate=smooth(4*math.min(u,1-u))*smooth(4*math.min(v,1-v))
  local baseRock=a.stone*wa+b.stone*wb+c.stone*wc
  local rock=baseRock+(slope-baseRock)*gate*.65
  local variation=.13*math.sin(wx*1.63+wz*.47)+.09*math.sin(wz*2.26-wx*.73)
  rock=smooth(rock+variation*4*rock*(1-rock))
  local cover=(a.turf*wa+b.turf*wb+c.turf*wc)*(1-rock*.86)
  local margin=a.exposure*wa+b.exposure*wb+c.exposure*wc
  cover=cover+margin*(smooth(cover-variation*2*cover*(1-cover))-cover)
  if erode and gate>0 then
   local dx=(i+j<=3 and hNE-hNW or hSE-hSW)/W.cell
   local dz=(i+j<=3 and hSW-hNW or hSE-hNE)/W.cell
   local d=.045
   local ex=(erosion(u+d/W.cell,v,wx+d,wz,h+dx*d)-erosion(u-d/W.cell,v,wx-d,wz,h-dx*d))/(2*d)
   local ez=(erosion(u,v+d/W.cell,wx,wz+d,h+dz*d)-erosion(u,v-d/W.cell,wx,wz-d,h-dz*d))/(2*d)
   n=Vector3(n.x/n.y-ex,1,n.z/n.y-ez)
   h=h+erosion(u,v,wx,wz,h)
  end
  ---@type Color, Color, Color
  local ca,cb,cc=a.color,b.color,c.color
  local soil=Color(ca.r*wa+cb.r*wb+cc.r*wc,ca.g*wa+cb.g*wb+cc.g*wc,ca.b*wa+cb.b*wb+cc.b*wc,1)
  local eu,ev=soilUV(wx,wz)
  local p={pos=Vector3(wx,h,wz),normal=n:Normalized(),soil=soil,cover=cover,rock=rock,eu=eu,ev=ev}
  if rock>.001 then mesh.stone=true end
  if cover>.001 then mesh.turf=true end
  points[index]=p;return p
 end
 local function tri(a,b,c)
  local verts=mesh.vertices;verts[#verts+1]=a;verts[#verts+1]=b;verts[#verts+1]=c
 end
 if detail then
  for j=0,2 do for i=0,2 do
   tri(sample(i,j),sample(i,j+1),sample(i+1,j))
   tri(sample(i+1,j),sample(i,j+1),sample(i+1,j+1))
  end end
 else
  -- Add the matching thirds only on a boundary opposite a detailed tile.
  -- The small fan lies in one simulation triangle, even on a plain slope.
  ---@param cornerIndex integer
  local function atCorner(cornerIndex)return sample((cornerIndex-1)%2*3,(cornerIndex-1)//2*3) end
  ---@param ids [integer,integer,integer]
  local function collar(ids,sides,ci,cj)
   if not (sides[1] or sides[2] or sides[3]) then
    tri(atCorner(ids[1]),atCorner(ids[2]),atCorner(ids[3]));return
   end
   local rim={}
   for k=1,3 do
    local a,b=ids[k]-1,ids[k%3+1]-1
    local ax,ay,bx,by=a%2,a//2,b%2,b//2
    rim[#rim+1]=sample(ax*3,ay*3)
    if sides[k] then
     rim[#rim+1]=sample(2*ax+bx,2*ay+by);rim[#rim+1]=sample(ax+2*bx,ay+2*by)
    end
   end
   local mid=sample(ci,cj)
   for k=1,#rim do tri(mid,rim[k],rim[k%#rim+1]) end
  end
  collar(faces[1],{adj[4],false,adj[1]},1,1)
  collar(faces[2],{false,adj[3],adj[2]},2,2)
 end
 return mesh
end
---@param mesh {vertices: table<integer,CliffPaintVertex>}
local function cliffLayer(g,mesh,layer,uvScale,waterY)
 uvScale=uvScale or (1/8.3)
 local verts=mesh.vertices
 for i=1,#verts,3 do
  local a,b,c=verts[i],verts[i+1],verts[i+2]
  local paint=layer=='land'or layer=='bank' or (layer=='cliff' and (a.rock>.001 or b.rock>.001 or c.rock>.001))
   or (layer=='turf' and (a.cover>.001 or b.cover>.001 or c.cover>.001))
  if paint then for j=i,i+2 do
  local s=verts[j];local p,n=s.pos,s.normal
  if layer=='bank'then
   local wet=1-smooth((p.y-(waterY or .4)+.03)/.40)
   local level=.98-.22*wet
   surfaceVertex(g,p,n,Color(level,level,level,1),(p.x*.96+p.z*.28)/4.8,(p.z*.96-p.x*.28)/4.8)
  elseif layer=='land' then surfaceVertex(g,p,n,s.soil,s.eu,s.ev)
  elseif layer=='cliff' then
   -- Bedding follows elevation with a gentle regional dip. Both axes are
   -- continuous in world space, independent of the tile or face orientation.
   local u=(p.x*.83+p.z*.58+.22*math.sin(p.z*.37))/6.1
   local v=(p.y+p.x*.14-p.z*.14+.12*math.sin(p.x*.32+p.z*.21))/3.85
   local patina=.91+.045*math.sin(p.x*.49+p.z*.43)+.035*math.cos(p.y*2-p.z*.24)
   surfaceVertex(g,p,n,Color(patina,patina*.985,patina*.95,s.rock),u,v)
  else
   local shade=.92+.026*math.sin(p.x*.17+p.z*.13)+.034*math.cos(p.z*.21-p.x*.12)
   surfaceVertex(g,p,n,Color(shade,shade,shade,s.cover),p.x*uvScale,p.z*uvScale)
  end
  end end
 end
end
local function waterPoint(e,g,p)
 if e.waterV2 then
  local depth=clamp((e.waterY-p.y)/.37)
  surfaceVertex(g,Vector3(p.x,e.waterY,p.z),up,Color(1,1,1,depth),p.x,p.z)
  return
 end
 local depth=clamp((e.waterY-p.y)/e.waterY)
 local t=clamp(depth*.92+.04*math.sin(p.x*.27+p.z*.11))
 local color=Color(.21-.15*t,.49-.23*t,.54-.18*t,1)
 -- A small neutral swatch carries gentle surface grain. Continuous UVs stay
 -- well inside the swatch, so sampling never crosses into another atlas colour.
 local u=(1.5+.43*math.sin(p.x*.19+p.z*.06))/8
 local v=(1.5+.43*math.sin(p.z*.10-p.x*.09))/8
 surfaceVertex(g,Vector3(p.x,e.waterY,p.z),up,color,u,v)
end
local function waterTile(e,g,x,y)
 local v={}
 for i,o in ipairs(corners)do v[i]=groundVertex(e,x+o[1],y+o[2]).point end
 for _,tri in ipairs(faces)do
  if e.relief then
   -- Clip each actual ground triangle against the shared waterline. River bends
   -- and shoals now meet sloping land between vertices, including diagonal banks.
   local polygon={};local a=v[tri[3]]
   for _,index in ipairs(tri)do
    local b=v[index];local insideA,insideB=a.y<e.waterY,b.y<e.waterY
    if insideA~=insideB then
     local t=(e.waterY-a.y)/(b.y-a.y)
     polygon[#polygon+1]=Vector3(a.x+(b.x-a.x)*t,e.waterY,a.z+(b.z-a.z)*t)
    end
    if insideB then polygon[#polygon+1]=b end
    a=b
   end
   for i=2,#polygon-1 do waterPoint(e,g,polygon[1]);waterPoint(e,g,polygon[i]);waterPoint(e,g,polygon[i+1])end
  else
   for _,i in ipairs(tri)do local p=v[i];surfaceVertex(g,Vector3(p.x,e.waterY,p.z),up,white,p.x,p.z)end
  end
 end
end
local function legacyBank(e,g,x,y,edge)
 local a,b=corners[edge[3]],corners[edge[4]]
 local topA,topB=vertex(e,x+a[1],y+a[2]),vertex(e,x+b[1],y+b[2])
 local bottomA=Vector3(topA.x,e.waterY-.12,topA.z)
 local bottomB=Vector3(topB.x,e.waterY-.12,topB.z)
 local n=Vector3(-edge[1],0,-edge[2])
 for _,p in ipairs({topA,bottomA,bottomB,topA,bottomB,topB})do surfaceVertex(g,p,n,white,p.x,p.z)end
end
local function drawChunk(e,c)
 local w=e.world;local batches={land={},cliff={},turf={},water={},bank={}}
 for y=c.y,c.y1 do for x=c.x,c.x1 do
  local kind=w.terrain[key(x,y)]
  ---@type { [integer]:integer, mesh?: {vertices: table[],stone:boolean,turf:boolean} }
  local tile={x,y}
  if e.relief or kind~='water'then
   local detail=cliffCell(e,x,y)
   local adj={cliffCell(e,x,y-1),cliffCell(e,x+1,y),cliffCell(e,x,y+1),cliffCell(e,x-1,y)}
   local shore=kind=='water' or kind=='sand'
   local rim=e.relief and (detail or adj[1] or adj[2] or adj[3] or adj[4] or not shore and
    (cliffCell(e,x-1,y-1) or cliffCell(e,x-1,y+1) or cliffCell(e,x+1,y-1) or cliffCell(e,x+1,y+1)))
   if rim then
    tile.mesh=cliffMesh(e,x,y,detail,adj)
    if shore then
     if not e.riverMeadowV2 then tile.mesh.turf=false end
     tile.mesh.stone=false
    end
   end
   local under=e.riverMeadowV2 and e.relief and shore and batches.bank or batches.land
   under[#under+1]=tile
   if tile.mesh then
    if tile.mesh.stone then batches.cliff[#batches.cliff+1]=tile end
    if tile.mesh.turf then batches.turf[#batches.turf+1]=tile end
   elseif kind=='grass' or kind=='meadow' or kind=='dirt' or kind=='earth' or e.riverMeadowV2 and kind=='sand'then
    for _,d in ipairs(corners) do
     if groundVertex(e,x+d[1],y+d[2]).turf>.002 then
      batches.turf[#batches.turf+1]=tile;break
     end
    end
   end
  end
  if e.relief and (kind=='water' or kind=='sand')then
   if math.min(height(e,x,y),height(e,x+1,y),height(e,x,y+1),height(e,x+1,y+1))<e.waterY then batches.water[#batches.water+1]=tile end
  elseif not e.relief and kind=='water'then
   batches.water[#batches.water+1]=tile
   for _,edge in ipairs(edges)do
    if w.terrain[key(x+edge[1],y+edge[2])]~='water'then batches.bank[#batches.bank+1]={x,y,edge}end
   end
  end
 end end
 local materials={};local g=c.mesh;g:Clear()
 for _,slot in ipairs({'land','cliff','turf','water','bank'})do if #batches[slot]>0 then materials[#materials+1]=slot end end
 g:SetNumGeometries(#materials)
 for i,slot in ipairs(materials)do
  g:BeginGeometry(i-1,TRIANGLE_LIST)
  for _,p in ipairs(batches[slot])do
   if p.mesh and (slot=='land' or slot=='bank'or slot=='cliff' or slot=='turf') then cliffLayer(g,p.mesh,slot,e.turfUvScale,e.waterY)
   elseif slot=='land'then groundTile(e,g,p[1],p[2])
   elseif slot=='turf'then turfTile(e,g,p[1],p[2])
   elseif slot=='water'then waterTile(e,g,p[1],p[2])
   elseif e.riverMeadowV2 and e.relief and slot=='bank'then groundTile(e,g,p[1],p[2],true)
   else legacyBank(e,g,p[1],p[2],p[3])end
  end
 end
 g:Commit()
 for i,slot in ipairs(materials)do g:SetMaterial(i-1,e.terrainMaterials[slot])end
 c.fogDirty=true
end
function H.Create(e)
 local w=e.world;e.relief=w.mapStyle=='river-valley-relief-v1';e.waterY=e.relief and T.riverLevel or -.13
 e.chunks={};e.heights={};e.terrainMaterials=materialSet(e)
 if e.atmosphereStyle then require('scheme1.Atmosphere').PrepareTerrain(e)end
 if e.riverMeadowV2 then require('scheme1.RiverMeadow').PrepareTerrain(e)end
 for y=1,w.height,size do for x=1,w.width,size do
  local id=chunkKey(x,y);local node=e.scene:CreateChild('ValleyTerrain_'..id,LOCAL)
  local c={x=x,y=y,x1=math.min(w.width,x+size-1),y1=math.min(w.height,y+size-1),node=node,
   mesh=node:CreateComponent('CustomGeometry')}
  c.mesh.castShadows=e.relief;e.chunks[id]=c
 end end
 H.Update(e)
end
function H.Update(e)
 local w=e.world
 if e.terrainReady and e.heightRevision==w.heightRevision then return end
 local dirty={}
 e.landVertices={};e.cliffCells={}
 for y=1,w.height+1 do
  local row=e.heights[y]or{};e.heights[y]=row
  for x=1,w.width+1 do
   local h=T.Height(w,x,y)
   if h~=row[x]then
    row[x]=h
    if e.terrainReady then
     for yy=y-2,y+1 do for xx=x-2,x+1 do dirty[chunkKey(xx,yy)]=true end end
    end
   end
  end
 end
 for id,c in pairs(e.chunks)do if not e.terrainReady or dirty[id]then drawChunk(e,c)end end
 if e.terrainReady then
  for node,y in pairs(e.heightOffsets)do local p=node.position;node.position=Vector3(p.x,y+W.Ground(w,p.x,p.z),p.z)end
 end
 e.landVertices={};e.cliffCells={}
 e.heightRevision=w.heightRevision;e.terrainReady=true
end
function H.Fog(e)
 local w=e.world
 if not w.explored or e.fogRevision==w.fogRevision and e.fogHeightRevision==w.heightRevision then return end
 e.fogMaterial=e.fogMaterial or A.Material({.075,.095,.085},true)
 for _,c in pairs(e.chunks)do
  local hidden=0
  for y=c.y,c.y1 do for x=c.x,c.x1 do if not w.explored[key(x,y)]then hidden=hidden+1 end end end
  -- Exploration only reveals cells. A new session owns a new set of chunks.
  if hidden~=c.hidden or c.fogDirty then
   if hidden>0 then
    c.fog=c.fog or c.node:CreateChild('Unexplored',LOCAL):CreateComponent('CustomGeometry')
    local g=c.fog;g:Clear();g:SetNumGeometries(1);g:BeginGeometry(0,TRIANGLE_LIST)
    for y=c.y,c.y1 do for x=c.x,c.x1 do if not w.explored[key(x,y)]then
     for _,tri in ipairs(faces)do for _,i in ipairs(tri)do
      local o=corners[i];local p=vertex(e,x+o[1],y+o[2])
      g:DefineVertex(Vector3(p.x,math.max(e.waterY,p.y)+.075,p.z));g:DefineNormal(Vector3(0,1,0))
     end end
    end end end
    g:Commit();g.material=e.fogMaterial;g.castShadows=false;g.enabled=true
   elseif c.fog then c.fog.enabled=false end
   c.hidden=hidden;c.fogDirty=nil
  end
 end
 e.fogRevision=w.fogRevision;e.fogHeightRevision=w.heightRevision
end
return H
