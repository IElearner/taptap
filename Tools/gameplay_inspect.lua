-- SPDX-License-Identifier: AGPL-3.0-only
-- Read-only diagnostic against a copied current-plan snapshot, never the live VM.
local legacy,source,path=assert(arg[1]),assert(arg[2]),assert(arg[3]);package.path=legacy..'/scripts/?.lua;'..package.path
cjson=dofile(source..'/tests/campaign-v1/json.lua')
cache={Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
GetFile=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return nil end;return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}end}
local context=rawget(_G,'GAMEPLAY_INSPECT_CONTEXT');local w,s
if context and context.path==path then w,s=context.world,context.session;require('scheme1.NativeGeometry').Bind(w)
else
 local folder=assert(arg[0]:match('^(.*)/[^/]+$'))
 local data,reader=dofile(folder..'/gameplay_exact_snapshot_reader.lua')(path,require('platform.Codec'))
 w=assert(require('sim.Game').Restore(data.world));s=require('scheme1.NativeSession').Attach(w,data.actors,data.cargo);s.readOnlyDiagnosticReader=reader
end
if arg[4]=='auto'then
 local nativePrint=print;local selected,attempts
 attempts={};GAMEPLAY_INSPECT_CONTEXT={path=path,world=w,session=s}
 local allowGrow=arg[6]=='grow';local modes={'connect','staff','retrain-staff','military','formations','fishing-renew','infra','mixed','salt-shortcut','meal-shortcuts'}
 if allowGrow then modes[#modes+1]='grow'end
 print=function(value)selected=cjson.decode(value)end
 for _,mode in ipairs(modes)do
  arg[4]=mode;selected=nil;assert(loadfile(arg[0]))()
  assert(selected and selected.commands,'planning helper did not return commands')
  attempts[#attempts+1]={plan=mode,commands=#selected.commands,reason=selected.reason}
  if #selected.commands>0 then break end
 end
 print=nativePrint;selected.attemptedPlans=attempts;selected.planningWorldDecodedOnce=true;selected.readOnlySnapshotReader=s.readOnlyDiagnosticReader
 GAMEPLAY_INSPECT_CONTEXT=nil;print(cjson.encode(selected));return
end
local out={fish={},ranges={fisher=require('data.Definitions').units.utFisher.miningRange,farmer=require('data.Definitions').units.utFarmer.miningRange},tick=w.tick,deposits={},buildings={},units={},pathProbe={}}
if arg[4]=='profile'then
 local Native=require('scheme1.NativeSession');local totals={};local n=tonumber(arg[5])or 100
 for _=1,20 do assert(Native.Step(s))end
 local profile={coarse=true,now=function()return os.clock()*1000 end,record=function(name,ms)totals[name]=(totals[name]or 0)+ms end}
 local began=os.clock();for _=1,n do assert(Native.Step(s,profile))end;local elapsed=(os.clock()-began)*1000
 local top={'prepareUnits','construction','economyAssign','hunger','logistics','economy','enemyEconomy','combat','exploration','constructionCleanup','idle','unitVisuals','finalize'};local core=0;for _,name in ipairs(top)do core=core+(totals[name]or 0)end
 local tasks,active=0,0;for _,d in pairs(w.deliveries)do tasks=tasks+1;if d.state=='active'then active=active+1 end end
 print(cjson.encode({scope='independent diagnostic on restored copy; not current formal challenge input',tick=w.tick,samples=n,totalCpuMs=elapsed,meanNativeStepMs=elapsed/n,simGameCpuMs=core,nativeBindAndSyncResidualMs=elapsed-core,stages=totals,allDeliveries=tasks,activeDeliveries=active}));return
end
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
if arg[4]=='fish-access'then
 local N=require('sim.Navigation');local Terrain=require('sim.Terrain');local Geometry=require('scheme1.NativeGeometry');local rows={};local feet={}
 for _,b in pairs(w.buildings)do if b.state~='destroyed'then for _,p in ipairs(Geometry.Cells(w,b))do feet[p.x..','..p.y]=b.id end end end
 local from=w.units[14461]or N.Entrance(w,w.buildings[w.campaign.startStoreId])
 for id,r in pairs(w.resources)do if r.kind=='fish'and(r.quantity or 0)>0 then
  local row={id=id,x=r.x,y=r.y,quantity=r.quantity,boundBuildingId=r.boundBuildingId,economyReservedBy=r.economyReservedBy,explored=Sight and Sight.IsExplored(w,r.x,r.y)or require('sim.Exploration').IsExplored(w,r.x,r.y),neighbors={},existingFisherRanges={}}
  for _,house in pairs(w.buildings)do if house.type=='htFishermans'and house.state=='complete'then local e=N.Entrance(w,house);row.existingFisherRanges[#row.existingFisherRanges+1]={id=house.id,entrance=e,within=(r.x-e.x)^2+(r.y-e.y)^2<=require('data.Definitions').units.utFisher.miningRange^2,worker=house.workerId and w.units[house.workerId]}end end
  for dy=-1,1 do for dx=-1,1 do if dx~=0 or dy~=0 then local x,y=r.x+dx,r.y+dy;local key=x..','..y;local pass=N.Passable(w,x,y,false)
   row.neighbors[#row.neighbors+1]={x=x,y=y,terrain=w.terrain[key],dry=Terrain.DryFeet(w,x,y),passable=pass,reachable=pass and N.FindShared(w,from,{x=x,y=y},false)~=nil,buildingId=feet[key],field=w.fields[key]and w.fields[key].buildingId,road=w.roads[key]and w.roads[key].state}
  end end end
  rows[#rows+1]=row
 end end
 print(cjson.encode({tick=w.tick,remainingFish=rows,fromUnit=from.id}));return
end
if arg[4]=='food-routes'then
 local Nav=require('sim.Navigation');local rows={}
 for _,b in pairs(w.buildings)do if b.type=='htBakery'and b.state=='complete'then
  local row={id=b.id,x=b.x,y=b.y,target=b.stockTargets,fish={},salt={}};local to=Nav.Entrance(w,b)
  for _,p in pairs(w.buildings)do if p.state=='complete'and(p.type=='htFishermans'or p.type=='htSaltWorks')then
   local path=Nav.Find(w,Nav.Entrance(w,p),to,true);local group=p.type=='htFishermans'and row.fish or row.salt
   group[#group+1]={id=p.id,x=p.x,y=p.y,route=path and #path or -1,enabled=p.enabled,workerId=p.workerId}
  end end
  rows[#rows+1]=row
 end end
 print(cjson.encode({tick=w.tick,rows=rows}));return
end
if arg[4]=='meal-shortcuts'then
 local Nav=require('sim.Navigation');local Cmd=require('sim.Commands');local D=require('data.Definitions')
 local candidates={};local actors={};for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'and not D.units[u.type].isSoldier and(not tonumber(arg[6])or u.id==tonumber(arg[6]))then actors[#actors+1]=u end end
 table.sort(actors,function(a,b)return a.condition==b.condition and a.id<b.id or a.condition<b.condition end)
 for _,u in ipairs(actors)do
  local home=w.buildings[u.workplaceId];local from=home and home.state=='complete'and Nav.Entrance(w,home)or{x=math.floor(u.x+.5),y=math.floor(u.y+.5)}
  if Nav.Passable(w,from.x,from.y,false)then
   local nearest,dist
   for _,b in pairs(w.buildings)do if b.type=='htInn'and b.state=='complete'and b.enabled~=false then
    local food=false;for _,ware in ipairs(D.chinese.foodWares)do if(b.inventory[ware]or 0)>(b.reservedOut[ware]or 0)then food=true end end
    local entry=Nav.Entrance(w,b);local d=Nav.LengthDiag(from,entry)
    if food and(not dist or d<dist or d==dist and b.id<nearest.id)then nearest,dist=b,d end
   end end
   if nearest and dist<=26 then
    local to=Nav.Entrance(w,nearest);local commute=Nav.FindCommute(w,from,to);local terrain=Nav.FindShared(w,from,to,false)
    if commute and terrain and #commute>#terrain+18 then candidates[#candidates+1]={u=u,from=from,to=to,inn=nearest,old=#commute}end
   end
  end
 end
 for _,c in ipairs(candidates)do
  local from,to=c.from,c.to;local limit=math.abs(from.x-to.x)+math.abs(from.y-to.y)+12
  local q,seen={{x=from.x,y=from.y}},{[from.x..','..from.y]=true};local at=1;local found
  while q[at]and not found do local p=q[at];at=at+1
   for _,d in ipairs({{0,-1},{1,0},{-1,0},{0,1}})do local x,y=p.x+d[1],p.y+d[2];local key=x..','..y
    if not seen[key]and math.abs(x-from.x)+math.abs(y-from.y)+math.abs(x-to.x)+math.abs(y-to.y)<=limit then
     seen[key]=true;local road=w.roads[key];local field=w.fields[key];local plan={kind='planRoad',roadType='stone',x=x,y=y}
     local allowed=road and Nav.Passable(w,x,y,false)or not road and flow.CanPlanTileSpace(w,'planRoad',x,y)and(Cmd.CanPlanTile(w,plan)or field and not field.economyReservedBy and Cmd.CanFieldEdit(w,{kind='demolishField',x=x,y=y})and Nav.Passable(w,x,y,false))
     if allowed then local node={x=x,y=y,parent=p,road=not road and plan or nil,field=field and{kind='demolishField',x=x,y=y}or nil};q[#q+1]=node
      if x==to.x and y==to.y then found=node;break end
     end
    end
   end
  end
  local path={};while found do table.insert(path,1,found);found=found.parent end
  local commands={}
  if #path>0 and #path<c.old-15 then
   for _,p in ipairs(path)do if p.field then commands[#commands+1]=p.field end end
   for _,p in ipairs(path)do if p.road then commands[#commands+1]=p.road end end
  end
  if #commands>0 then print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,diagnosticTick=w.tick,unitId=c.u.id,innId=c.inn.id,oldCommute=c.old,plannedRoadLength=#path,reason='current-plan: build a real short road connection from workplace to the actual nearest supplied inn, publicly clearing only legal crop plots; workers construct every road normally'}));return end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands={},diagnosticTick=w.tick,reason='current-plan: no legal shorter meal road found'}));return
end
if arg[4]=='fish-shortcut'or arg[4]=='salt-shortcut'then
 local Nav=require('sim.Navigation');local Cmd=require('sim.Commands')
 local from=w.buildings[14316]and Nav.Entrance(w,w.buildings[14316]);local to=w.buildings[7531]and Nav.Entrance(w,w.buildings[7531])
 local commands={};local ingredient=arg[4]=='salt-shortcut'and'salt'or'fish';local threshold=ingredient=='salt'and 34 or 28
 if ingredient=='salt'then
  local candidates={};for _,b in pairs(w.buildings)do if b.type=='htSaltWorks'and b.state~='destroyed'and b.x<=35 and b.y>=44 then candidates[#candidates+1]=b end end
  table.sort(candidates,function(a,b)return a.id<b.id end)
  from=candidates[1]and Nav.Entrance(w,candidates[1]);local bakery=w.buildings[6996]or w.buildings[7531];to=bakery and Nav.Entrance(w,bakery)
 end
 if from and to then
  local old=Nav.Find(w,from,to,true)
  if not old or #old>threshold then
   local q,seen={{x=from.x,y=from.y}},{[from.x..','..from.y]=true};local at=1;local found
   while q[at]and not found do local p=q[at];at=at+1
    for _,d in ipairs({{0,-1},{1,0},{-1,0},{0,1}})do local x,y=p.x+d[1],p.y+d[2];local key=x..','..y
     if not seen[key]and math.abs(x-from.x)+math.abs(y-from.y)+math.abs(x-to.x)+math.abs(y-to.y)<=42 then
      seen[key]=true;local road=w.roads[key];local field=w.fields[key];local c={kind='planRoad',roadType='stone',x=x,y=y}
      local allowed=road and Nav.Passable(w,x,y,false)or not road and flow.CanPlanTileSpace(w,'planRoad',x,y)and(Cmd.CanPlanTile(w,c)or field and Cmd.CanFieldEdit(w,{kind='demolishField',x=x,y=y})and Nav.Passable(w,x,y,false))
      if allowed then
       local next={x=x,y=y,parent=p,road=not road and c or nil,field=field and{kind='demolishField',x=x,y=y}or nil};q[#q+1]=next
       if x==to.x and y==to.y then found=next;break end
      end
     end
    end
   end
   local path={};while found do table.insert(path,1,found);found=found.parent end
   for _,p in ipairs(path)do if p.field then commands[#commands+1]=p.field end end
   for _,p in ipairs(path)do if p.road then commands[#commands+1]=p.road end end
  end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,diagnosticTick=w.tick,ingredient=ingredient,reason='current-plan: replace real crop plots with a short legally constructed ingredient road to the existing western bakery; original locality policy then requests actual fish/salt and cooks salted fish normally'}));return
end
if arg[4]=='staff'then
 local D=require('data.Definitions');local Combat=require('sim.Combat');local need,have={},{};local schools={};local population,civilians,pending=0,0,0
 for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'then population=population+1;have[u.type]=(have[u.type]or 0)+1;if not Combat.IsSoldier(u)and u.type~='utRecruit'then civilians=civilians+1 end end end
 for _,b in pairs(w.buildings)do if b.state=='complete'and b.enabled~=false then
  local role=D.houses[b.type].worker;if role and role~='utNone'and role~='utRecruit'then need[role]=(need[role]or 0)+1 end
  if b.type=='htSchool'then
   if b.schoolJob then pending=pending+1;have[b.schoolJob.unitType]=(have[b.schoolJob.unitType]or 0)+1 end
   for _,q in ipairs(b.queue)do local role=type(q)=='table'and q.unitType or q;pending=pending+1;have[role]=(have[role]or 0)+1 end
   if not b.schoolJob and #b.queue==0 then schools[#schools+1]=b end
  end
 end end
 table.sort(schools,function(a,b)return a.id<b.id end)
 local commands={};local roles={};for role in pairs(need)do roles[#roles+1]=role end;table.sort(roles)
 if population+pending<295 and civilians<235 and require('sim.Treasury').Available(w)>=10 and schools[1]then
  for _,role in ipairs(roles)do if need[role]>(have[role]or 0)then commands[1]={kind='queueUnit',buildingId=schools[1].id,unitType=role};break end end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,diagnosticTick=w.tick,reason='current-plan: explicitly pay for a missing real professional required by completed workshops; do not alter recruitment fees or growth rules'}));return
end
if arg[4]=='fishing-renew'then
 local N=require('sim.Navigation');local Cmd=require('sim.Commands');local Geometry=require('scheme1.NativeGeometry');local Game=require('sim.Game');local D=require('data.Definitions');local Exchange=require('sim.Exchange');local Roads=dofile(source..'/tests/conquest-normal-v5/Roads.lua');local Sight=require('sim.Exploration')
 local range=D.units.utFisher.miningRange;local available={};local houses={};local active=false
 for _,r in pairs(w.resources)do if r.kind=='fish'and(r.quantity or 0)>0 and not r.boundBuildingId and Sight.IsExplored(w,r.x,r.y)then available[#available+1]=r end end
 local function coverage(world,entry)
  local quantity=0
  for _,r in ipairs(available)do if(r.x-entry.x)^2+(r.y-entry.y)^2<=range*range then
   local reachable=false
   for dy=-1,1 do for dx=-1,1 do if dx~=0 or dy~=0 then local p={x=r.x+dx,y=r.y+dy};if N.Passable(world,p.x,p.y,false)and N.FindShared(world,entry,p,false)then reachable=true end end end end
   if reachable then quantity=quantity+r.quantity end
  end end
  return quantity
 end
 for _,b in pairs(w.buildings)do if b.type=='htFishermans'and b.state~='destroyed'then
  if b.state~='complete'then active=true elseif b.enabled~=false and coverage(w,N.Entrance(w,b))>0 then active=true end
  houses[#houses+1]=b
 end end
 local commands={};local target,preview;local diagnostic={activeSourceExists=active,availableFishNodes=#available,attempted=0,dry=0,failures={}}
 if not active and #available>0 then
  table.sort(houses,function(a,b)return(a.id==14316 and b.id~=14316)or(a.id~=14316 and b.id~=14316 and a.id<b.id)end)
  local old=houses[1];diagnostic.old=old and old.id;diagnostic.canDemolish=old and Cmd.CanDemolish(w,old)
  if old and Cmd.CanDemolish(w,old)then
   local original={};for k,v in pairs(w)do original[k]=v end;original.events={};local trial=Game.Snapshot(original);Geometry.Bind(trial)
   local remove={kind='demolish',buildingId=old.id}
   assert(Game.Command(trial,remove));Geometry.Bind(trial)
   local origin=N.Entrance(trial,trial.buildings[trial.campaign.startStoreId]);local positions={}
   for y=10,94 do for x=8,54 do local entry=N.Entrance(trial,{type='htFishermans',x=x,y=y});local stock=coverage(trial,entry)
    if stock>0 then positions[#positions+1]={x=x,y=y,stock=stock,d=math.abs(x-old.x)+math.abs(y-old.y)}end
   end end
   table.sort(positions,function(a,b)return a.d==b.d and(a.stock==b.stock and(a.y==b.y and a.x<b.x or a.y<b.y)or a.stock>b.stock)or a.d<b.d end)
   local attempts=0
   for _,p in ipairs(positions)do
    local cells=Geometry.Cells(trial,{type='htFishermans',x=p.x,y=p.y});local entry=N.Entrance(trial,{type='htFishermans',x=p.x,y=p.y});local dry=true;local occupied={};local clears={};local keys={}
    for _,at in ipairs(cells)do occupied[at.x..','..at.y]=true end
    for dy=-1,1 do for dx=-1,1 do cells[#cells+1]={x=entry.x+dx,y=entry.y+dy}end end
    for _,at in ipairs(cells)do
     local key=at.x..','..at.y;local terrain=trial.terrain[key]
     if terrain=='sand'or terrain=='water'or not N.Passable(trial,at.x,at.y,false)then dry=false;break end
     local field=trial.fields[key]
     if field and not keys[key]then
      if field.economyReservedBy or not Cmd.CanFieldEdit(trial,{kind='demolishField',x=at.x,y=at.y})then dry=false;break end
      clears[#clears+1]={kind='demolishField',x=at.x,y=at.y};keys[key]=true
     end
    end
    if dry then for _,u in pairs(trial.units)do if u.alive and not u.inBuildingId and not u.inDoorway and occupied[math.floor(u.x+.5)..','..math.floor(u.y+.5)]then dry=false;break end end end
    if dry then diagnostic.dry=diagnostic.dry+1 end
    if dry and #clears<=24 and attempts<32 then
     attempts=attempts+1;diagnostic.attempted=attempts;local state={};for k,v in pairs(trial)do state[k]=v end;state.events={};local candidate=Game.Snapshot(state);Geometry.Bind(candidate)
     for _,c in ipairs(clears)do assert(Game.Command(candidate,c))end
     local placeOkay,placeWhy=flow.CanPlanVisual(candidate,'htFishermans',p.x,p.y)
     if not placeOkay and #diagnostic.failures<8 then diagnostic.failures[#diagnostic.failures+1]={x=p.x,y=p.y,why=placeWhy,clears=#clears}end
     if placeOkay then
      local batch=Roads.Building(candidate,origin,'htFishermans',p.x,p.y)
      if batch and batch[1].x==p.x and batch[1].y==p.y then
       target=p;preview=candidate;commands={remove};for _,c in ipairs(clears)do commands[#commands+1]=c end;for _,c in ipairs(batch)do commands[#commands+1]=c end;break
      end
     end
    end
   end
   if target then
    local missing,cost={},0
    for ware,n in pairs(D.houses.htFishermans.cost)do local gap=math.max(0,n-Exchange.Available(preview,ware));if gap>0 then missing[ware]=gap;cost=cost+gap*Exchange.BuyRates[ware]end end
    if cost>0 then
     commands={};local markets={};for _,b in pairs(w.buildings)do if b.type=='htMoneyHouse'and b.state=='complete'and b.enabled~=false and #b.tradeOrders==0 then markets[#markets+1]=b end end
     table.sort(markets,function(a,b)return a.id<b.id end);local market=markets[1]
     if market then
      if Exchange.UncommittedCash(w)>=cost then
       for _,ware in ipairs({'wtStone','wtTimber'})do if missing[ware]then commands[#commands+1]={kind='buyResource',buildingId=market.id,ware=ware,count=missing[ware]}end end
      else
       local amount=math.min(10,Exchange.Available(w,'wtGoldOre'));if amount>0 then commands[1]={kind='sellResource',buildingId=market.id,ware='wtGoldOre',count=amount}end
      end
     end
    end
   end
  end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,diagnosticTick=w.tick,plannedFishSite=target,planningDiagnostics=diagnostic,reason='current-plan: previously reachable fish are truly exhausted and every remaining deposit lies beyond the exact current fisher entrance range. Publicly relocate the empty western fishery to a validated dry site covering real reachable remaining fish; pay original construction/trade costs, retain its existing worker identity and all300 people; never replenish fish or import food/ingredients'}));return
end
if arg[4]=='formations'then
 local F=require('sim.Formation');local N=require('sim.Navigation');local Sight=require('sim.Exploration');local Combat=require('sim.Combat');local Game=require('sim.Game');local Geometry=require('scheme1.NativeGeometry');local D=require('data.Definitions')
 local E=dofile(source..'/tests/mode-difficulty-v1/Evidence.lua');local done={};local groups={};local loose={};local ready=0
 for _,g in pairs(w.squads or{})do
  local members=F.Members(w,g,true);local good=g.manualFormation and g.width==4 and g.state~='marching'and #members==12
  local anchor=g.slots and members[1]and g.slots[members[1].id]
  if good and anchor then for i,u in ipairs(members)do local x,y=E.slot(anchor.x,anchor.y,g.facing,i);if math.abs(u.x-x)>.18 or math.abs(u.y-y)>.18 then good=false;break end end else good=false end
  if good then ready=ready+1;for _,u in ipairs(members)do done[u.id]=true end end
 end
 local byGroup={}
 for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'and Combat.IsSoldier(u)and not done[u.id]and not u.inBuildingId and not u.inDoorway and not u.hungerTask then
  local key=u.squadId or(-u.id);byGroup[key]=byGroup[key]or{};byGroup[key][#byGroup[key]+1]=u
 end end
 for id,units in pairs(byGroup)do
  local g=id>0 and w.squads[id];local complete=not g or #F.Members(w,g,true)==#units
  if complete then table.sort(units,function(a,b)return a.id<b.id end);groups[#groups+1]={id=id,units=units}end
 end
 table.sort(groups,function(a,b)return #a.units==#b.units and a.units[1].id<b.units[1].id or #a.units>#b.units end)
 local commands={};local target=groups[1];local chosen={}
 if target then
  for _,u in ipairs(target.units)do chosen[#chosen+1]=u.id end
  if #chosen<12 then
   local rest={};for i=2,#groups do rest[#rest+1]=groups[i]end
   table.sort(rest,function(a,b)return #a.units==#b.units and a.units[1].id<b.units[1].id or #a.units<#b.units end)
   for _,g in ipairs(rest)do if #chosen<12 then for _,u in ipairs(g.units)do chosen[#chosen+1]=u.id end end end
  end
 end
 if #chosen>=12 then
  local original={};for k,v in pairs(w)do original[k]=v end;original.events={}
  local trial=Game.Snapshot(original);Geometry.Bind(trial)
  if #target.units<12 then
   local merge={kind='mergeSquads',unitIds=chosen,targetUnitId=target.units[1].id}
   if Game.Command(trial,merge)then commands[#commands+1]=merge else commands={}end
  end
  local anchorUnit=trial.units[target.units[1].id];local group=anchorUnit.squadId and trial.squads[anchorUnit.squadId];local members=group and F.Members(trial,group,true)or{}
  if #members>=12 then
   local selected,allowed,ids={},{},{}
   for i=1,12 do selected[i]=members[i];allowed[members[i].id]=true;ids[i]=members[i].id end
   local occupied={};for _,u in pairs(trial.units)do if u.alive and not allowed[u.id]and not u.inBuildingId then occupied[math.floor(u.x+.5)..','..math.floor(u.y+.5)]=true end end
   local sources={};for _,b in pairs(trial.buildings)do if b.state=='complete'and b.enabled~=false and(b.team or'player')=='player'and(b.type=='htStore'or b.type=='htBakery')then
    local food=(b.inventory.wtBread or 0)+(b.inventory.wtCuredMeat or 0)+(b.inventory.wtSaltFish or 0)+(b.inventory.wtWine or 0)
    if food>0 then sources[#sources+1]={b=b,door=N.Entrance(trial,b)}end
   end end
   local candidates,seen={},{}
   for _,source in ipairs(sources)do for dy=-24,24 do for dx=-24,24 do
    local x,y=source.door.x+dx,source.door.y+dy;local key=x..','..y
    if not seen[key]and N.LengthDiag(source.door,{x=x,y=y})<=25 then
     seen[key]=true;candidates[#candidates+1]={x=x,y=y,score=N.LengthDiag(selected[1],{x=x,y=y}),foodDistance=N.LengthDiag(source.door,{x=x,y=y})}
    end
   end end end
   table.sort(candidates,function(a,b)return a.score==b.score and(a.y==b.y and a.x<b.x or a.y<b.y)or a.score<b.score end)
   local farms={};for _,b in pairs(trial.buildings)do if b.state~='destroyed'and(b.type=='htFarm'or b.type=='htVineyard')then farms[#farms+1]=N.Entrance(trial,b)end end
   for _,p in ipairs(candidates)do
    local good=true
    for i=1,12 do local x,y=E.slot(p.x,p.y,'S',i);local key=x..','..y
     if occupied[key]or trial.fields[key]or trial.roads[key]or not Sight.IsExplored(trial,x,y)or not N.Passable(trial,x,y,false)then good=false;break end
     -- Keep the parade out of future crop requests, preserving real farming/haul routes.
     for _,farm in ipairs(farms)do if N.LengthDiag(farm,{x=x,y=y})<=16 then good=false;break end end
     if not good then break end
    end
    if good then
     local slots=F.Slots(trial,{width=4,facing='S'},p.x,p.y,selected)
     if slots then for i,u in ipairs(selected)do local x,y=E.slot(p.x,p.y,'S',i);local slot=slots[u.id];if not slot or slot.x~=x or slot.y~=y then good=false;break end end else good=false end
     if good then
      local move={kind='moveTroops',unitIds=ids,x=p.x,y=p.y,width=4,facing='S'}
      if Game.Command(trial,move)then commands[#commands+1]=move;break end
     end
    end
   end
   if #commands>0 and commands[#commands].kind~='moveTroops'then commands={}end
  else commands={}end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,diagnosticTick=w.tick,actualReadyFormations=ready,reason='current-plan: current original moveTroops preserves existing squads, so explicitly merge the actual selected compatible squads before forming twelve real militia in four columns and three rows; choose native-validated open dry terrain outside crop requests and off haul roads near actually stocked food. No unit identity, position, condition, equipment or rule is patched'}));return
end
if arg[4]=='retrain-staff'then
 local D=require('data.Definitions');local Combat=require('sim.Combat');local Nav=require('sim.Navigation');local Treasury=require('sim.Treasury')
 local civilians,population,have,need=0,0,{},{};local schools={};local serfs={};local commands={}
 for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'then
  population=population+1;if not Combat.IsSoldier(u)and u.type~='utRecruit'then civilians=civilians+1 end
  have[u.type]=(have[u.type]or 0)+1
  if u.retraining then
   have[u.retraining.unitType]=(have[u.retraining.unitType]or 0)+1
   if u.condition<900 then commands[#commands+1]={kind='cancelRetraining',unitId=u.id}end
  elseif u.type=='utSerf'and u.condition>=1200 and not u.task and not u.deliveryId and not u.carry and not u.hungerTask and not u.inBuildingId and not u.inDoorway then serfs[#serfs+1]=u end
 end end
 for _,b in pairs(w.buildings)do if b.state=='complete'and b.enabled~=false then
  local role=D.houses[b.type].worker;if role and role~='utNone'and role~='utRecruit'then need[role]=(need[role]or 0)+1 end
  if b.type=='htSchool'then
   if b.schoolJob then have[b.schoolJob.unitType]=(have[b.schoolJob.unitType]or 0)+1 end
   for _,q in ipairs(b.queue)do local role=type(q)=='table'and q.unitType or q;have[role]=(have[role]or 0)+1 end
   if not b.schoolJob and #b.queue==0 and not b.retrainingUnitId then schools[#schools+1]=b end
  end
 end end
 if #commands==0 and civilians>=235 and Treasury.Available(w)>=((D.chinese.retrainFee or{}).amount or 5)then
  table.sort(serfs,function(a,b)return a.condition==b.condition and a.id<b.id or a.condition>b.condition end)
  local roles={'utBaker','utFarmer','utCarpenter','utSaltWorker','utFisher','utBrewer','utAnimalBreeder','utButcher','utWoodcutter','utForester','utStonemason','utStonecutter','utMiner'}
  for _,role in ipairs(roles)do if(have[role]or 0)<(need[role]or 0)then
   local choice
   for _,u in ipairs(serfs)do for _,b in ipairs(schools)do
    local route=Nav.FindCommute(w,u,Nav.Entrance(w,b))
    if route and #route<=20 and(not choice or #route<choice.length or #route==choice.length and u.id<choice.u.id)then choice={u=u,b=b,length=#route}end
   end end
   if choice then commands[1]={kind='retrainUnit',unitId=choice.u.id,buildingId=choice.b.id,unitType=role};break end
  end end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,diagnosticTick=w.tick,reason='current-plan: near the240 civilian goal, retain existing people and pay the original school retraining fee to fill genuinely vacant professions using a rested idle serf and a real short school commute; cancel a delayed retraining through its public command before critical condition'}));return
end
if arg[4]=='military'then
 local D=require('data.Definitions');local Combat=require('sim.Combat');local soldiers,recruits,civilians,pending,pendingRecruit,population,axes=0,0,0,0,0,0,0
 local schools,shops,barracks={},{},{}
 for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'then
  population=population+1;if Combat.IsSoldier(u)then soldiers=soldiers+1 elseif u.type=='utRecruit'then recruits=recruits+1 else civilians=civilians+1 end
 end end
 for _,b in pairs(w.buildings)do if b.state~='destroyed'then
  axes=axes+(b.inventory.wtAxe or 0)
  if b.type=='htSchool'then
   if b.schoolJob then pending=pending+1;if b.schoolJob.unitType=='utRecruit'then pendingRecruit=pendingRecruit+1 end end
   for _,q in ipairs(b.queue)do pending=pending+1;if(type(q)=='table'and q.unitType or q)=='utRecruit'then pendingRecruit=pendingRecruit+1 end end
   if b.state=='complete'and b.enabled~=false and not b.schoolJob and #b.queue==0 then schools[#schools+1]=b end
  elseif b.type=='htWeaponWorkshop'and b.state=='complete'then shops[#shops+1]=b
  elseif b.type=='htBarracks'and b.state=='complete'then barracks[#barracks+1]=b end
 end end
 for _,list in ipairs({schools,shops,barracks})do table.sort(list,function(a,b)return a.id<b.id end)end
 local target=civilians>=240 and 60 or civilians>=223 and 48 or civilians>=205 and 36 or civilians>=176 and 24 or civilians>=133 and 12 or 0
 local commands={}
 if target>soldiers then
  local needed=target-soldiers
  for _,b in ipairs(shops)do if(b.orders.wtAxe or 0)<needed and axes<needed then commands[#commands+1]={kind='setOrder',buildingId=b.id,ware='wtAxe',count=math.min(12,needed)}end end
  local hire=math.min(6,math.max(0,target-soldiers-recruits-pendingRecruit),math.max(0,300-population-pending),math.floor(require('sim.Treasury').Available(w)/10))
  local queued=0
  for _,b in ipairs(schools)do
   for n=1,math.min(D.constants.schoolQueueMax,hire-queued)do commands[#commands+1]={kind='queueUnit',buildingId=b.id,unitType='utRecruit'};queued=queued+1 end
   if queued>=hire then break end
  end
  if recruits>0 then
   local assigned={};local queued=0
   for _,u in pairs(w.units)do if u.alive and u.type=='utRecruit'and(u.team or'player')=='player'and u.barracksId then assigned[u.barracksId]=(assigned[u.barracksId]or 0)+1 end end
   for _,b in ipairs(barracks)do queued=queued+#b.queue end
   for _,b in ipairs(barracks)do if b.enabled~=false then
    local count=math.min(6,math.max(0,(assigned[b.id]or 0)-#b.queue),math.max(0,target-soldiers-queued))
    for n=1,count do commands[#commands+1]={kind='queueUnit',buildingId=b.id,unitType='utMilitia'};queued=queued+1 end
   end end
  end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,diagnosticTick=w.tick,reason='current-plan: explicit paid recruitment, real axe recipe orders and up to six ordinary equipment orders for recruits actually assigned to each barracks; original native equipment/material/identity conversion checks remain authoritative',armyTarget=target,actualSoldiers=soldiers,existingRecruits=recruits}));return
end
if arg[4]=='infra'then
 local Nav=require('sim.Navigation');local Cmd=require('sim.Commands');local Roads=dofile(source..'/tests/conquest-normal-v5/Roads.lua')
 local counts={};local population=0
 for _,b in pairs(w.buildings)do if b.state~='destroyed'then counts[b.type]=(counts[b.type]or 0)+1 end end
 for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'then population=population+1 end end
 local kind,target
 if population>=120 and(counts.htSawmill or 0)<3 then kind='htSawmill';target={60,58}
 elseif population>=130 and(counts.htWeaponWorkshop or 0)<1 then kind='htWeaponWorkshop';target={27,12}
 elseif population>=130 and(counts.htBarracks or 0)<1 and Cmd.Unlocked(w,'htBarracks')then kind='htBarracks';target={31,14}
 elseif population>=300 and(counts.htBakery or 0)<29 then
  local best
  for _,b in pairs(w.buildings)do if b.type=='htMill'and b.state=='complete'and b.enabled~=false then
   local point=Nav.Entrance(w,b);local distance=10000
   for _,oven in pairs(w.buildings)do if oven.type=='htBakery'and oven.state~='destroyed'then distance=math.min(distance,Nav.LengthDiag(point,Nav.Entrance(w,oven)))end end
   if not best or distance>best.distance then best={b=b,distance=distance}end
  end end
  if best then kind='htBakery';target={best.b.x+5,best.b.y}end
 end
 if kind then for ware,n in pairs(require('data.Definitions').houses[kind].cost or{})do if require('sim.Exchange').Available(w,ware)<n then kind=nil;break end end end
 local commands={}
 if kind and Cmd.Unlocked(w,kind)then
  local origin=Nav.Entrance(w,w.buildings[w.campaign.startStoreId]);local positions={}
  for dy=-16,16 do for dx=-16,16 do positions[#positions+1]={x=target[1]+dx,y=target[2]+dy,d=math.abs(dx)+math.abs(dy)}end end
  table.sort(positions,function(a,b)return a.d==b.d and(a.y==b.y and a.x<b.x or a.y<b.y)or a.d<b.d end)
  local sites=flow.VisualSites(w)
  for _,p in ipairs(positions)do
   local cells=require('scheme1.NativeGeometry').Cells(w,{type=kind,x=p.x,y=p.y});local door=Nav.Entrance(w,{type=kind,x=p.x,y=p.y});local dry=true
   for dy=-1,1 do for dx=-1,1 do cells[#cells+1]={x=door.x+dx,y=door.y+dy}end end
   for _,at in ipairs(cells)do local terrain=w.terrain[at.x..','..at.y];if terrain=='sand'or terrain=='water'or not Nav.Passable(w,at.x,at.y,false)then dry=false;break end end
   local nearby=false
   if dry then for _,inn in pairs(w.buildings)do if inn.type=='htInn'and inn.state=='complete'and inn.enabled~=false then
    local route=Nav.FindCommute(w,door,Nav.Entrance(w,inn));if route and #route<=40 then nearby=true;break end
   end end end
   if dry and nearby and flow.CanPlanVisual(w,kind,p.x,p.y,sites)then
    local batch=Roads.Building(w,origin,kind,p.x,p.y)
    if batch and batch[1].x==p.x and batch[1].y==p.y then commands=batch;break end
   elseif dry and nearby and kind=='htBakery'then
    local clears={};local safe=true
    for y=p.y-2,p.y+5 do for x=p.x-2,p.x+5 do local field=w.fields[x..','..y]
     if field then
      if field.economyReservedBy or not Cmd.CanFieldEdit(w,{kind='demolishField',x=x,y=y})then safe=false else clears[#clears+1]={kind='demolishField',x=x,y=y}end
     end
    end end
    if safe and #clears>0 and #clears<=24 then
     local state={};for k,v in pairs(w)do state[k]=v end;state.events={};local trial=require('sim.Game').Snapshot(state);require('scheme1.NativeGeometry').Bind(trial)
     for _,c in ipairs(clears)do assert(require('sim.Game').Command(trial,c))end
     if flow.CanPlanVisual(trial,kind,p.x,p.y)then local batch=Roads.Building(trial,origin,kind,p.x,p.y)
      if batch and batch[1].x==p.x and batch[1].y==p.y then commands=clears;for _,c in ipairs(batch)do commands[#commands+1]=c end;break end
     end
    end
   end
  end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,diagnosticTick=w.tick,reason='current-plan: fund a real local material/army facility, or two additional staffed bakeries near underserved actual mills to cover the observed300-person production deficit; original costs, construction and recipes remain unchanged',buildingKind=kind}));return
end
if arg[4]=='mixed'then
 local Nav=require('sim.Navigation');local Roads=dofile(source..'/tests/conquest-normal-v5/Roads.lua');local Cmd=require('sim.Commands')
 local count=0;for _,b in pairs(w.buildings)do if b.type=='htSaltWorks'and b.state~='destroyed'and b.x<=35 and b.y>=44 then count=count+1 end end
 local commands={};local kind='htSaltWorks';local needed=count<1
 if not needed and(w.campaign.metrics.produced.wtSaltFish or 0)==0 then
  local localFish=false;for _,b in pairs(w.buildings)do if b.type=='htFishermans'and b.state~='destroyed'and b.x<30 and b.y>45 then localFish=true end end
  kind='htFishermans';needed=not localFish
 end
 if needed and Cmd.Unlocked(w,kind)then
  local origin=Nav.Entrance(w,w.buildings[w.campaign.startStoreId]);local positions={}
  for dy=-16,16 do for dx=-14,15 do positions[#positions+1]={x=20+dx,y=60+dy,d=math.abs(dx)+math.abs(dy)}end end
  table.sort(positions,function(a,b)return a.d==b.d and(a.y==b.y and a.x<b.x or a.y<b.y)or a.d<b.d end)
  local attempts=0
  for _,p in ipairs(positions)do
   local cells=require('scheme1.NativeGeometry').Cells(w,{type=kind,x=p.x,y=p.y});local door=Nav.Entrance(w,{type=kind,x=p.x,y=p.y});local dry=true
   for dy=-1,1 do for dx=-1,1 do cells[#cells+1]={x=door.x+dx,y=door.y+dy}end end
   for _,at in ipairs(cells)do local terrain=w.terrain[at.x..','..at.y];if terrain=='sand'or terrain=='water'or not Nav.Passable(w,at.x,at.y,false)then dry=false;break end end
   if dry and kind=='htFishermans'then
    local fish=false;for _,r in pairs(w.resources)do if r.kind=='fish'and(r.quantity or 0)>0 and(r.x-door.x)^2+(r.y-door.y)^2<=196 then fish=true;break end end
    if not fish then dry=false end
   end
   if dry then
    local occupied=false
    for _,u in pairs(w.units)do if u.alive and not u.inBuildingId and not u.inDoorway then
     for _,at in ipairs(cells)do if math.floor(u.x+.5)==at.x and math.floor(u.y+.5)==at.y then occupied=true;break end end
    end end
    if occupied then dry=false end
   end
   if dry and flow.CanPlanVisual(w,kind,p.x,p.y)then
    local batch=Roads.Building(w,origin,kind,p.x,p.y)
    if batch and batch[1].x==p.x and batch[1].y==p.y then commands=batch;break end
   elseif dry and attempts<8 then
    local clears={}
    for y=p.y-1,p.y+4 do for x=p.x-1,p.x+4 do
     local field=w.fields[x..','..y]
     if field and not field.economyReservedBy and Cmd.CanFieldEdit(w,{kind='demolishField',x=x,y=y})then clears[#clears+1]={kind='demolishField',x=x,y=y}end
    end end
    if #clears>0 and #clears<=16 then
     attempts=attempts+1
     local state={};for k,v in pairs(w)do state[k]=v end;state.events={}
     local trial=require('sim.Game').Snapshot(state);require('scheme1.NativeGeometry').Bind(trial)
     local valid=true;for _,c in ipairs(clears)do if not require('sim.Game').Command(trial,c)then valid=false;break end end
     if valid and flow.CanPlanVisual(trial,kind,p.x,p.y)then
      local batch=Roads.Building(trial,origin,kind,p.x,p.y)
      if batch and batch[1].x==p.x and batch[1].y==p.y then
       commands=clears;for _,c in ipairs(batch)do commands[#commands+1]=c end;break
      end
     end
    end
   end
  end
 end
 print(cjson.encode({serial=tonumber(arg[5])or 1,commands=commands,snapshot=true,diagnosticTick=w.tick,reason='current-plan: local salt/fishing capacity near actual western deposits and bakeries enables original mixed-food recipes via short ingredient roads'}));return
end
if arg[4]=='grow'then
 local population,stock,civilians,pending,pendingCivilians=0,0,0,0,0
 for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'then population=population+1;if not require('sim.Combat').IsSoldier(u)and u.type~='utRecruit'then civilians=civilians+1 end end end
 for _,b in pairs(w.buildings)do if b.type=='htSchool'and b.state~='destroyed'then
  if b.schoolJob then pending=pending+1;if b.schoolJob.unitType~='utRecruit'then pendingCivilians=pendingCivilians+1 end end
  for _,q in ipairs(b.queue)do local kind=type(q)=='table'and q.unitType or q;pending=pending+1;if kind~='utRecruit'then pendingCivilians=pendingCivilians+1 end end
 end end
 for _,b in pairs(w.buildings)do if b.state=='complete'and(b.team or'player')=='player'then for _,ware in ipairs(require('data.Definitions').chinese.foodWares)do stock=stock+(b.inventory[ware]or 0)end end end
 local commands={}
 if population+pending<300 and civilians+pendingCivilians<240 and stock>=population*.8 and require('sim.Treasury').Available(w)>=10 then
  local schools={};for _,b in pairs(w.buildings)do if b.type=='htSchool'and b.state=='complete'and b.enabled~=false and not b.schoolJob and #b.queue==0 then schools[#schools+1]=b end end
  table.sort(schools,function(a,b)return a.id<b.id end)
  local cash=require('sim.Treasury').Available(w);local target=(population>=90 and stock>=population*1.2)and math.min(6,math.floor(cash/10),300-population-pending,240-civilians-pendingCivilians)or 1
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
