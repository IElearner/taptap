local UI=require('urhox-libs/UI')
local S=require('game.Style')
local Modes=require('data.GameModes')
local Profile=require('game.Profile')
local Saves=require('game.Persistence')
local F={};local menu,receiver,node
local show
local function button(text,fn,id,extra)
 local p={id=id,width='100%',height=38,fontSize=13};for k,v in pairs(extra or{})do p[k]=v end
 return S.Button(text,fn,p)
end
local function back()show('home')end
local function start(mode)
 local seed=((menu.seed or''):match('^%s*$') and require('sim.StartingLayout').NextSeed() or tonumber(menu.seed))
 if not seed or seed<1 or seed>2147483646 or seed%1~=0 then menu.error='请输入 1—2147483646 的整数。';show('new');return end
 menu.options.onNewGame({mode=mode,difficulty=mode=='tutorial'and'novice'or mode=='peace'and'normal'or menu.difficulty,seed=seed})
end
local function optionRows()
 local p=Profile.Get().settings;local rows={S.Section('画质')};local choices={}
 for _,r in ipairs({{'high','精细'},{'balanced','均衡'},{'low','流畅'}})do local id=r[1]
  choices[#choices+1]=button(r[2],function()Profile.Set('quality',id);show('settings')end,'quality-'..id,{width='31%',selected=p.quality==id})
 end
 rows[#rows+1]=S.Row(choices,{width='100%',justifyContent='space-between'})
 rows[#rows+1]=S.Paragraph('重新进入地图后生效。',11,S.muted)
 rows[#rows+1]=S.Section('游戏')
 for _,setting in ipairs({{'autosave','自动存档'},{'compact','默认收起面板'},{'showObjectives','显示目标'}})do local key=setting[1]
  rows[#rows+1]=S.Row({S.Label(setting[2],13),UI.Panel{flexGrow=1},button(p[key]and'开启'or'关闭',function()Profile.Set(key,not p[key]);show('settings')end,'setting-'..key,{width=72,selected=p[key]})},{width='100%'})
 end
 return rows
end
local function newGame()
 local mode=Modes.Mode(menu.mode);local rules=Modes.Rules(menu.mode,menu.mode=='peace'and'normal'or menu.difficulty)
 local width,height=S.Size();local compact=height<500;local stacked=width<560
 local tabs={}
 for _,m in ipairs(Modes.modes)do if m.id=='peace'or m.id=='conquest'then local id=m.id
  tabs[#tabs+1]=button(m.name,function()menu.mode=id;show('new')end,'mode-'..id,{width='48%',height=36,selected=menu.mode==id})
 end end
 local opening=rules.opening;local armyCount=0;for _,count in pairs(opening.army or{})do armyCount=armyCount+count end
 local briefing={S.Label(mode.map,compact and 18 or 21,S.text),S.Paragraph(menu.mode=='peace'and'生产粮食与建材，扩充人口。'or mode.goal,13),S.Section('开局'),
  S.Paragraph(opening.name..' · '..(#opening.houses+4)..' 座建筑'..(armyCount>0 and' · '..armyCount..' 名驻军'or' · 无驻军'),12,S.gold)}
 local supplies={}
 for _,r in ipairs({{'timber',rules.timber},{'stone',rules.stone},{'coins',rules.coins},{'bread',rules.bread+rules.meat}})do
  supplies[#supplies+1]=S.Row({S.Icon(r[1],23),S.Label(tostring(r[2]),13)},{gap=4})
 end
 briefing[#briefing+1]=S.Row(supplies,{gap=12,flexWrap='wrap'})
 local total=0;for _,n in ipairs(rules.campGuards or{})do total=total+n end
 local threat=menu.mode=='conquest'and(rules.baseCount..' 处领地 · '..(total>0 and total or rules.guards*rules.baseCount)..' 名初始守军')or'无敌军 · 无时限'
 if menu.mode=='conquest'then briefing[#briefing+1]=S.Paragraph(rules.enemyPolicy=='reactive'and'征服两家后会遭到进攻。清军后接管领地。'or rules.enemyPolicy=='offensive'and'敌军会主动进攻。清军后接管领地。'or'敌军守卫领地，不主动袭击。',12,S.muted)
 elseif menu.mode=='invasion'then briefing[#briefing+1]=S.Paragraph('击退来敌后，仍须攻克敌营。',12,S.muted)end
 local levels={}
 for _,id in ipairs({'novice','normal','master'})do local v=Modes.Difficulty(id)
  levels[#levels+1]=button(v.name..(Profile.Get().medals[Profile.MedalKey(menu.mode,id,rules.missionProfileVersion)]and' ✓'or''),function()menu.difficulty=id;show('new')end,'difficulty-'..id,{width='31%',height=36,fontSize=13,selected=menu.difficulty==id})
 end
 local settings=menu.mode=='peace'and{S.Label(threat,12,S.gold,'mission-threat')}or{S.Section('难度'),S.Row(levels,{width='100%',justifyContent='space-between'}),S.Label(threat,12,S.gold,'mission-threat')}
 if menu.advanced then
  settings[#settings+1]=S.Row({S.Label('种子',12,S.muted),UI.TextField{id='map-seed',value=menu.seed or'',placeholder='留空随机',maxLength=10,flexGrow=1,flexBasis=0,minWidth=0,height=34,fontSize=13,onChange=function(_,value)menu.seed=value end}},{width='100%'})
 end
 if menu.error then settings[#settings+1]=S.Paragraph(menu.error,12,S.red)end
 return{S.Row(tabs,{width='100%',justifyContent='space-between'}),UI.Panel{height=1,width='100%',backgroundColor=S.edge,flexShrink=0},UI.Panel{width='100%',flexDirection=stacked and'column'or'row',gap=stacked and 12 or 22,children={
  UI.Panel{width=stacked and'100%'or'55%',gap=compact and 5 or 8,flexShrink=0,children=briefing},
  UI.Panel{flexGrow=1,flexBasis=stacked and'auto'or 0,minWidth=0,gap=6,children=settings}}}}
end
local function savesPage()
 local rows={};local found=false;local list=Saves.List()
 for _,id in ipairs({'auto','quick','1','2','3'})do local info=list[id]
  if type(info)=='table'then
   found=true;local slot=id;local mode=Modes.Mode(info.mode)
   rows[#rows+1]=S.Row({UI.Panel{flexGrow=1,flexBasis=0,minWidth=0,gap=4,children={S.Label((({auto='自动存档',quick='快速存档'})[id]or'存档 '..id),14,S.gold),S.Paragraph((mode and mode.name or'旧版进度')..' · '..((Modes.Difficulty(info.difficulty)or{}).name or'普通')..' · '..S.Time(info.tick),11,S.muted)}},button('载入',function()menu.options.onContinue(slot)end,'load-'..slot,{width=68})},{width='100%',paddingVertical=7})
   rows[#rows+1]=S.Rule()
  end
 end
 if not found then rows[#rows+1]=S.Paragraph('没有存档。',14,S.muted)end
 if menu.options.onLegacyContinue then rows[#rows+1]=button('读取此前进度',menu.options.onLegacyContinue,'load-legacy')end
 return rows
end
show=function(page)
 if not menu then return end
 menu.page=page;menu.body:ClearChildren()
 local rows={}
 if page=='new'then menu.heading:SetText('新游戏');rows=newGame()
 elseif page=='load'then menu.heading:SetText('载入游戏');rows=savesPage()
 elseif page=='settings'then menu.heading:SetText('设置');rows=optionRows()
 elseif page=='help'then
  menu.heading:SetText('操作指南')
  rows[#rows+1]=button('基础教学',function()start('tutorial')end,'menu-tutorial')
  for _,r in ipairs(require('game.Help'))do rows[#rows+1]=S.Section(r.title);rows[#rows+1]=S.Paragraph(r.text,12)end
 elseif page=='credits'then
  menu.heading:SetText('制作与许可')
  rows={S.Section('商人与骑士·新生'),S.Paragraph('模拟规则参考 KaM Remake。',13),S.Paragraph('KaM Remake · AGPL-3.0',12,S.muted),S.Paragraph('Fusion Pixel 字体 · SIL Open Font License',12,S.muted)}
 else
  menu.heading:SetText('商人与骑士·新生')
  rows={button('继续游戏',function()menu.options.onContinue()end,'menu-continue',{disabled=not Saves.List().latest,selected=Saves.List().latest~=nil,height=42}),
   button('新游戏',function()show('new')end,'menu-new',{height=42}),
   button('测试城镇 · 300人',function()menu.options.onPeace300Review()end,'menu-peace300-review',{height=38,disabled=not menu.options.onPeace300Review}),
   button('载入游戏',function()show('load')end,'menu-load'),
   S.Row({button('设置',function()show('settings')end,'menu-settings',{width='48%'}),button('操作指南',function()show('help')end,'menu-help',{width='48%'})},{width='100%',justifyContent='space-between'}),
   button('制作与许可',function()show('credits')end,'menu-credits',{height=28,fontSize=11})}
 end
 menu.scroll:ScrollToTop();for _,v in ipairs(rows)do menu.body:AddChild(v)end
 menu.back:SetVisible(page~='home');menu.mapToggle:SetVisible(page=='new');menu.startFooter:SetVisible(page=='new');F.Resize()
end
function F.Fit()
 if not menu then return end
 local _,height=S.Size();local top,_,bottom=S.Padding(menu.frame)
 local chrome=top+bottom+36+1+16+menu.gap*4+(menu.page=='new'and(40+menu.gap)or 0)
 S.FitHeight(menu.frame,menu.body,math.max(160,height-28),chrome,180)
end
function F.Resize()
 if not menu then return end
 local width,height=S.Size();local layout=(width<560 and'narrow'or'wide')..(height<500 and'-short'or'-tall')
 if menu.layout and menu.layout~=layout then menu.layout=layout;show(menu.page);return end
 menu.layout=layout;menu.padding=height<500 and 12 or 18;menu.gap=height<500 and 6 or 8
 local desired=({home=370,new=820,settings=420,load=520,help=600,credits=450})[menu.page]or 480
 local top,right,bottom,left=S.FramePadding({padding=menu.padding})
 menu.frame:SetStyle({width=math.min(desired,width-28),height=math.min(height-28,menu.page=='home'and 360 or 510),
  paddingTop=top,paddingRight=right,paddingBottom=bottom,paddingLeft=left,gap=menu.gap})
 menu.heading:SetFontSize(menu.page=='home'and 21 or 20)
 F.Fit()
end
function F.Start(options)
 UI.Init({theme=S.Theme(),scale=S.Scale})
 menu={options=options,mode='conquest',difficulty='normal',seed='',page='home'}
 menu.heading=S.Label('商人与骑士·新生',21,S.text,'game-title')
 menu.body=UI.Panel{width='100%',gap=8,flexShrink=0}
 menu.scroll=UI.ScrollView{width='100%',flexGrow=1,flexBasis=0,minHeight=0,scrollX=false,showScrollbar=true,children={menu.body}}
 menu.back=button('返回',back,'page-back',{width=62,height=32,fontSize=12})
 menu.mapToggle=button('地图',function()menu.advanced=not menu.advanced;show('new')end,'map-options',{width=54,height=32,fontSize=12,visible=false})
 menu.startFooter=button('开始游戏',function()start(menu.mode)end,'start-campaign',{height=40,visible=false,selected=true})
 local line=UI.Panel{width='100%',height=1,backgroundColor=S.edge,flexShrink=0}
 menu.frame=S.Frame({S.Row({menu.heading,UI.Panel{flexGrow=1},menu.mapToggle,menu.back},{height=36,width='100%'}),line,menu.scroll,menu.startFooter,S.Label(S.release,10,S.muted,'releaseVersion')},{id='menu-frame',width=370,height=360,padding=18,gap=8})
 local root=UI.Panel{width='100%',height='100%',backgroundColor=S.ink,children={
  UI.Panel{position='absolute',left=0,top=0,right=0,bottom=0,backgroundImage=require('game.Art').menuBackground,backgroundFit='cover',backgroundColor={32,39,32,255}},
  UI.Panel{position='absolute',left=0,top=0,right=0,bottom=0,backgroundColor={12,21,18,80}},
  UI.SafeAreaView{width='100%',height='100%',nativeMenuInset=true,alignItems='center',justifyContent='center',children={menu.frame}}}}
 UI.SetRoot(root);show('home');input.mouseVisible=true
 node=Node();receiver=node:CreateScriptObject('LuaScriptObject')
 receiver:SubscribeToEvent('ScreenMode',function()F.Resize()end)
 receiver:SubscribeToEvent('EndRendering',function()F.Fit()end)
 receiver:SubscribeToEvent('KeyDown',function(_,_,e)if e:GetInt('Key')==KEY_ESCAPE and menu.page~='home'then back()end end)
 _G.GameMenuTest={Page=show,State=function()return menu end}
end
function F.Stop()
 if receiver then receiver:UnsubscribeFromAllEvents();receiver=nil end
 if node then node:Dispose();node=nil end
 menu=nil;_G.GameMenuTest=nil;UI.Shutdown()
end
return F
