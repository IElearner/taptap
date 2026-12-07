-- Authored single-cell routes with alternating turns. With KaM corner coverage
-- these read as diagonal approaches and gentle bends, not square stair treads.
local Brush=require('reborn.RoadBrush')
local M={}
M.paths={
 {{9,10},{11,11},{14,12},{17,11},{19,10}},
 {{9,10},{12,12},{13,14},{12,16},{12,17},{9,17}},
 {{9,17},{12,18},{16,19},{19,18},{21,17}},
 {{21,17},{25,18},{29,19},{33,18},{36,18},{38,19}}}
function M.Build(w,base)
 local cells={}
 local function add(x,y)cells[x..','..y]={x=x,y=y}end
 for _,p in ipairs(base)do
  if p.y>19 or p.x>38 then add(p.x,p.y)end
 end
 for _,path in ipairs(M.paths)do for i=2,#path do
  for _,p in ipairs(Brush.Trace({x=path[i-1][1],y=path[i-1][2]},{x=path[i][1],y=path[i][2]}))do add(p.x,p.y)end
 end end
 -- Explicit frontage cells remain at each unchanged opening building entrance.
 for _,b in pairs(w.buildings)do add(b.entrance.x,b.entrance.y)end
 local out={};for _,p in pairs(cells)do out[#out+1]=p end
 table.sort(out,function(a,b)return a.y==b.y and a.x<b.x or a.y<b.y end)
 return out
end
return M
