local UI=require('urhox-libs/UI')
local S=require('game.Style')
local Modes=require('data.GameModes')
local Profile=require('game.Profile')
local Saves=require('game.Persistence')
local Campaign=require('sim.Campaign')
local D=require('data.Definitions')
local Labels=require('ui.Labels')
local Commands=require('sim.Commands')
local Recruitment=require('game.Recruitment')
local ResourceInfo=require('game.ResourceInfo')
local H={}
local pages={inspect='村庄',person='人物',resource='矿藏',build='建造',recruit='招工',army='军队',stock='物资',goals='目标',targets='备货'}
local roles={'utSerf','utBuilder','utWoodcutter','utCarpenter','utStonemason','utStonecutter','utForester','utFarmer','utBaker','utFisher','utSaltWorker','utBrewer','utAnimalBreeder','utButcher','utMiner','utMetallurgist','utSmith','utMoneyChanger','utRecruit'}
local keys=require('reborn.Catalog').Keys
local function player(v)return(v.team or'player')=='player'end
local function name(kind)return({htSiegeWorkshop='攻城工坊'})[kind]or Labels.houses[kind]or(D.houses[kind]or{}).name or kind end
local function wareName(ware)return Labels.wares[ware]or ware end
local function world(h)return h.state.native.authority end
local function text(h,widget,value)
 if widget._gameText~=value then widget:SetText(value);widget._gameText=value end
end
local function source(h,command)h.action('sourceCommand',command);h.listKey=nil;H.Refresh(h)end
local function button(h,title,fn,id,extra)
 local p={id=id,width='100%',height=h.mobile and 44 or 36,fontSize=13}
 for k,v in pairs(extra or{})do p[k]=v end
 return S.Button(title,fn,p)
end
local function titleRow(label,value)
 return S.Row({S.Label(label,13,S.muted),UI.Panel{flexGrow=1},S.Label(tostring(value),14,S.text)},{width='100%'})
