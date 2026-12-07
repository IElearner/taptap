-- Dedicated inspection world. All positions are advanced by Game.move at the
-- normal simulation pace; no presentation-only lap, speed, or teleport loop.
local Space=require('reborn.Space')
local Brush=require('reborn.RoadBrush')
local Book=require('reborn.StockBook')
local Resources=require('reborn.Resources')
local Roster=require('art.AllWalkV6Roster')
local M={}
local outer={{7,11},{11,10},{15,11},{20,10},{25,11},{29,12},{33,11},{35,14},{33,17},{34,20},{29,21},{25,20},{21,21},{17,20},{13,21},{9,20},{7,17},{7,14},{7,11}}
local paths={
 {name='不规则外环',count=10,points=outer},
 {name='S 弯环线',count=8,points={{11,10},{12,12},{17,13},{22,12},{27,14},{24,16},{20,17},{20,19},{25,20},{21,21},{17,20},{13,21},{9,20},{7,17},{7,14},{7,11},{11,10}}},
 {name='交叉路口环线',count=7,points={{7,14},{11,16},{16,16},{20,17},{24,18},{29,17},{33,17},{34,20},{29,21},{25,20},{21,21},{17,20},{13,21},{9,20},{7,17},{7,14}}},
 {name='折返支路',count=4,points={{16,16},{16,18},{13,19},{16,18},{16,16}}},
 {name='连续斜向小环',count=4,points={{29,12},{33,16},{33,17},{35,14},{33,11},{29,12}}}
}
local function expand(points)
 local out={}
 for i=2,#points do for _,p in ipairs(Brush.Trace({x=points[i-1][1],y=points[i-1][2]},{x=points[i][1],y=points[i][2]}))do
  local prior=out[#out];if not prior or p.x~=prior.x or p.y~=prior.y then out[#out+1]={x=p.x,y=p.y}end
 end end
 local first,last=out[1],out[#out];assert(first.x==last.x and first.y==last.y,'review loop is open');table.remove(out)
 return out
end
function M.Create(api,addUnit)
 local w=api.CreateReviewFoundation(24539)
 w.name='不规则道路行走检阅';w.scenario='reborn-road-walk-review-v12'
 -- Clear the dedicated field, not the ordinary game. Keep the authored ground,
 -- cliffs, river, bridges, and distant forest. No road is painted across a blocker.
 w.buildings={};w.spatial.buildings={};w.units={};w.carriers={};w.squads={};w.fields={};w.warehouseId=nil;w.book=Book.New()
 for id,r in pairs(w.resources)do if r.x>=6 and r.x<=37 and r.y>=8 and r.y<=24 then
  w.resources[id]=nil
  if w.terrain[r.x..','..r.y]=='grass'then w.spatial.blocked[Space.Key(r.x,r.y)]=nil end
 end end
 Resources.Normalize(w)
 local kept={};w.spatial.roads={}
 for key,r in pairs(w.roads)do if r.roadType=='bridge'then kept[key]=r;w.spatial.roads[Space.Key(r.x,r.y)]='complete'end end
 w.roads=kept;w.roadPlanKeys={};w.roadPlanSequence=0;w.roadRevision=(w.roadRevision or 0)+1
 w.roadWalkReview={version=12,routes={},members={},normalSpeed=80,
  focusLabels={'斜向小环','S 形弯路','折返支路','交叉路口','总览'}}
 w.mapPlan={id='road-walk-review-v12',name='道路检阅场',focus={
  {x=31,y=14,zoom=1},{x=19,y=14,zoom=1},{x=14,y=18,zoom=1.15},{x=21,y=17,zoom=1},{x=21,y=15.5,zoom=.5}}}
 for _,spec in ipairs(paths)do local cells=expand(spec.points)
  for _,p in ipairs(cells)do assert(api.AddRoad(w,p.x,p.y,'stone'),'review road blocked: '..p.x..','..p.y)end
  w.roadWalkReview.routes[#w.roadWalkReview.routes+1]={name=spec.name,cells=cells,count=spec.count}
 end
 local used={};local role=0
 for routeId,r in ipairs(w.roadWalkReview.routes)do for i=1,r.count do
  role=role+1;local start=math.floor((i-.5)*#r.cells/r.count)%#r.cells+1
  for _=1,#r.cells do local p=r.cells[start];if not used[p.x..','..p.y]then break end;start=start%#r.cells+1 end
  local p=r.cells[start];assert(not used[p.x..','..p.y],'duplicate review spawn');used[p.x..','..p.y]=true
  local u=addUnit(w,Roster[role].unitId,p.x,p.y,'road-review');local walk={};local from=p
  -- Each link is checked through the same complete-road router used by logistics.
  for n=1,#r.cells do local target=r.cells[(start+n-1)%#r.cells+1]
   local segment=assert(Space.Route(w.spatial,from,target,true),'review route disconnected')
   assert(#segment==1,'review route took a shortcut');walk[#walk+1]=segment[1];from=target
  end
  u.route,u.routeIndex=walk,1;u.action='walk'
  local first=walk[1];u.direction=first.x~=p.x and(first.x>p.x and'E'or'W')or(first.y>p.y and'S'or'N')
  w.roadWalkReview.members[#w.roadWalkReview.members+1]={id=u.id,name=Roster[role].name,routeId=routeId,laps=0}
 end end
 assert(role==#Roster and role==33)
 w.testNotes='独立道路行走检阅：33 角色、5 条循环路线；沿用正式地形与道路图块，检阅区域清空建筑和资源以便看清脚步。只运行正常行走，普通游戏与玩家存档不改动。'
 w.paused=false;w.speed=1;assert(api.Check(w));return w
end
function M.Update(w,move)
 for _,member in ipairs(w.roadWalkReview.members)do local u=w.units[member.id]
  u.previousX,u.previousY=u.x,u.y
  move(u)
  -- Reset at the final arrival, avoiding a stationary tick at every waypoint/lap.
  if u.routeIndex>#u.route then member.laps=member.laps+1;u.routeIndex=1 end
 end
end
function M.Check(w)
 local review=w.roadWalkReview;if not review then return true end
 if #review.members~=33 or #review.routes~=5 or w.speed~=1 then return false,'道路行走检阅配置无效'end
 local seen={}
 for _,member in ipairs(review.members)do local u=w.units[member.id]
  if not u or not u.alive or seen[u.type]or not u.route or #u.route==0 then return false,'道路检阅人物无效'end
  seen[u.type]=true
  for _,p in ipairs(u.route)do if w.spatial.roads[Space.Key(p.x,p.y)]~='complete'then return false,'检阅路线离开已建成道路'end end
  if w.spatial.roads[Space.Key(math.floor(u.x+.5),math.floor(u.y+.5))]~='complete'then return false,'检阅人物离开道路'end
 end
 return true
end
return M
