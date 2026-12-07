-- Read-only presentation. The same persistent core survives every state.
-- Gameplay owns resource IDs, cluster membership, quantities and construction.
local A=require('scheme1.Assets')
local Profiles=require('data.DepositsV1')
local Groups=require('scheme1.DepositOutcropGroups')
local Coal=require('scheme1.CoalOutcrop')
local DepositGround=require('sim.DepositGround')
local V={}
local byResource={coal='htCoalMine',iron='htIronMine',ironOre='htIronMine',gold='htGoldMine',goldOre='htGoldMine',stone='htQuarry',rawStone='htQuarry'}
local function kindFor(r,options)
 return options.buildingKind or r.boundDepositKind or byResource[r.kind or r.type]
end
function V.Profile(r,options)return Profiles[kindFor(r,options or{})]end
local function enabled(node,value)if node then node:SetDeepEnabled(not not value)end end
local function frame(parent,p)
 local root=parent:CreateChild('ConstructionFrame',LOCAL)
 local wood=A.Material({.29,.17,.085});local lo,hi=p.coreBounds[1],p.coreBounds[2]
 local z=math.max(p.workFeet[3]+.75,.8);local left,right=lo[1]+.4,hi[1]-.4
 local top=math.min(3.2,hi[2]+.1)
 for i,x in ipairs({left,(left+right)/2,right})do
  A.Box(root,'TemporaryPost'..i,{x,top/2,z},{.14,top,.14},wood,true)
 end
 A.Box(root,'ContactRail',{(left+right)/2,.90,z},{right-left,.13,.14},wood,true)
 A.Box(root,'UpperRail',{(left+right)/2,top,z},{right-left+.3,.16,.16},wood,true)
 return root
end
-- These prefabs export their ore faces and overburden in the same local space.
-- Share the packed, unmodified vertex streams across deposits of a kind. Each
-- deposit keeps its own drawable, octree bounds, resource ancestor and mineral tint.
local packedByPrefab=setmetatable({},{__mode='v'})
local function packLayers(parts,staged)
 local vertices,indices,offsets=VectorBuffer(),VectorBuffer(),{}
 local reference=parts[1].model:GetGeometry(0,0):GetVertexBuffer(0)
 local vertexCount,indexCount=0,0
 for i,part in ipairs(parts)do
  if part.model.numGeometries~=1 or part.model:GetNumGeometryLodLevels(0)~=1 then return end
  local g=part.model:GetGeometry(0,0)
  if g.primitiveType~=TRIANGLE_LIST or g.numVertexBuffers~=1 then return end
  local vb,ib=g:GetVertexBuffer(0),g:GetIndexBuffer()
  if not ib or ib.indexSize~=2 or vb.vertexSize~=reference.vertexSize or vb.elementMask~=reference.elementMask
    or vertexCount+vb.vertexCount>65535 then return end
  vertices:Write(vb:GetData())
  offsets[i]=indexCount
  local src=ib:GetData()
  src:Seek(g.indexStart*ib.indexSize)
  for j=1,g.indexCount do indices:WriteUShort(vertexCount+src:ReadUShort())end
  vertexCount=vertexCount+vb.vertexCount;indexCount=indexCount+g.indexCount
 end
 local vb,ib=VertexBuffer(),IndexBuffer()
 vb:SetShadowed(true);ib:SetShadowed(true)
 assert(vb:SetSize(vertexCount,reference:GetElements()))
 assert(ib:SetSize(indexCount,false))
 assert(vb:SetData(vertices) and ib:SetData(indices))
 local models,bounds={},BoundingBox()
 for i=#parts,1,-1 do
  bounds:Merge(parts[i].model.boundingBox)
  if staged or i==1 then
   local shape=Geometry()
   assert(shape:SetVertexBuffer(0,vb));shape:SetIndexBuffer(ib)
   assert(shape:SetDrawRange(TRIANGLE_LIST,offsets[i],indexCount-offsets[i],true))
   local model=Model()
   model:SetNumGeometries(1)
   assert(model:SetGeometry(0,0,shape))
   model:SetBoundingBox(bounds)
   models[i]=model
  end
 end
 return models
end
local function bindLayers(root,path,names,staged)
 local parts={}
 for i,name in ipairs(names)do
  local node=root:GetChild(name,true)
  local part=node and node:GetComponent('StaticModel')
  if not part or node.worldTransform~=root.worldTransform then return end
  if i>1 and (part.material~=parts[1].material or part.castShadows~=parts[1].castShadows)then return end
  parts[i]=part
 end
 local models=packedByPrefab[path]
 if not models then
  models=packLayers(parts,staged)
  if not models then return end
  packedByPrefab[path]=models
 end
 local material,shadow=parts[1].material,parts[1].castShadows
 -- The town camera and Scene.select reserve these two bits for separate
 -- render and triangle-pick drawables. Keeping the original octree leaves
 -- preserves the SDK's exact hit normal at overlapping faces.
 for _,part in ipairs(parts)do
  part.viewMask=0x80000000;part.castShadows=false
 end
 local drawable=root:CreateComponent('StaticModel',LOCAL)
 drawable.viewMask=0x40000000;drawable.model=models[1];drawable.material=material;drawable.castShadows=shadow
 return drawable,models
