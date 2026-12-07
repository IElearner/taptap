-- KaM's measured 32px road COVERAGE, including slanted corner shoulders and
-- loose edges. Original RGB is never imported; the atlas uses our stone art.
local P=require('art.Draw')
local Roads=require('art.RoadShape')
local Tiles=require('art.KamRoadTiles')
local M={}
local caches=setmetatable({},{__mode='k'})
function M.Geometry(w)
 local c=caches[w];if c and c.source==w.roads and c.revision==w.roadRevision then return c.tiles end
 local tiles={}
 for _,r in pairs(w.roads)do if type(r)=='table'and r.roadType~='bridge'and Roads.Complete(r)then
  local mask=Tiles.Mask(w,r.x,r.y);local base,turn=Tiles.Get(mask)
  local frame=mask*16+(r.y-1)%4*4+(r.x-1)%4
  tiles[#tiles+1]={x=r.x,y=r.y,mask=mask,base=base,rotation=turn,frame=frame,
   atlasX=frame%16*32,atlasY=math.floor(frame/16)*32}
 end end
 table.sort(tiles,function(a,b)return a.y==b.y and a.x<b.x or a.y<b.y end)
 caches[w]={source=w.roads,revision=w.roadRevision,tiles=tiles};return tiles
end
function M.Draw(view,w,minX,maxX,minY,maxY)
 local vg=view.vg;local image=P.Image(view,'art/map-style-v23/stone-road-atlas.png');if image<=0 then return end
 nvgSave(vg);if nvgShapeAntiAlias then nvgShapeAntiAlias(vg,0)end
 for _,tile in ipairs(M.Geometry(w))do if not minX or(tile.x>=minX and tile.x<=maxX and tile.y>=minY and tile.y<=maxY)then
  local x,y=(tile.x-.5)*40,(tile.y-.5)*40
  -- A 32px source tile maps to the same 40px cell as KaM. Adjacent tiles use
  -- matching global material phases; the original pixel coverage is untouched.
  nvgBeginPath(vg);nvgRect(vg,x,y,40,40)
  nvgFillPaint(vg,nvgImagePattern(vg,x-tile.atlasX*1.25,y-tile.atlasY*1.25,640,640,0,image,1));nvgFill(vg)
 end end
 nvgRestore(vg)
end
function M.DrawPlans(view,w)
 local vg,z=view.vg,view.zoom
 for key in pairs(w.roadPlanKeys or{})do local r=w.roads[key]
  if r then local x,y=view.project(r.x,r.y)
   if (r.buildPhase or 0)>0 then
    nvgBeginPath(vg);nvgRoundedRect(vg,x-13*z,y-13*z,26*z,26*z,4*z);nvgFillColor(vg,P.Color({103,87,57,185}));nvgFill(vg)
   end
   nvgBeginPath(vg);nvgRoundedRect(vg,x-12*z,y-12*z,24*z,24*z,3*z)
   nvgStrokeColor(vg,P.Color((r.buildPhase or 0)>0 and{215,185,116,190}or{111,186,218,180}));nvgStrokeWidth(vg,1.5*z);nvgStroke(vg)
  end
 end
end
return M
