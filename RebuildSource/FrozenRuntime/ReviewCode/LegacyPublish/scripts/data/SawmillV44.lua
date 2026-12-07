-- The geometry of one redesigned building, independent of production recipes.
local M={bounds={82,140,334,362}}
function M.Configure(data)
 local p=data.buildings.htSawmill
 p.presentationVersion=44
 p.workFeet={219,321};p.contact={232,306};p.facing='E'
 p.inputPoint={214,334};p.outputPoint={276,334};p.laneY=340
 p.walkToWindow={157,331};p.rest='inside';p.restFacing='N'
 p.restDescription='Walk through the main-house door and rest inside, then return through the same doorway.'
 p.workDescription='Face east beside the saw trestle; fixed feet and whole-body poses, only wrist and saw shift one pixel.'
 p.station={233,311,55,6};p.restAperture=nil
 p.footprint={7,4}
end
return M
