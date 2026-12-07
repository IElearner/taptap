-- The whole authored terrain is rendered directly. Live roads/resources remain
-- separate. The master is never converted back to generic grass/cliff tiles.
local P=require('art.Draw')
local Plan=require('reborn.FixedTerrainV8')
local RoadSurface=require('art.StoneRoadSurface')
local M={}
local function styled(path)return(path:gsub('art/fixed%-world%-v8/','art/map-style-v23/terrain/'))end
local function field(v,w,f)
 local x,y=f.x,f.y;local z=v.zoom;local vg=v.vg
 local a,b=v.project(x-.47,y-.47);local c,d=v.project(x+.47,y+.47)
 P.TexturePoly(v,{a,b,c,b,c,d,a,d},'art/map-style-v23/terrain/earth.png',0,0,128*z,128*z,{173,144,105})
 local mature=f.stage=='ripe'or f.stage=='grown'or f.stage=='harvest'
 local age=f.age or f.growth or f.progress or 0;local planted=age>0 or f.stage=='growing'or mature
 nvgBeginPath(vg)
 for row=0,4 do local yy=y-.36+row*.17;local sx,sy=v.project(x-.4,yy);local ex,ey=v.project(x+.4,yy)
  nvgMoveTo(vg,sx,sy);nvgLineTo(vg,ex,ey)
 end
 nvgStrokeColor(vg,P.Color({106,76,39}));nvgStrokeWidth(vg,math.max(.5,z));nvgStroke(vg)
 if f.kind=='wine'and f.state=='complete'then
  for row=0,4 do local yy=y-.36+row*.17;local sx,sy=v.project(x-.4,yy);local ex,ey=v.project(x+.4,yy)
   P.Line(vg,sx,sy,sx,sy-13*z,{110,77,45},2*z);P.Line(vg,ex,ey,ex,ey-13*z,{110,77,45},2*z)
   P.Line(vg,sx,sy-9*z,ex,ey-9*z,{139,126,92},z)
   if planted then for j=0,4 do local px,py=v.project(x-.32+j*.16,yy)
    P.Rect(vg,px,py-12*z,5*z,7*z,{70,106,49});if mature then P.Rect(vg,px+z,py-7*z,2*z,3*z,{114,71,108})end
   end end
  end
  return
 end
 if f.kind=='wine'and f.state=='complete'then
  for row=0,4 do
   local yy=y-.36+row*.17;local sx,sy=v.project(x-.4,yy);local ex,ey=v.project(x+.4,yy)
   P.Line(vg,sx,sy,sx,sy-13*z,{110,77,45},2*z);P.Line(vg,ex,ey,ex,ey-13*z,{110,77,45},2*z)
   P.Line(vg,sx,sy-9*z,ex,ey-9*z,{139,126,92},z)
   if planted then for stalk=0,4 do
    local px,py=v.project(x-.32+stalk*.16,yy);P.Rect(vg,px,py-12*z,5*z,7*z,{70,106,49})
    if mature then P.Rect(vg,px+z,py-7*z,2*z,3*z,{114,71,108})end
   end end
  end
  return
 end
 if not planted then return end
 nvgBeginPath(vg)
 for row=0,4 do for stalk=0,6 do
  local sx,sy=v.project(x-.36+stalk*.12,y-.34+row*.17);local h=(mature and 11 or 3+math.min(7,age*7/255))*z
  nvgMoveTo(vg,sx,sy);nvgLineTo(vg,sx+z,sy-h)
 end end
 nvgStrokeColor(vg,P.Color(mature and{226,188,65}or{107,147,53}));nvgStrokeWidth(vg,math.max(.5,2*z));nvgStroke(vg)
end
function M.Draw(view,w,minX,maxX,minY,maxY)
 local z=view.zoom;local ox,oy=view.flatProject(.5,.5)
 if w.buildingAnimationReview then
  for _,o in ipairs(w.buildingAnimationReview.origins)do
   local px,py=view.flatProject(o[1]+.5,o[2]+.5)
   P.Sprite(view,'art/map-style-v23/terrain/terrain-master.png',px,py,60*40*z,40*40*z)
  end
 else P.Sprite(view,'art/map-style-v23/terrain/terrain-master.png',ox,oy,w.width*40*z,w.height*40*z)end
 local originX,originY=view.flatProject(0,0)
 nvgSave(view.vg);nvgTranslate(view.vg,originX,originY);nvgScale(view.vg,z,z)
 RoadSurface.Draw(view,w,minX,maxX,minY,maxY)
 nvgRestore(view.vg)
 for _,f in pairs(w.fields)do if f.x>=minX and f.x<=maxX and f.y>=minY and f.y<=maxY then field(view,w,f)end end
 if view.terrainGrid then
  nvgBeginPath(view.vg)
  for x=minX,maxX+1 do local a,b=view.flatProject(x-.5,minY-.5);local c,d=view.flatProject(x-.5,maxY+.5);nvgMoveTo(view.vg,a,b);nvgLineTo(view.vg,c,d)end
  for y=minY,maxY+1 do local a,b=view.flatProject(minX-.5,y-.5);local c,d=view.flatProject(maxX+.5,y-.5);nvgMoveTo(view.vg,a,b);nvgLineTo(view.vg,c,d)end
  nvgStrokeColor(view.vg,P.Color({229,223,180,95}));nvgStrokeWidth(view.vg,math.max(.5,z));nvgStroke(view.vg)
 end
end
function M.Items(w,minY,maxY)
 if w.buildingAnimationReview then return{}end
 local out={}
 for _,a in ipairs(Plan.foreground)do if a.row>=minY and a.row<=maxY then
  out[#out+1]={kind='terrain',entity={id='painted-cliff-'..a.row,y=a.row},layer='painted',row=a.row,depth=a.row+.495}
 end end
 return out
end
function M.DrawRow(view,w,row)
 local scale=w.width*40/Plan.source_width
 for _,a in ipairs(Plan.foreground)do if a.row==row then
  local x,y=view.flatProject(.5+a.sourceX*scale/40,.5+a.sourceY*scale/40)
  P.Sprite(view,styled(a.path),x,y,a.width*scale*view.zoom,a.height*scale*view.zoom)
 end end
end
return M
