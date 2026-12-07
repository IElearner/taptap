-- Right-hand JRPG command windows; real actions still use Application's dispatcher.
local UI=require('urhox-libs/UI')
local C=require('reborn.Catalog')
local Military=require('reborn.Military')
local Resources=require('reborn.Resources')
local Geometry=require('reborn.HudLayout')
local Theme=require('reborn.JrpgTheme')
local H={panelOpen=false,tab='inspect',page=1,squadId=1,buildingKind='htStore',notice=''}
local root,detail,noticeLabel,titleLabel,pauseButton,speedButton
local resourceLabels={};local dispatch
local tabs={{id='inspect',name='查看'},{id='build',name='建造'},{id='chains',name='物流'},{id='army',name='军队'},{id='regions',name='区域'},{id='menu',name='菜单'}}
local titles={inspect='村镇手册',build='营造计划',chains='物资账簿',army='军团指令',regions='区域导览',menu='冒险手册'}
local function readable(size)
 local g=GetGraphics();return math.max(size or 9,9/(UI.GetScale()/g:GetDPR()))
end
local function label(text,size,color)
 return UI.Label{text=text,fontSize=readable(size),fontColor=color or Theme.light,flexShrink=1,whiteSpace='normal',lineHeight=1.5}
end
local function row(children)
 return UI.Panel{flexDirection='row',gap=6,alignItems='center',children=children}
end
local function button(text,fn,props)
 props=props or{};props.text=text;props.onClick=fn;props.height=props.height or 42
 props.fontSize=readable(props.fontSize or 10.5);props.paddingHorizontal=6;props.minWidth=0
 props.backgroundColor=Theme.surface;props.hoverBackgroundColor=Theme.raised;props.pressedBackgroundColor=Theme.ink;props.textColor=Theme.light
 return UI.Button(props)
end
local function pair(a,b)
 a:SetStyle({flexGrow=1,flexBasis=0});b:SetStyle({flexGrow=1,flexBasis=0})
 return row{a,b}
end
function H.GetLayout(width,height,dpr)
 local g=GetGraphics();dpr=dpr or g:GetDPR();width=width or g:GetWidth()/dpr;height=height or g:GetHeight()/dpr
 local safe=UI.GetSafeAreaInsets and UI.GetSafeAreaInsets()or{}
 local insets={left=safe.left or 0,right=safe.right or 0,top=safe.top or 0,bottom=safe.bottom or 0}
 local sdk=_G.sdk
 if sdk and sdk.GetNativeExitMenuRect then local rect=sdk:GetNativeExitMenuRect();if rect then insets.top=math.max(insets.top,rect.bottom*g:GetHeight()/UI.GetScale())end end
 return Geometry.Resolve(width,height,UI.GetScale()/dpr,H.panelOpen,insets)
end
function H.Open(tab)
 if tab then H.tab=tab end;H.panelOpen=true;H.Build()
end
function H.Close()H.panelOpen=false;H.Build()end
function H.Select(tab)
 H.panelOpen=not(H.panelOpen and H.tab==tab);H.tab=tab;H.Build()
