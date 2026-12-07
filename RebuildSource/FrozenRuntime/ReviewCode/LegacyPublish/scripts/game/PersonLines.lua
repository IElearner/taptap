local D=require('data.Definitions')
local P={seed=104729}
local lines={
 utVintner={'藤蔓得绑牢些。','等这串葡萄熟透了再摘。','今年的果子长得好。'},
 utMiller={'磨石正在转呢。','粮袋别受潮。','面粉马上就磨好了。'},
 utTanner={'这张皮还得再泡一泡。','边缘要绷紧。','收好皮料，别让它晒裂了。'},
 utBrineDrawer={'这一桶卤水很浓。','井绳还结实。','先把木桶提上来。'},
 utWorksClerk={'来，登记一下。','工匠们已经候着了。','村里又多了位好帮手。'},
 utTownOfficer={'各处的消息都在这里。','城里一切照常。','有何要事？'},
 utSerf={'这趟货送到哪儿？','路通了，活就好干。','交给我吧。','这就搬过去。'},
 utBuilder={'地基得先打牢。','量好尺寸再动手。','给我留条运料的路。','这面墙还得找平。'},
 utWoodcutter={'这斧头还锋利着。','老树的纹理最密。','林子里有好木料。','别忘了给新树留地方。'},
 utCarpenter={'顺着木纹，锯口才齐。','榫头还得再试一遍。','好木料不能糟蹋。','刨花的味道真不错。'},
 utForester={'小树得慢慢养。','今天的土还算湿润。','再种几棵，林子就密了。','那边适合栽树。'},
 utStonemason={'这块石头有道裂缝。','落锤之前得看准。','石料就在岩层里。','先把碎石清开。'},
 utStonecutter={'边角得磨平。','慢点凿，别伤了石芯。','好石料，能用上许多年。','这块可以砌墙。'},
 utFarmer={'看这穗子，快熟了。','雨水要是再足些就好了。','地里还有活等着呢。','今年的收成就看这片田了。'},
 utBaker={'炉火正合适。','面团还得醒一会儿。','闻见刚出炉的香味了吗？','下一炉就快好了。'},
 utFisher={'鱼群刚才还在那边。','水面起风了。','鱼线可不能打结。','今天换个钓点。'},
 utBrewer={'这一桶得再酿些时日。','好酒不怕慢。','先尝尝这一批葡萄。','桶箍还得紧一紧。'},
 utSaltWorker={'火候不能急。','卤水要慢慢煎。','盐花已经结出来了。','先把这锅收好。'},
 utAnimalBreeder={'这些家伙又饿了。','先把食槽添满。','院里的围栏还结实。','这只小家伙挺精神。'},
 utButcher={'刀刃得保持干净。','这一批要赶紧处理。','案台收拾好了。','熏房的火别太旺。'},
 utMiner={'矿脉往深处去了。','先看看支柱牢不牢。','这层岩里有矿。','灯油还够。'},
 utMetallurgist={'炉温还得再高些。','等杂质沉下去。','这一炉的成色不错。','先把铸模准备好。'},
 utSmith={'趁热落锤。','炉里正烧得旺。','这条刃还得淬火。','铁料已经烧红了。'},
 utMoneyChanger={'账目要一笔一笔算。','有货可换，也有货可卖。','铜板已经数清了。','收据给您留着。'},
 utRecruit={'听候差遣。','我会守好岗位。','装备备齐就能出发。','还得再练练。'},
}
local soldier={'听候命令。','我们守着这里。','队伍已经就位。','前面的路，我看着呢。'}
function P.Appearance(u,w)
 local b=w and u.workplaceId and w.buildings[u.workplaceId]
 return require('scheme1.OccupationAppearance').For(u.type,b and b.type)
end
function P.Title(u,w)
 local id=P.Appearance(u,w)
 return({utVintner='葡萄农',utMiller='磨坊工',utTanner='制革匠',utBrineDrawer='汲卤工',utWorksClerk='工曹吏',utTownOfficer='城务官'})[id]or require('ui.Labels').units[u.type]or'居民'
end
function P.Choose(u,last,appearance)
 local choices={}
 for _,line in ipairs(lines[appearance or u.type]or(D.units[u.type]and D.units[u.type].isSoldier and soldier)or{'我在这儿。','有什么吩咐？','这就去办。'})do choices[#choices+1]=line end
 if(u.condition or D.constants.conditionMax)<D.constants.hungerThreshold then
  choices={'伙房里还有热饼吗？','先让我吃点东西。','肚子已经咕咕叫了。'}
 elseif u.action=='eat'or u.state=='eating'then choices={'这顿饭来得正好。','吃完就有力气了。','热乎的，真不错。'}
 elseif u.carry or u.deliveryId then choices[#choices+1]='这一趟送完就回来。'end
 P.seed=(P.seed*48271)%2147483647
 local index=P.seed%#choices+1
 if choices[index]==last then index=index%#choices+1 end
 return choices[index]
end
return P
