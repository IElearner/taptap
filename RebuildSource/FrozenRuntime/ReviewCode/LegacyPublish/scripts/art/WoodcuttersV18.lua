local P=require('art.Draw')
local Rest=require('reborn.WoodcutterRest')
local Skin=require('data.WoodcuttersSkinV20')
local A={root=Skin.root,anchorX=Skin.anchorX,anchorY=Skin.anchorY,width=Skin.width,height=Skin.height}
function A.Stock(b)return math.max(0,math.floor((b.inventory or{}).wtTrunk or 0))end
function A.Items(b)
 local y=b.y+2
 return{{kind='building',entity=b,layer='woodBody',depth=y+.001},
  {kind='building',entity=b,layer='woodScene',depth=y+.002},
  {kind='building',entity=b,layer='woodOverlay',depth=y+.003}}
end
function A.SleepSample(w,b)
 local j=b.workerJob;local tick=j.phase=='rest'and(j.elapsed or 0)or w.tick
 return{angle=math.sin(tick*math.pi/20)*.018,snore=tick%32,frame=tick%20}
end
function A.FadeRoof(view,b,w,x,y,k)
 local u=view.followBuilderId and w.units[view.followBuilderId]
 if not u or not u.alive or u.hidden or u.inside or u.inBuildingId or u.y>=b.y+2 then return false end
 local sx,sy=view.project(u.x,u.y)
 return sx+18*k>x+Skin.minX*k and sx-18*k<x+Skin.maxX*k and sy>y+Skin.roofTop*k and sy-40*k<y+Skin.roofBottom*k
end
function A.Draw(view,b,w,state,layer)
 local dx,dy=view.project(b.x+3,b.y+2);local k=view.zoom;local dpr=view.dpr or 1
 local x=math.floor((dx-A.anchorX*k)*dpr+.5)/dpr;local y=math.floor((dy-A.anchorY*k)*dpr+.5)/dpr
 local function sprite(root,name,px,py,ww,hh)P.Sprite(view,root..name..'.png',x+px*k,y+py*k,ww*k,hh*k)end
 if layer=='woodBody'then
  if A.FadeRoof(view,b,w,x,y,k)then
   -- Inspection follows the real worker. Fade only the roof that covers him;
   -- the lower wall, stock and rest scene retain their original pixels.
   nvgSave(view.vg);nvgIntersectScissor(view.vg,x,y,288*k,Skin.roofBottom*k)
   P.Sprite(view,A.root..'hut.png',x,y,288*k,256*k,.18);nvgRestore(view.vg)
   nvgSave(view.vg);nvgIntersectScissor(view.vg,x,y+Skin.roofBottom*k,288*k,(256-Skin.roofBottom)*k)
   sprite(A.root,'hut',0,0,288,256);nvgRestore(view.vg)
  else sprite(A.root,'hut',0,0,288,256)end
 elseif layer=='woodScene'then
  local count=A.Stock(b)
  local columns=Skin.stockColumns
  for i=0,math.min(12,count)-1 do
   sprite('art/buildings/woodcutters-v17/','log',Skin.stockX+(i%columns)*16+(math.floor(i/columns)%2),Skin.stockY-math.floor(i/columns)*6,17,8)
  end
  if Rest.Visible(w,b)then
   local sample=A.SleepSample(w,b)
   local pivotX,pivotY=Skin.restX+24,Skin.restY+52
   nvgSave(view.vg);nvgTranslate(view.vg,x+pivotX*k,y+pivotY*k);nvgRotate(view.vg,sample.angle);nvgTranslate(view.vg,-x-pivotX*k,-y-pivotY*k)
   sprite(A.root,'chair-sleep',Skin.restX,Skin.restY,44,54);nvgRestore(view.vg)
   if sample.snore<25 then
    local rise=math.floor(sample.snore/5)
    P.Text(view,x+(Skin.restX+24+math.floor(sample.snore/10))*k,y+(Skin.restY-4-rise)*k,'z',7*k,{230,225,194,190-sample.snore*4})
    if sample.snore>11 then P.Text(view,x+(Skin.restX+31)*k,y+(Skin.restY-11-rise)*k,'Z',9*k,{230,225,194,210-sample.snore*4})end
   end
  else sprite(A.root,'chair-empty',Skin.restX,Skin.restY,44,54)end
  if Rest.AxeHanging(w,b)then sprite('art/buildings/woodcutters-v17/','axe',Skin.axeX,Skin.axeY,9,20)end
 elseif layer=='woodOverlay'then
  P.Rect(view.vg,x+Skin.stockLabelX*k,y+229*k,48*k,14*k,{48,35,23});P.Rect(view.vg,x+(Skin.stockLabelX+1)*k,y+230*k,46*k,12*k,{106,77,43})
  P.Text(view,x+(Skin.stockLabelX+24)*k,y+236*k,tostring(A.Stock(b)),11*k,{255,231,174})
  if state.selectedId==b.id or state.selectedBuildingId==b.id then P.Text(view,x+174*k,y+247*k,'伐木屋 · 原木 '..A.Stock(b),11*k,{255,231,174})end
 end
end
function A.ClipDoor(view,b)
 local x,y=view.project(b.x+3,b.y+2);local k=view.zoom
 nvgSave(view.vg);nvgIntersectScissor(view.vg,x-Skin.doorHalfWidth*k,y-Skin.doorHeight*k,2*Skin.doorHalfWidth*k,(Skin.doorHeight+22)*k);return true
end
return A
