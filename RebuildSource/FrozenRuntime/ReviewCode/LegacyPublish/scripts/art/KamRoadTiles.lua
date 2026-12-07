-- KaM's cardinal overlay contract (N=1,E=2,S=4,W=8). The tuple is the
-- original base-tile number and clockwise quarter-turn, not a road material.
local M={cellPixels=40,sourcePixels=32,states={
 {248,0},{248,0},{248,1},{250,3},
 {248,0},{248,0},{250,0},{252,0},
 {248,1},{250,2},{248,1},{252,3},
 {250,1},{252,2},{252,1},{254,0}}}
function M.Mask(w,x,y)
 local mask=0
 for _,d in ipairs({{0,-1,1},{1,0,2},{0,1,4},{-1,0,8}})do
  local r=w.roads[(x+d[1])..','..(y+d[2])]
  if r==true or r=='complete'or type(r)=='table'and r.state=='complete'then mask=mask+d[3]end
 end
 return mask
end
function M.Get(mask)local s=M.states[mask+1];return s[1],s[2]end
return M
