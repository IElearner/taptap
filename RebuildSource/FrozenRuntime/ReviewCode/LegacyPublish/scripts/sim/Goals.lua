-- New tutorial-map objectives; original simulation rules and values remain unchanged.
local G={};local cache=setmetatable({},{__mode='k'})
function G.Describe(w)
 local old=cache[w];local revision=w.navigationRevision or 0
 if old and old.tick==w.tick and old.revision==revision then return old.value end
 local houses,living,soldiers={},0,0
 for _,b in pairs(w.buildings)do if b.state=='complete'and(b.team or'player')=='player'then houses[b.type]=(houses[b.type]or 0)+1 end end
 local C=require('sim.Combat')
 for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'then living=living+1;if C.IsSoldier(u)then soldiers=soldiers+1 end end end
 local p=w.stats.produced or{}
 local road=require('sim.Navigation');local store
 for _,b in pairs(w.buildings)do if b.type=='htStore'and b.state=='complete'and(b.team or'player')=='player'then store=b;break end end
 local shortcut=store and road.Find(w,road.Entrance(w,store),{x=28,y=16},true)
 local goals={
  {text='先补主街短连接，减少脚夫绕路；不要一开始铺长路',done=shortcut and #shortcut<=25 or false},
  {text='建伐木场、锯木坊、采石场与石作坊；原石须加工',done=houses.htWoodcutters~=nil and houses.htSawmill~=nil and houses.htQuarry~=nil and houses.htStoneWorks~=nil},
  {text='优先建农庄、磨坊、食坊，保证炊饼供食肆',done=(p.wtBread or 0)>0},
  {text='用林务所护林人补种，樵夫只负责采伐',done=houses.htForesters~=nil},
  {text='在钱庄出售余粮、石材等换铜板；金砂最贵；招工10、转职5',done=(p.wtCopper or 0)>0},
  {text='盐井汲卤、煎盐坊制盐，食坊腌鱼与制腊肉',done=(p.wtSalt or 0)>0 and ((p.wtSaltFish or 0)+(p.wtCuredMeat or 0))>0},
  {text='葡萄园采葡萄，酒坊酿酒',done=(p.wtGrapes or 0)>0 and(p.wtWine or 0)>0},
  {text='稳定供粮后再扩员（当前'..living..'人），可把闲置职业转为脚夫',done=living>=30 and(p.wtCopper or 0)>0},
  {text='可选：造装备并编队，探索远方并清剿一处驻军营地',done=(w.stats.campsCleared or 0)>0},
 }
 if w.frontier then
  local camps=(w.exploration or{}).camps or{};local cleared=0
  for _,camp in ipairs(camps)do if camp.cleared then cleared=cleared+1 end end
  goals[#goals]={text='边疆开拓：清剿全部敌营（'..cleared..'/'..#camps..'），完成后可继续建设',done=w.frontier.victoryTick~=nil}
  local state=w.frontier;local p=require('sim.Difficulty').Get(w)
  if p and p.raidMinutes and not state.victoryTick then
   local remaining=math.max(0,math.ceil(((state.pending and state.pending.launchTick)or state.nextRaidTick or w.tick)-w.tick)/600)
   goals[#goals+1]={text=(state.pending and'敌军正在集结'or'备战：发展军备与军粮')..'，约'..math.ceil(remaining)..'分钟后出兵；共已来袭'..state.wave..'次',done=false}
  end
 end

 cache[w]={tick=w.tick,revision=revision,value=goals};return goals
end
return G