end
local function content()
 local children={};local w=H.world;detail=nil
 if w.workflowTown and H.tab=='regions'then
  children[#children+1]=label('全城工作与物流 · 34 类',11,Theme.gold)
  children[#children+1]=label('人物走到交互点后切换完整姿势；原料、在制品与成品都记入同一本账。',9,Theme.muted)
  children[#children+1]=button('全城总览',function()dispatch('focus',0)end)
  for i,g in ipairs(w.workflowTown.groups)do local index=i
   children[#children+1]=button(g.name,function()dispatch('focus',index)end)
   for _,id in ipairs(g.buildingIds)do local bid=id;local b=w.buildings[id]
    children[#children+1]=button('  '..C.buildings[b.type].name..' · '..b.recipeIndex,function()
     dispatch('workflowBuilding',bid)
    end,{height=34})
   end
  end
 elseif w.buildingAnimationReview and(H.tab=='regions'or H.tab=='inspect')then
  local review=w.buildingAnimationReview
  children[#children+1]=label('26 类 · 工作 / 休息交互',11,Theme.gold)
  children[#children+1]=pair(button('工作动作',function()dispatch('animationPhase','work')end),button('休息动作',function()dispatch('animationPhase','rest')end))
  children[#children+1]=button('自动轮播',function()dispatch('animationPhase','auto')end)
  for i,g in ipairs(review.groups)do local index=i
   children[#children+1]=button((review.group==i and'> 'or'')..g.name..' · '..#g.buildingIds..' 类',function()dispatch('focus',index);H.Build()end)
  end
 elseif w.buildingDesignReview and(H.tab=='regions'or H.tab=='inspect')then
  local review=w.buildingDesignReview
  children[#children+1]=label('34 类建筑 · 7 个分区',11,Theme.gold)
  if w.buildingTownReview then
   children[#children+1]=label('原地图 · 建筑均已完成，角色原地站立。拖动地图或缩放查看。',9,Theme.muted)
   children[#children+1]=button('全地图总览 · 34 类',function()dispatch('focus',0);H.Build()end)
   children[#children+1]=button('显示 / 隐藏建筑名称',function()dispatch('designLabels')end)
  else children[#children+1]=label('原有 40 像素人物；当前展示建筑及交互空间，动作尚未逐项制作。',9,Theme.muted)end
  for i,g in ipairs(review.groups)do local index=i
   children[#children+1]=button((review.group==i and'> 'or'')..g.name..' · 5 类',function()dispatch('focus',index);H.Build()end)
  end
  if not w.buildingTownReview then
  children[#children+1]=label('人物位置',10,Theme.gold)
  children[#children+1]=button('门前 · 核对人物比例',function()dispatch('designPlacement','entrance')end)
  children[#children+1]=pair(button('工作位置',function()dispatch('designPlacement','work')end),button('休息位置',function()dispatch('designPlacement','rest')end))
  children[#children+1]=button('显示 / 隐藏交互落点',function()dispatch('designSockets')end)
  children[#children+1]=button(review.neutralGround and'地面：简洁 → 草地纹理'or'地面：草地纹理 → 简洁',function()dispatch('designGround')end)
  end
 elseif w.woodcuttersReview and H.tab=='inspect'then
  detail=label('',9);children={
   label('进门隐藏 → 实际交木 → 挂斧小憩 → 取斧出工',9,Theme.muted),
   pair(button('查看伐木屋',function()dispatch('woodFocus')end),button('跟随樵夫',function()dispatch('woodFollow')end)),
   pair(button('启停运木',function()dispatch('woodTransport')end),button('暂停单步',function()dispatch('woodStep')end)),detail}
  table.insert(children,4,button(H.snoreMuted and'呼噜声：已关 → 开启'or'呼噜声：已开 → 关闭',function()dispatch('woodSound')end))
 elseif w.roadWalkReview and H.tab=='inspect'then
  detail=label('',9);children={
   label('33 个角色清晰度对比：保持同一位置与动画帧切换配色。',9,Theme.muted),
   button('检阅渔人',function()dispatch('reviewType','utFisher')end),
   pair(button('上一角色',function()dispatch('reviewPerson',-1)end),button('下一角色',function()dispatch('reviewPerson',1)end)),
   button('跟随当前角色',function()dispatch('followPerson')end),
   button('跟随营造匠',function()dispatch('followBuilder')end),
   button(H.peopleClarity and'全角色：精修 → 原版'or'全角色：原版 → 精修',function()dispatch('peopleClarity')end),
   pair(button('清晰 1×',function()dispatch('pixelZoom',1)end),button('清晰 2×',function()dispatch('pixelZoom',2)end)),
   detail,label('沿真实道路循环行走。可暂停后单步查看脚步与转向。',9,Theme.muted)}
 elseif H.tab=='army'then
  children[#children+1]=label('选择军团，再点击地图下达移动指令。',9,Theme.muted)
  for _,shape in ipairs(Military.shapes)do children[#children+1]=button(Military.names[shape],function()dispatch('formation',shape)end)end
  children[#children+1]=pair(button('转向',function()dispatch('rotate')end),button('停止',function()dispatch('stop')end))
  children[#children+1]=button('移动至地图',function()dispatch('moveMode')end)
  local troops=w.squads
  if troops[H.squadId]then children[#children+1]=button('招募同兵种',function()dispatch('train',troops[H.squadId].type)end)
  else
   children[#children+1]=label('初始没有军队。在军营备齐装备后招募。',9,Theme.muted)
   for _,kind in ipairs(C.Keys(C.troops))do children[#children+1]=button('招募 '..C.troops[kind].name,function()dispatch('train',kind)end)end
  end
  for id=1,#troops do local squadId=id;local squad=troops[id]
   children[#children+1]=button((id==H.squadId and'> 'or'')..squad.name..'  '..#squad.unitIds..'人',function()H.squadId=squadId;dispatch('selectSquad',squadId);H.Build()end)
  end
 elseif H.tab=='build'then
  children[#children+1]=label('每格需 1 石料，由营造匠施工、脚夫运输。',9,Theme.muted)
  children[#children+1]=pair(button('规划石砖路',function()dispatch('road','stone')end),button('取消 / 拆路',function()dispatch('road','erase')end))
  children[#children+1]=pair(button('规划麦田',function()dispatch('field','corn')end),button('规划葡萄田',function()dispatch('field','wine')end))
  children[#children+1]=pair(button('施工格线',function()dispatch('buildGrid')end),button('结束建造',function()dispatch('cancelPlacement')end))
  local kinds,seen={},{}
  for _,kind in ipairs({'htWoodcutters','htQuarry','htSawmill','htFarm','htFishermans','htForesters','htStore','htInn','htCoalMine','htIronMine','htGoldMine','htSaltWell'})do
   if C.buildings[kind]then kinds[#kinds+1]=kind;seen[kind]=true end
  end
  for _,kind in ipairs(C.Keys(C.buildings))do if not seen[kind]then kinds[#kinds+1]=kind end end
  local pages=math.ceil(#kinds/8);H.page=math.min(pages,H.page)
  children[#children+1]=label('建筑目录  '..H.page..' / '..pages,9,Theme.gold)
  local start=(H.page-1)*8+1
  for i=start,math.min(#kinds,start+7)do local kind=kinds[i];local b=C.buildings[kind]
   children[#children+1]=button(b.name,function()H.buildingKind=kind;dispatch('place',kind)end)
  end
  children[#children+1]=pair(button('上一页',function()H.page=math.max(1,H.page-1);H.Build()end),button('下一页',function()H.page=H.page%pages+1;H.Build()end))
 elseif H.tab=='chains'then
  detail=label('',9);children={detail,button('钱庄：金锭换铜板',function()dispatch('exchange')end)}
 elseif H.tab=='regions'then
  children[#children+1]=label('前往查看，不改变村民和军队的任务。',9,Theme.muted)
  local foundation=w.scenario=='reborn-foundation-v2'
  local names=w.roadWalkReview and w.roadWalkReview.focusLabels or foundation and{'村镇','林石','矿脉','河岸','总览'}or{'村镇','食物','工业','军阵','总览'}
  for i,name in ipairs(names)do local index=i;children[#children+1]=button(name,function()dispatch('focus',index)end)end
 elseif H.tab=='menu'then
  children[#children+1]=label(w.name,12,Theme.gold)
  children[#children+1]=button('保存进度',function()dispatch('save')end)
  children[#children+1]=button('读取进度',function()dispatch('load')end)
  children[#children+1]=button('重载开局',function()dispatch('reset')end)
  children[#children+1]=button('返回主界面',function()dispatch('home')end)
  children[#children+1]=label('重载开局不会覆盖已保存的进度。\n\n拖动地图 · 滚轮或双指缩放\n空格：暂停  F5：保存  F9：读取',9,Theme.muted)
 else
  detail=label('',9);children={detail,button('开工／停工',function()dispatch('toggleBuilding')end),label('点击建筑查看库存，点击树木、矿物或鱼群查看资源。',9,Theme.muted)}
 end
 return UI.ScrollView{flexGrow=1,flexBasis=0,minHeight=0,scrollX=false,showScrollbar=true,
  children={UI.Panel{padding=2,gap=8,children=children}}}
end
local function resources()
 resourceLabels={};local slots={{'timber','wtTimber','木材'},{'stone','wtStone','石料'},{'coins','wtCopper','铜板'},{'bread','wtBread','面包'},{'grain','wtCorn','麦穗'},{'people','people','居民'}}
 local rows={}
 for r=0,1 do local cells={}
  for i=r*3+1,r*3+3 do local s=slots[i];local n=label('0',9);n:SetStyle({minWidth=30,flexGrow=1});resourceLabels[s[2]]=n
   cells[#cells+1]=UI.Panel{flexDirection='row',flexGrow=1,flexBasis=0,minWidth=0,gap=3,alignItems='center',children={Theme.Icon(s[1],20),n}}
  end
  rows[#rows+1]=row(cells)
 end
 return rows
end
function H.Build()
 if not H.world or not dispatch then return end
 local layout=H.GetLayout();H.layout=layout;local base=layout.base;local compact=layout.compact
 titleLabel=label(H.world.name,12,Theme.gold)
 local statusChildren={titleLabel}
 if H.world.roadWalkReview then resourceLabels={};statusChildren[#statusChildren+1]=label('33 个角色 · 5 条循环路线',9);statusChildren[#statusChildren+1]=label('正常速度 · 可缩放检阅',9,Theme.muted)
 else for _,r in ipairs(resources())do statusChildren[#statusChildren+1]=r end end
 local status=Theme.Window(base.status,statusChildren)
 local commands={label('指令',9,Theme.gold)}
 local nav={}
 local activeTabs=H.world.buildingDesignReview and{{id='regions',name='建筑'},{id='menu',name='菜单'}}or H.world.roadWalkReview and{{id='inspect',name='角色'},{id='regions',name='路线'},{id='menu',name='菜单'}}or tabs
 for _,t in ipairs(activeTabs)do local tab=t.id;local selected=H.panelOpen and H.tab==tab
  nav[#nav+1]=UI.Button{id='command-'..tab,width='100%',height=compact and 46 or 63,minWidth=0,paddingHorizontal=2,paddingVertical=2,gap=1,
   backgroundColor=selected and Theme.raised or Theme.ink,borderColor=selected and Theme.gold or Theme.edge,
   hoverBackgroundColor=Theme.raised,pressedBackgroundColor=Theme.ink,alignItems='center',justifyContent='center',
   children={Theme.Icon(tab,compact and 20 or 32),UI.Label{text=t.name,fontSize=readable(10.5),lineHeight=1,textAlign='center',whiteSpace='nowrap',fontColor=selected and Theme.gold or Theme.light},UI.Label{text=selected and'>'or'',position='absolute',left=1,top=compact and 12 or 22,fontSize=9,fontColor=Theme.gold}},onClick=function()H.Select(tab)end}
 end
 commands[#commands+1]=UI.ScrollView{flexGrow=1,flexBasis=0,minHeight=0,showScrollbar=false,children={UI.Panel{gap=5,children=nav}}}
 pauseButton=button('',function()dispatch('pause')end,{width='100%',height=36});commands[#commands+1]=pauseButton
 if H.world.roadWalkReview then commands[#commands+1]=button('单步',function()dispatch('reviewStep')end,{width='100%',height=32})end
 speedButton=button('',function()dispatch('speed')end,{width='100%',height=32});commands[#commands+1]=speedButton
 commands[#commands+1]=button(H.panelOpen and'收起' or'展开',function()H.panelOpen=not H.panelOpen;H.Build()end,{width='100%',height=32})
 local rail=Theme.Window(base.rail,commands,4)
 local children={status,rail}
 if H.panelOpen then
  local close=button('×',H.Close,{width=34,height=30})
  local heading=row{Theme.Icon(H.tab,24),UI.Panel{flexGrow=1,flexBasis=0,minWidth=0,children={label(titles[H.tab]or'村镇手册',12,Theme.gold)}},close}
  children[#children+1]=Theme.Window(base.panel,{heading,content()})
 else detail=nil end
 noticeLabel=label(H.notice,9,Theme.light);noticeLabel:SetStyle({maxLines=2,lineHeight=1.25})
 children[#children+1]=Theme.Window(base.notice,{noticeLabel})
 root=UI.Panel{width='100%',height='100%',pointerEvents='box-none',children=children}
 UI.SetRoot(root,true);H.Refresh()
end
function H.Init(world,action)
 H.world=world;dispatch=action;H.selectedBuildingId=nil;H.selectedResourceId=nil;H.squadId=1;H.tab='inspect';H.page=1;H.panelOpen=false
 H.peopleClarity=true;H.reviewPersonIndex=1
 H.notice='村庄已就绪。点击右侧「运行」启程。'
 UI.Init({theme=Theme.Create(),scale=UI.Scale.DEFAULT})
 H.Build()
end
function H.Message(text)
 H.notice=tostring(text);if noticeLabel then noticeLabel:SetText(H.notice)end
end
function H.Refresh()
 if not H.world or not root then return end
 local layout=H.GetLayout();if H.layout.signature~=layout.signature then H.Build();return end
 local w=H.world;local stock={};local buildings,builders,people=0,0,0
 for _,b in pairs(w.buildings)do if b.state~='destroyed'then
  buildings=buildings+1;for ware,n in pairs(b.inventory)do stock[ware]=(stock[ware]or 0)+n end
 end end
 for _,u in pairs(w.units)do if u.alive then people=people+1;if u.role=='builder'then builders=builders+1 end end end
 for ware,n in pairs(resourceLabels)do n:SetText(tostring(ware=='people'and people or stock[ware]or 0))end
 pauseButton:SetText(w.paused and'运行' or'暂停');speedButton:SetText(w.roadWalkReview and'正常 1×'or w.speed..'×')
 if not detail then return end
 if w.roadWalkReview and H.tab=='inspect'then
  local chosen=w.roadWalkReview.members[H.reviewPersonIndex or 1]
  local lines={'当前角色：'..chosen.name,'33 个角色 · 正常游戏速度',''}
  for _,m in ipairs(w.roadWalkReview.members)do lines[#lines+1]=m.name..' · '..w.roadWalkReview.routes[m.routeId].name..' · '..m.laps..' 圈'end
  detail:SetText(table.concat(lines,'\n'))
 elseif H.tab=='chains'then
  local lines={'运输已送达   '..w.metrics.delivered..' 件','旅店已供餐   '..w.metrics.meals..' 次','','产出记录'}
  for _,ware in ipairs(C.Keys(w.metrics.produced))do lines[#lines+1]=(C.wares[ware]or ware)..'   '..w.metrics.produced[ware]end
  if not next(w.metrics.produced)then lines[#lines+1]='尚未生产，运行后开始记录。'end
  detail:SetText(table.concat(lines,'\n'))
 elseif H.tab=='inspect'then
  local resource=H.selectedResourceId and w.resources[H.selectedResourceId]
  if resource then
   local lines={Resources.names[Resources.Kind(resource)]or resource.kind,'位置   '..resource.x..', '..resource.y,'储量   '..resource.quantity,resource.quantity>0 and'可采集'or'已耗尽'}
   if resource.kind=='fish'then lines[#lines+1]='渔屋连接道路后，渔人会前往可达的岸边钓鱼。'end
   detail:SetText(table.concat(lines,'\n'));return
  end
  local b=H.selectedBuildingId and w.buildings[H.selectedBuildingId]
  if b then
   local lines={C.buildings[b.type].name,b.enabled==false and'已停工'or(b.phase or'等待任务'),'已完成   '..b.cycles..' 批','','建筑库存'}
   for _,ware in ipairs(C.Keys(b.inventory))do lines[#lines+1]=(C.wares[ware]or ware)..'   '..b.inventory[ware]end
   if b.geometryVersion==43 then
    for _,entry in ipairs({{'work:','台上原料'},{'output:','待入架成品'}})do
     local a=w.book.accounts[entry[1]..b.id]
     if a and next(a.stock)then
      lines[#lines+1]='';lines[#lines+1]=entry[2]
      for _,ware in ipairs(C.Keys(a.stock))do lines[#lines+1]=(C.wares[ware]or ware)..'   '..a.stock[ware]end
     end
    end
   end
   local source=b.sourceId and w.resources[b.sourceId]
   if b.type=='htWoodcutters'and b.workerId then local u=w.units[b.workerId];local v=u.visualAnimation
    lines[#lines+1]='朝向   '..(({N='上',S='下',E='右',W='左'})[u.direction]or u.direction)
    if v and v.owner=='woodcutter-chop-v18'then lines[#lines+1]='伐木动作   '..({'预备','蓄力','劈砍','收斧'})[v.frameIndex0+1]end
   end
   if source then lines[#lines+1]='';lines[#lines+1]='资源储量   '..source.quantity end
   detail:SetText(table.concat(lines,'\n'))
  else
   detail:SetText(buildings..' 栋建筑\n'..#w.carriers..' 名搬运工\n'..builders..' 名营造匠\n'..#w.squads..' 支军团\n\n选择右侧指令，开始建设村庄。')
  end
 end
end
function H.Blocks(x,y)return Geometry.Blocks(H.GetLayout(),x,y)end
function H.Shutdown()
 UI.Shutdown();root=nil;detail=nil;noticeLabel=nil;H.layout=nil;resourceLabels={};dispatch=nil
end
return H
