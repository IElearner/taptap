-- Authored bridge deck and rails; north/south art is drawn separately, never rotated.
local P=require('art.Draw')
local Assets=require('art.MapAssetsV4')
local New=require('art.MapAssetsV5')
local A={}
local function draw(view,b,layer,row)
 local z=view.zoom;local x,y=view.project(b.x,b.y)
 if b.orientation=='NS'then
  local a=New.bridge_ns;local scale=(b.y1-b.y0+1)*40/320
  local width,height=128*z,384*z*scale;local left,top=x-64*z,y-192*z*scale
  local from,to=a.deckLeft,a.deckRight
  if layer=='rails'then
   for _,clip in ipairs({{0,a.deckLeft},{a.deckRight,128}})do
    nvgSave(view.vg)
    nvgIntersectScissor(view.vg,left+clip[1]*z,top,(clip[2]-clip[1])*z,height)
    local _,ry=view.project(b.x,row);nvgIntersectScissor(view.vg,left,ry-20*z,width,40*z)
    P.Sprite(view,a.path,left,top,width,height);nvgRestore(view.vg)
   end
  else
   nvgSave(view.vg);nvgIntersectScissor(view.vg,left+from*z,top,(to-from)*z,height)
   local _,ry=view.project(b.x,row);nvgIntersectScissor(view.vg,left,ry-20*z,width,40*z)
   P.Sprite(view,a.path,left,top,width,height);nvgRestore(view.vg)
  end
 else
  local a=Assets.bridge_ew;local scale=(b.x1-b.x0+1)*40/320
  local width,height=384*z*scale,128*z;local left,top=x-192*z*scale,y-64*z
  local from,to=0,128
  if layer=='back'then to=a.deckTop elseif layer=='deck'then from,to=a.deckTop,a.deckBottom else from=a.deckBottom end
  nvgSave(view.vg);nvgIntersectScissor(view.vg,left,top+from*z,width,(to-from)*z)
  P.Sprite(view,a.path,left,top,width,height);nvgRestore(view.vg)
 end
end
function A.Decks(view,w)
 if w.groundLevels then return end
 for _,b in ipairs(w.bridges or{})do if b.state=='complete'then draw(view,b,'deck')end end
end
function A.Items(w)
 local out={}
 for _,b in ipairs(w.bridges or{})do if b.state=='complete'then
  if b.orientation=='NS'then for row=b.y0,b.y1 do
   out[#out+1]={kind='bridge',entity=b,position={x=b.x,y=row},row=row,layer='deck',depth=row-.48}
   out[#out+1]={kind='bridge',entity=b,position={x=b.x,y=row},row=row,layer='rails',depth=row+.48}
  end
  else
   if w.groundLevels then out[#out+1]={kind='bridge',entity=b,layer='deck',depth=b.y-.48}end
   out[#out+1]={kind='bridge',entity=b,layer='back',depth=b.y-.47}
   out[#out+1]={kind='bridge',entity=b,layer='front',depth=b.y+.49}
  end
 end end
 return out
end
function A.Draw(view,b,layer,row)draw(view,b,layer,row)end
return A
