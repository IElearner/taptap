-- Frontier scenario rules. Army statistics remain those of the pinned KaM data.
-- Timed attacks mobilise existing camp soldiers, like KaM's delayed AI attacks;
-- they never create replacement armies or change difficulty on a loaded world.
local D=require('data.Definitions')
local N=require('sim.Navigation')
local F=require('sim.Formation')
local S={}
local profiles={
 {id='novice',name='新手',summary='1处弱小势力，无主动来袭',startSummary='220铜板 · 56份口粮 · 敌营4名初始守军',coins=220,timber=44,stone=24,bread=48,meat=8,baseCount=1,campSize=4,recruitLimit=6},
 {id='normal',name='普通',summary='2处势力，无主动来袭',startSummary='150铜板 · 32份口粮 · 每营6名初始守军',baseCount=2,campSize=6,recruitLimit=12},
 {id='elite',name='精英',summary='3处势力，准备期后遇袭',startSummary='280铜板 · 基础产业与8名守军',coins=280,timber=52,stone=28,bread=76,meat=16,raidMinutes=40,interval=7200,sortie=2400,baseCount=3,campSize=10,recruitLimit=24,raidSize=3,raidMax=6},
 {id='master',name='大师',summary='4处强敌，较早组织来袭',startSummary='420铜板 · 双套粮食产业与24名守军',coins=420,timber=64,stone=32,bread=144,meat=32,raidMinutes=25,interval=4800,sortie=3000,baseCount=4,campSize=14,recruitLimit=36,raidSize=5,raidMax=8},
}
local byId={};for _,p in ipairs(profiles)do byId[p.id]=p end
function S.List()return profiles end
function S.Id(value)
 local id=value;if type(value)=='table'then id=value.difficulty end
 if id==nil then return 'normal' end
 return byId[id]and id or nil
