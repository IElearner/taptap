-- Shared widget/render/input geometry; coordinates crossing DPR use CSS pixels.
local L={}
function L.Resolve(width,height,scale,open,safe)
 safe=safe or{};scale=math.max(.1,scale);local w,h=width/scale,height/scale
 local gap=10;local top=(safe.top or 0)+gap;local bottom=h-(safe.bottom or 0)-gap
 local railWidth=70;local railX=w-(safe.right or 0)-gap-railWidth
 local panelWidth=math.min(260,math.max(200,w*.29));local panelX=railX-gap-panelWidth
 local compact=bottom-top<620;local statusHeight=compact and 104 or 112;local noticeHeight=72
 local base={
  rail={x=railX,y=top,w=railWidth,h=math.max(120,bottom-top)},
  status={x=panelX,y=top,w=panelWidth,h=statusHeight},
  notice={x=panelX,y=bottom-noticeHeight,w=panelWidth,h=noticeHeight},
  panel={x=panelX,y=top+statusHeight+gap,w=panelWidth,h=math.max(80,bottom-top-statusHeight-noticeHeight-gap*2)}
 }
 local css={};for k,r in pairs(base)do css[k]={x=r.x*scale,y=r.y*scale,w=r.w*scale,h=r.h*scale}end
 local viewportWidth=(open and panelX-gap or railX-gap)*scale
 return{base=base,css=css,compact=compact,scale=scale,open=open,
  signature=table.concat({width,height,scale,tostring(open),top,bottom,railX},':'),
  viewport={x=0,y=0,w=math.max(1,viewportWidth),h=height}}
end
function L.Blocks(g,x,y)
 for k,r in pairs(g.css)do if(k~='panel'or g.open)and x>=r.x and y>=r.y and x<=r.x+r.w and y<=r.y+r.h then return true end end
 return false
end
return L
