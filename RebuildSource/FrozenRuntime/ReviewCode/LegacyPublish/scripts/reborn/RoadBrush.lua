-- Cardinal grid strokes. Joints/material are rendered by the same RoadShape.
local Space=require('reborn.Space')
local B={}
function B.Trace(a,b)
 local out={{x=a.x,y=a.y}};local x,y=a.x,a.y
 local dx,dy=math.abs(b.x-x),math.abs(b.y-y);local sx=b.x>=x and 1 or-1;local sy=b.y>=y and 1 or-1
 local ix,iy=0,0
 while ix<dx or iy<dy do
  if ix<dx and(iy>=dy or (ix+.5)/math.max(1,dx)<=(iy+.5)/math.max(1,dy))then x=x+sx;ix=ix+1 else y=y+sy;iy=iy+1 end
  out[#out+1]={x=x,y=y}
 end
 return out
end
function B.Apply(w,api,a,b,kind)
 local last,changed,reason=nil,0,nil
 for _,p in ipairs(B.Trace(a,b))do
  if kind~='erase'and last and not Space.CanStep(w.spatial,last,p)then reason='道路不能直接跨越悬崖，请沿坡道或桥梁修建';break end
  local okay,why,n=api.AddRoadStamp(w,p.x,p.y,kind)
  if not okay then reason=why or'此格受水域、建筑或资源阻挡';break end
  changed=changed+(n or 0)
  last=p
 end
 return last or a,changed,reason
end
return B
