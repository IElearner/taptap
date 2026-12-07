-- Independent formations and movement orders; no original-game combat loop is called.
local Space=require('reborn.Space')
local M={shapes={'line','block','column','wedge'},names={line='横列',block='方阵',column='纵队',wedge='楔形'}}
local faces={'N','E','S','W'}
local vectors={N={0,-1},E={1,0},S={0,1},W={-1,0}}
function M.Offset(index,count,shape)
 local i=index-1
 if shape=='line'then return i-(count-1)/2,0 end
 if shape=='column'then return 0,i-math.floor(count/2)end
 if shape=='wedge'then if i==0 then return 0,0 end;local row=math.ceil(i/2);return i%2==1 and-row or row,row end
 local width=math.ceil(math.sqrt(count));return i%width-math.floor(width/2),math.floor(i/width)
end
function M.Targets(g,x,y,shape,face)
 local v=vectors[face];local targets={};local seen={}
 for i,uid in ipairs(g.unitIds)do
  local a,b=M.Offset(i,#g.unitIds,shape)
  local xx,yy=math.floor(x-v[2]*a-v[1]*b+.5),math.floor(y+v[1]*a-v[2]*b+.5)
  local key=Space.Key(xx,yy);assert(not seen[key],'formation slot collision');seen[key]=true;targets[uid]={x=xx,y=yy}
 end
 return targets
end
function M.Order(w,id,x,y,shape,face)
 local g=w.squads[id];if not g then return false,'请选择军队'end
 shape=shape or g.shape;face=face or g.facing
 if not M.names[shape]or not vectors[face]then return false,'无效阵型或朝向'end
 local slots=M.Targets(g,x,y,shape,face);local routes={}
 for _,uid in ipairs(g.unitIds)do local u=w.units[uid];local p=slots[uid]
  local from={x=math.floor(u.x+.5),y=math.floor(u.y+.5)}
  local route=Space.Route(w.spatial,from,p,false)
  if not route then return false,'阵位越界、受阻或无法到达'end
  routes[uid]=Space.AlignRoute(u,route)
 end
 g.shape,g.facing,g.x,g.y,g.slots,g.state=shape,face,x,y,slots,'marching'
 for uid,route in pairs(routes)do local u=w.units[uid];u.route=route;u.routeIndex=1;u.orderSquad=id end
 w.metrics.orders=w.metrics.orders+1;return true
end
function M.Rotate(w,id)local g=w.squads[id];if not g then return false end;local n=1;for i,f in ipairs(faces)do if f==g.facing then n=i end end;return M.Order(w,id,g.x,g.y,g.shape,faces[n%4+1])end
function M.Stop(w,id)
 local g=w.squads[id];if not g then return false end
 for _,uid in ipairs(g.unitIds)do local u=w.units[uid];u.route=nil;u.action='idle'end
 g.state='ready';return true
end
return M
