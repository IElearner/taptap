-- Overlapping authored alpha decals in world space; no repeated square tiles.
local Noise=require('art.GroundNoise')
local P=require('art.Draw')
local Assets=require('art.MapAssetsV4')
local G={spacing=112}
function G.Stamps(w,minX,maxX,minY,maxY)
 local result={};local step=w.mapArtVersion==6 and 72 or G.spacing
 for cy=math.floor(minY*40/step)-2,math.ceil(maxY*40/step)+2 do
  for cx=math.floor(minX*40/step)-2,math.ceil(maxX*40/step)+2 do
   local h=Noise.Hash(w.seed,cx,cy,1);local j=Noise.Hash(w.seed,cx,cy,2)
   result[#result+1]={x=cx*step+(h%97)-48,y=cy*step+(j%97)-48,variant=1+(h>>8)%6,
    rotation=0,alpha=.46+((h>>18)%28)/100}
   if w.mapArtVersion==6 then
    local stamp=result[#result];stamp.variant=1+(h>>8)%12;stamp.alpha=.36+((h>>18)%18)/100
    stamp.x=cx*step+h%49-24;stamp.y=cy*step+j%49-24
   end
  end
 end
 return result
end
function G.Draw(view,w,minX,maxX,minY,maxY)
 if w.buildingDesignReview and w.buildingDesignReview.neutralGround then return end
 -- At whole-map scale the subpixel detail is unnecessary. Keep previews fast
 -- and clip authored decals to the actual map rather than the screen alone.
 if(view.pixelMin or 1)>=4 then return end
 local left,top=view.project(.5,.5);local right,bottom=view.project(w.width+.5,w.height+.5)
 nvgSave(view.vg);nvgIntersectScissor(view.vg,math.min(left,right),math.min(top,bottom),math.abs(right-left),math.abs(bottom-top))
 for _,s in ipairs(G.Stamps(w,minX,maxX,minY,maxY))do
  local a=Assets['grass_patch_'..s.variant];local x,y=view.project(s.x/40,s.y/40)
  nvgSave(view.vg);nvgTranslate(view.vg,x,y)
  P.Sprite(view,a.path,-96*view.zoom,-96*view.zoom,192*view.zoom,192*view.zoom,s.alpha)
  nvgRestore(view.vg)
 end
 nvgRestore(view.vg)
end
return G