end
function S.Get(value)local id=S.Id(value);return id and byId[id]or nil end
function S.Label(value)local p=S.Get(value);return p and p.name or'未知难度'end
local function keys(t)local a={};for k in pairs(t or{})do a[#a+1]=k end;table.sort(a);return a end
local function message(w,text,kind,extra)
 w.messages[#w.messages+1]={tick=w.tick,text=text}
 if w.frontier then w.frontier.notice={tick=w.tick,text=text,kind=kind}end
 local e={tick=w.tick,kind=kind};for k,v in pairs(extra or{})do e[k]=v end;w.events[#w.events+1]=e
end
local function vacancy(w,x,y,used)
 if used[x..','..y]or not N.Passable(w,x,y,false)then return false end
 for _,u in pairs(w.units)do if u.alive and math.abs(u.x-x)<.4 and math.abs(u.y-y)<.4 then return false end end
 return true
end
local function placeUnit(w,kind,cx,cy)
 for radius=0,8 do for dy=-radius,radius do for dx=-radius,radius do
  local x,y=cx+dx,cy+dy
  if math.max(math.abs(dx),math.abs(dy))==radius and vacancy(w,x,y,{})then
   local u=require('sim.World').AddUnit(w,kind,x,y);u.hp=D.units[kind].hp;u.condition=2025;return u
  end
 end end end
 error('起步单位没有可通行位置')
end
local function starterHouse(w,kind,x,y)
 local World=require('sim.World');local b=World.AddBuilding(w,kind,x,y,true)
 local e=N.Entrance(w,b)
 -- Freight roads are four-connected, even though soldiers can walk diagonally.
 -- Use an actual orthogonal road corridor, never stamp a diagonal walking path.
 local queue={{x=e.x,y=e.y}};local parent={[e.x..','..e.y]=false};local head=1;local found
 while head<=#queue do
  local q=queue[head];head=head+1
  if q.x==6 and q.y==16 then found=q;break end
  for _,d in ipairs({{0,-1},{-1,0},{1,0},{0,1}})do
   local px,py=q.x+d[1],q.y+d[2];local k=px..','..py
   if parent[k]==nil and not w.fields[k]and N.Passable(w,px,py,false)then parent[k]=q;queue[#queue+1]={x=px,y=py}end
  end
 end
 assert(found,'起步设施道路不可达')
 while found do
  local k=found.x..','..found.y
  if not w.roads[k]then w.roads[k]={x=found.x,y=found.y,state='complete',roadType='stone'}end
  found=parent[k]
 end
 w.roads[e.x..','..e.y]={x=e.x,y=e.y,state='complete',roadType='stone'};N.Invalidate(w)
 local worker=D.houses[kind].worker
 if worker and kind~='htBarracks'then placeUnit(w,worker,e.x,e.y)end
 if kind=='htFarm'then
  local planted=0
  for yy=y+4,y+9 do for xx=x,x+5 do local k=xx..','..yy
   if planted<18 and not w.roads[k]and not w.fields[k]and N.Passable(w,xx,yy,false)then
    w.fields[k]={x=xx,y=yy,kind='corn',state='complete',age=255,stage='ripe'};planted=planted+1
   end
  end end
 end
 return b
end
function S.Apply(w,value)
 local p=assert(S.Get(value),'无效难度')
 w.mode='frontier';w.difficulty=p.id
 if p.coins then
  local store,inn
  for _,b in pairs(w.buildings)do if b.type=='htStore'then store=b elseif b.type=='htInn'then inn=b end end
  if store and inn then
   inn.inventory.wtBread=5;inn.inventory.wtCuredMeat=math.min(5,p.meat)
   store.inventory.wtTimber=p.timber;store.inventory.wtStone=p.stone;store.inventory.wtCopper=p.coins
   store.inventory.wtBread=p.bread-inn.inventory.wtBread;store.inventory.wtCuredMeat=p.meat-inn.inventory.wtCuredMeat
  end
 end
 if p.raidMinutes then
  starterHouse(w,'htWoodcutters',8,18);starterHouse(w,'htSawmill',14,18)
  starterHouse(w,'htMill',26,18);local bakery=starterHouse(w,'htBakery',31,18)
  starterHouse(w,'htBarracks',37,18);starterHouse(w,'htFarm',20,18)
  bakery.orders.wtBread=999
  if p.id=='master'then
   starterHouse(w,'htMill',14,30);local second=starterHouse(w,'htBakery',19,30)
   starterHouse(w,'htFarm',8,30);second.orders.wtBread=999
  end
  local roster=p.id=='elite'and{'utAxeFighter','utAxeFighter','utAxeFighter','utAxeFighter','utLanceCarrier','utLanceCarrier','utBowman','utBowman'}
   or{'utSwordFighter','utSwordFighter','utSwordFighter','utSwordFighter','utSwordFighter','utSwordFighter','utSwordFighter','utSwordFighter','utSwordFighter','utSwordFighter','utPikeman','utPikeman','utPikeman','utPikeman','utPikeman','utPikeman','utBowman','utBowman','utBowman','utBowman','utScout','utScout','utScout','utScout'}
  local groups={}
  for i,kind in ipairs(roster)do local u=placeUnit(w,kind,10+(i-1)%12,14+math.floor((i-1)/12)*2);local class=F.Class(u);groups[class]=groups[class]or{};groups[class][#groups[class]+1]=u end
  for _,class in ipairs(keys(groups))do F.Group(w,groups[class],math.min(4,#groups[class]),'E')end
 end
 if w.exploration then
  w.frontier={version=1,difficulty=p.id,wave=0,raids={},nextRaidTick=p.raidMinutes and p.raidMinutes*600 or nil}
  if p.campSize then
   local reinforcement=p.id=='elite'and{'utAxeFighter','utLanceCarrier','utBowman','utAxeFighter'}or{'utSwordFighter','utPikeman','utBowman','utScout','utAxeFighter'}
   for _,camp in ipairs(w.exploration.camps)do
    while #camp.unitIds<p.campSize do
     local kind=reinforcement[(#camp.unitIds%#reinforcement)+1];local u=placeUnit(w,kind,camp.x,camp.y)
     u.team='enemy';u.campId=camp.id;u.guardX=u.x;u.guardY=u.y;u.condition=2700;camp.unitIds[#camp.unitIds+1]=u.id
    end
   end
  end
  for _,camp in ipairs(w.exploration.camps)do require('sim.EnemyBases').Initialize(w,camp,p)end
 end
 require('sim.Exploration').Update(w,true)
end
local function campById(w,id)
 for _,camp in ipairs((w.exploration or{}).camps or{})do if camp.id==id then return camp end end
end
local function available(w,camp)
 local a={}
 for _,id in ipairs(camp.unitIds)do local u=w.units[id]
  if u and u.alive and not u.raidId and not u.enemySupplyTask and not u.enemyRecruitExit and (u.raidRestUntil or 0)<=w.tick
   and not(u.action=='attack'and u.state=='fighting')and(u.x-camp.x)^2+(u.y-camp.y)^2<=144 then a[#a+1]=u end
 end
 return a
end
local function targetPoint(w)
 for _,kind in ipairs({'htStore','htSchool','htInn'})do for _,id in ipairs(keys(w.buildings))do local b=w.buildings[id]
  if b.type==kind and b.state=='complete'and(b.team or'player')=='player'then return N.Entrance(w,b)end
 end end
 for _,id in ipairs(keys(w.units))do local u=w.units[id];if u.alive and(u.team or'player')=='player'and not u.inBuildingId then return{x=math.floor(u.x+.5),y=math.floor(u.y+.5)}end end
end
local function send(w,units,x,y)
 local classes={};for _,u in ipairs(units)do local c=F.Class(u);classes[c]=classes[c]or{};classes[c][#classes[c]+1]=u end
 local plans={}
 for _,class in ipairs(keys(classes))do local list=classes[class];local preview={width=math.min(3,#list),facing='W'}
  local slots=F.Slots(w,preview,x,y,list)
  if not slots then return nil end
  plans[#plans+1]={units=list,slots=slots}
 end
 local ids={}
 for _,plan in ipairs(plans)do local g=assert(F.Group(w,plan.units,math.min(3,#plan.units),'W'));assert(F.Order(w,g,x,y,plan.slots,'attackMove'));g.stance='aggressive';ids[#ids+1]=g.id end
 return ids
end
local function launch(w,state,p,pending)
 local camp=campById(w,pending.campId);local troops={}
 if camp then
  local candidates=available(w,camp)
  local amount=math.min(#candidates-2,p.raidSize+math.floor(state.wave/2),p.raidMax)
  -- The first two available soldiers retain the camp; all attackers already
  -- existed on this map and remain members of the camp's finite army.
  for i=3,2+amount do troops[#troops+1]=candidates[i]end
 end
 local goal=targetPoint(w)
 local groups=#troops>0 and goal and send(w,troops,goal.x,goal.y)
 if groups then
  state.wave=state.wave+1;local id=state.wave
  local raid={id=id,campId=camp.id,unitIds={},squadIds=groups,launchedTick=w.tick,returnTick=w.tick+p.sortie,state='outbound'}
  for _,u in ipairs(troops)do u.raidId=id;raid.unitIds[#raid.unitIds+1]=u.id end
  state.raids[#state.raids+1]=raid
  message(w,'敌军已离营来袭，请集结守军，保护村民。','raidLaunched',{raidId=id,campId=camp.id,count=#troops})
 else message(w,'敌军此次集结已取消。','raidCancelled',{campId=pending.campId})end
 state.pending=nil;state.nextRaidTick=w.tick+p.interval
end
function S.Update(w)
 local state=w.frontier;local p=S.Get(w)
 if not state or not p or state.victoryTick then return end
 local camps=(w.exploration or{}).camps or{};local living=0
 for _,camp in ipairs(camps)do
  if camp.base then if not require('sim.EnemyBases').Defeated(w,camp)then living=living+1 end
  else for _,id in ipairs(camp.unitIds)do if w.units[id]and w.units[id].alive then living=living+1 end end end
 end
 if #camps>0 and living==0 then
  state.victoryTick=w.tick;state.pending=nil;state.nextRaidTick=nil
  message(w,'边疆开拓完成：所有敌营已清剿。你可以继续建设这片土地。','frontierVictory');return
 end
 if not p.raidMinutes then return end
 for _,raid in ipairs(state.raids)do if raid.state=='outbound'or raid.state=='returning'then
  local units={};local fighting=false
  for _,id in ipairs(raid.unitIds)do local u=w.units[id];if u and u.alive then units[#units+1]=u;if u.action=='attack'and u.state=='fighting'then fighting=true end end end
  if #units==0 then raid.state='defeated';raid.finishedTick=w.tick
  elseif raid.state=='outbound'and w.tick>=raid.returnTick and not fighting and w.tick%30==0 then
   local camp=campById(w,raid.campId)
   if camp then local groups=send(w,units,camp.x,camp.y);if groups then raid.state='returning';raid.squadIds=groups end end
  elseif raid.state=='returning'then
   local camp=campById(w,raid.campId);local home=camp~=nil
   for _,u in ipairs(units)do if not camp or(u.x-camp.x)^2+(u.y-camp.y)^2>36 then home=false end end
   if home and not fighting then
    for _,gid in ipairs(raid.squadIds)do local g=w.squads[gid];if g then F.Stop(w,g,false)end end
    for _,u in ipairs(units)do u.raidId=nil;u.raidRestUntil=w.tick+1200;u.defendTargetId=nil;u.combatOrder=nil end
    raid.state='returned';raid.finishedTick=w.tick;message(w,'来袭敌军已撤回营地。','raidReturned',{raidId=raid.id})
   end
  end
 end end
 if state.pending then if w.tick>=state.pending.launchTick then launch(w,state,p,state.pending)end
 elseif state.nextRaidTick and w.tick>=state.nextRaidTick-1200 then
  local chosen
  for offset=1,#camps do local camp=camps[((state.wave+offset-1)%#camps)+1];if #available(w,camp)>2 then chosen=camp;break end end
  if chosen then
   state.pending={campId=chosen.id,launchTick=math.max(state.nextRaidTick,w.tick+1200)}
   local goal=targetPoint(w);local direction=not goal and'远方'or(chosen.x>goal.x and'东境'or'西境')
   message(w,direction..'有敌军集结，约两分钟后出兵。','raidWarning',{campId=chosen.id,launchTick=state.pending.launchTick})
  else state.nextRaidTick=w.tick+p.interval end
 end
end
function S.Check(w,check)
 if w.campaign then require('sim.Campaign').Check(w,check);return end
 check(w.mode==nil or w.mode=='frontier','游戏模式无效')
 check(S.Id(w)~=nil,'难度无效')
 local state=w.frontier
 if state then
  check(type(state)=='table','边疆进度无效')
  if type(state)~='table'then return end
  local function integer(v,min)return type(v)=='number'and v==v and v<math.huge and v> -math.huge and v>=(min or 0)and v%1==0 end
  check(state.version==1 and state.difficulty==S.Id(w),'边疆难度不一致')
  check(integer(state.wave),'来袭轮次无效')
  check(type(state.raids)=='table','来袭记录无效')
  check(state.nextRaidTick==nil or integer(state.nextRaidTick),'来袭时间无效')
  check(state.victoryTick==nil or integer(state.victoryTick),'胜利时间无效')
  if state.notice then check(type(state.notice)=='table'and integer(state.notice.tick)and type(state.notice.text)=='string','边疆提示无效')end
  local p=S.Get(w)
  check(p and(p.raidMinutes~=nil or not state.pending and not state.nextRaidTick),'和平难度不能安排来袭')
  if state.pending then
   local pending=state.pending
   check(type(pending)=='table'and integer(pending.campId,1)and integer(pending.launchTick)and campById(w,pending.campId)~=nil,'集结记录无效')
  end
  local seen={};local allowed={outbound=true,returning=true,returned=true,defeated=true}
  for _,raid in pairs(type(state.raids)=='table'and state.raids or{})do
   local valid=type(raid)=='table'and integer(raid.id,1)and integer(raid.campId,1)and integer(raid.launchedTick)and integer(raid.returnTick)and type(raid.unitIds)=='table'and type(raid.squadIds)=='table'and allowed[raid.state]
   check(valid,'来袭队伍记录无效')
   if valid then
    check(not seen[raid.id]and integer(state.wave)and raid.id<=state.wave,'来袭队伍编号无效');seen[raid.id]=true
    check(campById(w,raid.campId)~=nil,'来袭营地不存在')
    local members={}
    for _,id in pairs(raid.unitIds)do local u=w.units[id]
     check(integer(id,1)and not members[id]and u and u.team=='enemy'and u.campId==raid.campId,'来袭士兵归属无效');members[id]=true
     if u and u.alive and(raid.state=='outbound'or raid.state=='returning')then check(u.raidId==raid.id,'来袭士兵反向绑定丢失')end
    end
    for _,id in pairs(raid.squadIds)do check(integer(id,1)and w.squads and w.squads[id]~=nil,'来袭编队不存在')end
   end
  end
 end
end
return S
