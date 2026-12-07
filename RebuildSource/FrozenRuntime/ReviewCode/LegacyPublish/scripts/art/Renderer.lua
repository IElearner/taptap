-- Original world art, aligned to KaM's 40px unrotated map plane.
local D=require('data.Definitions')
local P=require('art.Draw')
local T=require('art.Terrain')
local B=require('art.Building')
local Actors=require('art.Actors')
local E=require('sim.Exploration')
local UnitVisuals=require('sim.UnitVisuals')
local Motion=require('art.Motion')
local Theme=require('art.MapTheme')
local BridgeArt=require('art.BridgeArt')
local FloorFlora=require('art.FloorFlora')
local R={ProjectionVersion='kam-axis40-height-v1',CellSize=40}
local function house(b)
 local d=D.houses[b.type]
 if b.geometryVersion==31 or b.geometryVersion==32 or b.geometryVersion==34 or b.geometryVersion==43 then
  local layout=require('reborn.Catalog').Layout(b)
  return setmetatable({width=layout.width,height=layout.height,entrance={x=layout.door.x,y=layout.door.y+1}},{__index=d})
 end
 if b.type=='htSawmill'and(b.geometryVersion==30 or not b.id)then return setmetatable({width=6,height=2,entrance={x=2,y=2}},{__index=d})end
 if b.type=='htWoodcutters'and(b.geometryVersion==23 or not b.id)then return setmetatable({width=6,height=3,entrance={x=2,y=3}},{__index=d})end
 if b.type=='htWoodcutters'and b.geometryVersion==18 then return setmetatable({width=6,height=3,entrance={x=3,y=3}},{__index=d})end
 return d
end
local function zoom(view)return math.max(.04,math.min(3,view.zoom or 1))end
function R.Resize(view,width,height)view.width=math.max(1,width);view.height=math.max(1,height)end
function R.Create()
 local g=GetGraphics();local dpr=math.max(.5,g:GetDPR())
 local view={vg=nvgCreate(0),fontId=-1,width=g:GetWidth()/dpr,height=g:GetHeight()/dpr,dpr=dpr,cameraX=0,cameraY=0,zoom=1,initialized=false,disposed=false,left=0,top=56,drawHud=nil,artImages={}}
 assert(view.vg,'NanoVG context creation failed')
 view.fontId=nvgCreateFont(view.vg,'reborn-pixel','Fonts/Reborn/FusionPixel-12px-Prop-zh_hans.ttf')
 view.project=function(x,y,z)return R.WorldToScreen(view,x,y,z)end
 view.flatProject=function(x,y,z)return R.FlatWorldToScreen(view,x,y,z)end
 return view
end
function R.HeightAt(view,x,y)return T.HeightAt(view.world,x,y)end
function R.FlatWorldToScreen(view,x,y,z)
 local k=40*zoom(view);local cx=(view.left or 0)+(view.cameraViewportWidth or view.viewportWidth or view.width)*.5;local cy=(view.top or 56)+(view.cameraViewportHeight or view.viewportHeight or view.height-120)*.5
 return cx+(x-view.cameraX)*k,cy+(y-view.cameraY-(z or 0))*k
end
function R.WorldToScreen(view,x,y,z)return R.FlatWorldToScreen(view,x,y,(z or 0)+R.HeightAt(view,x,y))end
function R.ScreenToWorld(view,sx,sy)
 local k=40*zoom(view);local cx=(view.left or 0)+(view.cameraViewportWidth or view.viewportWidth or view.width)*.5;local cy=(view.top or 56)+(view.cameraViewportHeight or view.viewportHeight or view.height-120)*.5
 local x=view.cameraX+(sx-cx)/k;local flatY=view.cameraY+(sy-cy)/k
 if view.world and view.world.groundLevels then local y,cliff=require('reborn.Geography').UnprojectY(view.world,x,flatY);return x,y,cliff end
 if not(view.world and view.world.heightMap)then return x,flatY end
 -- Same piecewise-bilinear height surface as terrain. At fixed X, each node
 -- row is a linear segment; choose the frontmost valid surface at folds.
 local best=nil;local h=math.max(8,view.maxTerrainHeight or 0)
 local low=math.max(.5,math.floor(flatY-h)-1);local high=math.min(view.world.height+.5,math.ceil(flatY+h)+1)
 for j=math.floor(low+.5),math.ceil(high+.5)-1 do
  local y0=j-.5;local y1=j+.5;local a=y0-R.HeightAt(view,x,y0);local b=y1-R.HeightAt(view,x,y1)
  if math.abs(b-a)>1e-10 then
   local t=(flatY-a)/(b-a);if t>=-1e-9 and t<=1+1e-9 then best=y0+math.max(0,math.min(1,t))end
  end
 end
 return x,best or flatY
