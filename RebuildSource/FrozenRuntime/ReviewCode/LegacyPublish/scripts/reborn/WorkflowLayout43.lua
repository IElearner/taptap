local Data=require('data.WorkflowsV43')
-- Apply the existing sawmill revision before either occupancy or work setup
-- reads it; save loading must not depend on which module was required first.
require('data.SawmillV44').Configure(Data)
local Space=require('reborn.Space')
local M={}
function M.For(kind)
 local p=assert(Data.buildings[kind]);local w,h=p.footprint[1],p.footprint[2]
 if kind=='htSwine'then return Space.Layout({'#########','#########','##D######','##.######'})end
 local col=math.max(0,math.min(w-1,math.floor((w-1)*.5+(p.door[1]-p.canvas[1]*.5)/40+.5)))
 local rows={};for y=1,h do rows[y]=string.rep('#',w)end
 rows[h]=string.rep('#',col)..'D'..string.rep('#',w-col-1)
 return Space.Layout(rows)
end
return M
