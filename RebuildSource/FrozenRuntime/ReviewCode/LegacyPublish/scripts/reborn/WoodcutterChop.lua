-- Anatomical action and actual tree-root contact share one measured contract.
local tips=require('data.WoodcuttersChopContacts')
local M={version=18,cycleTicks=10}
function M.Frame(elapsed)
 local t=(elapsed or 0)%10
 return t<2 and 0 or t<5 and 1 or t<7 and 2 or 3
end
function M.Plan(r,cell,geometryVersion)
 if cell.x==r.x then return nil end
 local dx,dy=r.x-cell.x,r.y-cell.y
 local direction=math.abs(dx)>math.abs(dy)and(dx>0 and'E'or'W')or(dy>0 and'S'or'N')
 if direction~='E'and direction~='W'then return nil end
 local tip=geometryVersion==43 and{x=direction=='W'and-21 or 21,y=-18}or tips[direction]
 local rootX=r.x+(r.artOffsetX or 0)/40;local rootY=r.y+(r.artOffsetY or 0)/40
 -- Touch the near side of the actual trunk, 10px above its ground anchor.
 local tx=rootX+(direction=='E'and-6 or direction=='W'and 6 or 0)/40
 local height=direction=='S'and 22 or 10
 local ty=rootY+(-height+(direction=='N'and 4 or direction=='S'and-4 or 0))/40
 local x,y=tx-tip.x/40,ty-tip.y/40
 -- Keep feet within the same legally reached cell, outside the blocked tree.
 if math.abs(x-cell.x)>.49 or math.abs(y-cell.y)>.49 then return nil end
 return{x=x,y=y,direction=direction,contactX=tx,contactY=ty,treeId=r.id}
end
function M.Prefer(w,j)
 if not j.preferredChopDirection then
  local state=w.woodcutterRandomState or(w.seed or 24539)
  state=(state*48271)%2147483647;w.woodcutterRandomState=state
  j.preferredChopDirection=state%2==0 and'W'or'E'
 end
 return j.preferredChopDirection
end
function M.Animation(u,j,elapsed,paused)
 u.direction=j.treePlan and j.treePlan.direction or u.direction
 u.visualAnimation={version=1,owner='woodcutter-chop-v18',phase='chop',action='uaWork',direction=u.direction,
  frameCount=4,frameIndex0=M.Frame(elapsed),elapsedTicks=elapsed,cycleTick=(elapsed or 0)%10,loop=true,paused=paused or false,visibility='world'}
end
function M.Active(w,u,resolved)
 local b=w.buildings and w.buildings[u.workplaceId]
 return u.type=='utWoodcutter'and(u.direction=='W'or u.direction=='E')and b and b.type=='htWoodcutters'and b.workerJob and b.workerJob.phase=='working'
  and u.visualAnimation and u.visualAnimation.owner=='woodcutter-chop-v18'and resolved.visible
end
return M
