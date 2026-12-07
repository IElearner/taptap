-- Terrain, roads, forests and deposits are views of the real game coordinates.
local A=require('scheme1.Assets')
local Space=require('reborn.Space')
local W=require('scheme1.World')
local Library=require('scheme1.Library')
local Construction=require('scheme1.ConstructionView')
local StoneRoad=require('scheme1.KamStoneRoad')
local Clip=require('scheme1.ParcelClip')
local Deposits=require('scheme1.DepositView')
local Binding=require('sim.DepositBinding')
local TreeWork=require('scheme1.TreeWorkVisibility')
local CropGrowth=require('scheme1.CropGrowth')
local CropFields=require('scheme1.CropFields')
local E={}
-- Both crop models and both terrain LODs have an old slab at .027m and
-- raised ridges at .0795m. Anchor the top of the ridges under the new bed.
local cropBaseTop=.0795
local cropBurialY=.010
local function bindMaterials(drawable,definition)
 local materials=definition.materials or{definition.material}
 for i,path in ipairs(materials)do drawable:SetMaterial(i-1,assert(cache:GetResource('Material',path)))end
end
function E.Create(scene,w,atmosphereStyle,environmentDetail)
 local e={scene=scene,world=w,groups={},farGroups={},farOwners={},resources={},fields={},roads={},instanceOwners={},heightOffsets={}}
 e.atmosphereStyle=atmosphereStyle==true
 e.riverMeadowV2=e.atmosphereStyle and environmentDetail~=false
 e.treeWork=TreeWork.New()
 e.parcelClip=Clip.New()
 e.stoneRoads=StoneRoad.Create(scene,W.cell)
 local all=require('data.Scheme1Buildings').props
 local overrides=Library.version>=4 and Library.equipment.environmentProps or{}
 local cropNear,cropFar=CropGrowth.Definitions();e.cropDefinitions=cropNear
 e.lods={};for kind,d in pairs(cropFar)do e.lods[kind]=d end
 for kind,d in pairs(require('data.Scheme1TerrainLOD'))do e.lods[kind]=d end
 if Library.version>=4 then for kind,d in pairs(Library.equipment.environmentLOD or{})do e.lods[kind]=d end end
 local function distantGroup(kind,definition)
  local group=e.farGroups[kind]
  if not group then
   group=scene:CreateChild('OverviewInstances_'..kind,LOCAL):CreateComponent('StaticModelGroup')
   local d=e.lods[kind]or definition
   group.model=assert(cache:GetResource('Model',d.model));bindMaterials(group,d)
   group.castShadows=not e.cropDefinitions[kind] and not({stoneRoad=true,flowerPatch=true,grassTuft=true,soil=true,wheatPatch=true,vinePatch=true})[kind]
   group.enabled=e.distant==true;e.farGroups[kind]=group
  end
  return group
 end
 local function instance(kind,x,y,z,scale,angle)
  local p=e.cropDefinitions[kind]or overrides[kind]or all[kind];if not p then return nil end
  local key=kind..':'..math.floor(x/19.2)..':'..math.floor(z/19.2)
  local entry=e.groups[key]
  local group=entry and entry.drawable
  if not group then
   local n=scene:CreateChild('Instances_'..kind,LOCAL)
   local display=e.distant and(e.lods or{})[kind]or p;display=display or p
   group=n:CreateComponent('StaticModelGroup');group.model=assert(cache:GetResource('Model',display.model))
   bindMaterials(group,display)
   group.castShadows=not e.cropDefinitions[kind] and not({stoneRoad=true,flowerPatch=true,grassTuft=true,soil=true,wheatPatch=true,vinePatch=true})[kind]
   group.enabled=e.distant~=true
   e.groups[key]={drawable=group,definition=p,kind=kind}
  end
  local n=scene:CreateChild(kind..'_instance',LOCAL);n.position=Vector3(x,y+W.Ground(w,x,z),z);e.heightOffsets[n]=y
  n.scale=Vector3(scale or 1,scale or 1,scale or 1);n.rotation=Quaternion(0,angle or 0,0)
  group:AddInstanceNode(n);e.instanceOwners[n]=group
  local far=distantGroup(kind,p);far:AddInstanceNode(n);e.farOwners[n]=far
  TreeWork.Register(e.treeWork,n,kind,x,z,angle or 0)
  return n
 end
 e.instance=instance
 e.removeInstance=function(node)
  if not node then return end
  TreeWork.Forget(e.treeWork,node)
  local group=e.instanceOwners[node]
  if group then group:RemoveInstanceNode(node);e.instanceOwners[node]=nil end
  local far=e.farOwners[node];if far then far:RemoveInstanceNode(node);e.farOwners[node]=nil end
  e.heightOffsets[node]=nil;node:Remove()
 end
 local cell=W.cell
 require('scheme1.HeightView').Create(e)
 -- One tiny shared draw for ground contact, including overview views where
 -- individual dynamic shadows are smaller than a screen pixel.
 local contact=scene:CreateChild('BuildingContactShadows',LOCAL):CreateComponent('CustomGeometry')
 contact:BeginGeometry(0,TRIANGLE_LIST)
 for _,b in pairs(w.buildings)do
  local m=W.Definition(b);local x,z=W.Center(b)
  local width,depth=m.width*cell+.5,m.height*cell+.5
  for _,p in ipairs({{0,0},{0,1},{1,0},{1,0},{0,1},{1,1}})do
   contact:DefineVertex(Vector3(x+(p[1]-.5)*width,.003+W.BaseY(e.world,b),z+(p[2]-.5)*depth))
   contact:DefineNormal(Vector3(0,1,0));contact:DefineTexCoord(Vector2(p[1],p[2]))
  end
 end
 contact:Commit();contact.material=assert(cache:GetResource('Material','scheme1/environment/ContactShadow.xml'))
 e.contact=contact; e.contactSignature=nil
 -- MeadowTufts supplies the cosmetic grass and flowers with one shared
 -- style across land types. Real trees, deposits and crops still use instances.
 for z=2,w.height-1,2 do
  for _,x in ipairs({1,w.width})do if not e.relief or w.terrain[x..','..z]=='grass' and w.explored and w.explored[x..','..z] then instance(z%4==0 and'pineTree'or'oakTree',x*cell,.0,z*cell,.7+(z%3)*.12,z*17%360)end end
 end
 for x=3,w.width-2,3 do
  for _,z in ipairs({1,w.height})do if not e.relief or w.terrain[x..','..z]=='grass' and w.explored and w.explored[x..','..z] then instance(x%2==0 and'pineTree'or'oakTree',x*cell,0,z*cell,.7,x*43%360)end end
 end
 E.Update(e)
 return e
