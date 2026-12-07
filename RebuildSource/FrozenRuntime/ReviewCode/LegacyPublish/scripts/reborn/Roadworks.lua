-- Road-only fieldwork, following KaM's task phases: walk, 3x11 dig ticks,
-- wait for a physical stone handoff, 3x11 lay ticks, finish. No instant paint.
local C=require('reborn.Catalog')
local Book=require('reborn.StockBook')
local Space=require('reborn.Space')
local Resources=require('reborn.Resources')
local rules=require('data.ConstructionRules')
local M={}
function M.Account(key)return 'r:'..key end
function M.Normalize(w)
 w.roadPlanKeys=w.roadPlanKeys or{};w.roadPlanSequence=w.roadPlanSequence or 0
 for key,r in pairs(w.roads)do if type(r)=='table'and r.state~='complete'and r.roadType~='bridge'then
  w.roadPlanKeys[key]=true
 end end
end
function M.Plan(w,x,y)
 local key=x..','..y;if w.roads[key]then return true,nil,0 end
 local account=w.book.accounts[M.Account(key)]
 if account then
  for _,values in ipairs({account.stock,account.incoming,account.outgoing})do
   for _,n in pairs(values)do if n~=0 then return false,'工地石料交接尚未结束',0 end end
  end
 else assert(Book.Open(w.book,M.Account(key),'road'))end
 w.roadPlanSequence=w.roadPlanSequence+1
 local r={id=w.roadPlanSequence,x=x,y=y,roadKey=key,roadType='stone',state='planned',enabled=true,
  buildPhase=0,elapsed=0,phase='等待营造匠',entrance={x=x,y=y},required={wtStone=1}}
 w.roads[key]=r;w.roadPlanKeys[key]=true;w.spatial.roads[Space.Key(x,y)]='planned'
 w.roadRevision=(w.roadRevision or 0)+1;return true,nil,1
end
local function release(w,r)
 local u=r.builderId and w.units[r.builderId]
 if u and u.roadTaskKey==r.roadKey then u.roadTaskKey=nil;u.route=nil;u.action='idle';u.state='idle'end
 r.builderId=nil
end
function M.CanRemove(w,x,y)
 local r=w.roads[x..','..y]
 if not r then return false,'此格没有道路或规划'end
 if type(r)=='table'and r.roadType=='bridge'then return false,'桥梁不使用普通道路拆除工具'end
 if type(r)=='table'and r.state~='complete'and(r.buildPhase or 0)>0 then return false,'营造匠已经开工，完工前不能取消'end
 return true
end
function M.Remove(w,x,y)
 local okay,why=M.CanRemove(w,x,y);if not okay then return false,why,0 end
 local key=x..','..y;local r=w.roads[key]
 if type(r)=='table'then release(w,r)end
 w.roads[key]=nil;w.roadPlanKeys[key]=nil;w.spatial.roads[Space.Key(x,y)]=nil
 w.roadRevision=(w.roadRevision or 0)+1;return true,nil,1