end
local function grid(children,columns)
 local rows={};local row={}
 for _,child in ipairs(children)do
  child:SetStyle({width='auto',flexGrow=1,flexBasis=0,minWidth=0})
  row[#row+1]=child
  if #row==columns then rows[#rows+1]=S.Row(row,{gap=5,width='100%'});row={}end
 end
 if #row>0 then
  while #row<columns do row[#row+1]=UI.Panel{flexGrow=1,flexBasis=0,minWidth=0,pointerEvents='none'}end
  rows[#rows+1]=S.Row(row,{gap=5,width='100%'})
 end
 return UI.Panel{width='100%',gap=5,children=rows}
end
local function formation(h,columns,rotation)
 local w=world(h);local groups={};local order={'N','NE','E','SE','S','SW','W','NW'}
 for _,id in ipairs(h.state.selectedTroops or{})do local u=w.units[id]
  if u and u.alive and u.squadId then groups[u.squadId]=true end
 end
 for _,id in ipairs(keys(groups))do local g=w.squads[id];local members=require('sim.Formation').Members(w,g,true);local ids={}
  for _,u in ipairs(members)do ids[#ids+1]=u.id end
  local facing=g.facing or'S';local index=5;for i,v in ipairs(order)do if v==facing then index=i end end
  source(h,{kind='formation',unitIds=ids,width=math.max(1,math.min(#ids,(g.width or 1)+(columns or 0))),facing=order[(index-1+(rotation or 0))%8+1]})
 end
end
local function amounts(t)
 local a={};for _,k in ipairs(keys(t or{}))do if t[k]>0 then a[#a+1]=wareName(k)..' '..t[k]end end
 return #a>0 and table.concat(a,'  ')or'无'
end
local function inventoryKeys(b)
 local wares={};local def=D.houses[b.type]
 for ware,n in pairs(b.inventory or{})do if n>0 then wares[ware]=true end end
 if b.type~='htStore'and b.type~='htMoneyHouse'then
  for _,recipe in ipairs(def.recipes or{})do
   for ware in pairs(recipe.inputs or{})do wares[ware]=true end
   for ware in pairs(recipe.outputs or{})do wares[ware]=true end
  end
 end
 return keys(wares)
end
local function tab(h,page)
 if page~='resource'then h.selectedResourceId=nil end
 h.page=page;h.drawer=true;h.listKey=nil;H.Populate(h);H.Resize(h)
 local art=require('game.Art');local slots=art.slots or art.buttons
 for id,v in pairs(h.tabs)do v:SetStyle({backgroundImage=id==page and slots.selected or slots.normal})end
 h.captureUntil=(h.state.inputClock or 0)+.15
end
function H.OpenPage(h,page)if page=='recruit'then h.recruitSchoolId=nil end;tab(h,page)end
function H.SelectPerson(h,id)
 local u=world(h).units[id];if not u or not u.alive then return false end
 local words=require('game.PersonLines');h.state.selectedUnitId=id;h.personLine=words.Choose(u,h.personLine,words.Appearance(u,world(h)))
 tab(h,'person');return true
end
function H.SelectResource(h,id)
 if not ResourceInfo.Resolve(world(h),id)then return false end
 h.selectedResourceId=id;h.state.selectedId=nil;h.state.selectedUnitId=nil
 tab(h,'resource');return true
end
function H.ClearResource(h)
 if h.page~='resource'then return end
 h.selectedResourceId=nil;h.page='inspect';h.drawer=false;h.listKey=nil;H.Resize(h)
end
function H.CloseDialog(h)
 if h.overlay then h.overlay:Destroy();h.overlay=nil end
 h.dialogPanel=nil;h.dialogBody=nil
 if h.modal then h.state.world.paused=h.menuWasPaused or false end
 h.modal=nil;h.captureUntil=(h.state.inputClock or 0)+.15
end
local function dialog(h,title,rows,id)
 local was=h.state.world.paused
 if h.modal then was=h.menuWasPaused end
 H.CloseDialog(h);h.menuWasPaused=was;h.modal=id or title;h.state.world.paused=true
 local width,height=S.Size()
 local close=button(h,'返回',function()H.CloseDialog(h)end,'dialog-close',{width=68,height=34,visible=id~='result'and id~='load-error'})
 h.dialogBody=UI.Panel{width='100%',gap=8,flexShrink=0,children=rows}
 local wide=id=='help'or id=='result'
 local panel=S.Frame({S.Row({S.Label(title,18,S.gold),UI.Panel{flexGrow=1},close},{height=34,width='100%'}),S.Rule(),
  UI.ScrollView{width='100%',flexGrow=1,flexBasis=0,minHeight=0,scrollX=false,showScrollbar=true,children={h.dialogBody}}},
  {id='game-dialog',width=math.min(wide and 540 or 430,width-30),height=math.min(450,height-32),padding=14,gap=6})
 h.dialogPanel=panel
 h.overlay=UI.Panel{position='absolute',left=0,right=0,top=0,bottom=0,backgroundColor={10,15,12,175},pointerEvents='auto',children={
  UI.SafeAreaView{width='100%',height='100%',nativeMenuInset=true,alignItems='center',justifyContent='center',children={panel}}}}
 h.root:AddChild(h.overlay)
end
function H.RequestRecruit(h,role,preferred,count)
 preferred=preferred or h.recruitSchoolId
 local quote,why=Recruitment.Quote(world(h),role,preferred,1)
 if not quote then dialog(h,'无法招工',{S.Paragraph(why,14,S.red)},'recruit-error');return end
 count=math.max(1,math.min(quote.maximum,count or 1))
 local cost=count*Recruitment.Fee()
 dialog(h,'确认招工',{
  S.Paragraph('招募 '..count..' 名'..(Labels.units[role]or role),17,S.text),
  titleRow('费用',cost..' 铜板'),
  S.Label('开始培训时扣除费用。',12,S.muted),
  S.Row({button(h,'－',function()H.RequestRecruit(h,role,quote.buildingId,count-1)end,'recruit-less',{width=56,disabled=count<=1}),
   S.Label(tostring(count)..' 人',16,S.text),
   button(h,'＋',function()H.RequestRecruit(h,role,quote.buildingId,count+1)end,'recruit-more',{width=56,disabled=count>=quote.maximum})},{width='100%',justifyContent='space-between',alignItems='center'}),
  S.Row({button(h,'取消',function()H.CloseDialog(h)end,'cancel-recruit',{width='48%'}),
   button(h,'确认',function()
    local fresh,reason=Recruitment.Quote(world(h),role,quote.buildingId,count)
    if not fresh then dialog(h,'无法招工',{S.Paragraph(reason,14,S.red)},'recruit-error');return end
    H.CloseDialog(h);h.action('recruit',fresh);h.listKey=nil;H.Refresh(h)
   end,'confirm-recruit',{width='48%',selected=true})},{width='100%',justifyContent='space-between'})
 },'confirm-recruit')
end
local function camera(h)
 local s=h.state;return{focusX=s.focusX,focusY=s.focusY,focusZ=s.focusZ,span=s.span,yaw=s.yaw,pitch=s.pitch}
end
local function save(h,slot)
 local ok,message=Saves.Write(h.state.native,slot,camera(h));h.state.message=message;h.state.messageUntil=h.state.world.tick+60
 if not ok then dialog(h,'无法保存',{S.Label(message,14,S.red)},'save-error')end
 return ok
end
local function saveMenu(h,loading)
 local rows={};local list=Saves.List()
 for _,v in ipairs(loading and{'auto','quick','1','2','3'}or{'1','2','3'})do
  local slot=v;local info=list[v];local mode=info and Modes.Mode(info.mode)
  local label=({auto='自动存档',quick='快速存档'})[slot]or'存档 '..slot
  local choose=button(h,loading and'载入'or'保存',function()
   if loading then
    dialog(h,'载入进度',{S.Paragraph('未保存的进度将丢失。',14),S.Row({button(h,'取消',function()saveMenu(h,true)end,'cancel-load',{width='48%'}),button(h,'载入',function()h.action('loadSlot',slot)end,'confirm-load',{width='48%',selected=true})},{width='100%',justifyContent='space-between'})},'confirm-load')
   elseif info then
    dialog(h,'覆盖存档',{S.Paragraph('覆盖 '..label..'？',14),S.Row({button(h,'取消',function()saveMenu(h,false)end,'cancel-save',{width='48%'}),button(h,'覆盖',function()if save(h,slot)then H.CloseDialog(h)end end,'confirm-save',{width='48%',selected=true})},{width='100%',justifyContent='space-between'})},'confirm-save')
   elseif save(h,slot)then H.CloseDialog(h)end
  end,'slot-'..slot,{disabled=loading and not info,width=66})
  rows[#rows+1]=S.Row({UI.Panel{flexGrow=1,flexBasis=0,minWidth=0,gap=4,children={S.Label(label,14,S.gold),S.Paragraph(info and((mode and mode.name or'旧版进度')..' · '..S.Time(info.tick)..' · '..info.population..' 人')or'空',11,S.muted)}},choose},{width='100%',paddingVertical=5})
  rows[#rows+1]=S.Rule()
 end
 dialog(h,loading and'载入游戏'or'保存游戏',rows,loading and'load'or'save')
end
local function settings(h)
 local p=Profile.Get().settings;local rows={S.Section('画质')};local choices={}
 for _,r in ipairs({{'high','精细'},{'balanced','均衡'},{'low','流畅'}})do local id=r[1]
  choices[#choices+1]=button(h,r[2],function()Profile.Set('quality',id);settings(h)end,'game-quality-'..id,{width='31%',selected=p.quality==id})
 end
 rows[#rows+1]=S.Row(choices,{width='100%',justifyContent='space-between'})
 rows[#rows+1]=S.Paragraph('重新进入地图后生效。',11,S.muted);rows[#rows+1]=S.Section('游戏')
 for _,r in ipairs({{'autosave','自动存档'},{'showObjectives','显示目标'}})do local id=r[1]
  rows[#rows+1]=S.Row({S.Label(r[2],13),UI.Panel{flexGrow=1},button(h,p[id]and'开启'or'关闭',function()Profile.Set(id,not p[id]);settings(h);H.Refresh(h)end,'game-setting-'..id,{width=72,selected=p[id]})},{width='100%'})
 end
 dialog(h,'设置',rows,'settings')
end
function H.Menu(h)
 dialog(h,'暂停',{
  button(h,'继续游戏',function()H.CloseDialog(h)end,'resume-game'),
  S.Row({button(h,'保存游戏',function()saveMenu(h,false)end,'pause-save',{width='48%',disabled=h.state.options.peace300Review==true}),button(h,'载入游戏',function()saveMenu(h,true)end,'pause-load',{width='48%'})},{width='100%',justifyContent='space-between'}),
  S.Row({button(h,'本局目标',function()H.CloseDialog(h);tab(h,'goals')end,'pause-goals',{width='48%'}),button(h,'设置',function()settings(h)end,'pause-settings',{width='48%'})},{width='100%',justifyContent='space-between'}),
  button(h,'操作指南',function()local rows={};for _,r in ipairs(require('game.Help'))do rows[#rows+1]=S.Section(r.title);rows[#rows+1]=S.Paragraph(r.text,12)end;dialog(h,'操作指南',rows,'help')end,'pause-help'),
  button(h,'返回主菜单',function()
   dialog(h,'返回主菜单',{S.Paragraph('保存当前进度？',15),
    button(h,'保存并返回',function()if save(h,'quick')then h.action('returnToMenu')end end,'save-and-exit',{disabled=h.state.options.peace300Review==true}),
    button(h,'直接返回',function()h.action('returnToMenu')end,'exit-without-save'),button(h,'继续游戏',function()H.CloseDialog(h)end,'cancel-exit')},'exit')
  end,'pause-exit'),S.Label(S.release,11,S.muted)
 },'pause')
end
function H.Back(h)
 if h.modal=='result'or h.modal=='load-error'then return
 elseif h.modal then H.CloseDialog(h)
 elseif h.state.placement then h.action('cancelPlacement')
 elseif h.drawer and h.mobile then h.drawer=false;H.Resize(h)
 elseif h.state.inspectionReturn then h.action('leaveInspection')
 else H.Menu(h)end
end
local function objectiveWidgets(h)
 local w=world(h);local rows=Campaign.Objectives(w);h.objectiveRows={}
 if not w.campaign then return{S.Label('此进度可继续自由建设。',14,S.muted)}end
 local result={S.Label(Modes.Mode(w.campaign.mode).map,17,S.gold),S.Rule()};local current
 for _,r in ipairs(rows)do if not r.done then current=r.id;break end end
 for _,r in ipairs(rows)do
  local label=S.Label('',12,r.done and S.green or S.muted)
  local fill=UI.Panel{height='100%',width='0%',backgroundColor=S.green}
  h.objectiveRows[r.id]={label=label,fill=fill,record=r}
  result[#result+1]=UI.Panel{width='100%',gap=5,paddingVertical=5,children={
   S.Row({S.Label(w.campaign.mode=='tutorial'and r.name or r.text,12,r.done and S.green or S.text),UI.Panel{flexGrow=1},label},{width='100%'}),
   UI.Panel{width='100%',height=5,backgroundColor={110,82,51,45},children={fill}}}}
  if r.id==current and w.campaign.mode=='tutorial'then
   result[#result+1]=S.Paragraph(r.text,12)
   if r.hint then result[#result+1]=S.Paragraph(r.hint,11,S.muted)end
  end
 end
 if w.campaign.mode=='invasion'and not w.campaign.result and w.campaign.wave<#w.campaign.waves then
  result[#result+1]=S.Rule();result[#result+1]=button(h,'提前迎敌',function()source(h,{kind='readyForWave'})end,'call-next-wave')
 end
 return result
end
function H.Populate(h)
 local w=world(h);local b=w.buildings[h.state.selectedId]
 if h.page=='targets'and not require('scheme1.StockTargets').Available(b)then h.page='inspect'end
 local key=table.concat({h.page,h.state.selectedId or'',h.state.selectedUnitId or'',h.selectedResourceId or'',h.buildGroup or'village',w.nextId,tostring(b and b.state),h.state.placement and h.state.placement.kind or'',table.concat(h.state.selectedTroops or{},',')},':')
 if h.page=='resource'then
  local mineral=ResourceInfo.Resolve(w,h.selectedResourceId)
  key=key..':'..tostring(mineral and mineral.buildingId)..':'..tostring(mineral~=nil)
 end
 if h.page=='inspect'and b then key=key..':'..table.concat(inventoryKeys(b),',')..':'..(b.tradeRevision or 0)end
 if h.page=='build'then
  for _,g in ipairs(Modes.buildGroups)do for _,kind in ipairs(g.types)do key=key..(Commands.Unlocked(w,kind)and'1'or'0')end end
 elseif h.page=='army'or h.page=='recruit'then key=key..':'..math.floor(w.tick/30)
 elseif h.page=='goals'then for _,r in ipairs(Campaign.Objectives(w))do key=key..':'..tostring(r.done)end end
 if key==h.listKey then return end
 local viewKey=table.concat({h.page,h.state.selectedId or'',h.state.selectedUnitId or'',h.selectedResourceId or'',h.buildGroup or'village'},':')
 if viewKey~=h.viewKey then h.scroll:ScrollToTop();h.viewKey=viewKey end
 h.listKey=key;h.list:ClearChildren();h.dynamic={};h.objectiveRows=nil;h.hungerFill=nil
 local function add(v)h.list:AddChild(v)end
 h.stockRows=nil
 if h.page=='targets'then
  require('scheme1.StockTargets').Build(h,b,S.Label);return
 end
 if h.page=='goals'then for _,v in ipairs(objectiveWidgets(h))do add(v)end;return end
 if h.page=='resource'then
  local mineral=ResourceInfo.Resolve(w,h.selectedResourceId)
  if not mineral then add(S.Paragraph('矿藏已不可见。',13,S.muted));return end
  local quantity=S.Label(tostring(mineral.amount),19,S.text)
  local status=S.Label(mineral.status,12,S.muted)
  add(S.Row({UI.Panel{id='mineral-icon',width=64,height=64,flexShrink=0,backgroundImage=mineral.icon,backgroundFit='contain',pointerEvents='none'},
   UI.Panel{flexGrow=1,minWidth=0,gap=4,children={S.Label(mineral.amountLabel,12,S.muted),quantity,status}}},{width='100%',gap=12}))
  h.dynamic[#h.dynamic+1]={kind='resource',resource=mineral.id,label=quantity,status=status}
  if mineral.buildingId then
   add(button(h,'查看矿场',function()h.action('building',mineral.buildingId)end,'resource-building'))
  end
  return
 end
 if h.page=='person'then
  local u=w.units[h.state.selectedUnitId]
  if not u then add(S.Paragraph('选择居民或士兵。',14,S.muted));return end
  local art=require('game.Art');local home=u.workplaceId and w.buildings[u.workplaceId]
  local appearance=home and require('scheme1.OccupationAppearance').jobs[home.type]
  local portrait=art.portraits and(appearance and art.portraits[appearance[2]]or art.portraits[u.type])
  local inset=art.portraitSlice or art.slice;local border={inset.top,inset.right,inset.bottom,inset.left}
  local portraitPanel=UI.Panel{id='person-portrait',width=h.mobile and 108 or 126,height=h.mobile and 142 or 174,flexShrink=0,backgroundImage=art.panels.portrait or art.panels.stone,backgroundFit='sliced',backgroundSlice=border,padding=5,children={
   UI.Panel{width='100%',height='100%',backgroundImage=portrait,backgroundFit='contain',pointerEvents='none'}}}
  local line=(h.personLine or require('game.PersonLines').Choose(u)):gsub('。$','')
  local speech=S.Frame({S.Paragraph(line,12,S.text)},
   {id='person-speech',frameStyle='strip',width='100%',padding=8,flexShrink=0})
  h.hungerFill=UI.Panel{id='person-hunger-fill',height='100%',width='100%',backgroundColor=S.green,borderRadius=3}
  local hunger=UI.Panel{id='person-hunger',width='100%',height=20,padding=4,backgroundImage=art.panels.hunger or art.panels.progress,backgroundFit='sliced',backgroundSlice={5,5,5,5},children={h.hungerFill}}
  local status=S.Paragraph('',11,S.muted);h.dynamic[#h.dynamic+1]={kind='personState',unit=u.id,label=status}
  add(S.Row({portraitPanel,UI.Panel{id='person-details',flexGrow=1,flexBasis=0,minWidth=0,gap=6,children={speech,S.Label('饱食',12,S.muted),hunger,status}}},{width='100%',minHeight=h.mobile and 142 or 174,alignItems='stretch',gap=8}))
  local follow=button(h,'跟随',function()h.action('unit',u.id)end,'follow-person',{width=u.workplaceId and'48%'or'100%'})
  if u.workplaceId and w.buildings[u.workplaceId]then
   add(S.Row({follow,button(h,'工作地',function()h.action('building',u.workplaceId)end,'person-workplace',{width='48%'})},{width='100%',justifyContent='space-between'}))
  else add(follow)end
  if player(u)and require('sim.Combat').IsSoldier(u)then
   add(S.Row({button(h,'前进',function()h.action('armyCommand','moveTroops')end,'person-move',{width='48%'}),button(h,'进攻',function()h.action('armyCommand','attackMove')end,'person-attack',{width='48%'})}))
   add(button(h,'军队编组',function()tab(h,'army')end,'person-army'))
  elseif not player(u)then
   add(button(h,'命令已选部队进攻',function()source(h,{kind='attack',unitIds=h.state.selectedTroops or{},targetId=u.id})end,'attack-enemy-person',{disabled=#(h.state.selectedTroops or{})==0}))
  end
 elseif h.page=='build'then
  local art=require('game.Art');local land={}
  for _,r in ipairs({{'道路','placeRoad','stone','road'},{'拆路','placeRoad','erase','erase'},{'麦田','placeField','corn','grain'},{'葡萄田','placeField','wine','grapes'}})do local row=r
   land[#land+1]=S.Tile(art.icons[r[4]]or art.icons.build,r[1],function()h.action(row[2],row[3])end,{id='build-'..row[3],width=64,height=54,fontSize=11})
  end
  add(grid(land,4));local cats={}
  for _,r in ipairs(Modes.buildGroups)do local id=r.id
   cats[#cats+1]=button(h,r.name,function()h.buildGroup=id;h.listKey=nil;H.Populate(h)end,'category-'..id,{width=50,height=30,fontSize=11,paddingHorizontal=4,paddingVertical=4,backgroundColor=h.buildGroup==id and S.raised or S.wood})
  end
  add(grid(cats,5));add(UI.Panel{height=1,width='100%',backgroundColor=S.edge})
  for _,g in ipairs(Modes.buildGroups)do if g.id==h.buildGroup then
   local tiles={};local locked={}
   for _,kind in ipairs(g.types)do local id=kind;local def=D.houses[id]
    if def and def.cost then
     local unlocked,requirement=Commands.Unlocked(w,id)
     tiles[#tiles+1]=S.Tile(art.buildings and art.buildings[id]or art.icons.build,name(id),function()h.buildSelection=id;h.action('placeBuilding',id)end,{id='plan-'..id,disabled=not unlocked,width=64,height=78,fontSize=11})
     if not unlocked then locked[requirement]=true end
    end
   end
   add(grid(tiles,4))
   local selected=h.buildSelection and D.houses[h.buildSelection]
   if selected then add(S.Rule());add(S.Label(name(h.buildSelection),14,S.gold));add(S.Row({S.Icon('timber',22),S.Label(tostring(selected.cost.wtTimber or 0),13),S.Icon('stone',22),S.Label(tostring(selected.cost.wtStone or 0),13)}))end
   for _,required in ipairs(keys(locked))do add(S.Paragraph('尚需：'..name(required),11,S.muted))end
  end end
 elseif h.page=='recruit'then
  local art=require('game.Art');local tiles={}
  add(S.Row({S.Icon('coins',22),S.Label('每人 '..Recruitment.Fee()..' 铜板',12,S.muted)}));add(S.Rule())
  if h.recruitSchoolId then add(S.Label('工曹署 #'..h.recruitSchoolId,12,S.muted))end
  for _,role in ipairs(roles)do local id=role;local total,working=0,0
   for _,u in pairs(w.units)do if u.alive and player(u)and u.type==id then total=total+1;if u.workplaceId or u.deliveryId then working=working+1 end end end
   tiles[#tiles+1]=S.Tile(art.portraits and art.portraits[id]or art.icons.people,(Labels.units[id]or id)..' '..total,function()H.RequestRecruit(h,id)end,{id='hire-'..id,height=94})
  end
  add(grid(tiles,3))
  add(S.Rule());add(S.Label('训练队列',16,S.gold))
  for _,school in pairs(w.buildings)do if player(school)and school.type=='htSchool'and(not h.recruitSchoolId or school.id==h.recruitSchoolId)then
   if school.schoolJob then add(S.Label((Labels.units[school.schoolJob.unitType]or'学员')..' · 训练中',12,S.gold))end
   for index,v in ipairs(school.queue or{})do local slot=index;local house=school.id;local role=type(v)=='table'and v.unitType or v
    add(button(h,(Labels.units[role]or role)..'    取消',function()source(h,{kind='cancelQueuedUnit',buildingId=house,index=slot})end,'cancel-hire-'..slot,{height=34,fontSize=12}))
   end
  end end
 elseif h.page=='army'then
  local selected={};for _,id in ipairs(h.state.selectedTroops or{})do selected[id]=true end
  local all,groups={},{}
  for _,id in ipairs(keys(w.units))do local u=w.units[id]
   if u.alive and player(u)and require('sim.Combat').IsSoldier(u)then
    all[#all+1]=id;local groupKey=u.squadId and'squad-'..u.squadId or'loose-'..u.type
    local g=groups[groupKey]or{ids={},kind=u.type};groups[groupKey]=g;g.ids[#g.ids+1]=id
   end
  end
  add(S.Label('指挥',17,S.gold))
  add(button(h,'全选军队 · '..#all..' 人',function()h.action('selectArmy',all);tab(h,'army')end,'army-select-all',{disabled=#all==0}))
  local commands={}
  for _,r in ipairs({{'前进','moveTroops','forward'},{'进攻','attackMove','attack'},{'驻守','hold','hold'},{'停止','stop','stop'}})do local order=r[2]
   commands[#commands+1]=S.Tile(require('game.Art').icons[r[3]],r[1],function()h.action('armyCommand',order)end,{id='army-'..order,width=64,height=64,disabled=#(h.state.selectedTroops or{})==0})
  end
  add(grid(commands,4))
  local form={};local chosen=#(h.state.selectedTroops or{})>0
  for _,r in ipairs({{'左转',0,-1},{'右转',0,1},{'减列',-1,0},{'增列',1,0}})do local item=r
   form[#form+1]=button(h,r[1],function()formation(h,item[2],item[3])end,'formation-'..r[1],{width=64,height=34,fontSize=12,disabled=not chosen})
  end
  add(grid(form,4))
  add(S.Row({button(h,'拆分队伍',function()source(h,{kind='splitSquad',unitIds=h.state.selectedTroops})end,'army-split',{width='48%',disabled=not chosen}),
   button(h,'合并同类',function()
    local selectedUnit=w.units[(h.state.selectedTroops or{})[1]];local ids={};local F=require('sim.Formation')
    if not selectedUnit then return end
    for _,id in ipairs(all)do if F.Class(w.units[id])==F.Class(selectedUnit)then ids[#ids+1]=id end end
    source(h,{kind='mergeSquads',unitIds=ids})
   end,'army-merge',{width='48%',disabled=not chosen})}))
  for _,k in ipairs(keys(groups))do local g=groups[k];local marked=true;for _,id in ipairs(g.ids)do if not selected[id]then marked=false end end
   add(button(h,(Labels.units[g.kind]or g.kind)..'    '..#g.ids..' 人',function()h.action('selectArmy',g.ids);tab(h,'army')end,'army-group-'..k,{backgroundColor=marked and S.raised or S.wood,borderColor=marked and S.gold or S.edge}))
  end
  if #all==0 then add(S.Paragraph('没有部队。训练新兵后，在兵营装备。',12,S.muted))end
  add(S.Rule());add(S.Label('军营',17,S.gold))
  add(button(h,'训练新兵 · 10 铜板',function()H.RequestRecruit(h,'utRecruit')end,'army-recruit'))
  local barracks
  for _,house in pairs(w.buildings)do if player(house)and house.type=='htBarracks'and house.state=='complete'then barracks=house;break end end
  if not barracks then add(S.Label('需要修建军营。',13,S.muted))else
   for _,role in ipairs(require('data.KamCatalog').barracksMenu)do local id=role;local def=D.units[id]
    add(button(h,'装备 '..(Labels.units[id]or id),function()h.action('trainTroop',id)end,'equip-'..id))
    add(S.Label(amounts(def.equipment),11,S.muted))
   end
   add(S.Label('装备队列：'..#barracks.queue,12,S.muted))
  end
  for _,town in pairs(w.buildings)do if player(town)and town.type=='htTownHall'and town.state=='complete'then
   add(S.Rule());add(S.Label('雇佣兵',17,S.gold))
   for _,role in ipairs(require('data.KamCatalog').townHallMenu)do local id=role
    local cost={};for ware,n in pairs(D.units[id].mercenaryCost)do local actual=ware=='wtGold'and'wtCopper'or ware;cost[actual]=(cost[actual]or 0)+n*(ware=='wtGold'and(D.chinese.townHallCoinMultiplier or 10)or 1)end
    add(button(h,(Labels.units[id]or id)..' · '..amounts(cost),function()h.action('trainTroop',id)end,'mercenary-'..id))
   end
   break
  end end
 elseif h.page=='stock'then
  if w.settlementVersion then add(S.Paragraph('全领地库存；跨地区运货需要道路连通。',11,S.muted))end
  for _,group in ipairs({{title='建材',wares={'wtTrunk','wtTimber','wtRawStone','wtStone'}},{title='粮食',wares={'wtCorn','wtFlour','wtBread','wtGrapes','wtWine','wtFish','wtSaltFish','wtRawMeat','wtCuredMeat','wtSausage','wtSalt','wtBrine'}},{title='矿冶与皮料',wares={'wtCoal','wtIronOre','wtGoldOre','wtIron','wtGold','wtCopper','wtPig','wtHorse','wtSkin','wtLeather'}},{title='军备',wares={'wtWoodenShield','wtIronShield','wtLeatherArmor','wtIronArmor','wtAxe','wtSword','wtLance','wtPike','wtBow','wtCrossbow'}}})do
   add(S.Section(group.title));local entries={}
   for _,ware in ipairs(group.wares)do
    local row,label=S.Ledger(wareName(ware),'0',{width='49%'})
    h.dynamic[#h.dynamic+1]={kind='stock',ware=ware,label=label};entries[#entries+1]=row
   end
   add(grid(entries,2))
  end
 elseif b and b.state~='destroyed'then
  if not player(b)then
   add(S.Label('敌军建筑',12,S.red))
   add(titleRow('耐久',require('sim.BuildingCombat').Ensure(b)))
   add(button(h,'命令已选部队进攻',function()source(h,{kind='attackBuilding',unitIds=h.state.selectedTroops or{},targetBuildingId=b.id})end,'attack-fort',{disabled=#(h.state.selectedTroops or{})==0}));return
  end
  if b.state~='complete'then
   add(S.Section('施工中'));add(S.Paragraph('所需：'..amounts(b.construction and b.construction.required),12));add(S.Paragraph('送达：'..amounts(b.inventory),12))
  else
   if w.settlementVersion then
    local status=S.Label('',11,S.muted);add(status)
    h.dynamic[#h.dynamic+1]={kind='supplyNetwork',building=b.id,label=status}
   end
   local phase=S.Paragraph('',13);h.dynamic[#h.dynamic+1]={kind='phase',building=b.id,label=phase}
   local art=require('game.Art');local info={phase}
   if b.workerId then info[#info+1]=button(h,'工人',function()h.action('unit',b.workerId)end,'follow-worker',{height=30,fontSize=12})end
   add(S.Row({UI.Panel{width=72,height=70,flexShrink=0,backgroundImage=art.buildings[b.type],backgroundFit='contain'},UI.Panel{flexGrow=1,flexBasis=0,minWidth=0,gap=6,children=info}},{width='100%',gap=10,alignItems='center'}))
   add(S.Row({button(h,'内部',function()h.action('building',b.id)end,'inspect-interior',{width='48%'}),button(h,b.enabled==false and'开工'or'停工',function()h.action('toggleBuilding')end,'toggle-production',{width='48%'})},{width='100%',justifyContent='space-between'}))
   if b.type=='htSchool'then
    add(button(h,'招募工人',function()h.recruitSchoolId=b.id;tab(h,'recruit')end,'school-recruit',{selected=true}))
   end
   add(S.Section('库存'));local entries={}
   for _,ware in ipairs(inventoryKeys(b))do
    local row,value=S.Ledger(wareName(ware),'0',{width='49%'})
    h.dynamic[#h.dynamic+1]={kind='buildingStock',building=b.id,ware=ware,label=value};entries[#entries+1]=row
   end
   if #entries>0 then add(grid(entries,2))else add(S.Label('空',12,S.muted))end
   local house=D.houses[b.type]
   if house.needsPlayerOrder then
    add(S.Section('生产订单'))
    for _,recipe in ipairs(house.recipes or{})do local ware=keys(recipe.outputs)[1]
     if ware then
      local row,value=S.Ledger(wareName(ware),'0');h.dynamic[#h.dynamic+1]={kind='order',ware=ware,building=b.id,label=value};add(row)
      add(S.Paragraph(amounts(recipe.inputs)..' → '..amounts(recipe.outputs),11,S.muted))
      add(S.Row({button(h,'＋1',function()source(h,{kind='setOrder',buildingId=b.id,ware=ware,count=math.min(999,(b.orders[ware]or 0)+1)})end,'order-one-'..ware,{width='31%'}),
       button(h,'＋10',function()source(h,{kind='setOrder',buildingId=b.id,ware=ware,count=math.min(999,(b.orders[ware]or 0)+10)})end,'order-ten-'..ware,{width='31%'}),
       button(h,'取消',function()source(h,{kind='setOrder',buildingId=b.id,ware=ware,count=0})end,'order-clear-'..ware,{width='31%'})},{justifyContent='space-between'}))
     end
    end
   end
   if b.type=='htMoneyHouse'then
    add(S.Rule());add(S.Label('贸易',16,S.gold))
    for _,o in ipairs(b.tradeOrders or{})do local orderId=o.id
     add(S.Label((o.kind=='buy'and'购入 'or'出售 ')..wareName(o.ware)..' × '..o.remaining,12))
     add(button(h,'取消交易',function()source(h,{kind='cancelTrade',buildingId=b.id,orderId=orderId})end,'cancel-trade-'..orderId,{height=30,fontSize=12}))
    end
    for _,ware in ipairs(keys(require('sim.Exchange').Rates))do local rate=require('sim.Exchange').Rates[ware]
     add(S.Label(wareName(ware),13,S.text))
     add(S.Row({button(h,'买 1 · '..require('sim.Exchange').BuyRates[ware],function()h.action('buy',{buildingId=b.id,ware=ware,count=1})end,'buy-'..ware,{width='48%',fontSize=12}),
      button(h,'卖 1 · '..rate,function()h.action('sell',{buildingId=b.id,ware=ware,count=1})end,'sell-'..ware,{width='48%',fontSize=12})},{justifyContent='space-between'}))
    end
   end
   if require('scheme1.StockTargets').Available(b)then
    add(button(h,'备货',function()tab(h,'targets')end,'stock-targets'))
   end
  end
  add(S.Rule());add(button(h,'拆除建筑',function()
   dialog(h,'拆除 '..name(b.type),{S.Paragraph('转移库存，返还一半建材。',14),S.Row({button(h,'取消',function()H.CloseDialog(h)end,'cancel-demolish',{width='48%'}),button(h,'拆除',function()source(h,{kind='demolish',buildingId=b.id});H.CloseDialog(h)end,'confirm-demolish',{width='48%',textColor=S.red})},{width='100%',justifyContent='space-between'})},'demolish')
  end,'demolish-building',{textColor=S.red}))
 else
  local tiles={}
  for _,id in ipairs(keys(w.buildings))do local house=w.buildings[id];if player(house)and house.state~='destroyed'then local bid=id
   tiles[#tiles+1]=S.Tile(require('game.Art').buildings[house.type],name(house.type),function()h.action('building',bid)end,{id='house-'..bid,width=86,height=82,fontSize=11})
  end end
  add(grid(tiles,3))
 end
end
function H.Create(state,action)
 UI.Init({theme=S.Theme(),scale=S.Scale})
 local w=state.native.authority;local p=Profile.Get().settings
 local width,height=S.Size();local h={game=true,state=state,action=action,page='inspect',buildGroup='village',drawer=width>=1000 and not p.compact,mobile=width<1000 or height<600,labels={},tabs={},dynamic={}}
 h.button=function(title,fn,buttonWidth)return button(h,title,fn,nil,{width=buttonWidth or'100%',height=36,fontSize=12})end
 h.drawer=h.mobile and false or h.drawer
 h.labels.stock={};local resources={}
 for _,r in ipairs({{'timber','wtTimber'},{'stone','wtStone'},{'bread','food'},{'coins','wtCopper'},{'people','people'}})do
  local value=S.Label('0',14,S.text,'resource-'..r[2]);h.labels.stock[r[2]]=value
  resources[#resources+1]=S.Row({S.Icon(r[1],25),value},{gap=5})
 end
 h.labels.clock=S.Label('00:00',12,S.muted)
 h.resourceStrip=S.Row(resources,{gap=12})
 h.pause=button(h,'暂停',function()action('pause')end,'game-pause',{width=56,height=34,fontSize=12})
 h.speed=button(h,'1×',function()action('gameSpeed')end,'game-speed',{width=44,height=34})
 h.topControls=S.Row({h.labels.clock,h.pause,h.speed,button(h,'菜单',function()H.Menu(h)end,'game-menu',{width=60,height=34})},{gap=8,justifyContent='flex-end'})
 h.topSpacer=UI.Panel{flexGrow=1}
 h.top=S.Frame({h.resourceStrip,h.topSpacer,h.topControls},{id='resource-bar',frameStyle='strip',position='absolute',left=0,right=0,top=0,height=48,padding=7,gap=12,flexDirection='row',alignItems='center'})
 h.list=UI.Panel{width='100%',gap=6,paddingRight=10,flexShrink=0}
 h.close=button(h,'收起',function()h.drawer=false;H.Resize(h);action('cameraRefresh')end,'collapse-panel',{width=60,height=32,fontSize=12})
 h.panelTitle=S.Label('房屋',17,S.gold)
 h.minimap=require('game.Minimap').Create(state,action,100)
 h.scroll=UI.ScrollView{width='100%',flexGrow=1,flexBasis=0,minHeight=0,scrollX=false,showScrollbar=true,children={h.list}}
 h.panel=S.Frame({S.Row({h.panelTitle,UI.Panel{flexGrow=1},h.close}),h.minimap,S.Rule(),h.scroll},
  {id='management-panel',position='absolute',right=0,top=54,height=350,width=306,padding=10,gap=6})
 local tools={}
 for _,r in ipairs({{'inspect','房屋'},{'build','建造'},{'recruit','居民'},{'army','军队'},{'stock','物资'},{'goals','目标'}})do local page=r[1]
  local art=require('game.Art');local icon=({recruit='people',stock='timber',goals='orders'})[page]or page
  local v=S.Tile(art.icons[icon],r[2],function()if h.page==page and h.drawer then h.drawer=false;H.Resize(h)else if page=='recruit'then h.recruitSchoolId=nil end;tab(h,page)end;action('cameraRefresh')end,{id='tab-'..page,width=58,height=54})
  h.tabs[page]=v;tools[#tools+1]=v
 end
 h.toolbar=S.Frame(tools,{id='game-toolbar',frameStyle='strip',position='absolute',left=0,bottom=0,height=64,padding=5,gap=5,flexDirection='row'})
 h.camera=S.Row({button(h,'左转',function()action('cameraStep',-1)end,'camera-left',{width=55,height=36,fontSize=12}),button(h,'右转',function()action('cameraStep',1)end,'camera-right',{width=55,height=36,fontSize=12}),button(h,'＋',function()action('zoom',.85)end,'camera-zoom-in',{width=36,height=36}),button(h,'－',function()action('zoom',1.18)end,'camera-zoom-out',{width=36,height=36})},
  {id='camera-controls',position='absolute',left=0,bottom=70,gap=5})
 h.labels.message=S.Paragraph('',12,S.text,'game-notice')
 h.message=S.Frame({h.labels.message},{id='notice-frame',frameStyle='strip',position='absolute',left=0,top=54,width=240,padding=8,visible=false})
 h.labels.goal=S.Paragraph('',12,S.text,'current-objective')
 h.goal=S.Frame({h.labels.goal},{id='objective-brief',frameStyle='strip',position='absolute',left=0,top=54,width=240,padding=8,onClick=function()tab(h,'goals')end})
 h.labels.training=S.Paragraph('',12,S.text,'training-label')
 h.trainingFill=UI.Panel{id='training-progress-fill',width='0%',height='100%',backgroundColor=S.gold}
 h.training=S.Frame({h.labels.training,UI.Panel{width='100%',height=5,backgroundColor=S.edge,children={h.trainingFill}}},
  {id='training-progress',frameStyle='strip',position='absolute',left=0,top=96,width=280,padding=8,gap=5,visible=false})
 h.labels.roadPlan=S.Label('',12,S.text)
 h.confirmRoad=button(h,'确认',function()action('confirmRoadPlan')end,'confirm-road-plan',{width=70,height=36,selected=true})
 h.undoRoad=button(h,'撤回',function()action('undoRoadPlan')end,'undo-road-plan',{width=70,height=36})
 h.roadPlan=S.Frame({h.labels.roadPlan,S.Row({h.confirmRoad,h.undoRoad,button(h,'取消',function()action('cancelRoadPlan')end,'cancel-road-plan',{width=70,height=36})},{gap=5,width='100%'})},
  {id='road-plan-controls',frameStyle='strip',position='absolute',right=0,bottom=70,width=270,padding=10,gap=5,visible=false})
 h.cancel=button(h,'取消',function()action('cancelPlacement')end,'cancel-placement',{position='absolute',right=0,bottom=60,width=100,visible=false})
 h.safe=UI.SafeAreaView{width='100%',height='100%',nativeMenuInset=true,pointerEvents='box-none',children={h.top,h.panel,h.toolbar,h.camera,h.goal,h.message,h.training,h.roadPlan,h.cancel}}
 local thoughts=require('game.UnitThoughts').Create(h)
 h.root=UI.Panel{width='100%',height='100%',pointerEvents='box-none',children={thoughts,h.safe}}
 UI.SetRoot(h.root);H.Resize(h);H.Refresh(h)
 return h
end
function H.Resize(h)
 local width,height=S.Size();local mobile=width<1000 or height<600
 if h.mobile~=mobile then h.listKey=nil end
 h.mobile=mobile
 local portrait=width<height
 local compactTop=width<640;local topHeight=compactTop and 84 or 48
 h.top:SetStyle({height=topHeight,flexDirection=compactTop and'column'or'row',alignItems=compactTop and'stretch'or'center',gap=compactTop and 1 or 12})
 h.topSpacer:SetVisible(not compactTop)
 h.resourceStrip:SetStyle({justifyContent=compactTop and'space-between'or'flex-start',gap=compactTop and 4 or 12})
 h.topControls:SetStyle({height=34})
 local top=portrait and math.max(topHeight+6,math.floor(height*.46))or topHeight+6
 local maximum=math.max(120,height-top-70)
 h.panel:SetStyle({width=portrait and width or 306,top=top,right=0})
 local b=world(h).buildings[h.state.selectedId]
 local mapVisible=not h.mobile and h.page=='inspect'and not(b and b.state~='destroyed')
 h.panel:SetVisible(h.drawer==true);h.minimap:SetVisible(mapVisible)
 local pt,_,pb=S.Padding(h.panel)
 if h.drawer then S.FitHeight(h.panel,h.list,maximum,55+pt+pb+(mapVisible and 106 or 0),120)end
 if portrait then h.panel:SetStyle({top=math.max(topHeight+6,height-70-h.panel.props.height)})end
 if h.dialogPanel then local dt,_,db=S.Padding(h.dialogPanel);S.FitHeight(h.dialogPanel,h.dialogBody,height-32,57+dt+db,150)end
 h.side=h.drawer and not h.mobile and 320 or 0
 h.camera:SetVisible(not(portrait and h.drawer))
 local toolbarWidth=math.min(width,402);local toolbarGap=width<450 and 3 or 5
 local tt,tr,tb,tl=S.Padding(h.toolbar)
 h.toolbar:SetStyle({width=toolbarWidth,gap=toolbarGap})
 for _,v in pairs(h.tabs)do v:SetStyle({width=math.min(58,(toolbarWidth-tl-tr-toolbarGap*5)/6),height=64-tt-tb})end
 h.labels.clock:SetVisible(width>=680)
 local _,gr,_,gl=S.Padding(h.goal)
 local goalWidth=math.max(120,UI.MeasureTextWidth(h.labels.goal.props.text or'',UI.Theme.FontSize(12))+gr+gl+4)
 h.goal:SetStyle({top=topHeight+6,width=math.min(goalWidth,320,width-(h.drawer and not portrait and 318 or 12))})
 h.goal:SetVisible(not h.modal and not h.state.placement and Profile.Get().settings.showObjectives and not(h.mobile and h.drawer))
 local roadMode=require('scheme1.NormalPlay').StrokeMode(h.state)
 h.cancel:SetVisible(h.state.placement~=nil and not roadMode)
 h.roadPlan:SetVisible(roadMode==true)
 h.roadPlan:SetStyle({bottom=portrait and 116 or 70,width=math.min(270,width-10)})
 h.captureRects={h.top,h.toolbar,h.camera}
 if h.drawer then h.captureRects[#h.captureRects+1]=h.panel end
 if h.goal:IsVisible()then h.captureRects[#h.captureRects+1]=h.goal end
 if h.cancel:IsVisible()then h.captureRects[#h.captureRects+1]=h.cancel end
 if h.roadPlan:IsVisible()then h.captureRects[#h.captureRects+1]=h.roadPlan end
 if h.training:IsVisible()then h.captureRects[#h.captureRects+1]=h.training end
end
function H.BlocksInput(h,x,y)
 if h.modal or(h.captureUntil or 0)>(h.state.inputClock or 0)then return true end
 local _,_,scale=S.Size();x,y=x/scale,y/scale
 for _,v in ipairs(h.captureRects or{})do if v:IsVisible()then local r=v:GetAbsoluteLayout();if x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h then return true end end end
 return false
end
function H.Refresh(h)
 local w=world(h);local totals={};local population=0
 h.state.selectedTroops=require('scheme1.ArmyOrders').LiveSelection(w,h.state.selectedTroops)
 for _,b in pairs(w.buildings)do if player(b)and b.state~='destroyed'then for ware,n in pairs(b.inventory or{})do totals[ware]=(totals[ware]or 0)+n end end end
 for _,u in pairs(w.units)do if player(u)and u.alive then population=population+1 end end
 local training=Recruitment.Status(w)
 text(h,h.labels.training,(training.text or'')..(training.stage=='funding'and training.incoming>0 and' · 在途'..training.incoming or''))
 h.trainingFill:SetStyle({width=((training.progress or 0)*100)..'%',backgroundColor=training.stage=='funding'and S.edge or S.gold})
 h.training:SetVisible(training.pending>0 and not h.modal and not(h.mobile and h.drawer))
 local trained=0
 for _,u in pairs(w.units)do if player(u)and u.trainedAt then trained=math.max(trained,u.id)end end
 if h.lastRecruitPending and h.lastRecruitPending>0 and training.pending==0 and trained>(h.lastTrainedUnit or 0)then
  h.state.message='培训完成';h.state.messageUntil=w.tick+60
 end
 h.lastRecruitPending=training.pending;h.lastTrainedUnit=trained
 local stroke=h.state.roadStroke;local selected=stroke and #stroke.cells or 0
 local placement=h.state.placement;local planName=placement and placement.kind=='field'and(placement.value=='wine'and'葡萄田'or'农田')or'道路'
 text(h,h.labels.roadPlan,planName..' · 已选 '..selected..' 格'..(stroke and stroke.blocked and' · 有阻挡'or''))
 h.confirmRoad:SetStyle({disabled=selected==0 or stroke and stroke.blocked~=nil})
 h.undoRoad:SetStyle({disabled=selected==0})
 local foods=0;for ware in pairs(D.chinese.foodRestore)do foods=foods+(totals[ware]or 0)end
 for ware,label in pairs(h.labels.stock)do text(h,label,tostring(ware=='people'and population or ware=='food'and foods or totals[ware]or 0))end
 text(h,h.labels.clock,S.Time(w.tick));text(h,h.speed,tostring(h.state.gameSpeed or 1)..'×');text(h,h.pause,h.state.world.paused and'继续'or'暂停')
 if h.drawer then
  H.Populate(h);local b=w.buildings[h.state.selectedId];local u=w.units[h.state.selectedUnitId]
  local mineral=h.page=='resource'and ResourceInfo.Resolve(w,h.selectedResourceId)
  local heading=mineral and mineral.name or h.page=='inspect'and b and name(b.type)or h.page=='person'and u and require('game.PersonLines').Title(u,w)or pages[h.page]or'村庄'
  text(h,h.panelTitle,heading);require('scheme1.StockTargets').Refresh(h)
 end
 for _,v in ipairs(h.drawer and h.dynamic or{})do local b=v.building and w.buildings[v.building]
  if v.kind=='stock'then text(h,v.label,tostring(totals[v.ware]or 0))
  elseif v.kind=='resource'then
   local mineral=ResourceInfo.Resolve(w,v.resource)
   text(h,v.label,mineral and tostring(mineral.amount)or'—')
   text(h,v.status,mineral and mineral.status or'矿藏已不可见')
  elseif v.kind=='supplyNetwork'and b then
   local linked=require('sim.Settlements').Network(w,b.settlementId or 0)==0
   text(h,v.label,linked and'路网：与本城相通'or'路网：独立领地 · 当地经营')
  elseif v.kind=='buildingStock'and b then text(h,v.label,tostring(b.inventory[v.ware]or 0))
  elseif v.kind=='goods'and b then text(h,v.label,'库存：'..amounts(b.inventory))
  elseif v.kind=='order'and b then text(h,v.label,'待制 '..(b.orders[v.ware]or 0))
  elseif v.kind=='personState'then
   local u=w.units[v.unit]
   if u then
    local status=not u.alive and'已阵亡'or u.state=='eating'and'正在用餐'or u.action=='walk'and'行进中'or u.action=='work'and'作业中'or u.action=='attack'and'交战中'or u.inBuildingId and'屋内'or'待命'
    local workplace=u.workplaceId and w.buildings[u.workplaceId]
    text(h,v.label,status..(workplace and' · '..name(workplace.type)or''))
    if h.hungerFill then
     local fraction=math.max(0,math.min(1,(u.condition or 0)/D.constants.conditionMax))
     h.hungerFill:SetStyle({width=(fraction*100)..'%',backgroundColor=fraction<.18 and S.red or fraction<.4 and S.gold or S.green})
    end
   end
  elseif v.kind=='phase'and b then
   local needsWorker=D.houses[b.type].worker and D.houses[b.type].worker~='utNone'
   local reason=tostring(b.waitReason or'')
   local waiting=reason:find('output full',1,true)and'成品已满'or reason:find('order',1,true)and'等待订单'or reason:find('waiting for',1,true)and'缺少原料'or reason:find('no available',1,true)and'等待采集'or'等待生产'
   local phase=b.enabled==false and'已停工'or b.waitReason and waiting or b.production and'生产中'or b.workerId and'待命'or needsWorker and'等待工人'or'运作中'
   text(h,v.label,phase)
  end
 end
 local objectives=Campaign.Objectives(w);local first
 for _,r in ipairs(objectives)do
  if not r.done and not first then first=r end
  local item=h.objectiveRows and h.objectiveRows[r.id]
  if item then
   text(h,item.label,r.done and'完成'or math.min(r.value,r.target)..'/'..r.target)
   item.fill:SetStyle({width=(math.min(1,r.value/math.max(1,r.target))*100)..'%'})
  end
 end
 local s=w.campaign
 if s and s.mode=='invasion'and not s.result and s.nextWaveTick and s.wave<#s.waves then
  text(h,h.labels.goal,'来敌 '..math.min(s.wave+1,#s.waves)..'/'..#s.waves..' · '..S.Time(math.max(0,s.nextWaveTick-w.tick)))
 elseif first then
  text(h,h.labels.goal,(s and s.mode=='tutorial'and first.name or first.text)..'  '..math.min(first.value,first.target)..'/'..first.target)
 else text(h,h.labels.goal,s and'目标完成'or'河谷')end
 local message=h.state.message
 if message and message~=''then text(h,h.labels.message,Labels.Translate(message))end
 h.message:SetVisible(message~=nil and message~=''and not h.modal)
 local noticeTop=(h.top.props.height or 48)+6
 if h.goal:IsVisible()then noticeTop=(h.goal.props.top or noticeTop)+h.goal:GetAbsoluteLayout().h+6 end
 h.training:SetStyle({top=noticeTop,width=math.min(280,select(1,S.Size())-20)})
 if h.training:IsVisible()then noticeTop=noticeTop+h.training:GetAbsoluteLayout().h+6 end
 local noticeRight=h.message.props.paddingRight or 0
 local noticeLeft=h.message.props.paddingLeft or 0
 local noticeWidth=math.max(100,UI.MeasureTextWidth(h.labels.message.props.text or'',UI.Theme.FontSize(12))+noticeLeft+noticeRight+8)
 h.message:SetStyle({top=noticeTop,width=math.min(noticeWidth,360,select(1,S.Size())-20)})
 if h.state.loadFailure and not h.loadErrorShown then
  h.loadErrorShown=true
  dialog(h,'无法载入',{S.Label(h.state.loadFailure,14,S.red),button(h,'选择其他存档',function()saveMenu(h,true)end,'load-another'),button(h,'返回主菜单',function()h.action('returnToMenu')end,'load-error-exit')},'load-error')
 end
 if s and s.result and not s.resultAcknowledged and not h.resultShown then
  h.resultShown=true
  if not h.state.options.peace300Review then
   Profile.Record(w)
   if Profile.Get().settings.autosave then save(h,'auto')end
  end
  local won=s.result=='victory'
  local rows={S.Label(w.resultText or(won and'目标已完成。'or'村庄已失守。'),18,S.text),S.Rule(),titleRow('用时',S.Time(s.finishedTick)),titleRow('居民',population),titleRow('完成运输',s.metrics.delivered),titleRow('供应用餐',s.metrics.meals),S.Rule()}
  if won then rows[#rows+1]=button(h,'继续建设',function()s.resultAcknowledged=true;H.CloseDialog(h);h.state.world.paused=false end,'continue-after-victory')end
  rows[#rows+1]=button(h,'重新开始',function()h.action('restartCampaign')end,'retry-mission')
  rows[#rows+1]=button(h,'载入存档',function()saveMenu(h,true)end,'result-load')
  rows[#rows+1]=button(h,'返回主菜单',function()h.action('returnToMenu')end,'result-exit')
  dialog(h,won and'胜利'or'战败',rows,'result')
 end
 H.Resize(h)
end
H.Save=save
H.LoadMenu=saveMenu
return H