end
function E.SetDetail(e,distant)
 if e.distant==distant then return end
 for _,entry in pairs(e.groups)do
  -- The ordinary spatial chunks remain for close views; the overview groups
  -- share exactly the same nodes, so cuts, planting and growth stay live.
  entry.drawable.enabled=not distant
  if not distant and entry.isDetailed~=true then
   entry.drawable.model=assert(cache:GetResource('Model',entry.definition.model))
   bindMaterials(entry.drawable,entry.definition);entry.isDetailed=true
  end
 end
 for _,group in pairs(e.farGroups)do group.enabled=distant end
 e.distant=distant
end
local function bridgeDefinition(w,r)
 for _,b in ipairs(w.bridges or{})do if b.id==r.bridgeId then return b end end
 local ns=w.roads[r.x..','..(r.y-1)]or w.roads[r.x..','..(r.y+1)]
 return {orientation=ns and'NS'or'EW',elevation=0}
end
local function clearRoad(e,view)
 if view.surface then e.removeInstance(view.surface)end
 if view.root then view.root:Remove()end
end
local function roadView(e,key,r)
 local phase=r.buildPhase or 0;local cell=W.cell;local bridge=r.roadType=='bridge'and bridgeDefinition(e.world,r)or nil
 local account=e.world.book and e.world.book.accounts['r:'..key];local stock=e.world.nativeFlow and r.inventory or account and account.stock or{}
 local signature=table.concat({r.state or'complete',phase,r.fieldKind or'',r.roadType or'stone',stock.wtStone or 0,stock.wtTimber or 0,bridge and bridge.orientation or'',bridge and bridge.elevation or 0,e.world.heightRevision or 0},':')
 local old=e.roads[key];if old and old.signature==signature then return end
 if old then clearRoad(e,old)end
 local view={root=e.scene:CreateChild('Roadwork_'..key,LOCAL),signature=signature,audit={state=r.state,phase=phase,stockStone=stock.wtStone or 0,stockWood=stock.wtTimber or 0,bridge=bridge~=nil}}
 view.root.position=Vector3(r.x*cell,bridge and bridge.elevation or W.Ground(e.world,r.x*cell,r.y*cell),r.y*cell);e.roads[key]=view;Construction.BeginBlocks(view.root)
 if bridge then
  local ns=bridge.orientation=='NS'
  local wide=bridge.y0 and bridge.y1 and bridge.y1>bridge.y0 and not ns
  for i=1,10 do local d=(i-5.5)*cell/10
   Construction.Block(view.root,'BridgeDeckBoard',{ns and 0 or d,-.052,ns and d or 0},ns and{cell*.90,.12,cell/10-.012}or{cell/10-.012,.12,wide and cell or cell*.90},'wood')
  end
  for _,side in ipairs({-1,1})do
   Construction.Block(view.root,'BridgeStringer',{ns and side*cell*.33 or 0,-.20,ns and 0 or side*cell*.33},ns and{.17,.20,cell}or{cell,.20,.17},'beam')
   if not wide or (side==-1 and r.y==bridge.y0) or (side==1 and r.y==bridge.y1)then
   Construction.Block(view.root,'BridgeRailPost',{ns and side*cell*.45 or 0,.36,ns and 0 or side*cell*.45},{.11,.74,.11},'beam')
   Construction.Block(view.root,'BridgeHandrail',{ns and side*cell*.45 or 0,.70,ns and 0 or side*cell*.45},ns and{.075,.075,cell}or{cell,.075,.075},'oak')
   end
   if e.world.terrain[r.x..','..r.y]=='water'then Construction.Block(view.root,'BridgePier',{ns and side*cell*.33 or 0,-.50,ns and 0 or side*cell*.33},{.21,.88,.21},'beam')end
  end
  Construction.EndBlocks(view.root);return
 end
 -- A non-bridge road never draws paving over water, even for malformed old data.
 if e.world.terrain[r.x..','..r.y]=='water'then view.audit.suppressedOverWater=true;Construction.EndBlocks(view.root);return end
 for _,x in ipairs({-.43,.43})do for _,z in ipairs({-.43,.43})do
  Construction.Block(view.root,'RoadSurveyPeg',{x*cell,.14,z*cell},{.045,.28,.045},'oak',false)
 end end
 for _,side in ipairs({-1,1})do
  Construction.Block(view.root,'RoadBoundary',{side*cell*.43,.08,0},{.018,.018,cell*.86},'oak',false)
 end
 if phase>0 then
  local dug=phase<4 and phase/3 or 1
  Construction.Block(view.root,'ExcavatedRoadbed',{0,.009,(1-dug)*cell*.43},{cell*.86,.016,cell*.86*dug},'dirt',false)
  for i=1,3 do Construction.Block(view.root,'RoadbedGroove',{(i-2)*cell*.24,.021,(1-dug)*cell*.43},{.025,.009,cell*.80*dug},'beam',false)end
 end
 if phase>=5 and r.fieldKind=='wine'then
  for _,side in ipairs({-1,1})do Construction.Block(view.root,'InstalledVinePost',{side*cell*.30,.47,0},{.07,.94,.07},'beam')end
  Construction.Block(view.root,'InstalledVineRail',{0,.80,0},{cell*.64,.045,.045},'wood')
 end
 Construction.EndBlocks(view.root)
 for _,ware in ipairs({'wtStone','wtTimber'})do for i=1,(stock[ware]or 0)do
  local n=A.Prop(e.scene,ware=='wtStone'and'stone'or'plank',view.root)
  if n then n.name='Delivered_'..ware..'_'..i;n.position=Vector3(cell*.27,.03+(i-1)*.20,cell*.26);n.scale=Vector3(.55,.55,.55)end
 end end
