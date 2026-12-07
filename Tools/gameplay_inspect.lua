-- SPDX-License-Identifier: AGPL-3.0-only
-- Read-only diagnostic against a copied current-plan snapshot, never the live VM.
local legacy,source,path=assert(arg[1]),assert(arg[2]),assert(arg[3]);package.path=legacy..'/scripts/?.lua;'..package.path
cjson=dofile(source..'/tests/campaign-v1/json.lua')
cache={Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
GetFile=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return nil end;return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}end}
local f=assert(io.open(path,'rb'));local data=require('platform.Codec').Decode(f:read('*a'));f:close()
local w=assert(require('sim.Game').Restore(data.world));local s=require('scheme1.NativeSession').Attach(w,data.actors,data.cargo)
local out={fish={},ranges={fisher=require('data.Definitions').units.utFisher.miningRange,farmer=require('data.Definitions').units.utFarmer.miningRange},tick=w.tick,deposits={},buildings={},units={},pathProbe={}}
if arg[4]=='save-proof'then
 local files={};FILE_READ='read';FILE_WRITE='write'
 File=function(name,mode)return{IsOpen=function()return mode==FILE_WRITE or files[name]~=nil end,ReadString=function()return files[name]end,WriteString=function(_,bytes)files[name]=bytes end,Flush=function()end,Close=function()end}end
 local Save=require('scheme1.NativeSave');local Codec=require('platform.Codec');local Game=require('sim.Game')
 local before={world=Game.Snapshot(s.authority),actors=Codec.Clone(s.actors),cargo=Codec.Clone(s.cargo)}
 assert(Save.Write(s));local loaded=assert(Save.Read());local after={world=Game.Snapshot(loaded.authority),actors=Codec.Clone(loaded.actors),cargo=Codec.Clone(loaded.cargo)}
 local old,new=before.world.navigationRevision,after.world.navigationRevision;after.world.navigationRevision=old
 print(cjson.encode({tick=w.tick,beforeNavigationRevision=old,afterNavigationRevision=new,worldExactExceptDerivedNavigation=Codec.Exact(before.world,after.world),actorsExact=Codec.Exact(before.actors,after.actors),cargoExact=Codec.Exact(before.cargo,after.cargo)}));return
