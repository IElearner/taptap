local UI=require('urhox-libs/UI')
local Theme=require('reborn.JrpgTheme')
local Menu={}
local frontend=false
-- Bump the build suffix for every published preview; it identifies the loaded code.
local RELEASE_LABEL='v0.2.29 · 20261123.11'
function Menu.Version()return require('game.Style').release end
local function button(text,callback,width,id)
    return UI.Button{id=id,text=text,height=44,width=width or'100%',fontSize=12,
        backgroundColor=Theme.surface,textColor=Theme.light,borderColor=Theme.gold,onClick=callback}
end
function Menu.Start(options)
 if options.only3D and options.onNewGame then frontend=true;require('game.Frontend').Start(options);return end
    UI.Init({theme=Theme.Create(),scale=UI.Scale.DEFAULT})
    local content={
        UI.Label{text='商人与骑士·新生',fontSize=18,fontColor=Theme.gold},
        UI.Label{id='releaseVersion',text=RELEASE_LABEL,fontSize=12,fontColor=Theme.gold},
        UI.Label{text='建设村镇 · 经营物流 · 统领军队',fontSize=13,fontColor={184,195,166}},
        button('进入游戏 · 像素3D全城',options.onGame),button('继续普通游戏',options.onContinue)
    }
    if options.onProductionScenario then
        content[#content+1]=button('完整物流链 · 实况检阅',options.onProductionScenario,nil,'productionNineScenario')
    end
    if options.onStoneRoadReview then content[#content+1]=button('石砖路施工与拼接',options.onStoneRoadReview,nil,'roadReviewScenario')end
    if options.onConstructionReplay then
        content[#content+1]=button('锯木坊 · 实际建造过程',options.onConstructionReplay,nil,'constructionReplay')
    end
    if options.onCastReview then content[#content+1]=button('全镇人物与工位检阅',options.onCastReview) end
    if options.only3D then
        content[#content+1]=UI.Label{text='34 类建筑 · 完整物流、工作与休息流程',fontSize=12,fontColor=Theme.gold}
        content[#content+1]=UI.Label{text='实况检阅可左右换向、平移与缩放，点击建筑查看内部',fontSize=11,fontColor={168,184,151},flexShrink=1}
    else
        local archive={
            UI.Label{text='保留的2D场景',fontSize=12,fontColor=Theme.gold},
            button('2D游戏 · 原进度保留',options.onLegacyGame),
            button('2D全城工作流 · 保留版',options.onLegacyTown),
            UI.Panel{width='100%',height=44,flexDirection='row',justifyContent='space-between',gap=8,children={
                button('人物行走测试',options.onReview,'48%'),button('道路行走测试',options.onRoadReview,'48%')}},
            button('地形与造路测试',options.onInteraction),
            button('伐木屋交互测试',options.onWoodcutters),
            button('锯木坊重构 · 工作、交货与休息',options.onSawmill),
            button('猪圈完整交互 · 简洁像素 Demo',options.onPigsty),
            button('全城工作与物流 · 34 类基础建筑',options.onWorkflowTown),
            button('全建筑地图实景 · 34 类',options.onBuildingDesign),
            button('建筑工作与休息 · 26 类',options.onBuildingAnimation),
            button('全链路与军阵测试',options.onFullChain),
            UI.Label{text='道路测试：33 个角色沿不规则路网循环行走；支持暂停、单步和缩放。',fontSize=11,fontColor={168,184,151},flexShrink=1}
        }
        for _,widget in ipairs(archive)do content[#content+1]=widget end
    end
    UI.SetRoot(UI.Panel{width='100%',height='100%',backgroundColor=Theme.ink,justifyContent='center',alignItems='center',children={
        UI.SafeAreaView{width='100%',height='100%',justifyContent='center',alignItems='center',children={
            UI.ScrollView{width='88%',maxWidth=560,height='92%',scrollX=false,showScrollbar=true,children={
            UI.Panel{width='100%',padding=18,gap=9,backgroundColor=Theme.surface,borderColor=Theme.gold,borderWidth=2,children=content}}}
        }}
    }})
    _G.input.mouseVisible=true
end
function Menu.Stop()
 if frontend then frontend=false;require('game.Frontend').Stop()else UI.Shutdown()end
end
return Menu
