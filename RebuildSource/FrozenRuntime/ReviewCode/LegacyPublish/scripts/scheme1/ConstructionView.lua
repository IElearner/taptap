-- Presentation only: preparation, installed work and delivered stock are separate.
local A=require('scheme1.Assets')
local C=require('reborn.Catalog')
local W=require('scheme1.World')
local rules=require('data.ConstructionRules')
local receiving=require('data.ConstructionReceiving')
local Ranges=require('scheme1.ConstructionRanges')
local profiles=require('data.ConstructionV2')
local V={}
local material
local function atlasMaterial()
 if not material then
  material=assert(cache:GetResource('Material','scheme1-v3/shared/Materials/TimberAndStone.xml')):Clone()
  material:SetTechnique(0,cache:GetResource('Technique','Techniques/DiffNormal.xml'))
  material:SetShaderParameter('MatSpecColor',Variant(Vector4(.02,.02,.02,8)))
 end
 return material
end
local faces={
 {{0,0,1},{{-.5,-.5,.5},{.5,-.5,.5},{.5,.5,.5},{-.5,.5,.5}}},
 {{0,0,-1},{{.5,-.5,-.5},{-.5,-.5,-.5},{-.5,.5,-.5},{.5,.5,-.5}}},
 {{1,0,0},{{.5,-.5,.5},{.5,-.5,-.5},{.5,.5,-.5},{.5,.5,.5}}},
 {{-1,0,0},{{-.5,-.5,-.5},{-.5,-.5,.5},{-.5,.5,.5},{-.5,.5,-.5}}},
 {{0,1,0},{{-.5,.5,-.5},{-.5,.5,.5},{.5,.5,.5},{.5,.5,-.5}}},
 {{0,-1,0},{{-.5,-.5,.5},{-.5,-.5,-.5},{.5,-.5,-.5},{.5,-.5,.5}}},
}
local swatches={wood=0,oak=1,beam=3,stone=10,iron=29,dirt=43}
-- Original V3 metric atlas. Batch a site's fixed pieces into two draws,
-- keeping shadow-casting framing separate from ground and survey markings.
local batches=setmetatable({},{__mode='k'})
local function emit(g,node,size,swatch)
 local tile=swatches[swatch]or 0;local col,row=tile%8,math.floor(tile/8)
 local uv={{.06,.94},{.94,.94},{.94,.06},{.06,.06}}
 local rotation=node.rotation;local position=node.position
 for _,face in ipairs(faces)do
  for _,i in ipairs({1,2,3,1,3,4})do local q=face[2][i]
   g:DefineVertex(position+rotation*Vector3(q[1]*size[1],q[2]*size[2],q[3]*size[3]))
   g:DefineNormal(rotation*A.V(face[1]));g:DefineTexCoord(Vector2((col+uv[i][1])/8,(row+uv[i][2])/8))
  end
 end
end
local function finishGeometry(g,shadow)
 g:GenerateTangents();g:Commit();g.material=atlasMaterial();g.castShadows=shadow
end
function V.BeginBlocks(parent)batches[parent]={}end
function V.EndBlocks(parent)
 local list=batches[parent];if not list then return end
 for _,shadow in ipairs({true,false})do
  local g
  for _,entry in ipairs(list)do if entry.shadow==shadow then
   if not g then
    local node=parent:CreateChild(shadow and'ConstructionSolid'or'ConstructionGround',LOCAL)
    g=node:CreateComponent('CustomGeometry');g:BeginGeometry(0,TRIANGLE_LIST)
   end
   emit(g,entry.node,entry.size,entry.swatch);entry.node:Remove()
  end end
  if g then finishGeometry(g,shadow)end
 end
 batches[parent]=nil
