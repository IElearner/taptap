local UI=require('urhox-libs/UI')
local Theme=require('reborn.JrpgTheme')
local C=require('reborn.Catalog')
local Labels=require('ui.Labels')
local Stock=require('scheme1.StockTargets')
local Army=require('scheme1.ArmyOrders')
local ReviewHud=require('scheme1.LogisticsReviewHud')
local H={}
local function label(text,size)return UI.Label{text=text,fontSize=size or 13,fontColor=Theme.light}end
local civilianTypes={'utSerf','utBuilder','utWoodcutter','utForester','utCarpenter','utStonemason','utStonecutter','utFarmer','utBaker','utFisher','utSaltWorker','utAnimalBreeder','utButcher','utBrewer','utMiner','utMetallurgist','utSmith','utMoneyChanger','utRecruit'}
function H.Populate(h)
 if h.game then return require('game.Interface').Populate(h)end
 local w=h.state.world;local selectedBuilding=h.state.native and h.state.native.authority.buildings[h.state.selectedId]
 local available=Stock.Available(selectedBuilding)
 if h.page=='stock' and not available then h.page='inspect'end
 local key=(h.page or'inspect')..':'..tostring(h.page~='stock' and h.page~='army'and w.nextId or'')..':'..tostring(h.state.selectedId)..':'..tostring(available)
 local army
 if h.page=='army'then
  army=Army.Roster(h.state.native.authority)
  key=key..':'..table.concat(army,',')..':'..table.concat(h.state.selectedTroops or{},',')..':'..tostring(h.state.placement and h.state.placement.kind)
 end
 if h.page=='recruit'then for _,b in pairs(w.buildings)do if b.type=='htSchool'then
  key=key..':'..b.id..':'..#(b.queue or{})..':'..tostring(b.schoolJob and b.schoolJob.id)
 end end end
 if key==h.listKey then return end;h.listKey=key;h.list:ClearChildren();h.stockRows=nil
 h.general:SetVisible(h.page~='stock' and h.page~='army');h.stockEntry:SetVisible(available==true and h.page=='inspect')
 if h.page=='stock'then Stock.Build(h,selectedBuilding,label);return end
 local function add(widget)h.list:AddChild(widget)end
 local button=h.button
 h.armyButtons=nil
 if army then
  local controls={units={}};h.armyButtons=controls
  if #army==0 then add(label('尚无正规军',13));return end
  local ids=h.state.selectedTroops or{}
  local selected={};for _,id in ipairs(ids)do selected[id]=true end
  controls.all=button('全选 · '..#army..' 人',function()h.action('selectArmy',army)end);add(controls.all)
  controls.move=button('选择行军目的地',function()h.action('placeArmy')end);controls.move:SetDisabled(#ids==0);add(controls.move)
  controls.stop=button('停止行军',function()h.action('stopArmy')end);controls.stop:SetDisabled(#ids==0);add(controls.stop)
  if h.state.placement and h.state.placement.kind=='moveTroops'then add(button('取消选点',function()h.action('cancelPlacement')end))end
  for _,id in ipairs(army)do
   local u=w.units[id]
   local item=button((selected[id]and'已选 · 'or'')..(Labels.units[u.type]or u.type)..' # '..id,function()h.action('selectArmy',{id})end)
   controls.units[id]=item;add(item)
  end
  return
 end
 if w.normalVersion then
  if h.page=='build'then add(button('取消选址',function()h.action('cancelPlacement')end))
  elseif h.page~='recruit'then
   add(button('开工／停工',function()h.action('toggleBuilding')end))
   if w.nativeFlow then
    local b=w.buildings[h.state.selectedId]
    if b and (b.team or'player')=='player' then
     local house=C.definitions.houses[b.type]
     if house.needsPlayerOrder then for i,r in ipairs(house.recipes or{})do
      local ware=C.Keys(r.outputs or{})[1];if ware then
       add(button('下单 · '..(Labels.wares[ware] or ware),function()h.action('orderRecipe',{buildingId=b.id,recipeIndex=i})end))
      end
     end end
     if b.type=='htMoneyHouse' then add(button('买卖物资',function()h.page='trade';h.listKey=nil;H.Populate(h)end))end
    end
   else
    add(button('切换配方',function()h.action('nextRecipe')end))
    add(button('钱庄兑换',function()h.action('exchange')end))
   end
  end
 end
 if h.page=='trade' and w.nativeFlow then
  local exchange=require('sim.Exchange');local id=h.state.selectedId
  for _,ware in ipairs(C.Keys(exchange.Rates))do
   local name=Labels.wares[ware]or ware
   add(button('出售 '..name..' · '..exchange.Rates[ware]..' 铜',function()h.action('sell',{buildingId=id,ware=ware})end))
   if exchange.BuyRates[ware]then
    add(button('购入 '..name..' · '..exchange.BuyRates[ware]..' 铜',function()h.action('buy',{buildingId=id,ware=ware})end))
   end
  end
 elseif h.page=='build' then
  add(label('选择后点击地图选址',12))
  add(button('修建道路 · 无需材料',function()h.action('placeRoad','stone')end))
  add(button('移除道路规划',function()h.action('placeRoad','erase')end))
  add(button('规划麦田',function()h.action('placeField','corn')end))
  add(button('规划葡萄田',function()h.action('placeField','wine')end))
  for _,kind in ipairs(C.Keys(C.buildings))do
   local d=C.buildings[kind];local id=kind
   local text=string.format('%s · 木%d 石%d',d.name,d.cost.wtTimber or 0,d.cost.wtStone or 0)
   add(button(text,function()h.action('placeBuilding',id)end))
  end
 elseif h.page=='recruit' then
  add(label('由工曹署收取报名费并训练',12))
  for _,kind in ipairs(civilianTypes)do local id=kind
   add(button((Labels.units[id]or id)..' · 10 铜',function()h.action('recruit',id)end))
  end
  for _,b in pairs(w.buildings)do if b.type=='htSchool'then
   if b.schoolJob then add(label((Labels.units[b.schoolJob.kind]or'学员')..' · 正在训练',11))end
   for _,ticket in ipairs(b.queue or {})do local schoolId,ticketId=b.id,ticket.id
    add(button((Labels.units[ticket.kind]or'学员')..' · 取消报名',function()h.action('cancelRecruit',{schoolId=schoolId,ticketId=ticketId})end))
   end
  end end
 else
  local groups=w.workflowTown and w.workflowTown.groups or{{name='村庄建筑',buildingIds=C.Keys(w.buildings)}}
  for _,group in ipairs(groups)do
   add(label(group.name,13));local seen={}
   for _,id in ipairs(group.buildingIds)do local b=w.buildings[id]
    if b and(not w.workflowTown or not seen[b.type])then
     local buildingId=id;seen[b.type]=true
     add(button(C.buildings[b.type].name,function()h.action('building',buildingId)end))
    end
   end
  end
  if w.castReview then
   add(label('驻军与营造',13))
   for _,role in ipairs(C.Keys(w.castReview.soldiers))do local uid=w.castReview.soldiers[role]
    add(button(C.troops[role].name,function()h.action('unit',uid)end))
   end
   add(button('营造匠',function()h.action('unit',w.castReview.builder)end))
  elseif w.normalVersion then
   add(label('军营征募',13))
   for _,role in ipairs(C.Keys(C.troops))do local id=role
    add(button(C.troops[role].name,function()h.action('trainTroop',id)end))
   end
  end
 end
end
function H.Create(state,action)
 if state.options.releaseGame or state.native and state.native.authority.campaign then return require('game.Interface').Create(state,action)end
 UI.Init({theme=Theme.Create(),scale=UI.Scale.DEFAULT,fonts={{family='sans',weights={normal='Fonts/Reborn/FusionPixel-12px-Prop-zh_hans.ttf'}}}})
 local h={state=state,action=action,drawer=false,labels={},page='inspect'}
 local function button(text,fn,width,id)
  return UI.Button{id=id,text=text,width=width or'100%',height=36,fontSize=12,backgroundColor=Theme.surface,textColor=Theme.light,borderColor=Theme.gold,onClick=fn}
 end
 h.button=button
 h.labels.title=label('商人与骑士 · 像素3D',16)
 h.defaultHint=state.options.productionScenario and'单指平移 · 双指缩放'or'单指平移 · 双指旋转／缩放／俯仰'
 h.labels.hint=label(h.defaultHint,11)
 h.labels.stock=label('',13);h.labels.phase=label('',13);h.labels.goods=label('',12);h.labels.metrics=label('',11)
 h.labels.name=label('全城导览',16)
 h.list=UI.Panel{width='100%',gap=5}
 h.labels.message=label('',11)
 local normal=state.world.normalVersion~=nil
 local width=state.native and'23%'or'32%'
 local function tab(title,page)
  return button(title,function()
   if state.placement and(page=='army' or h.page=='army'and page~='army'and state.placement.kind=='moveTroops')then h.action('cancelPlacement')end
   h.page=page;H.Refresh(h)
  end,width)
 end
 local tabItems={tab('查看','inspect'),tab('建造','build'),tab('招工','recruit')}
 if state.native then tabItems[#tabItems+1]=tab('军队','army');h.armyTab=tabItems[#tabItems]end
 local tabs=UI.Panel{height=normal and 36 or 0,visible=normal,flexDirection='row',gap=4,children=tabItems}
 h.stockEntry=button('备货目标',function()h.page='stock';H.Refresh(h)end)
 local header={h.labels.name,h.labels.phase,h.labels.goods,h.labels.message,tabs,h.stockEntry}
 local contents={}
 if not normal then
  contents[#contents+1]=UI.Panel{height=36,flexDirection='row',gap=6,children={
    button('上一栋',function()action('next',-1)end,'48%'),button('下一栋',function()action('next',1)end,'48%')}}
 end
 contents[#contents+1]=UI.Panel{height=36,flexDirection='row',gap=6,children={
    button('暂停／运行',function()action('pause')end,'48%'),button('工作剖顶',function()action('roof')end,'48%')}}
 if state.options.constructionReplay then
  h.constructionSpeed=button('回放速度 · 1×',function()action('constructionSpeed');H.Refresh(h)end)
  contents[#contents+1]=h.constructionSpeed
 end
 contents[#contents+1]=button('工位近景剖面',function()action('section')end)
 if normal then
  contents[#contents+1]=button('跟随岗位工人',function()
   local b=state.world.buildings[state.selectedId]
   local id=b and (b.presentationWorkerId or b.workerId)
   if id and state.world.units[id]then action('unit',id)end
  end)
 end
 if not normal then
  contents[#contents+1]=UI.Panel{height=36,flexDirection='row',gap=6,children={
    button('全景',function()action('overview')end,'48%'),button('自动巡览',function()action('tour')end,'48%')}}
 else contents[#contents+1]=button('全景',function()action('overview')end)end
 if state.replay then
  contents[#contents+1]=label('实测存档 · 本次试玩不保存',12)
 else
  contents[#contents+1]=UI.Panel{height=36,flexDirection='row',gap=6,children={
    button('保存',function()action('save')end,'48%'),button('读取',function()action('load')end,'48%')}}
 end
 contents[#contents+1]=h.labels.metrics
 h.general=UI.Panel{width='100%',gap=8,children=contents}
 if state.options.productionScenario then header[#header+1]=button('返回物流实况',function()action('reviewManagement')end)end
 header[#header+1]=UI.ScrollView{width='100%',flexGrow=1,flexBasis=0,minHeight=64,scrollX=false,
  children={UI.Panel{width='100%',gap=8,children={h.general,h.list}}}}
 h.panel=UI.Panel{position='absolute',top=58,right=12,bottom=12,width=264,padding=12,gap=8,
  backgroundColor={39,34,26,246},borderColor=Theme.gold,borderWidth=2,children=header}
 h.root=UI.Panel{width='100%',height='100%',pointerEvents='box-none',children={
  UI.Panel{position='absolute',left=12,top=10,right=12,height=42,paddingLeft=12,paddingRight=8,flexDirection='row',alignItems='center',gap=12,
   backgroundColor={39,34,26,240},borderColor=Theme.gold,borderWidth=2,children={
    h.labels.title,h.labels.stock,
    UI.Panel{flexGrow=1},button('建筑',function()h.drawer=not h.drawer;H.Resize(h)end,60),button('返回',function()action('exit')end,60)}},
  h.panel,
  UI.Panel{position='absolute',left=12,bottom=12,flexDirection='row',gap=8,pointerEvents='box-none',children={
   button('＋',function()action('zoom',.8)end,40),button('－',function()action('zoom',1.25)end,40),
   button('复位',function()action('resetCamera')end,58),
   button('性能',function()action('performance')end,50,'performanceToggle'),
   h.labels.hint}}}}
 require('scheme1.HudRenderCache').Attach(h.root,table.unpack(h.root.children))
 if state.options.productionScenario then
  h.ordinaryRoot=h.root;h.live=ReviewHud.Create(state,action)
  h.root=UI.Panel{width='100%',height='100%',pointerEvents='box-none',children={h.ordinaryRoot,h.live.root}}
 end
 UI.SetRoot(h.root);H.Resize(h);H.Refresh(h)
 return h
end
function H.Resize(h)
 if h.game then return require('game.Interface').Resize(h)end
 if h.live then
  h.ordinaryRoot:SetVisible(h.management==true);h.live.root:SetVisible(not h.management)
  if not h.management then ReviewHud.Resize(h.live);h.side=h.live.side;return end
 end
 local width=graphics:GetWidth()/math.max(.5,graphics:GetDPR())
 h.labels.title:SetVisible(width>=640);h.labels.hint:SetVisible(width>=640)
 local visible=width>=800 or h.drawer
 h.panel:SetVisible(visible);h.side=visible and 280 or 0
end
function H.Refresh(h)
 if h.game then return require('game.Interface').Refresh(h)end
 if h.live and not h.management then ReviewHud.Refresh(h.live);return end
 local roadHint=not not require('scheme1.NormalPlay').RoadMode(h.state)
 if h.roadHint~=roadHint then
  h.labels.hint:SetText(roadHint and'拖画道路 · 双指平移／缩放'or h.defaultHint);h.roadHint=roadHint
 end
 local w=h.state.world;local totals={}
 H.Populate(h);Stock.Refresh(h)
 if h.constructionSpeed then h.constructionSpeed:SetText('回放速度 · '..(h.state.replaySpeed or 1)..'×')end
 for _,b in pairs(w.buildings)do if (b.team or'player')=='player'then for k,n in pairs(b.inventory)do totals[k]=(totals[k]or 0)+n end end end
 local meals=0;for _,ware in ipairs(C.definitions.chinese.foodWares)do meals=meals+(totals[ware]or 0)end
 h.labels.stock:SetText(string.format('木 %d  石 %d  食 %d  铜 %d',totals.wtTimber or 0,totals.wtStone or 0,meals,totals.wtCopper or 0))
 h.labels.message:SetText(h.state.message or'')
 local b=w.buildings[h.state.selectedId]
 local u=w.units[h.state.followUnit]
 if h.page=='army'then
  h.labels.name:SetText('军队');h.labels.phase:SetText('已选择 '..#(h.state.selectedTroops or{})..' 名正规军');h.labels.goods:SetText('')
 elseif u and not b then
  h.labels.name:SetText((C.troops[u.type] or {}).name or '营造匠')
  h.labels.phase:SetText(({walk='巡逻',train='训练',attack='攻击',work='施工',idle='待命'})[u.action] or u.action)
  if u.squadId then
   local meal=u.lastRation
   h.labels.goods:SetText(string.format('体力 %d · %s',math.floor(u.condition or 0),u.rationClaim and'口粮配送中'or meal and('最近口粮：'..(Labels.wares[meal.ware]or meal.ware)) or'野外补给'))
  else h.labels.goods:SetText('')end
 elseif b then
  h.labels.name:SetText(C.buildings[b.type].name..(h.page=='stock'and' · 备货目标'or''))
  local phase=b.phase or'待命'
  local view=h.state.buildings and h.state.buildings[b.id]
  local site=view and view.construction and view.construction.audit
  if site and site.stage=='prepare'then
   phase=string.format('整地 %d/%d',site.preparedCells,#view.construction.cells)
  elseif site and site.stage=='build'then
   phase=site.assemblyName and string.format('%d/%d · %d%%\n%s',site.assemblyStage,site.assemblyCount,math.floor(site.progress*100),site.assemblyName)or'等待施工'
  end
  h.labels.phase:SetText((w.paused and'暂停 · 'or'')..phase)
  local goods={};for _,ware in ipairs(C.Keys(b.inventory))do if b.inventory[ware]>0 then goods[#goods+1]=(Labels.wares[ware]or C.wares[ware]or ware)..' '..b.inventory[ware]end end
  h.labels.goods:SetText(#goods>0 and table.concat(goods,'  ')or'库存为空')
 else h.labels.name:SetText('全城导览');h.labels.phase:SetText(w.paused and'暂停'or'正常速度');h.labels.goods:SetText('选择建筑查看真实库存')end
 h.labels.metrics:SetText(string.format('交付 %d · 用餐 %d · %d 人',w.metrics.delivered,w.metrics.meals,h.state.unitCount or 0))
end
function H.Stop()UI.Shutdown()end
return H
