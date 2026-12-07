local UI=require('urhox-libs/UI')
local Theme=require('reborn.JrpgTheme')
local C=require('reborn.Catalog')
local Names=require('ui.Labels')
local Review=require('scheme1.LogisticsReview')
local H={}
local function label(text,size,color)
 return UI.Label{text=text,fontSize=size or 13,fontColor=color or Theme.light}
end
local function panel(props)
 props.backgroundColor={39,34,26,245};props.borderColor=Theme.gold;props.borderWidth=1
 return UI.Panel(props)
end
local function btn(id,title,callback,width)
 return UI.Button{id=id,text=title,height=32,width=width or'100%',fontSize=12,backgroundColor=Theme.surface,textColor=Theme.light,onClick=callback}
end
local function row(children)return UI.Panel{height=34,width='100%',flexDirection='row',gap=4,children=children}end
local function amounts(map,columns)
 local text={}
 for i,k in ipairs(C.Keys(map))do
  local sep=i==1 and '' or columns and (i-1)%columns==0 and '\n' or '　'
  text[#text+1]=sep..(Names.wares[k]or k)..' '..map[k]
 end
 return table.concat(text)
end
local function name(w,id)
 local b=w.buildings[id];return b and(C.buildings[b.type].name..' # '..id)or'场外'
end
local states={work='作业',returnTool='归还工具',takeTool='领取工具',take='取料',put='放货',walk='行走',rest='休息',processing='加工',prepare='备料',idle='待命',collectOutput='收取成品',placeMaterial='安放原料',meal='用餐',machineOn='操作设备',machineOff='停机',economyReturn='返岗',harvest='采收',returnHome='返岗',goHome='返岗',dig='挖掘',outdoor='户外作业',nurseryWork='育苗',nurseryPick='取苗'}
local function stateText(s)return states[s]or({uaWalk='行走',uaWork='工作',workshop='工坊作业'})[s]or'执行任务'end
local function reason(s)
 if not s then return end
 if s:find('waiting for input, order or output space',1,true)then return '等待原料、订单或成品空位'end
 if s:find('output full',1,true)then return '成品货位已满'end
 if s:find('waiting for',1,true)then return '等待原料或任务'end
 return '暂缓作业'
end
local function refreshDirectory(h)
 local s=h.state
 local ids=Review.Houses(s.native.authority,h.chain)
 local active=s.selectedId
 local key=h.chain..'/'..table.concat(ids,',')..'/'..tostring(active)
 if h.dirKey==key then return end
 h.dirKey=key;h.rows:ClearChildren()
 for _,id in ipairs(ids)do
  local text=(active==id and '● 'or'')..name(s.native.authority,id)
  h.rows:AddChild(btn('reviewHouse'..id,text,function()h.action('building',id)end))
 end
end
function H.Create(s,action)
 local h={state=s,action=action,tab='chains',chain=1,drawer=false,fields={}}
 local function click(id,title,kind,value,w)return btn(id,title,function()action(kind,value)end,w)end
 h.title=label(s.options.roadReview and'道路检阅'or'物流实况',17,Theme.gold)
 h.clock=label('',12)
 h.pause=click('reviewPause','暂停','pause',nil,52)
 h.speed=click('reviewSpeed','1×','reviewSpeed',nil,44)
 h.toggle=btn('reviewDrawer','目录',function()h.drawer=not h.drawer;H.Resize(h);action('cameraRefresh')end,50)
 local top=panel{position='absolute',left=6,right=6,top=6,height=42,paddingHorizontal=6,flexDirection='row',alignItems='center',gap=4,
  children={h.title,h.clock,UI.Panel{flexGrow=1},h.pause,h.speed,h.toggle,click('reviewExit','返回','exit',nil,48)}}
 h.caption=label('',15,Theme.gold)
 local tabs=row({btn('reviewDetails','房屋实况',function()h.tab='details';H.Refresh(h)end,'48%'),
  btn('reviewChains','生产链目录',function()h.tab='chains';H.Refresh(h)end,'48%')})
 h.details=UI.Panel{width='100%',gap=5}
 for _,k in ipairs({'phase','inputs','outputs','other','processing','workers','deliveries'})do
  local item=UI.Label{width='100%',whiteSpace='normal',text='',fontSize=12,fontColor=Theme.light};h.fields[k]=item;h.details:AddChild(item)
 end
 h.cutControls=row({click('reviewSection','工位剖面','section',nil,'48%'),click('reviewRoof','切换屋顶','roof',nil,'48%')})
 h.follow=btn('reviewFollow','跟随脚夫',function()
  if h.deliveryId then action('unit',h.deliveryId)end
 end,'48%')
 h.followWorker=btn('reviewFollowWorker','跟随岗位工人',function()
  if h.workerId then action('unit',h.workerId)end
 end,'48%')
 h.followControls=row({h.followWorker,h.follow})
 h.over=click('reviewOverview','返回全城总览','overview')
 h.directory=UI.Panel{width='100%',gap=5}
 h.chainName=label('',14,Theme.gold)
 h.directory:AddChild(h.chainName)
 for i=1,#Review.chains,2 do
  local choices={}
  for n=i,math.min(i+1,#Review.chains)do
   choices[#choices+1]=btn('reviewChain'..n,Review.chains[n].name,function()h.chain=n;H.Refresh(h)end,'48%')
  end
  h.directory:AddChild(row(choices))
 end
 h.roadButtons={}
 h.roadEntry=btn('reviewRoads','道路检阅',function()h.tab='roads';H.Refresh(h)end)
 h.directory:AddChild(h.roadEntry)
 h.roads=UI.Panel{width='100%',gap=5}
 h.roadLabel=label('',13,Theme.gold);h.roads:AddChild(h.roadLabel)
 for _,mode in ipairs({'s','bend','t','cross','straight'}) do
  local b=btn('roadSample'..mode,Review.roadNames[mode],function()action('roadSample',mode)end)
  h.roads:AddChild(b);h.roadButtons[mode]=b
 end
 if s.options.roadReview then
  h.roads:AddChild(btn('roadConstruction','观看施工起点',function()action('roadReplay','world')end))
  h.roads:AddChild(btn('roadCompleted','查看完工道路',function()action('roadReplay','complete')end))
 end
 h.rows=UI.Panel{width='100%',gap=3};h.directory:AddChild(label('本链建筑',13,Theme.gold));h.directory:AddChild(h.rows)
 local list=UI.ScrollView{width='100%',flexGrow=1,flexBasis=0,minHeight=60,scrollX=false,
  children={UI.Panel{width='100%',gap=6,children={h.details,h.directory,h.roads,h.over,click('reviewManage','经营与军队','reviewManagement')}}}}
 h.panel=panel{position='absolute',top=54,right=6,bottom=52,width=280,padding=9,gap=6,children={h.caption,tabs,h.cutControls,h.followControls,list}}
 h.angle=label('',12)
 local controls={click('cameraLeft','左转','cameraStep',1,54),click('cameraRight','右转','cameraStep',-1,54),
  click('pitchUp','升高','pitchStep',1,42),click('pitchDown','降低','pitchStep',-1,42),
  click('zoomIn','放大','zoom',.8,42),click('zoomOut','缩小','zoom',1.25,42),
  click('performanceToggleReview','性能','performance',nil,44),h.angle}
 local camera=panel{position='absolute',bottom=6,left=6,height=39,paddingHorizontal=4,flexDirection='row',gap=3,alignItems='center',children=controls}
 h.root=UI.Panel{width='100%',height='100%',pointerEvents='box-none',children={top,h.panel,camera}}
 require('scheme1.HudRenderCache').Attach(h.root,top,h.panel,camera)
 H.Resize(h);H.Refresh(h);return h
end
function H.Resize(h)
 local width=graphics:GetWidth()/math.max(.5,graphics:GetDPR())
 local height=graphics:GetHeight()/math.max(.5,graphics:GetDPR())
 local compact=width<740
 h.portrait=compact and height>width
 local panelTop=h.portrait and math.max(130,math.floor(height*.48))or 54
 local panelWidth=h.portrait and width-12 or 280
 if panelTop~=h.panelTop or h.panelWidth~=panelWidth then
  h.panel:SetStyle({top=panelTop,width=panelWidth});h.panelWidth=panelWidth;h.panelTop=panelTop
 end
 h.panel:SetVisible(not compact or h.drawer)
 h.side=not h.portrait and (not compact or h.drawer)and 295 or 0
 h.bottomInset=h.portrait and h.drawer and height-panelTop or 0
 h.angle:SetVisible(width>=530);h.clock:SetVisible(width>=400);h.title:SetVisible(width>=310)
 h.toggle:SetVisible(compact)
end
function H.Refresh(h)
 local s=h.state;local w=s.native.authority;local b=w.buildings[s.selectedId]
 h.clock:SetText('时刻 '..w.tick);h.pause:SetText(s.world.paused and'继续'or'暂停')
 h.speed:SetText((s.replaySpeed or 1)..'×')
 h.angle:SetText(require('scheme1.Orbit').Name(s.yaw)..' · '..math.floor(s.pitch)..'°')
 h.caption:SetText(b and name(w,b.id)or'全城总览')
 h.chainName:SetText(Review.chains[h.chain].name)
 local details=h.tab=='details'
 local roads=h.tab=='roads'
 h.details:SetVisible(details);h.directory:SetVisible(h.tab=='chains');h.roads:SetVisible(roads)
 h.cutControls:SetVisible(details and b~=nil)
 h.followControls:SetVisible(false)
 h.toggle:SetText(details and'实况'or roads and'道路'or'目录')
 if roads then
  if h.roadVersion~=w.navigationRevision or h.roadWorld~=w then h.roadChoices=Review.Roads(w,s.options.roadReview and Review.roadSampleBounds);h.roadVersion=w.navigationRevision;h.roadWorld=w end
  for mode,item in pairs(h.roadButtons)do
   local count=#h.roadChoices[mode];item:SetText(Review.roadNames[mode]..' · '..count..' 处');item:SetDisabled(count==0)
  end
  local p=s.roadFocus
  h.roadLabel:SetText(p and(Review.roadNames[p.mode]..'　('..p.x..','..p.y..')')or(s.options.roadReview and s.options.roadCheckpoint=='world' and '施工现场 · 继续可看送石与铺设'or'选择实景路段，再点切换下一处'))
  return
 end
 if not details then refreshDirectory(h);return end
 local info=b and Review.Inspect(s.native,b.id)
 local t=h.fields
 if not info then
  t.phase:SetText('点击地图中的房屋，或从生产链目录选择。')
  for _,k in ipairs({'inputs','outputs','other','processing','workers','deliveries'})do t[k]:SetText('')end
  h.follow:SetVisible(false);h.followWorker:SetVisible(false);return
 end
 t.phase:SetText(not info.enabled and'已停工'or reason(info.waitReason)or(#info.processes>0 and '生产批次进行中')or #info.workers>0 and'岗位实况'or'服务建筑')
 t.inputs:SetText('原料在库　'..(next(info.inputs)and amounts(info.inputs,2)or'—'))
 t.outputs:SetText('成品在库　'..(next(info.outputs)and amounts(info.outputs,2)or'—'))
 t.other:SetText(next(info.other)and('其他库存　'..amounts(info.other,2))or'')
 local work={}
 for _,p in ipairs(info.processes)do
  local input=amounts(p.inputs);local output=amounts(p.outputs)
  work[#work+1]=('#%d  %s%s%s'):format(p.unit,p.inputCommitted and'已投料 'or'已预留 ',input~=''and input or'无需库料',output~=''and(' → '..output)or'')
 end
 t.processing:SetText('批次　'..(#work>0 and table.concat(work,'\n')or'当前无投料批次'))
 local people={}
 for _,p in ipairs(info.workers)do people[#people+1]=(Names.units[p.kind]or p.kind)..' # '..p.unit..' · '..stateText(p.activity)..(p.inside and'（屋内）'or'（屋外）')end
 if #info.diners>0 then people[#people+1]='用餐人员　'..table.concat(info.diners,'、')end
 t.workers:SetText('人员　'..(#people>0 and table.concat(people,'\n')or'当前无驻工'))
 local deliveries={};h.deliveryId=nil
 for _,d in ipairs(info.deliveries)do
  local outbound=d.from==info.id
  local dest=d.destKind=='unit'and('部队 # '..tostring(d.targetUnitId or d.to))or name(w,d.to)
  deliveries[#deliveries+1]=(outbound and'发往 'or'来自 ')..(outbound and dest or name(w,d.from))..'　'..(Names.wares[d.ware]or d.ware)..' ×1\n脚夫 #'..d.unit..' · '..(d.returning and(d.handoverCommitted and'已退回'or'退运') or d.handoverCommitted and'已交接'or d.carried and'在途'or'待取')
  if not h.deliveryId or d.carried then h.deliveryId=d.unit end
 end
 t.deliveries:SetText('运输　'..(#deliveries>0 and table.concat(deliveries,'\n')or'当前无运输单'))
 h.follow:SetVisible(h.deliveryId~=nil)
 h.workerId=info.workers[1] and info.workers[1].unit;h.followWorker:SetVisible(h.workerId~=nil);h.followControls:SetVisible(h.workerId~=nil or h.deliveryId~=nil)
end
return H
