-- A single coherent cottage/veranda base. Only people and physical stock vary.
local P=require('art.Draw')
local Rest=require('reborn.WoodcutterRest')
local A={root='art/buildings/woodcutters-v23/',width=352,height=256,anchorX=170,anchorY=218}
function A.Stock(b)return math.max(0,math.floor((b.inventory or{}).wtTrunk or 0))end
function A.Items(b)
 local y=b.y+2
 return{{kind='building',entity=b,layer='woodBody',depth=y+.001},
 {kind='building',entity=b,layer='woodScene',depth=y+.002},
 {kind='building',entity=b,layer='woodOverlay',depth=y+.003}}
end
function A.FadeRoof(view,b,w,x,y,k)
 local u=view.followBuilderId and w.units[view.followBuilderId]
 if not u or not u.alive or u.hidden or u.inside or u.inBuildingId or u.y>=b.y+2 then return false end
 local sx,sy=view.project(u.x,u.y)
 return sx+18*k>x+56*k and sx-18*k<x+312*k and sy>y+62*k and sy-40*k<y+166*k
end
function A.Draw(view,b,w,state,layer)
 local dx,dy=view.project(b.x+2,b.y+2);local k=view.zoom;local dpr=view.dpr or 1
 local x=math.floor((dx-A.anchorX*k)*dpr+.5)/dpr;local y=math.floor((dy-A.anchorY*k)*dpr+.5)/dpr
 local function sprite(name,px,py,ww,hh,alpha)P.Sprite(view,A.root..name..'.png',x+px*k,y+py*k,ww*k,hh*k,alpha)end
 if layer=='woodBody'then
  if A.FadeRoof(view,b,w,x,y,k)then
   nvgSave(view.vg);nvgIntersectScissor(view.vg,x,y,352*k,166*k);sprite('hut',0,0,352,256,.18);nvgRestore(view.vg)
   nvgSave(view.vg);nvgIntersectScissor(view.vg,x,y+166*k,352*k,90*k);sprite('hut',0,0,352,256);nvgRestore(view.vg)
  else sprite('hut',0,0,352,256)end
 elseif layer=='woodScene'then
  nvgSave(view.vg);nvgIntersectScissor(view.vg,x+72*k,y+168*k,50*k,39*k)
  -- Large logs fill the five-log display rack. Overflow is shown by the exact
  -- inventory plate; this does not cap or mutate the real ware account.
  for i=0,math.min(5,A.Stock(b))-1 do
   local row=math.floor(i/3);local col=i%3
   sprite('log',74+col*13+(row%2)*6,181+col*2+(row%2)-row*11,20,17)
  end
  nvgRestore(view.vg);sprite('stock-front',0,0,352,256)
  if Rest.Visible(w,b)then
   local j=b.workerJob;local tick=j.phase=='rest'and(j.elapsed or 0)or w.tick
   sprite('rest-person',0,0,352,256)
   if tick%32<25 then local rise=math.floor((tick%32)/5);P.Text(view,x+283*k,y+(143-rise)*k,'z',8*k,{239,225,196,190-(tick%32)*4})end
  end
  if Rest.AxeHanging(w,b)then P.Sprite(view,'art/buildings/woodcutters-v17/axe.png',x+144*k,y+183*k,9*k,20*k)end
 elseif layer=='woodOverlay'then
  P.Rect(view.vg,x+76*k,y+228*k,48*k,14*k,{48,35,23});P.Rect(view.vg,x+77*k,y+229*k,46*k,12*k,{106,77,43})
  P.Text(view,x+100*k,y+235*k,tostring(A.Stock(b)),11*k,{255,231,174})
  if state.selectedId==b.id or state.selectedBuildingId==b.id then P.Text(view,x+181*k,y+249*k,'伐木屋 · 原木 '..A.Stock(b),11*k,{255,231,174})end
 end
end
function A.ClipDoor(view,b)
 local x,y=view.project(b.x+2,b.y+2);local k=view.zoom
 nvgSave(view.vg);nvgIntersectScissor(view.vg,x-14*k,y-47*k,28*k,69*k);return true
end
return A
