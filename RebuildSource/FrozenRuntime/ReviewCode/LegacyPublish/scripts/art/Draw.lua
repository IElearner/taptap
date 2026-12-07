-- Original NanoVG pixel primitives and reusable original material patterns.
local P={}
local function byte(n)return math.floor(math.max(0,math.min(255,n))+.5)end
function P.Color(c,a)
 return nvgRGBA(byte(c[1]),byte(c[2]),byte(c[3]),byte(a or c[4] or 255))
end
function P.Rect(v,x,y,w,h,c)
 if w<=0 or h<=0 then return end
 nvgBeginPath(v); nvgRect(v,math.floor(x+.5),math.floor(y+.5),math.max(1,math.floor(w+.5)),math.max(1,math.floor(h+.5))); nvgFillColor(v,P.Color(c));nvgFill(v)
end
function P.Poly(v,pts,c)
 nvgBeginPath(v);nvgMoveTo(v,pts[1],pts[2]);for i=3,#pts,2 do nvgLineTo(v,pts[i],pts[i+1]) end;nvgClosePath(v);nvgFillColor(v,P.Color(c));nvgFill(v)
end
function P.Line(v,x,y,xx,yy,c,width)
 nvgBeginPath(v);nvgMoveTo(v,x,y);nvgLineTo(v,xx,yy);nvgStrokeColor(v,P.Color(c));nvgStrokeWidth(v,width or 1);nvgStroke(v)
end
function P.Text(view,x,y,s,size,c)
 if view.fontId<0 then return end
 nvgFontFaceId(view.vg,view.fontId);nvgFontSize(view.vg,size or 12);nvgTextAlign(view.vg,NVG_ALIGN_CENTER+NVG_ALIGN_MIDDLE);nvgFillColor(view.vg,P.Color(c or {244,230,195}));nvgText(view.vg,x,y,tostring(s),nil)
end
function P.Image(view,path,repeating)
 if repeating==nil then repeating=true end
 view.artImages=view.artImages or {}
 local key=path..(repeating and':tile'or':sprite')
 local id=view.artImages[key]
 if id==nil then
  local flags=NVG_IMAGE_NEAREST
  if repeating then flags=flags+NVG_IMAGE_REPEATX+NVG_IMAGE_REPEATY end
  id=nvgCreateImage(view.vg,path,flags)
  view.artImages[key]=id
  if id<=0 then view.artMissing=view.artMissing or {};view.artMissing[path]=true end
 end
 return id
end
function P.TexturePoly(view,pts,path,ox,oy,pw,ph,tint)
 local id=P.Image(view,path,true)
 if id<=0 then P.Poly(view.vg,pts,tint or {157,145,110});return end
 nvgBeginPath(view.vg);nvgMoveTo(view.vg,pts[1],pts[2]);for i=3,#pts,2 do nvgLineTo(view.vg,pts[i],pts[i+1]) end;nvgClosePath(view.vg)
 nvgFillPaint(view.vg,nvgImagePatternTinted(view.vg,ox,oy,pw,ph,0,id,P.Color(tint or {255,255,255})));nvgFill(view.vg)
end
function P.Sprite(view,path,x,y,w,h,alpha,bbox)
 local bx,by,bw,bh=x,y,w,h
 if bbox then
  bx=x+bbox[1]*w/128;by=y+bbox[2]*h/128;bw=(bbox[3]-bbox[1])*w/128;bh=(bbox[4]-bbox[2])*h/128
  if view.viewportWidth and(bx+bw<(view.left or 0)or bx>(view.left or 0)+view.viewportWidth or by+bh<(view.top or 0)or by>(view.top or 0)+view.viewportHeight)then return end
 end
 local id=P.Image(view,path,false)
 if id<=0 then return end
 nvgBeginPath(view.vg);nvgRect(view.vg,bx,by,bw,bh);nvgFillPaint(view.vg,nvgImagePattern(view.vg,x,y,w,h,0,id,alpha or 1));nvgFill(view.vg)
end
-- Draw an untouched atlas rectangle; source pixels are never resampled or edited.
function P.Slice(view,path,sx,sy,sw,sh,iw,ih,x,y,w,h,alpha)
 local id=P.Image(view,path,false);if id<=0 then return end
 local zx,zy=w/sw,h/sh
 nvgBeginPath(view.vg);nvgRect(view.vg,x,y,w,h)
 nvgFillPaint(view.vg,nvgImagePattern(view.vg,x-sx*zx,y-sy*zy,iw*zx,ih*zy,0,id,alpha or 1));nvgFill(view.vg)
end
return P