end
local function updateRoads(e,changed)
 local w=e.world
 StoneRoad.Update(e.stoneRoads,w,e.parcelClip,changed)
 local specials=e.stoneRoads.specials
 for key in pairs(specials)do local r=w.roads[key];if r and (r.roadType~='bridge' or not w.explored or w.explored[key]) then roadView(e,key,r)end end
 for key,view in pairs(e.roads)do if not specials[key]then clearRoad(e,view);e.roads[key]=nil end end
end
local function updateContacts(e)
 local ids=require('reborn.Catalog').Keys(e.world.buildings);local bits={}
 for _,id in ipairs(ids)do local b=e.world.buildings[id];if b.state=='complete'then bits[#bits+1]=tostring(id)end end
 local signature=table.concat(bits,':')..':'..(e.world.heightRevision or 0);if signature==e.contactSignature then return end
 e.contactSignature=signature;local contact=e.contact;contact:Clear();contact:SetNumGeometries(1);contact:BeginGeometry(0,TRIANGLE_LIST)
 for _,id in ipairs(ids)do local b=e.world.buildings[id]
  if b.state=='complete'then
   local m=W.Definition(b);local x,z=W.Center(b);local width,depth=m.width*W.cell+.5,m.height*W.cell+.5
   for _,p in ipairs({{0,0},{0,1},{1,0},{1,0},{0,1},{1,1}})do
    contact:DefineVertex(Vector3(x+(p[1]-.5)*width,.003+W.BaseY(e.world,b),z+(p[2]-.5)*depth));contact:DefineNormal(Vector3(0,1,0));contact:DefineTexCoord(Vector2(p[1],p[2]))
   end
  end
 end
 contact:Commit();contact.material=assert(cache:GetResource('Material','scheme1/environment/ContactShadow.xml'))
end
local function showDeposit(e,r,prior)
 if prior and not prior.geology then e.removeInstance(prior.node);prior=nil end
 local w=e.world
 local b=r.boundBuildingId and w.buildings[r.boundBuildingId]
 local visible=Deposits.SectionVisible(r,b,w)and(not w.explored or w.explored[r.x..','..r.y])
 local q,max=r.quantity,r.initialQuantity
 if b then q,max=Binding.Amount(w,b)end
 local opts={visible=not not visible,quantity=q,initialQuantity=max,distant=e.distant,
  cutaway=b and e.cutawayId==b.id,showConstructionFrame=false,originY=W.Ground(w,r.x*W.cell,r.y*W.cell)}
 if not prior and not visible then return nil end
 local view=prior or Deposits.Create(e.scene,w,r,opts)
 local stage=b and b.site
 local signature=table.concat({b and b.id or 0,b and b.state or'',stage and stage.stage or'',stage and stage.cell or 0,
  q or 0,max or 0,tostring(opts.visible),tostring(opts.distant),tostring(opts.cutaway),w.heightRevision or 0,
  w.navigationRevision or 0,w.resourceRevision or 0,w.depositGround and w.depositGround.revision or 0},':')
 if signature~=view.signature then
  Deposits.Update(view,w,r,b,opts)
  view.signature=signature
 end
 return view
end
-- Soil and furrows share the same clipped parcel, with continuous world-space UVs.
local function fieldBeds(e)
 local w=e.world
 if w.nativeFlow and e.fieldNavRevision==w.navigationRevision and e.fieldFogRevision==w.fogRevision
    and e.fieldClipVersion==e.parcelClip.version and e.fieldHeightRevision==w.heightRevision and e.fieldBedSignature then return end
 e.fieldNavRevision,e.fieldFogRevision=w.navigationRevision,w.fogRevision
 local keys={};for key,f in pairs(e.world.fields)do
  if not e.world.explored or e.world.explored[key]then keys[#keys+1]=key..':'..f.kind end
 end;table.sort(keys);local signature=table.concat(keys,'|')..':'..(w.heightRevision or 0)
 if signature==e.fieldBedSignature and e.fieldClipVersion==e.parcelClip.version then return end
 e.fieldBedSignature,e.fieldClipVersion=signature,e.parcelClip.version;e.fieldHeightRevision=w.heightRevision
 if e.fieldBeds then e.fieldBeds:Remove()end
 local root=e.scene:CreateChild('ContinuousFarmland',LOCAL);e.fieldBeds=root
 local bed=root:CreateChild('Soil',LOCAL):CreateComponent('CustomGeometry');bed:BeginGeometry(0,TRIANGLE_LIST)
 local furrows=root:CreateChild('Furrows',LOCAL):CreateComponent('CustomGeometry');furrows:BeginGeometry(0,TRIANGLE_LIST)
 local emitted={}
 local function quad(mesh,x0,z0,x1,z1,y)
  emitted[mesh]=true
  for _,p in ipairs({{x0,z0},{x0,z1},{x1,z0},{x1,z0},{x0,z1},{x1,z1}})do
   mesh:DefineVertex(Vector3(p[1],y+W.Ground(w,p[1],p[2]),p[2]));mesh:DefineNormal(Vector3(0,1,0));mesh:DefineTexCoord(Vector2(p[1]/2.8,p[2]/2.8))
  end
 end
 local cell=W.cell
 for key,f in pairs(e.world.fields)do if not e.world.explored or e.world.explored[key]then
  local left,back=(f.x-.5)*cell,(f.y-.5)*cell
  for _,r in ipairs(Clip.Pieces(e.parcelClip,key))do
   local x0,z0,x1,z1=left+r[1]*cell,back+r[2]*cell,left+r[3]*cell,back+r[4]*cell
   quad(bed,x0,z0,x1,z1,.013)
   for i=-2,2 do
    local line=f.x*cell+i*cell/5
    local a,b=math.max(x0,line-.018),math.min(x1,line+.018)
    if a<b then quad(furrows,a,z0,b,z1,.015)end
   end
  end
 end end
 bed:Commit();bed.enabled=emitted[bed]==true;bed.castShadows=false
 if emitted[bed]then bed.material=A.Material({.30,.215,.125})end
 furrows:Commit();furrows.enabled=emitted[furrows]==true;furrows.castShadows=false
 if emitted[furrows]then furrows.material=A.Material({.265,.185,.108})end
end
function E.Update(e)
 local w=e.world;require('scheme1.HeightView').Update(e)
 local changed=Clip.Update(e.parcelClip,w)
 updateRoads(e,changed);updateContacts(e);require('scheme1.HeightView').Fog(e);fieldBeds(e)
 e.meadowOccupied=Space.Occupancy(w.spatial)
 for id,r in pairs(w.resources)do
  local view=e.resources[id]
  if w.nativeFlow and r.depositGeometryVersion==1 and Deposits.Profile(r) then
   e.resources[id]=showDeposit(e,r,view)
  else
  if not view then
   local kind
   if r.kind=='tree'then kind=r.id%2==0 and'oakTree'or'pineTree'
   elseif r.kind=='coal'then kind='coalRock'
   elseif r.kind=='iron'then kind='ironRock'
   elseif r.kind=='gold'then kind='goldRock'
   elseif r.kind=='stone'then kind='mineRock'end
   if kind then
    view={node=e.instance(kind,r.x*W.cell,0,r.y*W.cell,r.kind=='tree'and .78 or .8,r.id*37%360),kind=kind,initial=r.initialQuantity or r.quantity or 1}
    if r.kind=='tree'then view.stump=e.instance('stump',r.x*W.cell,0,r.y*W.cell,.7,0)end
    e.resources[id]=view
   end
  end
  if view then
   local hidden=w.explored and not w.explored[r.x..','..r.y]
   local scale
   if r.kind=='tree'then
    scale=r.removed and 0 or r.state=='stump'and 0 or r.state=='growing'and(.08+.70*math.min(1,(r.age or 0)/40)^.85)or .78
    if view.stump then local q=not hidden and not r.removed and scale==0 and .7 or 0;A.SetTransform(view.stump,nil,nil,Vector3(q,q,q))end
   else scale=(r.removed or r.depleted or(r.quantity or 0)<=0)and 0 or .45+.35*math.min(1,(r.quantity or 0)/math.max(1,view.initial))end
   if hidden then scale=0 end
   if r.kind=='tree' and view.canopyScale~=scale then view.canopyScale=scale;e.treeWork.revision=e.treeWork.revision+1 end
   if view.node then A.SetTransform(view.node,nil,nil,Vector3(scale,scale,scale))end
  end
  end
 end
 for id,view in pairs(e.resources)do if not w.resources[id]then
  if view.geology then Deposits.Destroy(view)end
  e.removeInstance(view.node);e.removeInstance(view.stump);e.resources[id]=nil
 end end
 for key,f in pairs(w.fields)do
  if f.kind~='wine'then CropFields.Update(e,key,f)else
  local view=e.fields[key]
  if view and view.kind~=f.kind then for _,crop in ipairs(view.crops or{view.crop})do e.removeInstance(crop)end;e.removeInstance(view.soil);e.fields[key]=nil;view=nil end
  if not view then
   view={kind=f.kind,crops={}}
   local offsets=f.kind=='wine'and{{-.88,0},{0,0},{.88,0}}or{{-.72,-.72},{.72,-.72},{-.72,.72},{.72,.72},{0,0}}
   for _,at in ipairs(offsets)do view.crops[#view.crops+1]=e.instance(f.kind=='wine'and'vinePatch'or'wheatPatch',f.x*W.cell+at[1],cropBurialY-cropBaseTop*.65,f.y*W.cell+at[2],.65,0)end
   view.crop=view.crops[1];e.fields[key]=view
  end
  if view.crop then
   local scale=f.stage=='bare'and 0 or f.stage=='growing'and(.15+.5*math.min(1,(f.age or 0)/180))or .65
   if w.explored and not w.explored[key]then scale=0 end
   if view.scale~=scale then
    view.scale=scale
    for _,crop in ipairs(view.crops or{view.crop})do
     local p=crop.position
     local localY=cropBurialY-cropBaseTop*scale
     e.heightOffsets[crop]=localY
     crop.position=Vector3(p.x,localY+W.Ground(w,p.x,p.z),p.z)
     crop.scale=Vector3(scale,scale,scale)
    end
   end
  end
 end end
 for key,view in pairs(e.fields)do if not w.fields[key]then for _,crop in ipairs(view.crops or{view.crop})do e.removeInstance(crop)end;e.removeInstance(view.soil);e.fields[key]=nil end end
end
return E