end
local coverNames={'Overburden_Natural_0','Overburden_Natural_1','Overburden_Natural_2'}
local veinNames={'MineralVein_0','MineralVein_1','MineralVein_2','MineralVein_3'}
local outcropMaterials={htQuarry='Limestone',htCoalMine='CoalShale',htIronMine='Hematite',htGoldMine='GoldQuartz'}
local outcropDir='deposit-outcrops-v1/'
-- Visual selection is a pure function of the saved seed and permanent resource
-- ID. It must also be stable for old saves and synthetic string resource IDs.
function V.OutcropVariant(seed,id)
 local hash=2166136261
 local text=tostring(seed or 1)..'/'..tostring(id)
 for j=1,#text do hash=((hash~text:byte(j))*16777619)&0xffffffff end
 hash=(hash~(hash>>16))*2246822507&0xffffffff
 return ((hash~(hash>>13))%3)+1
end
local function naturalStage(quantity,complete,preparation)
 if complete or quantity<=0 or preparation>=.65 then return nil end
 return preparation>=.25 and 'cleared' or 'natural'
end
local function workPreparation(b)
 local site=b and b.site
 local preparation=0.0
 if site then
  if site.stage=='build'or site.stage=='complete'then preparation=1
  else
   local cells=0
   for _,row in ipairs(require('reborn.Catalog').definitions.houses[b.type].footprint)do for _,cell in ipairs(row)do if cell~=0 then cells=cells+1 end end end
   preparation=math.max(0,math.min(1,((site.cell or 1)-1)/math.max(1,cells)))
  end
 end
 return preparation
end
function V.SectionVisible(r,b,w)
 if w and b and b.boundDepositId~=r.id and Coal.Material((DepositGround.Group(w,r.id) or {}).kind)then
  return Coal.HasUnworked(w,r)
 end
 return not b or b.boundDepositId==r.id or (b.state~='complete' and workPreparation(b)<.65)
end
local function updateOutcrop(v,w,r,stage,distant,height)
 if not stage then enabled(v.outcrop,false);return end
 if not v.outcrop then
  v.outcrop=v.root:CreateChild('NaturalOutcrop',LOCAL)
  v.outcropDrawable=v.outcrop:CreateComponent('StaticModel',LOCAL)
  local path=v.coalGroup and Coal.Material(v.coalGroup.saved.kind) or outcropMaterials[v.buildingKind]..'.xml'
  v.oreMaterial=assert(cache:GetResource('Material',outcropDir..path))
  v.outcropGroup=v.coalGroup or Groups.For(w or {},r,v.buildingKind)
 end
 local builder=v.coalGroup and Coal or Groups
 local model,name=builder.Model(v.outcropGroup,r,stage,distant)
 if not model then v.outcropModel=nil;enabled(v.outcrop,false);return end
 if v.boundOutcropModel~=model then
  v.outcropDrawable.model=model
  v.outcropDrawable:SetMaterial(0,v.oreMaterial)
  assert(v.outcropDrawable:GetMaterial(0).name==v.oreMaterial.name,'missing mineral material on the active mesh')
  v.boundOutcropModel=model;v.outcropModel=name
 end
 v.outcropDrawable.castShadows=not distant
 v.outcrop.position=Vector3(0,height,0)
 enabled(v.outcrop,true)
