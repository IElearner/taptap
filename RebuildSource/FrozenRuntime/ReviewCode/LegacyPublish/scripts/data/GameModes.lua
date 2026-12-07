local M={version=1}
M.modes={
 {id='peace',name='和平发展',map='河谷新城',description='在河谷建立自给自足的城镇。没有敌军，也没有倒计时。',goal='建设产业，积蓄物资，安顿居民。',icon='build'},
 {id='conquest',name='征服',map='边境诸堡',description='发展村镇，筹备军备，征服邻邦并接管当地产业。',goal='击败敌方势力，统一河谷。',icon='army'},
 {id='invasion',name='抵御入侵',map='守望河谷',description='抵御来袭，稳住补给，再向敌方据点反攻。',goal='守住家园，消灭敌军并摧毁敌营。',icon='army'},
 {id='tutorial',name='初到河谷',map='河谷新城',description='从铺设第一段道路开始，学会建设、招工、生产与供食。',goal='完成河谷建设的八项任务。',icon='map'},
}
M.difficulties={
 {id='novice',name='新手',kamDifficulty='mdEasy3',description='物资充足，敌军较少，准备时间宽裕。',rank=1,coins=240,timber=52,stone=30,bread=80,meat=8,camps=1,guards=3,waves=3,waveSize=2,preparation=2400,interval=3000},
 {id='normal',name='普通',kamDifficulty='mdNormal',description='物资与战事较为均衡。',rank=2,coins=200,timber=44,stone=24,bread=64,meat=6,camps=2,guards=5,waves=4,waveSize=3,preparation=4200,interval=3000},
 {id='elite',name='精英',kamDifficulty='mdHard1',description='储备较少，敌军更多，需要稳定的生产与补给。',rank=3,coins=180,timber=40,stone=22,bread=56,meat=4,camps=3,guards=7,waves=5,waveSize=4,preparation=7200,interval=3000},
 {id='master',name='大师',kamDifficulty='mdHard3',description='起步紧凑，敌军精锐，须提前筹备军粮与兵器。',rank=4,coins=150,timber=32,stone=20,bread=48,meat=4,camps=4,guards=9,waves=6,waveSize=5,preparation=9600,interval=3000},
}
-- KaM exposes mission difficulty to each map script. These are this game's
-- authored missions, not universal KaM numeric multipliers. Freeze them on New.
M.missionProfileVersion=3
-- Historical profile2 orders are retained for source/reference compatibility.
-- Profile3 new games never attach these proactive conquest raids.
M.conquestAttacks={
 novice={delay=48000,interval=24000,stagger=6000,reserve=2,totalMen=5,attackMen=3,sortie=3600},
 normal={delay=36000,interval=18000,stagger=6000,reserve=3,totalMen=7,attackMen=4,sortie=3600},
 elite={delay=24000,interval=14400,stagger=4000,reserve=4,totalMen=9,attackMen=5,sortie=4200},
 master={delay=18000,interval=12000,stagger=3000,reserve=5,totalMen=11,attackMen=6,sortie=4800},
}
local function industry(extra)
 local result={'htWoodcutters','htSawmill','htQuarry','htStoneWorks','htFarm','htMill','htBakery','htForesters'}
 for _,kind in ipairs(extra or{})do result[#result+1]=kind end
 return result
end
M.missionProfiles={
 conquest={normal={annexation=true,width=174,height=128,baseCount=5,
  campSpots={{77,33,22,'东岭寨'},{52,77,20,'南泽寨'},{104,85,26,'远山寨'},{145,34,18,'北原寨'},{146,96,24,'铁松堡'}},
  campGuards={12,18,35,55,80},coins=420,timber=68,stone=48,bread=144,meat=12,
  initialMilitaryWares={wtAxe=12,wtBow=6,wtLeatherArmor=6},
  opening={name='河谷拓荒',houses={'htWoodcutters','htSawmill','htFarm'},army={},description='先稳住粮食和建材，建立军需，再向邻近领地进军。'},
  enemyPolicy='reactive',alertAfterConquests=2,alertGraceTicks=3600,
  conquestAttack={delay=0,interval=4800,stagger=3000,reserve=8,totalMen=20,attackMen=12,sortie=4800,
   maxActiveRaids=1,regroupTicks=7200,scaledSmallCamps=true}}},
 peace={
  novice={peaceGoals={bread=12,timber=12,stone=6,people=15,planted=1,foodReserve=8,industries=industry()}},
  normal={peaceGoals={bread=32,timber=24,stone=12,people=22,planted=4,wine=8,foodReserve=12,industries=industry({'htVineyard','htBrewery'})}},
  elite={peaceGoals={bread=64,timber=48,stone=24,people=30,planted=8,wine=12,salt=8,pig=2,leather=2,foodReserve=18,industries=industry({'htVineyard','htBrewery','htSaltWell','htSaltWorks','htSwine','htButchers','htTannery'})}},
  master={peaceGoals={bread=96,timber=72,stone=36,people=40,planted=12,wine=16,salt=12,pig=4,leather=4,iron=8,gold=8,axe=8,foodReserve=24,industries=industry({'htVineyard','htBrewery','htSaltWell','htSaltWorks','htSwine','htButchers','htTannery','htCoalMine','htIronMine','htIronSmithy','htGoldMine','htMetallurgists','htWeaponWorkshop'})}},
 },
 invasion={
  novice={conditionalWaves=true,waves=3,waveSize=4,invasionReserve=2,preparation=24000,interval=24000},
  normal={conditionalWaves=true,waves=4,waveSize=6,invasionReserve=3,preparation=21000,interval=21000},
  elite={conditionalWaves=true,waves=5,waveSize=8,invasionReserve=4,preparation=18000,interval=18000},
  master={conditionalWaves=true,waves=6,waveSize=12,invasionReserve=6,preparation=15000,interval=15000},
 },
}
M.openings={
 peace={
  novice={name='安稳村落',houses={'htWoodcutters','htSawmill','htFarm','htMill','htBakery'},army={},description='村民已有木材与粮食产业，继续完善河谷。'},
  normal={name='新垦河谷',houses={},army={},description='仓库、工曹署、旅店与钱庄，从基础产业起步。'},
  elite={name='石脊营地',houses={'htQuarry'},army={},description='村庄旁有一座采石场，其他产业尚待建设。'},
  master={name='艰难开拓',houses={},army={},description='只有起步村庄和有限物资，须谨慎安排建设。'},
 },
 conquest={
  novice={name='河谷远征军',houses={'htWoodcutters','htSawmill','htQuarry','htStoneWorks','htFarm','htMill','htBakery','htWeaponWorkshop','htBarracks'},army={utMilitia=14,utBowman=4},description='产业齐备，远征军已经集结，向灰狼堡进军。'},
  normal={name='边境驻军',houses={'htWoodcutters','htSawmill','htFarm','htMill','htBakery','htBarracks'},army={utMilitia=10,utBowman=2},description='已有供粮村庄与驻军，攻克边境两座敌堡。'},
  elite={name='前线营地',houses={'htWoodcutters','htSawmill','htBarracks'},army={utMilitia=12,utBowman=4},description='伐木营地与一支前线部队，须边发展边推进。'},
  master={name='孤军深入',houses={'htBarracks','htWeaponWorkshop'},army={utMilitia=14,utBowman=4,utLanceCarrier=2},description='部队已抵达，补给产业尚未建立，先安顿军民。'},
 },
 invasion={
  novice={name='守卫新城',houses={'htWoodcutters','htSawmill','htQuarry','htStoneWorks','htFarm','htMill','htBakery','htWeaponWorkshop','htBarracks'},army={utMilitia=10,utBowman=4},description='完整村镇和一支守军，熟悉前线与供给调度。'},
  normal={name='河谷哨站',houses={'htFarm','htMill','htBakery','htWeaponWorkshop','htBarracks'},army={utMilitia=8,utBowman=2},description='粮食产业已运行，补充建材与军备抵挡来敌。'},
  elite={name='边陲据点',houses={'htFarm','htBarracks'},army={utMilitia=10,utBowman=3},description='只有农庄和军营，尽快接起粮食与兵器产业。'},
  master={name='最后防线',houses={'htBarracks'},army={utAxeFighter=8,utBowman=4,utLanceCarrier=4},description='精锐守军护住少量建筑，建设与防守必须同时推进。'},
 },
 tutorial={novice={name='初到河谷',houses={},army={},description='从第一段道路开始，亲手建立木材与粮食产业。'}},
}
local function find(rows,id)for _,v in ipairs(rows)do if v.id==id then return v end end end
function M.Mode(id)return find(M.modes,id)end
function M.Difficulty(id)return find(M.difficulties,id or'normal')end
local function clone(value)
 if type(value)~='table'then return value end
 local result={};for k,v in pairs(value)do result[k]=clone(v)end;return result
end
local conquest=M.missionProfiles.conquest
conquest.novice={annexation=true,width=174,height=128,baseCount=5,campSpots=conquest.normal.campSpots,
 campGuards={8,12,20,25,35},enemyPolicy='defensive',coins=540,timber=84,stone=60,bread=180,meat=16,
 opening={name='河谷新村',houses={'htWoodcutters','htSawmill','htFarm','htMill'},army={},description='村庄已有木材与粮食产业。'},
 initialMilitaryWares={wtAxe=16,wtBow=8,wtLeatherArmor=8}}
conquest.master={annexation=true,width=174,height=128,baseCount=5,campSpots=conquest.normal.campSpots,
 campGuards={24,36,60,100,140},enemyPolicy='offensive',opening=M.openings.conquest.master,
 initialMilitaryWares={wtAxe=16,wtBow=8,wtLeatherArmor=8},
 conquestAttack={delay=18000,interval=7200,stagger=3000,reserve=8,totalMen=24,attackMen=16,sortie=4800,
 maxActiveRaids=1,regroupTicks=4800,scaledSmallCamps=true}}
function M.Rules(mode,difficulty,legacy)
 local m=M.Mode(mode);local d=M.Difficulty(difficulty)
 if not m or not d then return nil end
 local r={mode=mode,difficulty=d.id}
 for k,v in pairs(d)do r[k]=v end
 if mode=='tutorial'then
  local n=M.difficulties[1];for k,v in pairs(n)do r[k]=v end
  r.difficulty='novice';r.coins=260;r.bread=96
 end
 r.baseCount=mode=='conquest'and r.camps or mode=='invasion'and 1 or 0
 r.opening=clone(M.openings[mode][r.difficulty])
 if not legacy then
  local profile=M.missionProfiles[mode]and M.missionProfiles[mode][r.difficulty]
  for k,v in pairs(profile or{})do r[k]=clone(v)end
  r.missionProfileVersion=M.missionProfileVersion
  if mode=='conquest'and r.annexation then r.missionProfileVersion=5
  elseif mode=='conquest'then r.enemyPolicy='defensive'
  elseif mode=='invasion'then r.enemyPolicy='offensive';r.requireEnemyDefeat=true end
 end
 return r
end
M.tutorial={
 {id='road',name='铺路',text='打开建造，选择道路。拖出两格新路，让营造匠完成施工。',hint='道路无需材料。脚夫只沿连通的道路运货。',page='build'},
 {id='wood',name='木材产业',text='在树林附近建伐木场与锯木坊，用道路连到仓库。',hint='在招工中雇用樵夫与木匠。每座工坊只需一名对应工人。',page='build',building='htWoodcutters'},
 {id='timber',name='加工木材',text='等待樵夫送回原木，木匠把原木加工成木材。',hint='点击建筑可以查看库存、工人和正在进行的作业。',page='inspect',building='htSawmill'},
 {id='food',name='建立粮食产业',text='修建农庄、磨坊和食坊，并为它们接通道路、雇用工人。',hint='谷物先磨成面粉，再由食坊烤制炊饼。',page='build',building='htFarm'},
 {id='field',name='规划麦田',text='在农庄附近规划八格相连的麦田。',hint='田地不能占用道路、房屋、树木或水面。',page='build',building='htFarm'},
 {id='bread',name='开炉',text='在食坊下达炊饼订单，累计烤制八份炊饼。',hint='食坊需要订单。点击食坊，在生产中选择炊饼。',page='inspect',building='htBakery'},
 {id='meals',name='安顿居民',text='让脚夫把食物送到旅店，完成三次用餐。',hint='旅店只供用餐。食物必须实际送达，居民才有饭吃。',page='inspect',building='htInn'},
 {id='forest',name='留下明天的树林',text='修建林务所，雇用护林人，补种一棵树苗。',hint='护林人种树，樵夫伐木。两者分工不同。',page='build',building='htForesters'},
}
M.buildGroups={
 {id='village',name='村庄',types={'htStore','htSchool','htInn','htMoneyHouse','htTownHall'}},
 {id='materials',name='木石',types={'htWoodcutters','htForesters','htSawmill','htQuarry','htStoneWorks'}},
 {id='food',name='农牧',types={'htFarm','htMill','htBakery','htVineyard','htBrewery','htFishermans','htSaltWell','htSaltWorks','htSwine','htButchers','htStables'}},
 {id='metal',name='采冶',types={'htCoalMine','htIronMine','htGoldMine','htIronSmithy','htMetallurgists'}},
 {id='military',name='军备',types={'htWeaponWorkshop','htTannery','htArmorWorkshop','htWeaponSmithy','htArmorSmithy','htSiegeWorkshop','htBarracks','htWatchTower'}},
}
return M
