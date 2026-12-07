-- One coherent master owns the floor, station, stock supports and front lips.
-- All moving people are complete poses. No rotated limb or torso cutout.
local P=require('art.Draw')
local Flow=require('reborn.Workflow43')
local Props={wtTrunk={path='art/sawmill-v44/log.png',w=29,h=13},wtTimber={path='art/sawmill-v44/plank.png',w=24,h=9}}
local M={}
local dirs={W=0,E=1,S=2,N=3}
local function sprite(v,name,x,y,z)
 P.Sprite(v,'art/sawmill-v44/'..name..'.png',x,y,384*z,384*z)
end
local function material(v,ware,cx,base,scale,x,y,z)
 local a=Props[ware];if not a then return end
 P.Sprite(v,a.path,x+(cx-a.w*scale/2)*z,y+(base-a.h*scale)*z,a.w*scale*z,a.h*scale*z)
end
function M.Draw(v,b,w,x,y,z,s,open)
 sprite(v,'architecture',x,y,z)
 if open then sprite(v,'door-open',x,y,z)end
 local logs={{192,318},{201,318},{197,310}}
 for i=1,math.min(3,b.inventory.wtTrunk or 0)do local at=logs[i];material(v,'wtTrunk',at[1],at[2],.65,x,y,z)end
 for i=1,math.min(4,b.inventory.wtTimber or 0)do material(v,'wtTimber',297,320-i*4,.85,x,y,z)end
 local a=s.actor
 -- The material in process is on the real work account; it is never counted
 -- both on the cradle and on the bench. It stays visible for this recipe.
 local account=w.book.accounts['work:'..b.id]
 if a and a.mode=='work'and b.task and account and(account.stock.wtTrunk or 0)>0 then
  material(v,'wtTrunk',250,313,1,x,y,z)
 end
 if s.present and Flow.ActorVisible(a)then
  local px,py=x+a.x*z,y+a.y*z
  if a.mode=='work'then
   local f=math.floor(s.elapsed/6)%2
   P.Sprite(v,'art/sawmill-v44/work-'..f..'.png',px-32*z,py-56*z,64*z,64*z)
   if b.task and s.elapsed%12>=5 and s.elapsed%12<=8 then
    for i=1,3 do P.Rect(v.vg,x+(238+i*2)*z,y+(308+s.elapsed%12-5+i%2)*z,z,z,{192,149,88})end
   end
  else
   local direction=a.direction or'S'
   if a.mode=='take'then direction='W'elseif a.mode=='put'then direction='E'end
   local row=dirs[direction]
   if a.mode=='walk'then
    local f=math.floor((a.distance or 0)/8)%4
    P.Slice(v,'art/people-clarity-v14/utCarpenter.png',f*64,row*64,64,64,256,256,px-32*z,py-56*z,64*z,64*z)
   else
    P.Slice(v,'art/people-clarity-v14/utCarpenter-idle.png',row*64,0,64,64,256,64,px-32*z,py-56*z,64*z,64*z)
   end
   if a.carryWare then material(v,a.carryWare,a.x+4,a.y-12,.65,x,y,z)end
  end
 end
 -- Restrict foreground occlusion to the actual low support lips. Neither the
 -- table nor a rectangular facade mask is ever drawn across the worker.
 sprite(v,'cradle-front',x,y,z)
 sprite(v,'board-rack-front',x,y,z)
end
return M