end
function V.Create(scene,w,r,options)
 options=options or{}
 local p=assert(V.Profile(r,options),'unsupported geological deposit')
 local root=scene:CreateChild('Deposit_'..tostring(r.id),LOCAL)
 local geology=root:CreateChild('Geology',LOCAL);geology.position=A.V(p.visualOrigin)
 local v={root=root,geology=geology,definition=p,resourceId=r.id,buildingKind=kindFor(r,options),initialQuantity=options.initialQuantity or r.initialQuantity or r.quantity or r.qty or 0,veinMaterials={}}
 v.variant=V.OutcropVariant(w and w.seed,r.id)
 if w then v.coalGroup=Coal.For(w,r.id)end
 v.core=A.Prefab(scene,p.corePrefab,geology,'CanonicalCore')
 v.cover=A.Prefab(scene,p.coverPrefab,geology,'UnexcavatedCover')
 v.vein=A.Prefab(scene,p.veinPrefab,geology,'MineralVein')
 local vein
 if w and w.nativeFlow then
  v.coverDrawable,v.coverModels=bindLayers(v.cover,p.coverPrefab,coverNames,true)
  vein,v.veinModels=bindLayers(v.vein,p.veinPrefab,veinNames,false)
 end
 if vein then
  local material=vein.material:Clone();vein.material=material;v.veinMaterials[1]=material
 else
  -- Standalone prefab viewers have ordinary, unfiltered cameras.
  for _,part in ipairs(v.vein:GetComponents('StaticModel',true))do
   local material=part.material:Clone();part.material=material;v.veinMaterials[#v.veinMaterials+1]=material
  end
 end
 if options.showShell then
  v.shell=A.Prefab(scene,p.buildingPrefab,geology,'BuildingShell')
  v.farShell=A.Prefab(scene,p.lodShellPrefab,geology,'FarShell')
 end
 V.Update(v,w,r,nil,options)
 return v
end
function V.Update(v,w,r,b,options)
 options=options or{}
 b=b or(r.boundBuildingId and w and w.buildings and w.buildings[r.boundBuildingId])
 local p=v.definition
 v.root.position=Vector3(r.x*2.8,0,r.y*2.8)
 v.geology.position=Vector3(p.visualOrigin[1],options.originY~=nil and options.originY or p.visualOrigin[2],p.visualOrigin[3])
 local visible=options.visible~=false
 if v.root.enabled~=visible then enabled(v.root,visible)end
 if not visible then return v end
 local quantity=options.quantity
 if quantity==nil then quantity=r.quantity or r.qty or 0 end
 local initial=options.initialQuantity or v.initialQuantity
 local ratio=initial>0 and math.max(0,math.min(1,quantity/initial))or 0
 local complete=b and b.state=='complete'
 local site=b and b.site
 local building=b and (b.state=='building' or b.state=='planned')
 local preparation=workPreparation(b)
 local outcropStage=naturalStage(quantity,complete,preparation)
 local coreVisible=not outcropStage
 if v.coalGroup then
  outcropStage=Coal.Stage(v.coalGroup,r)
  coreVisible=b and b.boundDepositId==r.id and (complete or site and site.stage=='build')
 end
 updateOutcrop(v,w,r,outcropStage,options.distant,v.geology.position.y)
 enabled(v.core,coreVisible)
 local coversVisible=not v.coalGroup and not outcropStage and not complete and quantity>0 and not options.distant
 local firstCover
 for i=1,3 do
  local layerVisible=coversVisible and preparation<(.25+(i-1)*.3)
  enabled(v.cover:GetChild('Cover_'..i,true),layerVisible)
  if layerVisible and not firstCover then firstCover=i end
 end
 if v.coverDrawable then
  v.coverDrawable.enabled=firstCover~=nil
  if firstCover and v.coverRange~=firstCover then
   v.coverDrawable.model=v.coverModels[firstCover];v.coverRange=firstCover
  end
 end
 local showFrame=building and site and site.stage=='build' and options.showConstructionFrame~=false and not options.distant
 if showFrame and not v.frame then v.frame=frame(v.geology,p)end
 enabled(v.frame,showFrame)
 enabled(v.vein,coreVisible and not options.distant)
 local col=p.veinColor
 for _,m in ipairs(v.veinMaterials)do
  -- Only the mineral surface changes. The structural core never vanishes.
  local t=math.sqrt(ratio);m:SetShaderParameter('MatDiffColor',Variant(Color(.25+(col[1]-.25)*t,.245+(col[2]-.245)*t,.23+(col[3]-.23)*t,1)))
 end
 for _,name in ipairs(p.cutawayCoreNodes)do enabled(v.core:GetChild(name,true),coreVisible and not (options.cutaway and complete))end
 if v.shell then
  enabled(v.shell,complete and not options.distant);enabled(v.farShell,complete and options.distant)
  for _,n in ipairs(v.shell:GetChildren())do
   if n.name:match('^Roof') or n.name:match('^Upper')then enabled(n,complete and not options.distant and not options.cutaway)end
  end
 end
 v.audit={coreVisible=not not coreVisible,authoritativeDeposit=v.coalGroup~=nil,authoritativeCoal=v.coalGroup~=nil and v.coalGroup.saved.kind=='coal',outcropStage=outcropStage,outcropVariant=v.variant,outcropModel=outcropStage and v.outcropModel,resourceId=r.id,boundBuildingId=b and b.id,quantity=quantity,initialQuantity=initial,state=complete and(quantity>0 and'complete'or'depleted')or building and'construction'or(quantity>0 and'natural'or'depleted'),preparation=preparation,resourceOrigin={r.x*2.8,0,r.y*2.8},visualOrigin=p.visualOrigin,worldCoreAnchor={r.x*2.8+p.visualOrigin[1]+p.coreAnchor[1],v.geology.position.y+p.coreAnchor[2],r.y*2.8+p.visualOrigin[3]+p.coreAnchor[3]},coreModelUnchanged=true,coreIdentity=v.core:GetID(),buildingPrefab=p.buildingPrefab,distant=not not options.distant}
 return v
end
function V.Destroy(v)if v and v.root then v.root:Remove()end end
return V