end
function M.Demands(w,out)
 for _,key in ipairs(C.Keys(w.roadPlanKeys))do local r=w.roads[key]
  if r and r.fieldKind~='corn'and(r.buildPhase or 0)>0 and not r.stoneReceived and r.builderId then
   local a=w.book.accounts[M.Account(key)]
   local ware=r.fieldKind=='wine'and'wtTimber'or'wtStone'
   local gap=1-(a.stock[ware]or 0)-(a.incoming[ware]or 0)
   if gap>0 then out[#out+1]={b=r,ware=ware,gap=gap}end
  end
 end
end
local function free(w,p)
 local key=Space.Key(p.x,p.y)
 return p.x>=1 and p.x<=w.width and p.y>=1 and p.y<=w.height and not w.spatial.blocked[key]
  and not(w.spatial.resourceBlocks or{})[key]and not Space.Occupancy(w.spatial)[key]
end
M.Free=free
function M.DeliveryRoute(w,from,r,route)
 -- KaM hands the stone to the worker from an adjacent/diagonal tile (1.42),
 -- never teleports it to a road account or stands on top of the worker.
 for _,roadsOnly in ipairs({true,false})do local best
  for _,d in ipairs({{0,-1},{1,0},{0,1},{-1,0},{1,1},{-1,1},{1,-1},{-1,-1}})do
   local p={x=r.x+d[1],y=r.y+d[2]}
   if free(w,p)then local path=route(w,from,p,roadsOnly)
    if path and(not best or #path<#best)then best=path end
   end
  end
  if best then return best end
 end
end
function M.Ready(w,key)
 local r=w.roads[key];local u=r and r.builderId and w.units[r.builderId]
 return r and r.buildPhase==4 and not r.stoneReceived and u and u.alive and u.roadTaskKey==key
  and math.abs(u.x-r.x)<1e-6 and math.abs(u.y-r.y)<1e-6
end
function M.AcceptStone(w,key)
 if not M.Ready(w,key)then return false end
 local r=w.roads[key]
 if not Book.Consume(w.book,M.Account(key),r.fieldKind=='wine'and'wtTimber'or'wtStone',1,'营造用料，搬运工现场交付')then return false end
 r.stoneReceived=true;r.buildPhase=5;r.elapsed=0;r.phase='铺设石路'
 return true
end
local function assign(w,api)
 local jobs,workers={},{}
 for key in pairs(w.roadPlanKeys)do local r=w.roads[key];local u=r and r.builderId and w.units[r.builderId]
  if u and(not u.alive or u.roadTaskKey~=key)then release(w,r);u=nil end
  if r and not u and(not r.awaitRebid or w.tick>=r.awaitRebid)then jobs[#jobs+1]=r end
 end
 table.sort(jobs,function(a,b)return a.id<b.id end)
 for _,id in ipairs(C.Keys(w.units))do local u=w.units[id]
  if u.role=='builder'and u.alive and not u.constructionId and not u.roadTaskKey and not u.roadCooldown and not u.meal and not u.commute and(not u.siteBidUntil or w.tick>=u.siteBidUntil)then workers[#workers+1]=u end
 end
 local function distance(u,r)return(u.x-r.x)^2+(u.y-r.y)^2 end
 local function attach(u,r)
  if api.setRoute(w,u,{x=r.x,y=r.y},false)then u.roadTaskKey=r.roadKey;r.builderId=u.id;return true end
 end
 -- Same bidding direction as KaM AssignFieldworks: with surplus jobs each
 -- idle worker picks the closest reachable job; otherwise each job picks a worker.
 if #jobs>#workers then
  for _,u in ipairs(workers)do
   table.sort(jobs,function(a,b)local da,db=distance(u,a),distance(u,b);return da==db and a.id<b.id or da<db end)
   for _,r in ipairs(jobs)do if not r.builderId and attach(u,r)then break end end
  end
 else
  for _,r in ipairs(jobs)do
   table.sort(workers,function(a,b)local da,db=distance(a,r),distance(b,r);return da==db and a.id<b.id or da<db end)
   for _,u in ipairs(workers)do if not u.roadTaskKey and attach(u,r)then break end end
  end
 end
end
function M.ClearField(w,x,y)
 local key=x..','..y;local changed=w.fields[key]~=nil;w.fields[key]=nil
 for _,r in pairs(w.resources)do
  if r.x==x and r.y==y and not r.removed and(Resources.Kind(r)=='corn'or Resources.Kind(r)=='wine')then
   r.removed=true;r.quantity=0;changed=true
  end
 end
 if changed then w.resourceRevision=(w.resourceRevision or 0)+1 end
end
function M.Update(w,api)
 if not next(w.roadPlanKeys)then return end
 assign(w,api)
 for _,key in ipairs(C.Keys(w.roadPlanKeys))do local r=w.roads[key]
  if r then
   local u=r.builderId and w.units[r.builderId]
   if not u then r.phase='等待营造匠'
   else
    local nextPoint=u.route and u.route[u.routeIndex]
    if nextPoint and not free(w,nextPoint)then u.route=nil;api.setRoute(w,u,{x=r.x,y=r.y},false)end
    if u.route and not api.move(u)then r.phase='营造匠前往道路工地'
    elseif math.abs(u.x-r.x)>1e-6 or math.abs(u.y-r.y)>1e-6 then
     api.setRoute(w,u,{x=r.x,y=r.y},false);r.phase='等待可达的施工通道'
    else
     u.action='work';u.state='working'
     if r.fieldKind then
      r.elapsed=r.elapsed+1;r.state='building'
      if r.buildPhase==0 then r.buildPhase=1 end
      if r.fieldKind=='wine'and r.buildPhase<4 and r.elapsed>=rules.wineDigTicks then r.buildPhase=4;r.elapsed=0 end
      local finished=r.fieldKind=='corn'and r.elapsed>=rules.cornTicks or r.fieldKind=='wine'and r.buildPhase==5 and r.elapsed>=rules.wineLayTicks
      r.phase=r.buildPhase==4 and'等待葡萄架木料'or'开垦田地'
      if finished then
       release(w,r);w.roads[key]=nil;w.spatial.roads[Space.Key(r.x,r.y)]=nil;w.roadPlanKeys[key]=nil
       assert(api.field(w,r.x,r.y,r.fieldKind,true));w.metrics.fieldsConstructed=(w.metrics.fieldsConstructed or 0)+1
      end
     elseif r.buildPhase==0 then
      Resources.ClearExhausted(w,r.x,r.y);r.state='building';r.buildPhase=1;r.elapsed=0;r.phase='挖路基'
     elseif r.buildPhase==4 then
      r.phase='等待脚夫送来 1 石料';r.elapsed=r.elapsed+1
      local a=w.book.accounts[M.Account(key)]
      if w.normalVersion and r.elapsed>=120 and(a.incoming.wtStone or 0)==0 then
       release(w,r);r.awaitRebid=w.tick+30;r.elapsed=0;u.siteBidUntil=w.tick+20
      end
     elseif r.buildPhase<8 then
      if r.buildPhase==7 then M.ClearField(w,r.x,r.y)end
      r.elapsed=r.elapsed+1;r.phase=r.buildPhase<4 and'挖路基'or'铺设石路'
      if r.elapsed>=11 then r.buildPhase=r.buildPhase+1;r.elapsed=0 end
     else
      release(w,r);u.roadCooldown=5;w.roadPlanKeys[key]=nil;assert(api.complete(w,r.x,r.y,'stone'))
      w.metrics.roadsConstructed=(w.metrics.roadsConstructed or 0)+1
     end
    end
   end
  end
 end
end
function M.Check(w)
 for key in pairs(w.roadPlanKeys)do local r=w.roads[key]
  if not r or r.state=='complete'or not w.book.accounts[M.Account(key)]then return false,'道路施工计划无效'end
  if not r.buildPhase or r.buildPhase<0 or r.buildPhase>8 then return false,'道路施工阶段无效'end
  if r.buildPhase>=5 and not r.stoneReceived then return false,'道路未收到石料就开始铺设'end
 end
 return true
end
return M
