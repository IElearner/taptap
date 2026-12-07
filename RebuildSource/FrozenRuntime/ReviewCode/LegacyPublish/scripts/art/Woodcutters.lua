-- Original generated pixel layers, all anchors in native map pixels.
-- Stock is physical stock (including reserved goods until pickup), not totals.
local P=require('art.Draw')
local Rest=require('reborn.WoodcutterRest')
local A={root='art/buildings/woodcutters-v17/'}
function A.Stock(b)return math.max(0,math.floor((b.inventory or{}).wtTrunk or 0))end
function A.Items(b)
 if b.geometryVersion==23 then return require('art.WoodcuttersV23').Items(b)end
 if b.geometryVersion==18 then return require('art.WoodcuttersV18').Items(b)end
 local y=b.y+1
 return{{kind='building',entity=b,layer='woodBody',depth=y+.001},
  {kind='building',entity=b,layer='woodScene',depth=y+.002},
  {kind='building',entity=b,layer='woodOverlay',depth=y+.003}}
end
function A.Draw(view,b,w,state,layer)
 if b.geometryVersion==23 then return require('art.WoodcuttersV23').Draw(view,b,w,state,layer)end
 if b.geometryVersion==18 then return require('art.WoodcuttersV18').Draw(view,b,w,state,layer)end
 local doorX,doorY=view.project(b.x+2,b.y+1);local k=view.zoom
 local dpr=view.dpr or 1
 local x=math.floor((doorX-128*k)*dpr+.5)/dpr
 local y=math.floor((doorY-128*k)*dpr+.5)/dpr
 local function sprite(name,px,py,ww,hh)
  P.Sprite(view,A.root..name..'.png',x+px*k,y+py*k,ww*k,hh*k)
 end
 if layer=='woodBody'then
  sprite('hut',0,0,160,160)
 elseif layer=='woodScene'then
  local count=A.Stock(b)
  -- Every visible log stands for one physical ware; overflow retains exact count.
  for i=0,math.min(12,count)-1 do
   local row=math.floor(i/2);local col=i%2
   sprite('log',29+col*12+(row%2),125-row*3,14,6)
  end
  sprite(Rest.Visible(w,b)and((b.workerJob.elapsed or 0)%16<8 and'chair-sleep'or'chair-sleep-breath')or'chair-empty',63,112,30,36)
  if Rest.AxeHanging(w,b)then sprite('axe',111,102,8,18)end
 elseif layer=='woodOverlay'then
  -- A world-space wooden count plate, always readable without selecting hut.
  P.Rect(view.vg,x+26*k,y+137*k,34*k,13*k,{46,36,25})
  P.Rect(view.vg,x+27*k,y+138*k,32*k,11*k,{102,76,43})
  P.Text(view,x+43*k,y+143.5*k,tostring(A.Stock(b)),11*k,{255,232,174})
  if state.selectedId==b.id or state.selectedBuildingId==b.id then
   P.Text(view,x+86*k,y+157*k,'伐木屋 · 原木 '..A.Stock(b),11*k,{255,232,174})
  end
  if b.enabled==false then P.Text(view,x+127*k,y+149*k,'停工',9*k,{245,189,108})end
 end
end
-- Only the door transition can enter the footprint. Clip the actor's upper
-- body at the arch, so shoulders do not draw through the solid timber wall.
function A.ClipDoor(view,w,u)
 if not u.inDoorway then return false end
 local b=w.buildings[u.doorHouseId or u.workplaceId]
 if not b or b.type~='htWoodcutters'or b.state~='complete'then return false end
 if b.geometryVersion==23 then
  if u.y>b.y+2.45 then return false end
  return require('art.WoodcuttersV23').ClipDoor(view,b)
 end
 if b.geometryVersion==18 then
  if u.y>b.y+2.45 then return false end
  return require('art.WoodcuttersV18').ClipDoor(view,b)
 end
 if u.y>b.y+1.45 then return false end
 local x,y=view.project(b.x+2,b.y+1);local k=view.zoom
 nvgSave(view.vg);nvgIntersectScissor(view.vg,x-9*k,y-32*k,18*k,54*k)
 return true
end
return A