end
local function tile(view,x,y,c,inset)
 local q=inset or .5;local a,b=view.project(x-q,y-q);local d,e=view.project(x+q,y-q);local f,g=view.project(x+q,y+q);local h,i=view.project(x-q,y+q)
 P.Poly(view.vg,{a,b,d,e,f,g,h,i},c)
end
-- Build screen-space protection once, then query only nearby bins per tree.
-- The original sprite's bottom 16px contain the trunk/root; only its canopy fades.
local function canopyProtection(view,w,state,draw,left,top,vw,vh)
 local bins={};local cell=96
 local function add(x1,y1,x2,y2,depth)
  if x2<left or x1>left+vw or y2<top or y1>top+vh then return end
  x1=math.max(left,x1);y1=math.max(top,y1);x2=math.min(left+vw,x2);y2=math.min(top+vh,y2)
  local rect={x1=x1,y1=y1,x2=x2,y2=y2,depth=depth}
  for yy=math.floor(y1/cell),math.floor(y2/cell)do for xx=math.floor(x1/cell),math.floor(x2/cell)do
   local key=xx..':'..yy;local bin=bins[key]or{};bins[key]=bin;bin[#bin+1]=rect
  end end
 end
 local z=view.zoom
 for _,item in ipairs(draw)do if item.kind=='unit'then
  local u=item.entity
  if UnitVisuals.IsVisible(w,u)and not u.hidden and not u.inside and u.visible~=false and(not u.inBuildingId or item.position or u.inDoorway)and Actors.Resolve(u,w).visible then
   local pos=item.position or u;local x,y=view.project(pos.x,pos.y)
   add(x-18*z,y-40*z,x+18*z,y+3*z,item.depth)
  end
 end end
 local b=(w.buildings or{})[state.selectedBuildingId or state.selectedId]
 if b and b.state~='destroyed' then
  local d=house(b);local x1,y1,x2,y2
  if d then for _,xx in ipairs({b.x-.5,b.x+d.width-.5})do for _,yy in ipairs({b.y-.5,b.y+d.height-.5})do
   local x,y=view.project(xx,yy);local _,roof=view.project(xx,yy,3.3)
   x1=x1 and math.min(x1,x)or x;y1=y1 and math.min(y1,roof)or roof
   x2=x2 and math.max(x2,x)or x;y2=y2 and math.max(y2,y)or y
  end end;add(x1,y1,x2,y2,b.y-.5)end
 end
 return function(x,y,z,depth)
  local native=Theme.Active(w)
  local x1,y1,x2,y2=x-(native and 52 or 32)*z,y-(native and 104 or 78)*z,x+(native and 52 or 32)*z,y-(native and 20 or 14)*z
  for yy=math.floor(y1/cell),math.floor(y2/cell)do for xx=math.floor(x1/cell),math.floor(x2/cell)do
   local bin=bins[xx..':'..yy]
   if bin then for _,r in ipairs(bin)do
    if depth>r.depth and x1<r.x2 and x2>r.x1 and y1<r.y2 and y2>r.y1 then return true end
   end end
  end end
  return false
 end
end
local function resource(view,r,w,protected)
 if r.removed then return end
 local asset,id=Theme.Node(w,r)
 if asset then
  local wx,wy=Theme.Position(r);local x,y=view.project(wx,wy);local z=view.zoom;local left,top=x-64*z,y-120*z
  local box=asset.bbox
  view.resourcePickRects[#view.resourcePickRects+1]={node=r,x1=left+box[1]*z,y1=top+box[2]*z,x2=left+box[3]*z,y2=top+box[4]*z}
  if view.selectedResourceId==r.id then
   nvgBeginPath(view.vg);nvgEllipse(view.vg,x,y,14*z,6*z);nvgStrokeColor(view.vg,P.Color({235,204,126}));nvgStrokeWidth(view.vg,math.max(1,z));nvgStroke(view.vg)
  end
  local tree=id=='conifer'or id=='broadleaf'
  if tree and protected and protected(x,y,z,wy)then
   nvgSave(view.vg);nvgIntersectScissor(view.vg,left,top,128*z,100*z)
   P.Sprite(view,asset.path,left,top,128*z,128*z,.22,asset.bbox);nvgRestore(view.vg)
   nvgSave(view.vg);nvgIntersectScissor(view.vg,left,top+100*z,128*z,28*z)
   P.Sprite(view,asset.path,left,top,128*z,128*z,nil,asset.bbox);nvgRestore(view.vg)
  else P.Sprite(view,asset.path,left,top,128*z,128*z,nil,asset.bbox)end
  return
 end
 if r.depleted or r.removed then return end
 local x,y=R.WorldToScreen(view,r.x or 0,r.y or 0);local z=view.zoom
 local kind=tostring(r.kind or r.type or ''):lower()
 if kind:find('tree') or kind:find('wood') then
  if r.state=='stump' then
   P.Rect(view.vg,x-6*z,y-4*z,12*z,4*z,{105,78,43});P.Rect(view.vg,x-5*z,y-5*z,10*z,2*z,{171,138,77});return
  end
  if r.quantity==0 and r.state~='growing' then return end
  local growth=r.state=='growing' and math.max(.18,math.min(1,(r.age or 1)/(D.constants.TREE_AGE_FULL or 40)))or 1
  z=z*growth
  local variant=(r.id or math.floor((r.x or 0)*3+(r.y or 0)*7))%3
  local path='art/terrain/tree_'..variant..'.png'
  if protected and protected(x,y,z,r.y or 0)then
   -- Intersect the existing viewport clip; redraw the exact original pixels.
   nvgSave(view.vg);nvgIntersectScissor(view.vg,x-32*z,y-78*z,64*z,64*z)
   P.Sprite(view,path,x-32*z,y-78*z,64*z,80*z,.22);nvgRestore(view.vg)
   nvgSave(view.vg);nvgIntersectScissor(view.vg,x-32*z,y-14*z,64*z,16*z)
   P.Sprite(view,path,x-32*z,y-78*z,64*z,80*z);nvgRestore(view.vg)
  else P.Sprite(view,path,x-32*z,y-78*z,64*z,80*z)end
 elseif r.amount==0 or r.quantity==0 then return
 elseif kind:find('fish') then P.Line(view.vg,x-5*z,y,x+5*z,y-2*z,{160,204,203},2*z)
 -- All minerals are drawn on the terrain surface by Terrain.Draw.

 end
end
local function decoration(view,d,w)
 local a=Theme.Decoration(w,d);if not a then return end
 local x,y=view.project(d.x+(d.offsetX or 0)/40,d.y+(d.offsetY or 0)/40);local z=view.zoom
 P.Sprite(view,a.path,x-64*z,y-120*z,128*z,128*z,nil,a.bbox)
end
function R.Render(view,w,state)
 if view.disposed then return end
 state=state or {};view.world=w
 view.resourcePickRects={};view.selectedResourceId=state.selectedResourceId
 view.actorSelection={};view.actorSelectionState=state
 for _,id in ipairs(state.selectedUnits or{})do view.actorSelection[id]=true end
 local g=GetGraphics();view.dpr=math.max(.5,g:GetDPR());R.Resize(view,g:GetWidth()/view.dpr,g:GetHeight()/view.dpr)
 local hudModel=require('reborn.RenderLayout').Layout(view,w,state)
 if state.startMenu or state.cloudSavesOpen or state.slotsOpen then
  -- Opaque full-screen menus do not need the village drawn underneath them.
  nvgBeginFrame(view.vg,view.width,view.height,view.dpr)
  P.Rect(view.vg,0,0,view.width,view.height,{27,39,34})
  view.hudRenderModel=hudModel;if view.drawHud then view.drawHud(view,w,state)end;view.hudRenderModel=nil
  nvgEndFrame(view.vg);return
 end
 local frame=hudModel.viewport
 local left,top,vw,vh=0,56,view.width,math.max(1,view.height-120)
 if frame then left,top,vw,vh=frame.x,frame.y,math.max(1,frame.w),math.max(1,frame.h)end
 view.left=left;view.top=top;view.viewportWidth=vw;view.viewportHeight=vh
 view.cameraViewportWidth=hudModel.cameraViewport and hudModel.cameraViewport.w or vw
 view.cameraViewportHeight=hudModel.cameraViewport and hudModel.cameraViewport.h or vh
 if not view.initialized then
  local minX,maxX,minY,maxY
  local function include(x,y,z)
   local px,py=x*40,(y-T.HeightAt(w,x,y)-(z or 0))*40
   minX=minX and math.min(minX,px)or px;maxX=maxX and math.max(maxX,px)or px
   minY=minY and math.min(minY,py)or py;maxY=maxY and math.max(maxY,py)or py
  end
  for _,b in pairs(w.buildings or{})do if b.state~='destroyed'and b.team~='enemy'then local d=house(b)
   for _,xx in ipairs({b.x-.5,b.x+d.width-.5})do for _,yy in ipairs({b.y-.5,b.y+d.height-.5})do include(xx,yy,0);include(xx,yy,2.2)end end
  end end
  for _,u in pairs(w.units or{})do if u.alive and(u.team or'player')~='enemy'then include(u.x,u.y,0);include(u.x,u.y,.85)end end
  if minX then
   view.zoom=math.max(.55,math.min(1,(view.cameraViewportWidth-48)/math.max(1,maxX-minX),(view.cameraViewportHeight-40)/math.max(1,maxY-minY)))
   view.cameraX=(minX+maxX)/80;view.cameraY=(minY+maxY)/80
  else view.cameraX=w.width*.5;view.cameraY=w.height*.5 end
  view.initialized=true
 end
 view.zoom=zoom(view)
 if w.fixedMap then
  local cw=(w.buildingTownReview or w.buildingAnimationReview)and(view.cameraViewportWidth or vw)or vw
  local ch=(w.buildingTownReview or w.buildingAnimationReview)and(view.cameraViewportHeight or vh)or vh
  local hx,hy=cw/(80*view.zoom),ch/(80*view.zoom)
  view.cameraX=w.width<=hx*2 and(w.width+1)/2 or math.max(.5+hx,math.min(w.width+.5-hx,view.cameraX))
  view.cameraY=w.height<=hy*2 and(w.height+1)/2 or math.max(.5+hy,math.min(w.height+.5-hy,view.cameraY))
 end
 nvgBeginFrame(view.vg,view.width,view.height,view.dpr)
 P.Rect(view.vg,0,0,view.width,view.height,{42,57,38})
 nvgSave(view.vg);nvgScissor(view.vg,left,top,vw,vh)
 if w.fixedMap then
  local mx,my=view.flatProject(.5,.5);nvgIntersectScissor(view.vg,mx,my,w.width*40*view.zoom,w.height*40*view.zoom)
 end
 local x1,y1=R.ScreenToWorld(view,left-80,top-100);local x2,y2=R.ScreenToWorld(view,left+vw+80,top+vh+160)
 local minX=math.max(1,math.floor(math.min(x1,x2))-2);local maxX=math.min(w.width,math.ceil(math.max(x1,x2))+2)
 local minY=math.max(1,math.floor(math.min(y1,y2))-5);local maxY=math.min(w.height,math.ceil(math.max(y1,y2))+5)
 view.terrainGrid=state.gridMode
 local landscape=w.groundLevels and require(w.fixedMap and'art.FixedLandscapeV8'or(w.mapArtVersion or 0)>=6 and'art.LandscapeV7'or'art.LandscapeV5')
 T.Draw(view,w,minX,maxX,minY,maxY)
 require('art.StoneRoadSurface').DrawPlans(view,w)
 local floraCached=FloorFlora.Draw(view,w,require('reborn.Space').Occupancy(w.spatial))
 BridgeArt.Decks(view,w)
 if state.gridMode and not w.groundLevels then
  for yy=minY,maxY do for xx=minX,maxX do
   local a,b=view.project(xx-.5,yy-.5);local c,d=view.project(xx+.5,yy-.5);local e,f=view.project(xx-.5,yy+.5)
   P.Line(view.vg,a,b,c,d,{221,217,179,65},math.max(.5,view.zoom));P.Line(view.vg,a,b,e,f,{221,217,179,65},math.max(.5,view.zoom))
  end end
 end
 local draw=BridgeArt.Items(w)
 if landscape then for _,item in ipairs(landscape.Items(w,minY,maxY))do draw[#draw+1]=item end end
 local function buildingVisible(b)
  if b.team~='enemy'then return true end
  for _,cell in ipairs(require('sim.Navigation').Footprint(b))do if E.IsVisible(w,cell.x,cell.y)then return true end end
  return false
 end
 for _,b in pairs(w.buildings or{})do if buildingVisible(b)and b.state~='destroyed'and b.x>=minX-8 and b.x<=maxX+8 and b.y>=minY-8 and b.y<=maxY+8 then for _,item in ipairs(B.Items(b))do draw[#draw+1]=item end end end
 for _,r in pairs(w.resources or{})do if r.x>=minX-3 and r.x<=maxX+3 and r.y>=minY-3 and r.y<=maxY+3 and E.IsExplored(w,r.x,r.y)then draw[#draw+1]={kind='resource',entity=r,depth=(r.y or 0)+(r.artOffsetY or 0)/40}end end
 if floraCached then
  for _,item in ipairs(view.floraVisibleItems or{})do draw[#draw+1]=item end
 elseif w.decorations then
  local occupied=require('reborn.Space').Occupancy(w.spatial)
  for _,d in ipairs(w.decorations)do local k=d.x..','..d.y
   if d.x>=minX-1 and d.x<=maxX+1 and d.y>=minY-1 and d.y<=maxY+1 and not w.roads[k]and not w.fields[k]and not occupied[d.x..':'..d.y]and not w.spatial.blocked[d.x..':'..d.y]and E.IsExplored(w,d.x,d.y)then
    draw[#draw+1]={kind='decoration',entity=d,depth=d.y+(d.offsetY or 0)/40}
   end
  end
 end
 for _,u in pairs(w.units or{})do if UnitVisuals.IsVisible(w,u)and((u.team or'player')~='enemy'or E.IsVisible(w,u.x,u.y))then
  local seat=nil;local task=u.hungerTask
  if u.alive and task and (task.phase=='select'or task.phase=='eat')and u.inBuildingId then
   local inn=w.buildings[u.inBuildingId]
   if inn and inn.type=='htInn' and inn.eaters and inn.eaters[task.seat]==u.id then seat=B.InnSeat(inn,task.seat)end
  end
  local position=seat or Motion.Position(view,w,u)
  local depth=seat and seat.depth or(position and position.y or u.y)+.0001
  if u.inDoorway then local b=w.buildings[u.doorHouseId or u.workplaceId]
   if b and b.geometryVersion==43 then depth=math.max(depth,b.entrance.y-.45)end
  end
  draw[#draw+1]={kind='unit',entity=u,position=position,depth=depth}
 end end
 table.sort(draw,function(a,b)if a.depth==b.depth then return tostring(a.entity.id or a.kind)..(a.layer or '')<tostring(b.entity.id or b.kind)..(b.layer or '')end;return a.depth<b.depth end)
 if landscape and landscape.Prepare then landscape.Prepare(view,w,draw,minX,maxX,minY,maxY)end
 local protected=canopyProtection(view,w,state,draw,left,top,vw,vh)
 local actorState
 for _,item in ipairs(draw)do
  local e=item.entity;local pos=item.position or e;local sx,sy=view.project(pos.x or 0,pos.y or 0)
  if item.kind=='terrain'or(sx>left-320 and sx<left+vw+320 and sy>top-320 and sy<top+vh+320)then
   if item.kind=='terrain'then landscape.DrawRow(view,w,item.row,item.layer,minX,maxX,state.gridMode)
   elseif item.kind=='bridge'then BridgeArt.Draw(view,e,item.layer,item.row)
   elseif item.kind=='building'then B.Draw(view,e,w,state,item.layer)elseif item.kind=='unit'then
    local clipped=require('art.Woodcutters').ClipDoor(view,w,e)
    if item.position then actorState=actorState or setmetatable({},{__index=state});actorState.actorPosition=item.position;Actors.Draw(view,e,w,actorState)
    else Actors.Draw(view,e,w,state)end
    if clipped then nvgRestore(view.vg)end
   elseif item.kind=='decoration'then if not floraCached then decoration(view,e,w)end
   else resource(view,e,w,protected)end
  end
 end
 -- Reuse the culled depth list; only the selected visible enemy gets an overlay.
 local selected=state.selectedBuildingId or state.selectedId;local flagged={}
 for _,item in ipairs(draw)do local b=item.entity
  if item.kind=='building'and b.team=='enemy'and not flagged[b.id]then
   local visible=false;for _,cell in ipairs(require('sim.Navigation').Footprint(b))do if E.IsVisible(w,cell.x,cell.y)then visible=true;break end end
   if visible then
    flagged[b.id]=true;local d=house(b);local x,y=view.project(b.x+d.width*.5,b.y,2.8);local z=view.zoom
    P.Line(view.vg,x,y,x,y-23*z,{99,62,49},math.max(1,z));P.Poly(view.vg,{x,y-23*z,x+19*z,y-18*z,x,y-12*z},{200,75,58,255})
    if selected==b.id then
     local maximum=require('sim.BuildingCombat').MaxHP(b);local ratio=math.max(0,math.min(1,(b.hp or maximum)/maximum))
     P.Rect(view.vg,x-36*z,y-35*z,72*z,7*z,{37,29,25,240});P.Rect(view.vg,x-35*z,y-34*z,70*z*ratio,5*z,{218,91,67,255})
     P.Text(view,x,y-51*z,tostring(b.hp or maximum)..' / '..maximum,11*z,{255,224,207})
    end
   end
  end
 end
 -- All explored terrain and actors remain visible after the revealing source leaves.
 -- Avoid flashing frontier tiles as villagers cross rounded sight boundaries.
 if w.exploration then
  local fogMinX,fogMaxX,fogMinY,fogMaxY=minX,maxX,minY,maxY
  local vx1,vx2,vy1,vy2=T.VisibleBounds(view,w)
  if vx1 then
   fogMinX=math.max(fogMinX,vx1);fogMaxX=math.min(fogMaxX,vx2)
   fogMinY=math.max(fogMinY,vy1);fogMaxY=math.min(fogMaxY,vy2)
  end
  -- Fog is opaque and shares one paint. Keep the exact tile outlines but
  -- submit their subpaths together instead of filling every tile separately.
  local fog=false
  for yy=fogMinY,fogMaxY do for xx=fogMinX,fogMaxX do if not E.IsExplored(w,xx,yy)then
   if not fog then nvgBeginPath(view.vg);fog=true end
   local a,b=view.project(xx-.505,yy-.505);local c,d=view.project(xx+.505,yy-.505)
   local e,f=view.project(xx+.505,yy+.505);local h,i=view.project(xx-.505,yy+.505)
   nvgMoveTo(view.vg,a,b);nvgLineTo(view.vg,c,d);nvgLineTo(view.vg,e,f);nvgLineTo(view.vg,h,i);nvgClosePath(view.vg)
  end end end
  if fog then nvgFillColor(view.vg,P.Color({17,26,25,255}));nvgFill(view.vg)end
 end
 if state.buildType and state.placement then
  local anchor=state.placement;local color=anchor.valid and{122,200,147,175}or{220,105,89,175}
  for _,p in ipairs(require('sim.Navigation').Footprint({type=state.buildType,x=anchor.x,y=anchor.y}))do tile(view,p.x,p.y,color,.47)end
  local d=house({type=state.buildType});local e=d.entrance;tile(view,anchor.x+e.x,anchor.y+e.y,{239,208,123,210},.32)
  local sx,sy=R.WorldToScreen(view,anchor.x+d.width*.5,anchor.y+d.height*.5,1)
  P.Text(view,sx,sy,anchor.valid and'确认后开工'or'此处不可建设',14,{250,239,210})
 end
 for _,p in ipairs(state.paintTiles or{})do
  tile(view,p.x,p.y,p.skip and{143,163,151,135}or p.valid and{127,201,149,200}or{219,101,83,200},.43)
 end
 if state.selectedRoad then tile(view,state.selectedRoad.x,state.selectedRoad.y,{244,210,110,85},.48)end
 -- One flag/heading per selected group; slot markers stay on actual map tiles.
 local selectedGroups={}
 for _,id in ipairs(state.selectedUnits or{})do local u=w.units[id]
  if u and u.alive and u.squadId then selectedGroups[u.squadId]=true end
 end
 local groupIds={};for id in pairs(selectedGroups)do groupIds[#groupIds+1]=id end;table.sort(groupIds)
 local vectors={N={0,-1},NE={1,-1},E={1,0},SE={1,1},S={0,1},SW={-1,1},W={-1,0},NW={-1,-1}}
 for _,id in ipairs(groupIds)do local group=(w.squads or{})[id];local leader=group and w.units[group.leaderId]
  if leader and leader.alive then
   local sx,sy=R.WorldToScreen(view,leader.x,leader.y);local z=view.zoom;local tone={230,200,115}
   P.Line(view.vg,sx+9*z,sy-30*z,sx+9*z,sy-49*z,{99,74,44},math.max(1,z))
   P.Rect(view.vg,sx+9*z,sy-49*z,14*z,9*z,tone);P.Text(view,sx+16*z,sy-48*z,tostring(id),8*z,{38,45,32})
   local v=vectors[group.facing]or vectors.S;local ex,ey=R.WorldToScreen(view,leader.x+v[1]*.65,leader.y+v[2]*.65)
   P.Line(view.vg,sx,sy,ex,ey,{230,200,115,170},math.max(1,z))
   if group.state=='marching'or group.state=='regrouping'then
    for _,p in pairs(group.slots or{})do if E.IsExplored(w,p.x,p.y)then tile(view,p.x,p.y,{231,203,123,55},.12)end end
   end
  end
 end
 if state.orderMarker then
  local marker=state.orderMarker;local sx,sy=R.WorldToScreen(view,marker.x,marker.y)
  local tone=marker.kind=='attackMove'and{229,132,99}or{246,217,131}
  P.Line(view.vg,sx-10,sy,sx,sy-6,tone,2);P.Line(view.vg,sx,sy-6,sx+10,sy,tone,2)
  P.Line(view.vg,sx+10,sy,sx,sy+6,tone,2);P.Line(view.vg,sx,sy+6,sx-10,sy,tone,2)
 end
 nvgRestore(view.vg)
 view.hudRenderModel=hudModel
 if view.drawHud then view.drawHud(view,w,state) end
 view.hudRenderModel=nil
 nvgEndFrame(view.vg)
end
function R.PickResource(view,x,y)
 if x<(view.left or 0)or x>(view.left or 0)+(view.viewportWidth or view.width)or y<(view.top or 0)or y>(view.top or 0)+(view.viewportHeight or view.height)then return nil end
 for i=#(view.resourcePickRects or{}),1,-1 do local b=view.resourcePickRects[i]
  if not b.node.removed and x>=b.x1 and x<b.x2 and y>=b.y1 and y<b.y2 then return b.node end
 end
end
function R.Dispose(view)
 if view and not view.disposed then
  view.disposed=true;FloorFlora.Release(view);Actors.Release(view)
  if view.vg then for _,id in pairs(view.artImages or{})do if id>0 then nvgDeleteImage(view.vg,id)end end;nvgDelete(view.vg);view.vg=nil end
  view.world=nil;view.actorMotion=nil;view.artImages={}
 end
end
return R
