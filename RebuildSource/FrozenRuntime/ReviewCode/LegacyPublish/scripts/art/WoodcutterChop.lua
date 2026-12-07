local P=require('art.Draw')
local Model=require('reborn.WoodcutterChop')
local A={root='art/buildings/woodcutters-v18/',rows={W=0,E=1}}
function A.Draw(view,u,w,x,y,k)
 local row=A.rows[u.direction]or 0;local v=u.visualAnimation;local frame=v.frameIndex0
 local ratio=view.dpr or 1
 local left=math.floor((x-64*k)*ratio+.5)/ratio;local top=math.floor((y-80*k)*ratio+.5)/ratio
 local id=P.Image(view,A.root..'chop.png');local vg=view.vg
 nvgBeginPath(vg);nvgRect(vg,left,top,128*k,128*k)
 nvgFillPaint(vg,nvgImagePattern(vg,left-frame*128*k,top-row*128*k,512*k,256*k,0,id,1));nvgFill(vg)
 -- Brief blade arc follows the stroke, never a persistent magical glow.
 if not v.paused and(v.cycleTick==4 or v.cycleTick==5)then
  local b=w.buildings[u.workplaceId];local plan=b.workerJob.treePlan
  if plan then
   local tx,ty=view.project(plan.contactX,plan.contactY)
   local dx,dy=tx-x,ty-y+16*k;local length=math.max(1,math.sqrt(dx*dx+dy*dy))
   local px,py=-dy/length*13*k,dx/length*13*k
   nvgBeginPath(vg);nvgMoveTo(vg,tx-px-dx*.18,ty-py-dy*.18)
   nvgBezierTo(vg,tx+px*.2,ty+py*.2,tx+px*.75+dx*.08,ty+py*.75+dy*.08,tx+px,ty+py)
   nvgStrokeColor(vg,P.Color({244,224,172,v.cycleTick==4 and 130 or 75}));nvgStrokeWidth(vg,2*k);nvgStroke(vg)
   if v.cycleTick==5 then
    P.Rect(vg,tx-4*k,ty-2*k,2*k,k,{207,162,92});P.Rect(vg,tx+3*k,ty-4*k,k,2*k,{230,187,112})
   end
  end
 end
 return true
end
return A
