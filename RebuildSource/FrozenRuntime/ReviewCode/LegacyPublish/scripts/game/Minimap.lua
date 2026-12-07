local UI=require('urhox-libs/UI')
local S=require('game.Style')
local E=require('sim.Exploration')
local M={}
local inset=7
local inks={grass={85,108,64,255},meadow={108,128,72,255},dirt={135,112,76,255},sand={165,148,105,255},water={62,101,113,255},mountain={104,105,96,255},fog={31,37,34,255}}
function M.Create(state,action,size)
 local panel=UI.Panel{id='world-minimap',width='100%',height=size or 145,backgroundColor={0,0,0,0},borderRadius=6,backgroundImage=require('game.Art').panels.minimap,backgroundFit='sliced',backgroundSlice={8,8,8,8}}
 local base=panel.Render
 panel.Render=function(self,vg)
  base(self,vg)
  local w=state.native.authority;local r=self:GetAbsoluteLayout();local sx,sy=(r.w-inset*2)/w.width,(r.h-inset*2)/w.height
  local grouped={}
  for y=1,w.height,4 do for x=1,w.width,4 do
   local kind=E.IsExplored(w,x,y)and(w.terrain[x..','..y]or'grass')or'fog'
   grouped[kind]=grouped[kind]or{};grouped[kind][#grouped[kind]+1]={x,y}
  end end
  nvgSave(vg);nvgIntersectScissor(vg,r.x+inset,r.y+inset,r.w-inset*2,r.h-inset*2)
  for kind,points in pairs(grouped)do
   local c=inks[kind]or inks.grass;nvgBeginPath(vg)
   for _,p in ipairs(points)do nvgRect(vg,r.x+inset+(p[1]-1)*sx,r.y+inset+(p[2]-1)*sy,4*sx+.5,4*sy+.5)end
   nvgFillColor(vg,nvgRGBA(table.unpack(c)));nvgFill(vg)
  end
  for _,b in pairs(w.buildings)do if b.state~='destroyed'and E.IsExplored(w,b.x,b.y)then
   local c=(b.team or'player')=='player'and{220,195,135,255}or{180,78,60,255}
   nvgBeginPath(vg);nvgRect(vg,r.x+inset+(b.x-1)*sx,r.y+inset+(b.y-1)*sy,math.max(3,3*sx),math.max(3,3*sy));nvgFillColor(vg,nvgRGBA(table.unpack(c)));nvgFill(vg)
  end end
  for _,u in pairs(w.units)do if u.alive and not u.inBuildingId and E.IsExplored(w,u.x,u.y)then
   local c=(u.team or'player')=='player'and{130,191,213,255}or{224,101,77,255}
   nvgBeginPath(vg);nvgRect(vg,r.x+inset+(u.x-1)*sx,r.y+inset+(u.y-1)*sy,2,2);nvgFillColor(vg,nvgRGBA(table.unpack(c)));nvgFill(vg)
  end end
  local cell=require('scheme1.World').cell;local span=state.span/cell
  local cx,cy=state.focusX/cell,state.focusZ/cell
  nvgBeginPath(vg);nvgRect(vg,r.x+inset+(cx-span*.65-1)*sx,r.y+inset+(cy-span*.45-1)*sy,span*1.3*sx,span*.9*sy)
  nvgStrokeWidth(vg,1);nvgStrokeColor(vg,nvgRGBA(245,234,195,235));nvgStroke(vg);nvgRestore(vg)
 end
 panel.props.onClick=function(self,event)
  local r=self:GetAbsoluteLayout();local w=state.native.authority
  local x=math.max(1,math.min(w.width,1+(event.x-r.x-inset)/(r.w-inset*2)*w.width))
  local y=math.max(1,math.min(w.height,1+(event.y-r.y-inset)/(r.h-inset*2)*w.height))
  action('mapFocus',{x=x,y=y})
 end
 return panel
end
return M
