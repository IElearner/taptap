-- Authored curved approaches on the real one-cell road graph. Terrain, starting
-- buildings, bridges and resource positions are shared with the fixed map.
local Brush=require('reborn.RoadBrush')
local M={version=16,paths={
 -- Village crescent and diagonal link between the four unchanged frontages.
 {{9,10},{12,12},{16,13},{20,12},{19,10}},
 {{13,12},{16,15},{16,17},{15,20}},
 {{9,17},{12,18},{15,20},{18,19},{21,17}},
 -- The long east-west street now bends toward the eastern bridge approach.
 {{21,17},{24,19},{28,20},{32,18},{36,18},{38,20}},
 {{38,20},{39,20}},
 -- Follow the open slope through the cliffs; bridge cells remain unchanged.
 {{15,20},{17,23},{16,26},{16,28},{15,31},{15,32}},
 -- A shallow curve toward the southern forest, avoiding the existing trees.
 {{15,36},{16,38},{20,37},{24,38},{27,39},{31,38}}
}}
function M.Build(w,base)
 local cells={}
 local function add(x,y)cells[x..','..y]={x=x,y=y}end
 -- Keep the narrow, terrain-constrained eastern bank and mining access.
 for _,p in ipairs(base)do if p.x>=39 then add(p.x,p.y)end end
 for _,path in ipairs(M.paths)do for i=2,#path do
  for _,p in ipairs(Brush.Trace({x=path[i-1][1],y=path[i-1][2]},{x=path[i][1],y=path[i][2]}))do add(p.x,p.y)end
 end end
 for _,b in pairs(w.buildings)do add(b.entrance.x,b.entrance.y)end
 local out={};for _,p in pairs(cells)do out[#out+1]=p end
 table.sort(out,function(a,b)return a.y==b.y and a.x<b.x or a.y<b.y end)
 return out
end
return M
