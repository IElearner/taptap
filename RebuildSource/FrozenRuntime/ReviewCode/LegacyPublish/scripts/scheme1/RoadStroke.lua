-- Intersect the pointer segment with cells centred on integer map coordinates.
-- At a corner, keep a single connecting neighbour (prefer an available one).
local S={}
local function cell(value)return math.floor(value+.5)end
function S.Append(stroke,x,y,visit,canCross)
 local tx,ty=cell(x),cell(y)
 if stroke.x==nil then
  stroke.x,stroke.y=x,y
  return visit(tx,ty)
 end
 local x0,y0=stroke.x,stroke.y
 local cx,cy=cell(x0),cell(y0)
 stroke.x,stroke.y=x,y
 local dx,dy=x-x0,y-y0
 local sx=dx>=0 and 1 or -1
 local sy=dy>=0 and 1 or -1
 local nextX=dx==0 and math.huge or (cx+sx*.5-x0)/dx
 local nextY=dy==0 and math.huge or (cy+sy*.5-y0)/dy
 while cx~=tx or cy~=ty do
  local useX=cy==ty or (cx~=tx and nextX<nextY)
  if cx~=tx and cy~=ty and math.abs(nextX-nextY)<1e-8 then
   local openX,openY=canCross(cx+sx,cy),canCross(cx,cy+sy)
   if openX==openY then useX=sx>0 else useX=openX end
  end
  if useX then cx=cx+sx;nextX=nextX+1/math.abs(dx)
  else cy=cy+sy;nextY=nextY+1/math.abs(dy)end
  if not visit(cx,cy)then return false end
 end
 return true
end
return S
