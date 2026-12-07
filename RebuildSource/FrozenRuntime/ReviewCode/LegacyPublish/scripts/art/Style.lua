-- Handmade first-pass architectural vocabulary; gameplay dimensions come from Definitions.
local S={}
S.houses={
 htForesters={roof={66,119,82},form='hut',mark='林'},htStoneWorks={roof={112,125,137},form='shed',mark='石'},htSaltWell={roof={88,142,155},form='well',mark='卤'},htSaltWorks={roof={187,165,128},form='oven',mark='盐'},htBrewery={roof={117,78,123},form='barn',mark='酒'},htMoneyHouse={roof={63,112,121},form='hall',mark='兑'},
 htSchool={roof={125,66,57},form='hall',mark='学'},htInn={roof={167,97,54},form='hall',mark='食'},
 htQuarry={roof={115,118,107},form='shed',mark='石'},htWoodcutters={roof={95,116,65},form='hut',mark='木'},
 htSawmill={roof={154,91,51},form='shed',mark='锯'},htFarm={roof={170,136,69},form='barn',mark='麦'},
 htMill={roof={134,92,58},form='tower',mark='磨',machine='mill'},htBakery={roof={157,83,52},form='oven',mark='饼',machine='fire'},
 htSwine={roof={151,110,68},form='pen',mark='猪'},htButchers={roof={139,65,55},form='shed',mark='肉'},
 htVineyard={roof={103,109,64},form='pergola',mark='酒'},htGoldMine={roof={139,110,50},form='mine',mark='金'},
 htCoalMine={roof={75,78,77},form='mine',mark='煤'},htMetallurgists={roof={134,87,59},form='furnace',mark='炼',machine='fire'},
 htWeaponWorkshop={roof={135,94,57},form='workshop',mark='弓',machine='hammer'},htTannery={roof={146,109,71},form='pergola',mark='革'},
 htArmorWorkshop={roof={139,107,64},form='workshop',mark='甲',machine='hammer'},htStables={roof={144,116,67},form='pen',mark='马'},
 htIronMine={roof={100,101,94},form='mine',mark='铁'},htIronSmithy={roof={104,94,87},form='furnace',mark='铸',machine='fire'},
 htWeaponSmithy={roof={112,86,74},form='workshop',mark='兵',machine='hammer'},htArmorSmithy={roof={94,104,112},form='workshop',mark='铠',machine='hammer'},
 htBarracks={roof={111,82,78},form='fort',mark='营'},htStore={roof={145,101,62},form='barn',mark='仓'},
 htWatchTower={roof={98,109,122},form='watch',mark='哨'},htFishermans={roof={115,130,104},form='hut',mark='鱼'},
 htMarket={roof={147,72,59},form='market',mark='市'},htTownHall={roof={103,80,116},form='hall',mark='厅'},
 htSiegeWorkshop={roof={120,91,56},form='workshop',mark='械'},
}
S.directions={N={0,-1},NE={.707,-.707},E={1,0},SE={.707,.707},S={0,1},SW={-.707,.707},W={-1,0},NW={-.707,-.707}}
S.coats={utForester={64,144,89},utStonecutter={111,134,156},utSaltWorker={107,179,188},utBrewer={137,93,151},utMoneyChanger={190,153,60},utSerf={89,128,158},utBuilder={168,128,76},utFarmer={173,146,83},utWoodcutter={96,124,92},utMiner={119,119,130},utBaker={212,202,169},utButcher={171,158,135},utFisher={99,141,143},utCarpenter={145,112,78},utStonemason={145,147,144},utSmith={123,104,94},utMetallurgist={148,106,77},utAnimalBreeder={143,124,89},utRecruit={128,103,132}}
S.wares={wtTrunk={139,94,52},wtTimber={186,144,86},wtStone={148,151,151},wtCoal={55,58,65},wtGold={225,181,65},wtIron={147,162,175},wtGoldOre={157,127,76},wtIronOre={130,117,109},wtCorn={193,165,94},wtFlour={216,204,160},wtBread={192,133,62},wtFish={117,169,183},wtWine={143,71,101},wtSausage={149,82,65},wtPig={198,146,130},wtSkin={173,130,82},wtLeather={137,94,58},wtHorse={148,112,80}}
-- Distinct hand-authored building assemblies; dimensions remain gameplay-owned.
S.architecture={
 htForesters={roofAxis='y',saplings=true,depth=1.15},htStoneWorks={roofAxis='x',stoneBench=true,depth=1.2},htSaltWell={roofAxis='y',well=true,depth=1.1},htSaltWorks={roofAxis='x',saltPan=true,chimney=true,depth=1.25},htBrewery={roofAxis='x',jars=true,depth=1.4},htMoneyHouse={roofAxis='x',coinSign=true,depth=1.4},
 htSchool={roofAxis='x',dormer=true,flag=true,depth=1.35},htInn={roofAxis='x',awning=true,chimney=true,depth=1.45},
 htStore={roofAxis='x',loading=true,depth=1.5},htWoodcutters={roofAxis='y',logFrame=true,depth=1.1},
 htSawmill={roofAxis='x',sawBench=true,depth=1.1},htFarm={roofAxis='x',barnDoor=true,depth=1.4},
 htMill={roofAxis='y',windmill=true,depth=1.1},htBakery={roofAxis='x',oven=true,depth=1.15},
 htSwine={pen=true,depth=1.6},htStables={pen=true,tallPen=true,depth=1.7},htButchers={roofAxis='x',awning=true,depth=1.2},
 htVineyard={trellis=true,depth=1.4},htFishermans={roofAxis='y',net=true,depth=1.0},
 htCoalMine={roofAxis='x',mine='coal',depth=.7},htGoldMine={roofAxis='x',mine='gold',depth=.65},htIronMine={roofAxis='x',mine='iron',depth=.7},
 htMetallurgists={roofAxis='x',furnace=true,twinStack=true,depth=1.2},htIronSmithy={roofAxis='x',furnace=true,depth=1.3},
 htWeaponWorkshop={roofAxis='y',weaponRack=true,depth=1.2},htTannery={trellis=true,hideRack=true,depth=1.35},
 htArmorWorkshop={roofAxis='x',shieldRack=true,depth=1.2},htWeaponSmithy={roofAxis='y',anvil=true,depth=1.1},
 htArmorSmithy={roofAxis='x',shieldRack=true,chimney=true,depth=1.3},htBarracks={roofAxis='x',flag=true,gate=true,depth=1.5},
 htWatchTower={roofAxis='y',flag=true,depth=1.1},htMarket={roofAxis='x',awning=true,market=true,depth=1.3},
 htTownHall={roofAxis='x',dormer=true,flag=true,depth=1.6},htSiegeWorkshop={roofAxis='x',wheel=true,depth=1.5},
}
return S
