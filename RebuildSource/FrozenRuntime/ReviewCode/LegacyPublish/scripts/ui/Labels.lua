-- Original KaM identifiers, Chinese presentation only. No gameplay numbers.
-- SPDX-License-Identifier: AGPL-3.0-only
local L={
 houses={htForesters='林务所',htStoneWorks='石作坊',htSaltWell='盐井',htSaltWorks='煎盐坊',htBrewery='酒坊',htMoneyHouse='钱庄',htSchool='工曹署',htInn='食肆',htQuarry='采石场',htWoodcutters='伐木场',htSawmill='锯木坊',htFarm='农庄',htMill='磨坊',htBakery='食坊',htSwine='豕舍',htButchers='屠宰坊',htVineyard='葡萄园',htGoldMine='金矿',htCoalMine='煤矿',htMetallurgists='炼金坊',htWeaponWorkshop='弓矛坊',htTannery='制革坊',htArmorWorkshop='甲作坊',htStables='马厩',htIronMine='铁矿',htIronSmithy='炼铁坊',htWeaponSmithy='兵器铺',htArmorSmithy='铠甲铺',htBarracks='兵营',htStore='仓库',htWatchTower='瞭望塔',htFishermans='渔舍',htMarket='集市',htTownHall='府衙'},
 wares={wtCopper='铜板',wtRawStone='原石',wtBrine='卤水',wtSalt='盐',wtRawMeat='鲜肉',wtSaltFish='腌鱼',wtCuredMeat='腊肉',wtGrapes='葡萄',wtTrunk='原木',wtStone='石材',wtTimber='木板',wtIronOre='铁矿石',wtGoldOre='金砂',wtCoal='煤',wtIron='铁锭',wtGold='金锭',wtWine='酒',wtCorn='麦谷',wtBread='炊饼',wtFlour='面粉',wtLeather='皮革',wtSausage='熟肉',wtPig='猪',wtSkin='生皮',wtWoodenShield='木盾',wtIronShield='铁盾',wtLeatherArmor='皮甲',wtIronArmor='铁甲',wtAxe='战斧',wtSword='长剑',wtLance='长矛',wtPike='长枪',wtBow='长弓',wtCrossbow='弩',wtHorse='马',wtFish='鲜鱼'},
 units={utForester='护林人',utStonecutter='石匠',utSaltWorker='盐工',utBrewer='酿酒师',utMoneyChanger='司账',utSerf='脚夫',utBuilder='营造匠',utStonemason='采石工',utWoodcutter='樵夫',utCarpenter='木匠',utFisher='渔夫',utFarmer='农夫',utBaker='庖厨',utAnimalBreeder='牧人',utButcher='屠户',utMiner='矿夫',utMetallurgist='炼金匠',utSmith='铁匠',utRecruit='新兵',utMilitia='民兵',utAxeFighter='斧兵',utSwordFighter='剑兵',utBowman='弓箭手',utCrossbowman='弩兵',utLanceCarrier='矛兵',utPikeman='长枪兵',utScout='斥候',utKnight='铁骑',utRebel='义军',utRogue='游侠',utVagabond='流浪骑兵',utBarbarian='蛮兵',utWarrior='勇士'},
 states={planned='等待建造',building='施工中',complete='已建成',destroyed='已拆除',idle='待命',walking='行走',working='工作中',hungry='寻找食物',eating='就餐',dead='已死亡'},
}

-- Presentation-only translation: simulation identifiers and saved data remain unchanged.
function L.Translate(value)
 local text=tostring(value or'')
 text=text:gsub('[huw]t[A-Za-z0-9_]+',function(id)return L.houses[id]or L.units[id]or L.wares[id]or id end)
 return text:gsub('学堂','工曹署'):gsub('学校','工曹署')
end
return L