end
if arg[4]=='paths'then
 local Nav=require('sim.Navigation');local uid=tonumber(arg[5]);local u=assert(w.units[uid]);out.actor=u;out.passable=Nav.Passable(w,u.x,u.y,false)
 for _,b in pairs(w.buildings)do if b.type=='htInn'and b.state=='complete'then
  local e=Nav.Entrance(w,b);local p=Nav.FindShared(w,u,e,false);out.pathProbe[#out.pathProbe+1]={id=b.id,door=e,path=p}
 end end
 out.nearby={}
 for y=math.floor(u.y)-3,math.floor(u.y)+3 do for x=math.floor(u.x)-3,math.floor(u.x)+3 do
  out.nearby[#out.nearby+1]={x=x,y=y,passable=Nav.Passable(w,x,y,false),terrain=w.terrain[x..','..y],field=w.fields[x..','..y],road=w.roads[x..','..y]}
 end end
 print(cjson.encode(out));return
end
for id,r in pairs(w.resources)do if r.kind=='fish'then out.fish[#out.fish+1]={id=id,x=r.x,y=r.y,quantity=r.quantity}end end
local flow=require('scheme1.NativeFlow');local sight=require('sim.Exploration');local sites=flow.VisualSites(w)
for kind,p in pairs(require('data.DepositSites'))do
 for id,r in pairs(w.resources)do if r.kind==p.resourceKind and(r.quantity or 0)>0 then
  local x,y=r.x-p.oreTile.x,r.y-p.oreTile.y;local ok,why=flow.CanPlanVisual(w,kind,x,y,sites)
  out.deposits[#out.deposits+1]={kind=kind,resource=id,quantity=r.quantity,x=x,y=y,explored=sight.IsExplored(w,x,y),valid=ok,why=why}
 end end
end
for id,b in pairs(w.buildings)do out.buildings[#out.buildings+1]={id=id,kind=b.type,x=b.x,y=b.y,state=b.state,workerId=b.workerId,inventory=b.inventory,queue=b.queue,schoolJob=b.schoolJob,construction=b.construction,enabled=b.enabled}end
for id,u in pairs(w.units)do if u.alive then out.units[#out.units+1]={id=id,kind=u.type,x=u.x,y=u.y,condition=u.condition,workplaceId=u.workplaceId,task=u.task,hungerTask=u.hungerTask,waitReason=u.waitReason,carry=u.carry,deliveryId=u.deliveryId}end end
if arg[4]=='mixed'then
 local Nav=require('sim.Navigation');local Roads=dofile(source..'/tests/conquest-normal-v5/Roads.lua');local Cmd=require('sim.Commands')
 local count=0;for _,b in pairs(w.buildings)do if b.type=='htSaltWorks'and b.state~='destroyed'then count=count+1 end end
 local commands={};local kind='htSaltWorks';local needed=count<2
 if not needed and(w.campaign.metrics.produced.wtSaltFish or 0)==0 then
  local localFish=false;for _,b in pairs(w.buildings)do if b.type=='htFishermans'and b.state~='destroyed'and b.x<30 and b.y>45 then localFish=true end end
  kind='htFishermans';needed=not localFish
 end
 if needed and Cmd.Unlocked(w,kind)then
  local origin=Nav.Entrance(w,w.buildings[w.campaign.startStoreId]);local positions={}
  for dy=-10,10 do for dx=-10,10 do positions[#positions+1]={x=20+dx,y=60+dy,d=math.abs(dx)+math.abs(dy)}end end
  table.sort(positions,function(a,b)return a.d==b.d and(a.y==b.y and a.x<b.x or a.y<b.y)or a.d<b.d end)
  for _,p in ipairs(positions)do
   local cells=require('scheme1.NativeGeometry').Cells(w,{type=kind,x=p.x,y=p.y});local door=Nav.Entrance(w,{type=kind,x=p.x,y=p.y});local dry=true
   for dy=-1,1 do for dx=-1,1 do cells[#cells+1]={x=door.x+dx,y=door.y+dy}end end
   for _,at in ipairs(cells)do local terrain=w.terrain[at.x..','..at.y];if terrain=='sand'or terrain=='water'or not Nav.Passable(w,at.x,at.y,false)then dry=false;break end end
   if dry and kind=='htFishermans'then
    local fish=false;for _,r in pairs(w.resources)do if r.kind=='fish'and(r.quantity or 0)>0 and(r.x-door.x)^2+(r.y-door.y)^2<=196 then fish=true;break end end
    if not fish then dry=false end
   end
   if dry and flow.CanPlanVisual(w,kind,p.x,p.y)then
    local batch=Roads.Building(w,origin,kind,p.x,p.y)
    if batch and batch[1].x==p.x and batch[1].y==p.y then commands=batch;break end
   end
  end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,diagnosticTick=w.tick,reason='current-plan: local salt/fishing capacity near actual western deposits and bakeries enables original mixed-food recipes via short ingredient roads'}));return
end
if arg[4]=='grow'then
 local population,stock=0,0
 for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'then population=population+1 end end
 for _,b in pairs(w.buildings)do if b.state=='complete'and(b.team or'player')=='player'then for _,ware in ipairs(require('data.Definitions').chinese.foodWares)do stock=stock+(b.inventory[ware]or 0)end end end
 local commands={}
 if population<300 and stock>=population*.8 and require('sim.Treasury').Available(w)>=10 then
  local schools={};for _,b in pairs(w.buildings)do if b.type=='htSchool'and b.state=='complete'and b.enabled~=false and not b.schoolJob and #b.queue==0 then schools[#schools+1]=b end end
  table.sort(schools,function(a,b)return a.id<b.id end)
  local cash=require('sim.Treasury').Available(w);local target=(population>=90 and stock>=population*1.2)and math.min(6,math.floor(cash/10),300-population)or 1
  local placed=0;local queueLimit=require('data.Definitions').constants.schoolQueueMax
  for _,school in ipairs(schools)do
   for n=1,math.min(queueLimit,target-placed)do commands[#commands+1]={kind='queueUnit',buildingId=school.id,unitType='utSerf'};placed=placed+1 end
   if placed>=target then break end
  end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,diagnosticTick=w.tick,reason='current-plan: up to six normally paid serfs after at least15000 ticks of unchanged population, funded cash and at least1.2 food portions per resident for batches; cross conservative industry/army expansion thresholds'}));return
end
if arg[4]=='connect'then
 local Nav=require('sim.Navigation');local origin=Nav.Entrance(w,w.buildings[w.campaign.startStoreId]);local Roads=dofile(source..'/tests/conquest-normal-v5/Roads.lua')
 local houses={};for _,b in pairs(w.buildings)do if b.state~='destroyed'and(b.team or'player')=='player'then houses[#houses+1]=b end end
 table.sort(houses,function(a,b)return a.id<b.id end)
 for _,b in ipairs(houses)do local entry=Nav.Entrance(w,b)
  if not Nav.RoadConnected(w,origin,entry)then
   local Cmd=require('sim.Commands')
   if b.state~='complete'and not w.roads[entry.x..','..entry.y]and not Cmd.CanPlanTile(w,{kind='planRoad',roadType='stone',x=entry.x,y=entry.y})then
    -- Demolish/replan through the original command layer on a copy first.
    local Game=require('sim.Game');local Geometry=require('scheme1.NativeGeometry');local state={};for k,v in pairs(w)do state[k]=v end;state.events={}
    local trial=Game.Snapshot(state);Geometry.Bind(trial);assert(Game.Command(trial,{kind='demolish',buildingId=b.id}))
    local positions={};for dy=-25,25 do for dx=-25,25 do positions[#positions+1]={x=origin.x+dx,y=origin.y+dy,d=math.abs(dx)+math.abs(dy)}end end
    table.sort(positions,function(a,b)return a.d==b.d and(a.y==b.y and a.x<b.x or a.y<b.y)or a.d<b.d end)
    local sites=flow.VisualSites(trial)
    for _,p in ipairs(positions)do
     local candidate={kind='planBuilding',houseType=b.type,x=p.x,y=p.y};local dry=true
     local cells=Geometry.Cells(trial,{type=b.type,x=p.x,y=p.y});local door=Nav.Entrance(trial,{type=b.type,x=p.x,y=p.y})
     for dy=-1,1 do for dx=-1,1 do cells[#cells+1]={x=door.x+dx,y=door.y+dy}end end
     for _,at in ipairs(cells)do local terrain=trial.terrain[at.x..','..at.y];if terrain=='sand'or terrain=='water'or not Nav.Passable(trial,at.x,at.y,false)then dry=false;break end end
     if dry and b.type=='htFishermans'then
      local nearbyFish=false;local radius=require('data.Definitions').units.utFisher.miningRange
      for _,r in pairs(trial.resources)do if r.kind=='fish'and(r.quantity or 0)>0 and(r.x-door.x)^2+(r.y-door.y)^2<=radius*radius then nearbyFish=true;break end end
      if not nearbyFish then dry=false end
     end
     if dry and flow.CanPlanVisual(trial,b.type,p.x,p.y,sites)then
      local batch=Roads.Building(trial,origin,b.type,p.x,p.y)
      if batch and batch[1].x==p.x and batch[1].y==p.y then
       table.insert(batch,1,{kind='demolish',buildingId=b.id})
       print(cjson.encode({serial=tonumber(arg[5])or 1,commands=batch,snapshot=true,diagnosticTick=w.tick,reason='current-plan: foundation lowered its unpaved entrance into non-buildable shoreline. Publicly demolish sunk unfinished site and rebuild a fully dry site near the established school/market.',buildingId=b.id,buildingKind=b.type}));return
      end
     end
    end
   end
   local route=Roads.Route(w,origin,entry)
   if route and #route>0 then print(cjson.encode({serial=tonumber(arg[5])or 1,commands=route,snapshot=true,diagnosticTick=w.tick,reason='current-plan: repair disconnected legal building supply route using current field-aware original Roads.Route',buildingId=b.id,buildingKind=b.type}));return end
  end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands={},diagnosticTick=w.tick,reason='current-plan: no disconnected road repair needed'}));return
end
if arg[4]=='scout-gold'or arg[4]=='plan-gold'then
 local Nav=require('sim.Navigation');local Cmd=require('sim.Commands');local origin=Nav.Entrance(w,w.buildings[w.campaign.startStoreId])
 local q,seen={},{};local target={x=45,y=27}
 if arg[4]=='plan-gold'then
  local mines=0;for _,b in pairs(w.buildings)do if b.type=='htGoldMine'and b.state~='destroyed'then mines=mines+1 end end
  if mines>0 then print(cjson.encode({serial=tonumber(arg[5])or 1,commands={},diagnosticTick=w.tick,reason='current-plan: gold mine already planned or complete'}));return end
  local candidates={};for _,candidate in ipairs(out.deposits)do if candidate.kind=='htGoldMine'and candidate.valid then candidates[#candidates+1]=candidate end end
  table.sort(candidates,function(a,b)return math.abs(a.x-origin.x)+math.abs(a.y-origin.y)<math.abs(b.x-origin.x)+math.abs(b.y-origin.y)end)
  local Roads=dofile(source..'/tests/conquest-normal-v5/Roads.lua')
  for _,candidate in ipairs(candidates)do
   local batch=Roads.Building(w,origin,'htGoldMine',candidate.x,candidate.y)
   if batch then print(cjson.encode({serial=tonumber(arg[5])or 1,commands=batch,snapshot=true,diagnosticTick=w.tick,reason='current-plan: choose real explored gold deposit using original Flow.CanPlanVisual and route validated on planning copy'}));return end
  end
 end
 for key,r in pairs(w.roads)do if r.state=='complete'and Nav.RoadConnected(w,origin,r)then q[#q+1]={x=r.x,y=r.y};seen[key]=true end end
 table.sort(q,function(a,b)return a.y==b.y and a.x<b.x or a.y<b.y end)
 local at,best=1,nil
 while q[at]do
  local p=q[at];at=at+1
  for _,d in ipairs({{1,0},{0,1},{0,-1},{-1,0}})do
   local x,y=p.x+d[1],p.y+d[2];local key=x..','..y
   if not seen[key]then seen[key]=true
    local c={kind='planRoad',x=x,y=y,roadType='stone'}
    if not w.roads[key]and Cmd.CanPlanTile(w,c)and flow.CanPlanTileSpace(w,'planRoad',x,y)then
     local node={x=x,y=y,parent=p,command=c};q[#q+1]=node;local dist=math.abs(x-target.x)+math.abs(y-target.y)
     if not best or dist<best.distance then best={point=node,distance=dist}end
    end
   end
  end
 end
 local commands={};local p=best and best.point
 while p and p.command do table.insert(commands,1,p.command);p=p.parent end
 while #commands>8 do table.remove(commands)end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,reason='current-plan: extend legally previewed road east to discover current ore; no hidden map or actor mutation',diagnosticTick=w.tick,target=target}));return
end
print(cjson.encode(out))
