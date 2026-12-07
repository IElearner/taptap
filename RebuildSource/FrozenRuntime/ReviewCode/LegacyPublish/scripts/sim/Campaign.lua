local Modes=require('data.GameModes')
local D=require('data.Definitions')
local Nav=require('sim.Navigation')
local Codec=require('platform.Codec')
local C={}
local function friendly(v)return(v.team or'player')=='player'end
local function keys(t)local a={}for k in pairs(t or{})do a[#a+1]=k end;table.sort(a);return a end
local function count(t,f)local n=0;for _,v in pairs(t or{})do if not f or f(v)then n=n+1 end end;return n end
local function rulesFor(s)return s.rules or Modes.Rules(s.mode,s.difficulty,true)end
local function notice(w,text,kind)
 w.messages[#w.messages+1]={tick=w.tick,text=text}
 w.events[#w.events+1]={tick=w.tick,kind=kind or'missionNotice',text=text}
 w.campaign.notice={tick=w.tick,text=text}
end
local function spawn(w,kind,camp,index)
 local World=require('sim.World')
 for r=0,12 do for dy=-r,r do for dx=-r,r do
  local x,y=camp.x+dx,camp.y+2+dy
  if math.max(math.abs(dx),math.abs(dy))==r and Nav.Passable(w,x,y,false)then
   local free=true;for _,u in pairs(w.units)do if u.alive and(u.x-x)^2+(u.y-y)^2<.8 then free=false;break end end
   if free then
    local u=World.AddUnit(w,kind,x,y)
    u.team='enemy';u.campId=camp.id;u.factionId='enemy-'..camp.id;u.guardX=x;u.guardY=y;u.condition=2700;u.hp=D.units[kind].hp
    camp.unitIds[#camp.unitIds+1]=u.id;return u
   end
  end
 end end end
 error('敌军营地缺少可站立位置 '..tostring(index))
end
function C.Initialize(w,mode,difficulty)
 local rules=assert(Modes.Rules(mode,difficulty),'未知关卡或难度')
 w.mode='campaign';w.difficulty=rules.difficulty;w.scenario='river-valley-'..mode..'-v1'
 local state={version=1,mode=mode,difficulty=rules.difficulty,eventCursor=0,metrics={produced={},delivered=0,meals=0,planted=0,trained=0,roads=0,kills=0,civilianLosses=0,militaryLosses=0,sold=0},completedGoals={},waves={},wave=0,createdTick=w.tick}
 w.campaign=state;w.frontier=nil
 state.missionProfileVersion=rules.missionProfileVersion;state.kamDifficulty=rules.kamDifficulty
 state.rules=Codec.Clone(rules)
 local store,inn
 for _,b in pairs(w.buildings)do if friendly(b)and b.type=='htStore'then store=b elseif friendly(b)and b.type=='htInn'then inn=b end end
 assert(store and inn,'缺少起步建筑')
 if rules.annexation then require('sim.Settlements').Initialize(w,store);state.conqueredCampIds={}end
 store.inventory={wtTimber=rules.timber,wtStone=rules.stone,wtCopper=rules.coins,wtBread=rules.bread-6,wtCuredMeat=math.max(0,rules.meat-2)}
 inn.inventory={wtBread=6,wtCuredMeat=math.min(2,rules.meat)}
 for ware,n in pairs(rules.initialMilitaryWares or{})do store.inventory[ware]=n end
 state.initialRoads=count(w.roads);state.startStoreId=store.id
 local camps=(w.exploration or{}).camps or{}
 local World=require('sim.World')
 local names={'灰狼堡','石脊堡','北隘堡','铁松堡'}
 for _,camp in ipairs(camps)do
  camp.faction=rules.annexation and camp.faction or names[camp.id]or'边境军营'
  if mode=='conquest'then
   local guards=rules.campGuards and rules.campGuards[camp.id]or rules.guards
   state.initialEnemyCount=(state.initialEnemyCount or 0)+guards
   while #camp.unitIds<guards do
    local index=#camp.unitIds+1
    local kind=rules.annexation and(index%5==0 and'utBowman'or camp.id>=3 and index%4==0 and'utLanceCarrier'or camp.id>=4 and index%7==0 and'utAxeFighter'or'utMilitia')or rules.rank>=3 and index%4==0 and'utBowman'or rules.rank==4 and index%3==0 and'utAxeFighter'or'utMilitia'
    spawn(w,kind,camp,index)
   end
  elseif mode=='invasion'then
   local total=rules.conditionalWaves and(rules.waveSize+rules.invasionReserve)or rules.waves*rules.waveSize
   state.initialEnemyCount=total
   while #camp.unitIds<total do
    local index=#camp.unitIds+1
    local kind=rules.rank>=3 and index%5==0 and'utBowman'or rules.rank==4 and index%4==0 and'utLanceCarrier'or'utMilitia'
    spawn(w,kind,camp,index)
   end
   for i=1,rules.waves do
    local wave={id=i,unitIds={},state='waiting',campId=camp.id,requiredMen=rules.conditionalWaves and rules.waveSize or nil}
    if not rules.conditionalWaves then for j=1,rules.waveSize do wave.unitIds[j]=camp.unitIds[(i-1)*rules.waveSize+j]end end
    state.waves[i]=wave
   end
   state.nextWaveTick=rules.preparation
  end
 end
 require('game.ScenarioSetup').Apply(w,rules)
 for _,camp in ipairs(camps)do
  if mode=='conquest'or mode=='invasion'then
   local developing=rules.missionProfileVersion~=nil
   local guards=rules.campGuards and rules.campGuards[camp.id]or rules.guards
   local base=require('sim.EnemyBases').Initialize(w,camp,{campSize=guards,
    recruitLimit=developing and math.max(36,guards*6)or guards*3,
    startCopper=developing and guards*30 or nil,developing=developing,
    totalArmyLimit=rules.annexation and guards or rules.conditionalWaves and(rules.waveSize+rules.invasionReserve)or nil})
   if mode=='conquest'or rules.requireEnemyDefeat then
    local fort=assert(w.buildings[base.htBarracks],'enemy barracks missing')
    fort.campaignFort=true;camp.fortId=fort.id
   end
  end
 end
 if rules.conquestAttack then
  state.raids={};state.attackPlans={}
  for index,camp in ipairs(camps)do state.attackPlans[index]={campId=camp.id,nextTick=rules.conquestAttack.delay+(index-1)*rules.conquestAttack.stagger,launched=0}end
 end
 state.initialRoads=count(w.roads,function(r)return type(r)=='table'and r.state=='complete'and(r.team or'player')=='player'end)
 state.eventCursor=#w.events
 require('sim.Exploration').Update(w,true)
 notice(w,mode=='tutorial'and'欢迎来到河谷。先铺设一段新路。'or Modes.Mode(mode).goal,'missionStarted')
end
local function processEvents(w)
 local s=w.campaign;local m=s.metrics
 for i=s.eventCursor+1,#w.events do local e=w.events[i]
  local u=w.units[e.targetUnitId or e.unitId];local b=w.buildings[e.destId or e.sourceId]
  if e.kind=='produce'and b and friendly(b)and e.reason~='money house resource purchase'then m.produced[e.ware]=(m.produced[e.ware]or 0)+(e.quantity or 1)
  elseif e.kind=='delivery'and(not u or friendly(u))then m.delivered=m.delivered+1
  elseif e.kind=='foodConsumed'and u and friendly(u)then m.meals=m.meals+(e.quantity or 1)
  elseif e.kind=='plant'or e.kind=='treePlanted'then if not u or friendly(u)then m.planted=m.planted+1 end
  elseif e.kind=='roadComplete'then m.roads=m.roads+1
  elseif e.kind=='resourceSold'and(not b or friendly(b))then m.sold=m.sold+(e.copper or 0)
  elseif e.kind=='trained'or e.kind=='unitTrained'then if not u or friendly(u)then m.trained=m.trained+1 end
  elseif(e.kind=='death'or e.kind=='killed'or e.kind=='hungerDeath')and u then
   if not friendly(u)then m.kills=m.kills+1
   elseif require('sim.Combat').IsSoldier(u)then m.militaryLosses=m.militaryLosses+1 else m.civilianLosses=m.civilianLosses+1 end
  end
 end
 s.eventCursor=#w.events
end
local function row(id,name,text,value,target,extra)
 local r={id=id,name=name,text=text,value=value,target=target,done=value>=target}
 for k,v in pairs(extra or{})do r[k]=v end
 return r
end
local function defeatedCamps(w)
 local camps=(w.exploration or{}).camps or{};local captured=0
 for _,camp in ipairs(camps)do
  if w.settlementVersion then
   if camp.owner=='player'then captured=captured+1 end
  else
  local cleared=true
  for _,id in ipairs(camp.unitIds or{})do
   local u=w.units[id];if u and u.alive then cleared=false;break end
  end
  local fort=camp.fortId and w.buildings[camp.fortId]
  if cleared and fort and fort.state=='destroyed'then captured=captured+1 end
  end
 end
 return captured,#camps
end
function C.Objectives(w)
 local s=w.campaign;if not s then return{}end
 local rules=rulesFor(s);local p=s.metrics.produced
 local houses={};for _,b in pairs(w.buildings)do if friendly(b)and b.state=='complete'then houses[b.type]=(houses[b.type]or 0)+1 end end
 local population=count(w.units,function(u)return u.alive and friendly(u)end)
 local function h(kind)return houses[kind]or 0 end
 if s.mode=='tutorial'then
  local completedRoads=count(w.roads,function(r)return type(r)=='table'and r.state=='complete'and(r.team or'player')=='player'end)
  local values={math.max(0,completedRoads-s.initialRoads),math.min(1,h('htWoodcutters'))+math.min(1,h('htSawmill')),p.wtTimber or 0,
   math.min(1,h('htFarm'))+math.min(1,h('htMill'))+math.min(1,h('htBakery')),
   count(w.fields,function(f)return f.kind=='corn'and f.state=='complete'and friendly(f)end),p.wtBread or 0,s.metrics.meals,
   h('htForesters')>0 and s.metrics.planted or 0}
  local targets={2,2,4,3,8,8,3,1};local rows={}
  for i,t in ipairs(Modes.tutorial)do rows[i]=row(t.id,t.name,t.text,values[i],targets[i],{hint=t.hint,page=t.page,building=t.building})end
  return rows
 elseif s.mode=='peace'then
  local g=rules.peaceGoals
  if g then
   local rows={}
   local wares={
    {'bread','粮食自给','wtBread','htBakery'},{'timber','备足木材','wtTimber','htSawmill'},
    {'stone','石料储备','wtStone','htStoneWorks'},{'wine','河谷佳酿','wtWine','htBrewery'},
    {'salt','盐的生意','wtSalt','htSaltWorks'},{'pig','牧场兴旺','wtPig','htSwine'},
    {'leather','熟革备料','wtLeather','htTannery'},{'iron','炼出铁料','wtIron','htIronSmithy'},
    {'gold','铸就黄金','wtGold','htMetallurgists'},{'axe','有备无患','wtAxe','htWeaponWorkshop'},
   }
   for _,v in ipairs(wares)do if g[v[1]]then rows[#rows+1]=row(v[1],v[2],'累计自产物资',p[v[3]]or 0,g[v[1]],{building=v[4],page='build'})end end
   rows[#rows+1]=row('people','安居河谷','居民与驻军人数',population,g.people,{page='recruit'})
   rows[#rows+1]=row('forest','绿荫长存','护林人累计补种',s.metrics.planted,g.planted,{building='htForesters',page='build'})
   local reserve=0
   for _,b in pairs(w.buildings)do if friendly(b)and b.state=='complete'then
    for _,ware in ipairs({'wtBread','wtCuredMeat','wtSaltFish'})do reserve=reserve+((b.inventory or{})[ware]or 0)end
   end end
   rows[#rows+1]=row('reserve','粮仓有备','建筑内现有口粮',reserve,g.foodReserve,{building='htInn',page='inspect'})
   local complete,missing=0,nil
   for _,kind in ipairs(g.industries)do if h(kind)>0 then complete=complete+1 elseif not missing then missing=kind end end
   rows[#rows+1]=row('industry','河谷产业','建成所需产业',complete,#g.industries,{building=missing,page='build',requiredBuildings=g.industries})
   return rows
  end
  local rank=rules.rank
  local rows={
   row('food','粮食自给','累计生产炊饼',p.wtBread or 0,({12,24,40,64})[rank],{building='htBakery',page='build'}),
   row('wood','备足木材','累计加工木材',p.wtTimber or 0,({12,20,32,48})[rank],{building='htSawmill',page='build'}),
   row('stone','石料储备','累计加工石材',p.wtStone or 0,({6,10,16,24})[rank],{building='htStoneWorks',page='build'}),
   row('people','安居河谷','居民与驻军人数',population,({15,18,21,24})[rank],{page='recruit'}),
   row('forest','绿荫长存','护林人累计补种',s.metrics.planted,rank,{building='htForesters',page='build'}),
  }
  if rank>=2 then rows[#rows+1]=row('wine','河谷佳酿','累计酿造葡萄酒',p.wtWine or 0,(rank-1)*4,{building='htBrewery',page='build'})end
  if rank>=3 then rows[#rows+1]=row('salt','盐的生意','累计生产食盐',p.wtSalt or 0,(rank-2)*4,{building='htSaltWorks',page='build'})end
  if rank==4 then rows[#rows+1]=row('arms','有备无患','累计制作斧与长矛',(p.wtAxe or 0)+(p.wtLance or 0),8,{building='htWeaponWorkshop',page='build'})end
  return rows
 elseif s.mode=='conquest'then
  local captured,total=defeatedCamps(w)
  return{row('forts','征服边境',rules.annexation and'消灭各势力军队并接管领地'or'击败驻军并摧毁敌军营',captured,total,{page='army'}),row('supply','军民有粮','累计完成用餐',s.metrics.meals,3,{building='htInn',page='inspect',optional=true})}
 else
  local defeated=0;for _,v in ipairs(s.waves)do if v.state=='defeated'then defeated=defeated+1 end end
  local rows={row('waves','守住河谷','击退来袭部队',defeated,#s.waves,{page='army'}),row('food','补给不断','累计生产炊饼',p.wtBread or 0,8,{page='build',building='htBakery'})}
  if rules.requireEnemyDefeat then
   local captured,total=defeatedCamps(w)
   rows[#rows+1]=row('forts','反攻敌营','消灭驻军并摧毁敌军营',captured,total,{page='army'})
  end
  return rows
 end
end
local function campById(w,id)
 for _,camp in ipairs((w.exploration or{}).camps or{})do if camp.id==id then return camp end end
end
local function suppliedTroops(w,camp)
 local alive,stationed,ready=0,0,{}
 for _,id in ipairs(camp and camp.unitIds or{})do local u=w.units[id]
  if u and u.alive then
   alive=alive+1
   if not u.raidId then stationed=stationed+1 end
   if not u.raidId and not u.hungerTask and not u.enemySupplyTask and not u.enemyRecruitExit and not u.enemyGuardReturning
    and not u.inBuildingId and not u.inDoorway and u.state~='fighting'
    and(u.condition or 0)>=1200 and(u.raidRestUntil or 0)<=w.tick then ready[#ready+1]=u end
  end
 end
 return ready,alive,stationed
end
local function invasionRoster(w,s,v)
 local rules=rulesFor(s);local camp=campById(w,v.campId)
 local ready,alive,stationed=suppliedTroops(w,camp)
 local base=camp and camp.base
 local school=base and w.buildings[base.htSchool];local barracks=base and w.buildings[base.htBarracks]
 local canTrain=school and school.state=='complete'and school.enabled~=false and barracks and barracks.state=='complete'and barracks.enabled~=false
 if not canTrain and alive==0 and not(base and base.recruitId and w.units[base.recruitId]and w.units[base.recruitId].alive and barracks and barracks.state=='complete')then
  for i=s.wave+1,#s.waves do
   local pending=s.waves[i];pending.state='defeated';pending.finishedTick=w.tick;pending.cancelled=true;pending.reason='militarySourceDestroyed'
  end
  s.wave=#s.waves;s.nextWaveTick=nil
  w.events[#w.events+1]={tick=w.tick,kind='invasionAttackCancelled',campId=v.campId,reason='militarySourceDestroyed'}
  notice(w,'敌军已无力组织新的进攻。','raidCancelled');return
 end
 local reserve=canTrain and rules.invasionReserve or 0
 local amount=canTrain and v.requiredMen or math.min(v.requiredMen,#ready)
 if amount==0 or #ready<amount or stationed<amount+reserve then
  s.nextWaveTick=w.tick+300;v.waitReason='gatheringSuppliedTroops';return
 end
 local readyReserve=math.min(reserve,#ready-amount)
 local ids={};for i=readyReserve+1,readyReserve+amount do ids[#ids+1]=ready[i].id end
 return ids
end
local function launchWave(w,s)
 local v=s.waves[s.wave+1];if not v then return end
 local rules=rulesFor(s)
 local roster=v.unitIds
 if rules.conditionalWaves then roster=invasionRoster(w,s,v)end
 if not roster then return end
 local F=require('sim.Formation');local target=w.buildings[s.startStoreId]
 if not target or target.state=='destroyed'then
  target=nil
  for _,id in ipairs(keys(w.buildings))do local b=w.buildings[id]
   if friendly(b)and b.type=='htStore'and b.state=='complete'then target=b;break end
  end
 end
 if not target then return end
 local dest=Nav.Entrance(w,target);local classes={}
 for _,id in ipairs(roster)do local u=w.units[id];if u and u.alive then
  local k=F.Class(u);classes[k]=classes[k]or{};classes[k][#classes[k]+1]=u
 end end
 if next(classes)==nil then
  s.wave=s.wave+1;v.state='defeated';v.finishedTick=w.tick;s.nextWaveTick=w.tick+300;return
 end
 local destinations={}
 for radius=0,7 do for dy=-radius,radius do for dx=-radius,radius do
  if math.max(math.abs(dx),math.abs(dy))==radius then destinations[#destinations+1]={x=dest.x+3+dx,y=dest.y+2+dy}end
 end end end
 local prepared={}
 for _,k in ipairs(keys(classes))do
  local units=classes[k];local preview={width=math.min(rules.conditionalWaves and 4 or 3,#units),facing='W'}
  local placement
  for _,p in ipairs(destinations)do
   if Nav.Passable(w,p.x,p.y,false)and Nav.Find(w,units[1],p,false)then
    local slots=F.Slots(w,preview,p.x,p.y,units)
    if slots then placement={units=units,width=preview.width,x=p.x,y=p.y,slots=slots};break end
   end
  end
  if not placement then s.nextWaveTick=w.tick+300;return end
  prepared[#prepared+1]=placement
 end
 local started=false
 for _,p in ipairs(prepared)do
  local g=F.Group(w,p.units,p.width,'W')
  if g and F.Order(w,g,p.x,p.y,p.slots,'attackMove')then g.stance='aggressive';started=true end
 end
 if started then
  v.unitIds=roster;v.waitReason=nil
  for _,id in ipairs(roster)do w.units[id].raidId=v.id end
  s.wave=s.wave+1;v.state='marching';v.launchedTick=w.tick;s.warningWave=nil
  if rules.requireEnemyDefeat and s.wave==#s.waves then s.nextWaveTick=nil
  else s.nextWaveTick=w.tick+rules.interval end
  w.events[#w.events+1]={tick=w.tick,kind='invasionAttackLaunched',waveId=v.id,raidId=v.id,campId=v.campId,
   factionId='enemy-'..v.campId,unitIds=Codec.Clone(roster),count=#roster}
  notice(w,'第 '..s.wave..' 支敌军正在来袭。','raidLaunched')
 else s.nextWaveTick=w.tick+300 end
end
-- The repeating attack list follows KaM's delay + actual idle-army conditions.
-- Formation orders move real soldiers; a timer never creates a fighting unit.
local function orderRaid(w,units,goal,kind)
 kind=kind or'attackMove'
 local F=require('sim.Formation');local classes={};local plans={};local occupied={};local selected={}
 local function key(x,y)return math.floor(x+.5)..','..math.floor(y+.5)end
 for _,u in ipairs(units)do
  selected[u.id]=true
  local class=F.Class(u);classes[class]=classes[class]or{};classes[class][#classes[class]+1]=u
 end
 -- Other friendly soldiers retain their physical standing places. Within this
 -- expedition each class also reserves its final cells before the next class
 -- is planned, so different formations cannot wait for the same endpoint.
 for _,other in pairs(w.units)do
  if other.alive and not selected[other.id]and not other.inBuildingId and not other.inDoorway
   and F.Class(other)and(other.team or'player')==(units[1].team or'player')then
   occupied[key(other.x,other.y)]=true
  end
 end
 for _,class in ipairs(keys(classes))do
  local list=classes[class];local width=math.min(4,#list);local placement
  for radius=0,10 do
   for dy=-radius,radius do for dx=-radius,radius do if not placement and math.max(math.abs(dx),math.abs(dy))==radius then
    local x,y=goal.x+dx,goal.y+dy
    if not occupied[key(x,y)]and Nav.Passable(w,x,y,false)then
     local slots=F.Slots(w,{width=width,facing='W'},x,y,list)
     if slots then
      local possible=true
      for _,point in pairs(slots)do if occupied[key(point.x,point.y)]then possible=false;break end end
      if possible then
       for _,u in ipairs(list)do if not Nav.Find(w,u,slots[u.id],false)then possible=false;break end end
      end
      if possible then placement={list=list,width=width,x=x,y=y,slots=slots}end
     end
    end
   end end end
   if placement then break end
  end
  if not placement then return end
  for _,point in pairs(placement.slots)do occupied[key(point.x,point.y)]=true end
  plans[#plans+1]=placement
 end
 local groups,positions={},{}
 for _,p in ipairs(plans)do
  local g=assert(F.Group(w,p.list,p.width,'W'))
  if not F.Order(w,g,p.x,p.y,p.slots,kind)then return end
  g.stance='aggressive';groups[#groups+1]=g.id
  for id,point in pairs(p.slots)do positions[id]={x=point.x,y=point.y}end
 end
 return groups,positions
end
-- A completed expedition needs time to replace losses and physically feed its
-- soldiers. The launch interval alone must not produce overlapping expeditions.
local function finishRaid(w,s,raid,state,policy)
 raid.state=state;raid.finishedTick=w.tick
 local regroup=policy.regroupTicks or 0
 if regroup>0 then
  for _,plan in ipairs(s.attackPlans)do if plan.campId==raid.campId then
   plan.regroupUntil=w.tick+regroup
   plan.nextTick=math.max(plan.nextTick,plan.regroupUntil)
  end end
 end
end
local function raidHome(w,raid,units,camp)
 for _,u in ipairs(units)do
  if raid.returnPositions then
   local g=u.squadId and w.squads[u.squadId]
   local point=g and g.slots and g.slots[u.id]or raid.returnPositions[u.id]
   if not point or(u.x-point.x)^2+(u.y-point.y)^2>.0625 then return false end
  elseif(u.x-camp.x)^2+(u.y-camp.y)^2>64 then return false end
 end
 return true
end
local function raidReturning(w,raid,units)
 for _,u in ipairs(units)do
  local g=u.squadId and w.squads[u.squadId]
  if not g then return false end
  if g.state~='marching'or not g.order or g.order.kind~='move'then
   local point=g.slots and g.slots[u.id]
   if not point or(u.x-point.x)^2+(u.y-point.y)^2>.0625 then return false end
  end
 end
 return true
end
local function conquestAttacks(w,s)
 local rules=rulesFor(s)
 if rules.enemyPolicy=='defensive'then return end
 if rules.annexation and rules.enemyPolicy=='reactive'and(not s.attackAfterTick or w.tick<s.attackAfterTick)then return end
 local policy=rules.conquestAttack
 if not policy then return end
 local active={}
 for _,raid in ipairs(s.raids)do if raid.state=='outbound'or raid.state=='returning'then
  local units,fighting={},false
  for _,id in ipairs(raid.unitIds)do local u=w.units[id];if u and u.alive then units[#units+1]=u;if u.state=='fighting'then fighting=true end end end
  local camp=campById(w,raid.campId)
  if #units==0 then finishRaid(w,s,raid,'defeated',policy)
  elseif camp and not fighting then
   if raid.state=='returning'and raidHome(w,raid,units,camp)then
    for _,gid in ipairs(raid.squadIds or{})do local g=w.squads[gid];if g then require('sim.Formation').Stop(w,g,false)end end
    for _,u in ipairs(units)do u.raidId=nil;u.raidRestUntil=w.tick+(policy.regroupTicks or 1200);u.defendTargetId=nil;u.combatOrder=nil end
    finishRaid(w,s,raid,'returned',policy)
    w.events[#w.events+1]={tick=w.tick,kind='conquestAttackReturned',raidId=raid.id,campId=raid.campId}
   elseif w.tick>=raid.returnTick and w.tick>=(raid.retryTick or 0)
    and(raid.state~='returning'or not raidReturning(w,raid,units))then
    raid.retryTick=w.tick+300
    local groups,positions=orderRaid(w,units,{x=camp.x,y=camp.y},'move')
    if groups then raid.squadIds=groups;raid.returnPositions=positions;raid.state='returning'end
   end
  end
  if raid.state=='outbound'or raid.state=='returning'then active[raid.campId]=(active[raid.campId]or 0)+1 end
 end end
 for _,plan in ipairs(s.attackPlans)do if not plan.cancelled and w.tick>=plan.nextTick then
  plan.nextTick=w.tick+300
  local camp=campById(w,plan.campId);local fort=camp and w.buildings[camp.fortId]
  if camp and camp.owner~='player'and fort and fort.state=='complete'and fort.enabled~=false
   and(active[camp.id]or 0)<(policy.maxActiveRaids or math.huge)and w.tick>=(plan.regroupUntil or 0)then
   local ready,_,stationed=suppliedTroops(w,camp)
   local amount,threshold=policy.attackMen,policy.totalMen
   if policy.scaledSmallCamps and camp.base and camp.base.totalArmyLimit then
    local capacity=camp.base.totalArmyLimit
    amount=math.min(amount,math.max(0,capacity-policy.reserve))
    threshold=math.max(amount+policy.reserve,math.min(threshold,capacity))
   end
   if amount>0 and stationed>=threshold and #ready>=amount and stationed-amount>=policy.reserve then
    local target=w.buildings[s.startStoreId]
    if not target or target.state~='complete'then for _,id in ipairs(keys(w.buildings))do local b=w.buildings[id];if friendly(b)and b.type=='htStore'and b.state=='complete'then target=b;break end end end
    if target and target.state=='complete'then
     local readyReserve=math.min(policy.reserve,#ready-amount)
     local units={};for i=readyReserve+1,readyReserve+amount do units[#units+1]=ready[i]end
     local groups=orderRaid(w,units,Nav.Entrance(w,target))
     if groups then
      local raid={id=#s.raids+1,campId=camp.id,factionId=camp.factionId,unitIds={},squadIds=groups,
       state='outbound',launchedTick=w.tick,returnTick=w.tick+policy.sortie}
      for _,u in ipairs(units)do u.raidId=raid.id;raid.unitIds[#raid.unitIds+1]=u.id end
      s.raids[#s.raids+1]=raid;plan.launched=plan.launched+1;plan.nextTick=w.tick+policy.interval
      active[camp.id]=(active[camp.id]or 0)+1
      w.events[#w.events+1]={tick=w.tick,kind='conquestAttackLaunched',raidId=raid.id,campId=camp.id,
       factionId=camp.factionId,unitIds=Codec.Clone(raid.unitIds),count=#units}
      notice(w,camp.faction..'的军队已经离营。','raidLaunched')
     end
    end
   end
  end
 end end
end
local function finish(w,result,text)
 local s=w.campaign;if s.result then return end
 s.result=result;s.finishedTick=w.tick;w.result=result;w.resultText=text
 notice(w,text,result=='victory'and'missionVictory'or'missionDefeat')
end
function C.Update(w)
 local s=w.campaign;if not s then return end
 processEvents(w)
 if s.result then return end
 local civilians=count(w.units,function(u)return u.alive and friendly(u)and not require('sim.Combat').IsSoldier(u)end)
 local stores=count(w.buildings,function(b)return friendly(b)and b.type=='htStore'and b.state=='complete'end)
 if civilians==0 or s.mode=='invasion'and stores==0 then finish(w,'defeat',civilians==0 and'村庄已无人幸存。'or'仓库失守。');return end
 if s.mode=='conquest'then conquestAttacks(w,s)end
 if s.mode=='invasion'then
  for _,v in ipairs(s.waves)do if v.state=='marching'then
   local alive=false;for _,id in ipairs(v.unitIds)do if w.units[id]and w.units[id].alive then alive=true;break end end
   if not alive then v.state='defeated';v.finishedTick=w.tick;notice(w,'第 '..v.id..' 支敌军已被击退。','raidDefeated')end
  end end
  if s.wave<#s.waves and s.nextWaveTick and w.tick>=s.nextWaveTick-1200 and s.warningWave~=s.wave+1 then
   s.warningWave=s.wave+1;notice(w,'边境发现敌军，约两分钟后出发。','raidWarning')
  end
  if s.wave<#s.waves and s.nextWaveTick and w.tick>=s.nextWaveTick then launchWave(w,s)end
 end
 if w.tick%10~=0 then return end
 local rows=C.Objectives(w);local all=#rows>0
 for _,r in ipairs(rows)do
  if r.done and not s.completedGoals[r.id]then s.completedGoals[r.id]=w.tick;notice(w,'已完成：'..r.name,'objectiveComplete')end
  if not r.done and not r.optional then all=false end
 end
 if all then
  local text=({peace='河谷新城建成。',conquest='边境诸堡已被攻克。',invasion='来袭敌军全部退去，河谷守住了。',tutorial='你已掌握河谷建设的基础。'})[s.mode]
  if s.mode=='invasion'and rulesFor(s).requireEnemyDefeat then text='敌营已被攻克，河谷恢复安宁。'end
  finish(w,'victory',text)
 end
end
function C.Check(w,check)
 local s=w.campaign
 check(type(s)=='table'and s.version==1,'关卡记录无效')
 if type(s)~='table'then return end
 check(Modes.Rules(s.mode,s.difficulty)~=nil and w.difficulty==s.difficulty,'关卡难度无效')
 if s.missionProfileVersion then
  local difficulty=Modes.Difficulty(s.difficulty)
  check((s.missionProfileVersion==2 or s.missionProfileVersion==3 or s.missionProfileVersion==5)and type(s.rules)=='table'and s.rules.mode==s.mode and s.rules.difficulty==s.difficulty and s.rules.missionProfileVersion==s.missionProfileVersion,'关卡规则版本无效')
  if s.missionProfileVersion==3 and type(s.rules)=='table'then
   if s.mode=='conquest'then check(s.rules.enemyPolicy=='defensive'and not s.rules.conquestAttack,'征服敌军不得主动远征')
   elseif s.mode=='invasion'then check(s.rules.enemyPolicy=='offensive'and s.rules.requireEnemyDefeat==true,'入侵须包含反攻目标')end
  end
  check(difficulty and s.kamDifficulty==difficulty.kamDifficulty,'关卡难度映射无效')
 end
 check(type(s.metrics)=='table'and type(s.metrics.produced)=='table'and type(s.completedGoals)=='table','关卡进度无效')
 check(type(s.eventCursor)=='number'and s.eventCursor>=0 and s.eventCursor<=#w.events,'关卡事件位置无效')
 check(s.result==nil or(s.result=='victory'or s.result=='defeat')and s.finishedTick~=nil and w.result==s.result,'关卡结算无效')
 check(type(s.waves)=='table','来袭记录无效')
 if type(s.waves)=='table'then for i,v in ipairs(s.waves)do
  check(v.id==i and type(v.unitIds)=='table'and(v.state=='waiting'or v.state=='marching'or v.state=='defeated'),'来袭队伍无效')
  for _,id in ipairs(v.unitIds or{})do local u=w.units[id];check(u and u.team=='enemy','来袭人员丢失')end
 end end
end
return C