end
function V.Block(parent,name,p,size,swatch,shadow)
 local node=parent:CreateChild(name,LOCAL);node.position=A.V(p)
 local list=batches[parent]
 if list then list[#list+1]={node=node,size=size,swatch=swatch,shadow=shadow~=false}
 else
  local g=node:CreateComponent('CustomGeometry');g:BeginGeometry(0,TRIANGLE_LIST)
  local localNode={position=Vector3(0,0,0),rotation=Quaternion()}
  emit(g,localNode,size,swatch);finishGeometry(g,shadow~=false)
 end
 return node
end
function V.ShouldShowBuilding(b)return b.state=='complete'end
local function inventory(w,b)
 local account=w.book and w.book.accounts['b:'..b.id]
 return w.nativeFlow and b.inventory or account and account.stock or{}
end
function V.Snapshot(w,b)
 local site=b.site or{};local required=b.required or{};local stock=inventory(w,b)
 local wood=required.wtTimber or 0;local stone=required.wtStone or 0
 local effort=site.effort or 0;local unit=rules.reservePerMaterial
 local installed=effort
 if site.spent and site.reserve~=nil then
  local paid=((site.spent.wtTimber or 0)+(site.spent.wtStone or 0))*unit
  installed=math.min(effort,math.max(0,paid-site.reserve))
 end
 local progress=math.min(1,installed/math.max(1,(wood+stone)*unit))
 return {stage=b.state=='complete'and'complete'or(site.stage or'prepare'),
  preparedCells=math.max(0,(site.cell or 1)-1),activeCell=site.cell or 1,preparedMap=site.preparedMap,digMap=site.digMap,preparationSignature=site.preparationSignature,
  digProgress=math.min(1,(site.ticks or 0)/(rules.prepareHitsPerTile*rules.prepareHitTicks)),
  progress=progress,woodProgress=math.min(1,effort/math.max(1,wood*unit)),
  stoneProgress=math.max(0,math.min(1,(effort-wood*unit)/math.max(1,stone*unit))),
  stock={wtTimber=stock.wtTimber or 0,wtStone=stock.wtStone or 0},
  spent={wtTimber=(site.spent or{}).wtTimber or 0,wtStone=(site.spent or{}).wtStone or 0},
  effort=effort,reserve=site.reserve or 0,requiredWood=wood,requiredStone=stone}
end
-- Permanent construction pieces have the same local origins and materials as the
-- finished house. The source construction account controls all stage changes.
function V.Stage(b,state,profile)
 if b.state=='complete'then return #profile.stages end
 if state.stage~='build' or state.progress<=0 then return 0 end
 -- A first strike does not install the entire plinth at once.
 local first=math.min(.025,((profile.stages[2]or{}).threshold or .05)*.5)
 if state.progress<first then return 0 end
 local count=0
 for i,stage in ipairs(profile.stages)do
  if state.progress<stage.threshold then break end
  count=i
 end
 return count
end
function V.IsWorkingCrew(crew)
 if crew.working~=nil then return crew.working end
 return crew.phase=='windup'or crew.phase=='recover'or(crew.phase==nil and(crew.ticks or 0)>0)
end
local function removeAssembly(view)
 if not view.assembly then return end
 local models={}
 for _,part in ipairs(view.parts)do models[part.source.name]=true end
 view.assembly:Remove();view.assembly=nil;view.parts=nil;view.assemblyPath=nil;view.assemblyStage=nil
 for path in pairs(models)do cache:ReleaseResource('Model',path,false)end
end
local variantPath={near='prefab',far='lodPrefab',boundNear='boundPrefab',boundFar='boundLodPrefab'}
function V.AssemblyVariant(b)return b.boundDepositId and'boundNear'or'near'end
local function shell(view,b,state,distant)
 local profile=assert(profiles[b.type],'missing construction assembly '..b.type)
 local level=V.Stage(b,state,profile)
 state.assemblyStage=level;state.assemblyCount=#profile.stages
 state.assemblyName=level>0 and profile.stages[level].name or nil
 if level==0 then removeAssembly(view);return 0 end
 -- Decimated exterior triangles bridge several courses and leave floating faces
 -- when revealed in prefixes. Unfinished sites retain the real masonry pieces;
 -- completed buildings still use the normal exterior LOD and batching.
 local variant=V.AssemblyVariant(b)
 local path=profile[variantPath[variant]]
 if view.assemblyPath~=path then
  removeAssembly(view)
  local assembly=A.Prefab(view.scene,assert(path),view.root,'BuildingAssembly')
  local okay,parts=pcall(Ranges.Bind,assembly,assert(profile.variants[variant]),#profile.stages)
  if not okay then assembly:Remove();error(parts)end
  view.assembly=assembly;view.parts=parts;view.assemblyPath=path
 end
 -- Inspection/visibility refreshes must retain this instance's partial model,
 -- even when the authoritative construction stage has not changed.
 Ranges.Install(view.parts,level);view.assemblyStage=level
 return level
end
local function layout(view,b)
 local l=view.world and view.world.nativeFlow and view.world.spatial.buildings[b.id].layout or C.Layout(b)
 if l.groundworkCells then l={cells=l.groundworkCells,door=l.door}end
 local cx,cz=W.Center(b);local inside={};local vertices={};local edges={};local cells={}
 for _,p in ipairs(l.cells)do inside[p.x..','..p.y]=true end
 local function corner(x,z)
  local key=string.format('%.4f,%.4f',x,z)
  if not vertices[key]then vertices[key]={x=x,z=z}end
 end
 for _,p in ipairs(l.cells)do
  local x=(b.x+p.x)*W.cell-cx;local z=(b.y+p.y)*W.cell-cz;cells[#cells+1]={x=x,z=z,door=p.x==l.door.x and p.y==l.door.y}
  for _,d in ipairs({{0,-1},{1,0},{0,1},{-1,0}})do if not inside[(p.x+d[1])..','..(p.y+d[2])]then
   local horizontal=d[1]==0;local ex=x+d[1]*W.cell*.5;local ez=z+d[2]*W.cell*.5
   local ax,bx=ex,ex;local az,bz=ez,ez
   if horizontal then ax=ex-W.cell*.5;bx=ex+W.cell*.5 else az=ez-W.cell*.5;bz=ez+W.cell*.5 end
   edges[#edges+1]={x=ex,z=ez,horizontal=horizontal,ax=ax,az=az,bx=bx,bz=bz,
    insideX=x,insideZ=z,door=p.x==l.door.x and p.y==l.door.y}
   corner(ax,az);corner(bx,bz)
  end end
 end
 view.root.position=view.parent and Vector3(0,0,0) or Vector3(cx,0,cz);view.cells=cells;view.edges=edges;view.corners={}
 for _,key in ipairs(C.Keys(vertices))do view.corners[#view.corners+1]=vertices[key]end
 local storage={}
 for _,cell in ipairs(cells)do if not cell.door then storage[#storage+1]=cell end end
 view.stockCells={storage[1] or cells[1],storage[#storage] or cells[#cells]};view.centerX=cx;view.centerZ=cz
 view.entrance=b.nativePlacement and b.nativePlacement.entrance or{x=b.x+l.door.x,y=b.y+l.door.y+1}
end
function V.Create(scene,w,b,parent)
 local view={scene=scene,world=w,receiving=receiving[b.type],parent=parent,root=(parent or scene):CreateChild('Construction_'..b.id,LOCAL),signature='',audit={},cells={},edges={},corners={},stockCells={}}
 if view.receiving then
  local wareIds={timber='wtTimber',stone='wtStone'}
  view.floorSupports={wtTimber={},wtStone={}}
  for _,support in ipairs(profiles[b.type].receivingFloors)do
   local ware=assert(wareIds[support.ware])
   view.floorSupports[ware][support.lane]=support
  end
 end
 layout(view,b)
 view.ground=view.root:CreateChild('PreparedSiteGround',LOCAL)
 view.dressing=view.root:CreateChild('SiteDressing',LOCAL);return view
end
local function entranceFlag(view,w)
 if view.flagHeightRevision==w.heightRevision and view.entranceFlag then return end
 local at=view.entrance;local x,z=at.x*W.cell+.48,at.y*W.cell
 local height=W.Ground(w,x,z)-(view.parent and view.parent.worldPosition.y or 0)
 local position={x-view.centerX,height,z-view.centerZ}
 if view.entranceFlag then view.entranceFlag.position=A.V(position)
 else view.entranceFlag=A.EntranceFlag(view.root,position,true)end
 view.flagHeightRevision=w.heightRevision
end
local function preparedGround(view,state)
 -- Groundwork belongs to the real site, not to the near-detail LOD. The far
 -- shell deliberately omits interiors, including some finished floor faces.
 local signature=table.concat({state.stage,state.preparedCells,state.activeCell,math.floor(state.digProgress*4),state.preparationSignature or''},':')
 if view.groundSignature==signature then return end
 view.groundSignature=signature;view.ground:RemoveAllChildren()
 V.BeginBlocks(view.ground)
 for i,p in ipairs(view.cells)do
  if state.stage=='build'or(state.preparedMap and state.preparedMap[i]or not state.preparedMap and i<=state.preparedCells)then
   -- Adjacent prepared cells meet exactly, without a grass lattice between
   -- them. Keep the original top height below the installed native floors.
   V.Block(view.ground,'PreparedGround_'..i,{p.x,-.015,p.z},{W.cell,.08,W.cell},'dirt',false)
  elseif(state.digMap and(state.digMap[i]or 0)>0)or not state.digMap and i==state.activeCell and state.digProgress>0 then
   V.Block(view.ground,'ActiveExcavation',{p.x,.013,p.z},{W.cell*.92,.024,W.cell*.92*(state.digMap and state.digMap[i]or state.digProgress)},'dirt',false)
  end
 end
 V.EndBlocks(view.ground)
end
local function stock(view,ware,count,index)
 local cell=view.stockCells[index];local prop=ware=='wtTimber'and'plank'or'stone';local def=A.PropDefinition(prop)
 local scale=ware=='wtTimber'and .62 or .85;local height=(def.dimensions or def.size or{1,.2,1})[2]*scale
 for i=1,count do
  local node=A.Prop(view.scene,prop,view.dressing)
  if node then
   local offset=(i-1)%3;local layer=math.floor((i-1)/3)
   node.name='Delivered_'..ware..'_'..i;node.scale=Vector3(scale,scale,scale)
   local side=index==1 and -1 or 1
   local x,z=cell.x+side*W.cell*.31,cell.z+side*W.cell*.26+(offset-1)*.24
   local y=.035
   local apron=view.receiving and view.receiving[ware]
   if apron then
    x,z=apron.pile[1],apron.pile[3]-offset*.24
    local support=assert(view.floorSupports[ware][offset+1])
    if view.audit.assemblyStage>=support.stage then y=support.point[2] end
   end
   node.position=Vector3(x,y+layer*height,z)
  end
 end
end
function V.Update(view,w,b,time,distant)
 local state=V.Snapshot(w,b);state.contacts=view.contacts or{};view.audit=state
 if V.ShouldShowBuilding(b)then
  if view.signature~='complete'then view.root:RemoveAllChildren();view.signature='complete'end
  state.contacts={};view.contacts={};view.root:SetEnabled(false);return true
 end
 view.root:SetEnabled(true)
 entranceFlag(view,w)
 local level=shell(view,b,state,distant)
 preparedGround(view,state)
 local spots={};for _,id in ipairs(C.Keys((b.site or{}).crew or{}))do
  local crew=b.site.crew[id];local spot=V.IsWorkingCrew(crew)and crew.spot;if spot then spots[#spots+1]=id..':'..spot.x..','..spot.y..','..spot.direction end
 end
 -- Rebuild loose stacks only when the floor beneath an occupied lane is installed.
 local installedPiles=0
 if view.receiving then
  for _,ware in ipairs({'wtTimber','wtStone'})do
   local apron=view.receiving[ware]
   if apron then
    for i=1,math.min(3,state.stock[ware])do
     if level>=view.floorSupports[ware][i].stage then installedPiles=installedPiles+1 end
    end
   end
  end
 end
 local signature=table.concat({state.stage,state.preparedCells,math.floor(state.digProgress*4),state.preparationSignature or'',tostring(level>0),installedPiles,tostring(not not distant),state.stock.wtTimber,state.stock.wtStone,table.concat(spots,';')},':')
 if signature==view.signature then return false end
 view.signature=signature;local dress=view.dressing;dress:RemoveAllChildren();view.contacts={};state.contacts=view.contacts
 if distant and level>0 then return false end
 V.BeginBlocks(dress)
 for i,p in ipairs(view.cells)do
  local prepared=state.stage=='build'or(state.preparedMap and state.preparedMap[i]or not state.preparedMap and i<=state.preparedCells)
  if prepared then
   for q=1,3 do V.Block(dress,'CompactedFurrow',{p.x-W.cell*.36+(q-1)*W.cell*.36,.028,p.z},{.025,.009,W.cell*.88},'beam',false)end
  end
 end
 for _,p in ipairs(view.corners)do
  V.Block(dress,'SurveyStake',{p.x,.23,p.z},{.065,.46,.065},'oak')
  V.Block(dress,'StakeMark',{p.x,.39,p.z},{.11,.04,.08},'stone',false)
 end
 for _,e in ipairs(view.edges)do
  if not e.door then V.Block(dress,'SettingOutLine',{e.x,.13,e.z},e.horizontal and{W.cell,.018,.018}or{.018,.018,W.cell},'oak',false)end
 end
 if state.stage=='build'then
  local facing={N={0,-1},S={0,1},E={1,0},W={-1,0}}
  state.contacts={}
  for _,id in ipairs(C.Keys((b.site or{}).crew or{}))do
   local crew=b.site.crew[id];local spot=V.IsWorkingCrew(crew)and crew.spot;local d=spot and facing[spot.direction]
   if d then
    local x=(spot.x+d[1]*.5)*W.cell-view.centerX;local z=(spot.y+d[2]*.5)*W.cell-view.centerZ
    local horizontal=d[1]==0
    local width=.90
    for _,edge in ipairs(view.edges)do
     if edge.door and math.abs(edge.x-x)<.01 and math.abs(edge.z-z)<.01 then width=.28;break end
    end
    V.Block(dress,'WorkingFormRail',{x,.90,z},horizontal and{width,.12,.10}or{.10,.12,width},'oak')
    for _,side in ipairs({-1,1})do
     V.Block(dress,'WorkingFormSupport',{x+(horizontal and side*width*.36 or 0),.45,z+(horizontal and 0 or side*.36)},{.075,.90,.075},'beam')
    end
    state.contacts[#state.contacts+1]={workerId=id,position={x+view.centerX,.90,z+view.centerZ},direction=spot.direction}
   end
  end
 end
 V.EndBlocks(dress);view.contacts=state.contacts
 stock(view,'wtTimber',state.stock.wtTimber,1);stock(view,'wtStone',state.stock.wtStone,2)
 return false
end
function V.Destroy(view)if view and view.root then removeAssembly(view);view.root:Remove()end end
return V
