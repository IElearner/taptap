-- Chinese economy extension. All changed costs, recipes and occupations are custom
-- remake design, not claims about original KaM. Extracted source fields remain.
local O={}
local function clone(v)
 if type(v)~='table'then return v end
 local t={};for k,x in pairs(v)do t[k]=clone(x)end;return t
end
local houses={'htForesters','htStoneWorks','htSaltWell','htSaltWorks','htBrewery','htMoneyHouse'}
local units={'utForester','utStonecutter','utSaltWorker','utBrewer','utMoneyChanger'}
local wares={'wtRawStone','wtBrine','wtSalt','wtRawMeat','wtSaltFish','wtCuredMeat','wtGrapes','wtCopper'}
local function append(t,v)for _,x in ipairs(t)do if x==v then return end end;t[#t+1]=v end
local function keys(t)local r={};for k in pairs(t)do r[#r+1]=k end;table.sort(r);return r end
local function custom(t)t.customSource='docs/CHINESE_ECONOMY_CONTRACT.md';t.status='chinese-custom-design';return t end
local function recipe(worker,input,output,ticks)
 return custom{worker=worker,inputs=input,outputs=output,outputTypes=keys(output),ticks=ticks,insideTicks=ticks,houseStages={{action='haWork2',ticks=ticks}}}
end
local function capacity(t,n)local r={};for k in pairs(t)do r[k]=n or 5 end;return r end
local function io(h,input,output,recipes)
 h.inputs=input;h.outputs=output;h.inputTypes=keys(input);h.outputTypes=keys(output);h.recipes=recipes;h.needsPlayerOrder=false
end
function O.Apply(D)
 D.chinese=clone(require('data.ChineseRules'));D.dataRevision='chinese-economy-r1'
 local H,U,W=D.houses,D.units,D.wares
 local function unit(id,base,name)U[id]=custom(clone(U[base]));U[id].name=name;U[id].schoolTrainable=true;U[id].visualBase=base end
 unit('utForester','utWoodcutter','护林人');unit('utStonecutter','utStonemason','石匠')
 unit('utSaltWorker','utMiner','盐工');unit('utBrewer','utBaker','酿酒师');unit('utMoneyChanger','utBaker','司账')
 local names={wtRawStone='原石',wtBrine='卤水',wtSalt='盐',wtRawMeat='鲜肉',wtSaltFish='腌鱼',wtCuredMeat='腊肉',wtGrapes='葡萄',wtCopper='铜板',wtStone='石材',wtGoldOre='金砂',wtGold='金锭',wtFish='鲜鱼',wtBread='炊饼',wtWine='酒'}
 for id,name in pairs(names)do W[id]=W[id]or{};custom(W[id]);W[id].name=name end
 local function house(id,base,name,worker,unlock)
  H[id]=custom(clone(H[base]));local h=H[id];h.name=name;h.worker=worker;h.unlockedBy=unlock;h.visualBase=base
  h.gather=nil;h.inventory=nil;h.productionMultiplier=1;h.unverified={};return h
 end
 local cut=H.htWoodcutters;custom(cut);cut.name='伐木场';cut.gather.mode='cut';U.utWoodcutter.name='樵夫'
 local plant=house('htForesters','htWoodcutters','林务所','utForester','htWoodcutters')
 plant.gather=clone(cut.gather);plant.gather.mode='plant';plant.gather.workVariants={clone(cut.gather.workVariants[2])}
 local pr=clone(cut.recipes[1]);pr.worker='utForester';pr.outputs={};pr.outputTypes={};pr.outside=clone(plant.gather.workVariants[1]);pr.ticksByDirection=clone(pr.outside.ticksByDirection)
 io(plant,{},{},{custom(pr)})
 local quarry=H.htQuarry;custom(quarry);quarry.name='采石场';U.utStonemason.name='采石工'
 quarry.outputs={wtRawStone=12};quarry.outputTypes={'wtRawStone'};quarry.recipes[1].outputs={wtRawStone=3};quarry.recipes[1].outputTypes={'wtRawStone'};custom(quarry.recipes[1])
 local stone=house('htStoneWorks','htSawmill','石作坊','utStonecutter','htQuarry')
 io(stone,{wtRawStone=5},{wtStone=5},{recipe(stone.worker,{wtRawStone=1},{wtStone=1},240)})
 local well=house('htSaltWell','htGoldMine','盐井','utSaltWorker','htQuarry')
 well.cost={wtTimber=3,wtStone=2};well.construction=clone(quarry.construction)
 well.gather={resource='brine',mode='mine',workVariants={},source='Chinese custom finite brine deposit'}
 well.miningArea={left=7,up=11,right=6,down=2,x1=-7,y1=-11,x2=6,y2=2,resourceKind='brine'}
 well.gather.miningArea=clone(well.miningArea)
 io(well,{},{wtBrine=5},{recipe(well.worker,{},{wtBrine=1},384)})
 local salt=house('htSaltWorks','htBakery','煎盐坊','utSaltWorker','htQuarry')
 io(salt,{wtBrine=5},{wtSalt=5},{recipe(salt.worker,{wtBrine=1},{wtSalt=2},300)})
 local food=H.htBakery;custom(food);food.name='食坊';U.utBaker.name='庖厨'
 io(food,{wtFlour=5,wtFish=5,wtSalt=5,wtRawMeat=5},{wtBread=5,wtSaltFish=5,wtCuredMeat=5},{recipe(food.worker,{wtFlour=1},{wtBread=2},300),recipe(food.worker,{wtFish=1,wtSalt=1},{wtSaltFish=1},240),recipe(food.worker,{wtRawMeat=1,wtSalt=1},{wtCuredMeat=1},240)})
 local butcher=H.htButchers;custom(butcher);butcher.name='屠宰坊';butcher.outputs={wtRawMeat=5};butcher.outputTypes={'wtRawMeat'}
 for _,r in ipairs(butcher.recipes)do r.outputs={wtRawMeat=r.outputs.wtSausage or 1};r.outputTypes={'wtRawMeat'};custom(r)end
 local vineyard=H.htVineyard;custom(vineyard);vineyard.name='葡萄园';vineyard.outputs={wtGrapes=5};vineyard.outputTypes={'wtGrapes'}
 for _,r in ipairs(vineyard.recipes)do r.outputs={wtGrapes=r.outputs.wtWine or 1};r.outputTypes={'wtGrapes'};custom(r)end
 local brew=house('htBrewery','htBakery','酒坊','utBrewer','htVineyard')
 io(brew,{wtGrapes=5},{wtWine=5},{recipe(brew.worker,{wtGrapes=1},{wtWine=1},420)})
 H.htGoldMine.unlockedBy='htSawmill';H.htGoldMine.name='金矿';custom(H.htGoldMine)
 local gold=H.htMetallurgists;custom(gold);gold.name='炼金坊';gold.unlockedBy='htGoldMine';U.utMetallurgist.name='炼金匠'
 io(gold,{wtGoldOre=5,wtCoal=5},{wtGold=5},{recipe(gold.worker,{wtGoldOre=1,wtCoal=1},{wtGold=1},600)})
 local money=house('htMoneyHouse','htBakery','钱庄','utMoneyChanger','htMetallurgists')
 -- Trading is an explicit public transaction; no automatic minting or input hauling.
 io(money,{},{},{})
 money.unlockedBy='htStore';money.worker=nil
 H.htSchool.name='工曹署';io(H.htSchool,{},{},{})
 io(H.htTownHall,{wtCopper=80},{},{})
 io(H.htInn,{wtBread=5,wtCuredMeat=5,wtWine=5,wtSaltFish=5},{},{})
 for _,id in ipairs({'htStore','htMarket'})do local inv=H[id].inventory;if inv and inv.acceptedWares then for _,w in ipairs(wares)do append(inv.acceptedWares,w)end end end
 local C=D.constants;C.UNIT_CONDITION_BASE=.45;C.UNIT_CONDITION_RANDOM=.05;C.UNIT_CONDITION_PACE=8;C.conditionPace=8
 return D
end
function O.ApplyCatalog(C)
 for i=#C.buildMenu,1,-1 do if C.buildMenu[i]=='htMarket' then table.remove(C.buildMenu,i)end end
 for _,id in ipairs(houses)do append(C.houseEnum,id);append(C.buildMenu,id)end
 for _,id in ipairs(units)do append(C.unitEnum,id);append(C.schoolMenu,id)end
 for _,id in ipairs(wares)do append(C.wareEnum,id);append(C.storeMenu,id)end
 -- Pascal ordinals intentionally only describe the original upstream enums.
 C.chineseCustom={houses=clone(houses),units=clone(units),wares=clone(wares),source='docs/CHINESE_ECONOMY_CONTRACT.md'}
 return C
end
return O
