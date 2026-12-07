-- Landscape touch HUD. Logical coordinates; Renderer owns DPR and frame scope.
-- World reads only. Root executes returned commands, view and lifecycle actions.
-- SPDX-License-Identifier: AGPL-3.0-only
local D=require('data.Definitions')
local Difficulty=require('sim.Difficulty')
local Catalog=require('data.KamCatalog')
local Labels=require('ui.Labels')
local Commands=require('sim.Commands')
local Economy=require('sim.Economy')
local Status=require('ui.Status')
local Descriptions=require('data.BuildingDescriptions')
local Treasury=require('sim.Treasury')
local Exchange=require('sim.Exchange')
local Icons=require('ui.ResourceIcons')
local Formation=require('sim.Formation')
local H={LEFT=0,TOP=44,BOTTOM=52,TOUCH=44}
local P={ink={27,39,34,250},panel={35,49,41,252},head={44,62,51,255},tile={49,66,55,255},active={126,104,55,255},line={85,107,86,255},text={242,234,209,255},muted={166,181,162,255},disabled={54,62,54,255},gold={218,184,105,255},green={145,192,144,255},red={207,125,104,255},danger={137,68,51,255}}
H.CATEGORIES={{id='basic',name='基础'},{id='food',name='粮食'},{id='mining',name='矿冶'},{id='military',name='军需'},{id='other',name='其他'}}
local CATEGORY={htForesters='basic',htStoneWorks='basic',htSaltWell='mining',htSaltWorks='food',htBrewery='food',htMoneyHouse='mining',htSchool='basic',htInn='basic',htQuarry='basic',htWoodcutters='basic',htSawmill='basic',htStore='basic',htFarm='food',htMill='food',htBakery='food',htSwine='food',htButchers='food',htVineyard='food',htFishermans='food',htGoldMine='mining',htCoalMine='mining',htMetallurgists='mining',htIronMine='mining',htIronSmithy='mining',htWeaponWorkshop='military',htTannery='military',htArmorWorkshop='military',htStables='military',htWeaponSmithy='military',htArmorSmithy='military',htBarracks='military',htWatchTower='military',htMarket='other',htTownHall='other'}
-- Mobile task priority, independent of the immutable original catalog order.
local BASIC_ORDER={'htWoodcutters','htForesters','htSawmill','htQuarry','htStoneWorks','htSchool','htInn','htStore'}
local SOLDIERS={};for _,id in ipairs(Catalog.barracksMenu)do SOLDIERS[id]=true end;for _,id in ipairs(Catalog.townHallMenu)do SOLDIERS[id]=true end
local function num(v)return type(v)=='number'and v or 0 end
local function clamp(v,a,b)return math.max(a,math.min(b,v))end
local function keys(t)local a={};for k in pairs(t or{})do a[#a+1]=k end;table.sort(a,function(x,y)if type(x)=='number'and type(y)=='number'then return x<y end;return tostring(x)<tostring(y)end);return a end
local function clone(t)local a={};for k,v in pairs(t or{})do a[k]=type(v)=='table'and clone(v)or v end;return a end
local function name(kind,id)return Labels[kind][id]or((D[kind]or{})[id]or{}).name or tostring(id or'—')end
local function chars(t)local a={};for c in tostring(t or''):gmatch('[%z\1-\127\194-\244][\128-\191]*')do a[#a+1]=c end;return a end
local function short(t,limit)local a=chars(t);if #a>limit then while #a>=limit do a[#a]=nil end;a[#a+1]='…'end;return table.concat(a)end
local function message(t)if type(t)=='table'then return t.text or t.message or t.description or t.title or''end;return tostring(t or'')end
local function population(w)local count,byType=0,{};for _,u in pairs(w.units or{})do if u.alive and(u.team or'player')=='player'then count=count+1;byType[u.type]=(byType[u.type]or 0)+1 end end;return count,byType end
local function stock(w)
 local total,reserved,available={},{},{}
 for _,b in pairs(w.buildings or{})do if b.state~='destroyed'and(b.team or'player')=='player'then
  for id,q in pairs(b.inventory or{})do
   local actual=math.max(0,num(q));local held=math.min(actual,math.max(0,num((b.reservedOut or{})[id])))
   local committed=held
   if b.state~='complete'then committed=actual
   end
   total[id]=(total[id]or 0)+actual;reserved[id]=(reserved[id]or 0)+held;available[id]=(available[id]or 0)+actual-committed
  end
 end end
 return total,reserved,available
end
local function orderWares(set)local a,seen={},{};for _,id in ipairs(Catalog.storeMenu)do if set[id]then a[#a+1]=id;seen[id]=true end end;for _,id in ipairs(keys(set))do if not seen[id]then a[#a+1]=id end end;return a end
local function costs(t)local a={};for _,id in ipairs(orderWares(t or{}))do a[#a+1]=name('wares',id)..' '..tostring(t[id])end;return #a>0 and table.concat(a,' · ')or'无需材料'end
local function schoolFeeText()
 local fee=(D.chinese or{}).schoolFee or{ware='wtCopper',amount=10}
 return costs({[fee.ware]=fee.amount})
end
local function mercenaryFeeText(def)
 if not def.mercenaryCost then return'价格暂不可用'end
 local fee={};for ware,amount in pairs(def.mercenaryCost)do local coin=ware=='wtGold'and'wtCopper'or ware;fee[coin]=(fee[coin]or 0)+amount*(ware=='wtGold'and((D.chinese or{}).townHallCoinMultiplier or 10)or 1)end
 return costs(fee)
end
local function add(m,kind,x,y,w,h)local a={kind=kind,x=x,y=y,w=w,h=h};m.nodes[#m.nodes+1]=a;return a end
local function panel(m,x,y,w,h,style)local a=add(m,'panel',x,y,w,h);a.color=style or P.panel;return a end
local function block(m,x,y,w,h)local a=add(m,'block',x,y,w,h);a.action={ui='consume'};a.enabled=true;m.hits[#m.hits+1]=a;return a end
local function label(m,x,y,w,text,size,tone,h)local a=add(m,'label',x,y,w,h or 22);a.text=tostring(text or'');a.size=size or 14;a.color=tone or P.text;return a end
local function icon(m,id,x,y,size)local a=add(m,'icon',x,y,size,size);a.iconId=id;return a end
local function button(m,x,y,w,h,text,action,enabled,active,role)local a=add(m,'button',x,y,w,h or 48);a.text=text;a.action=action;a.enabled=enabled==true;a.active=active;a.role=role;a.size=15;m.hits[#m.hits+1]=a;return a end
local function lines(m,x,y,w,value,size,tone,maxRows)local a=chars(value);local per=math.max(4,math.floor(w/(size or 14)));for row=1,math.min(maxRows or 2,math.ceil(#a/per))do label(m,x,y+(row-1)*((size or 14)+5),w,table.concat(a,'',(row-1)*per+1,math.min(#a,row*per)),size,tone)end end
local function inside(a,x,y)return x>=a.x and y>=a.y and x<a.x+a.w and y<a.y+a.h end
local function chooseBuilding(w,s,kind)local b=(w.buildings or{})[s.trainingBuildingId or s.selectedBuildingId];if b and b.type==kind and(b.team or'player')=='player'and b.state=='complete'then return b end;for _,id in ipairs(keys(w.buildings))do b=w.buildings[id];if b.type==kind and(b.team or'player')=='player'and b.state=='complete'then return b end end end
local function fieldHouse(w,s,kind)local house=kind=='wine'and'htVineyard'or'htFarm';local b=(w.buildings or{})[s.selectedBuildingId];if b and b.state=='complete'and(b.team or'player')=='player'and b.type==house then return b end;for _,id in ipairs(keys(w.buildings))do b=w.buildings[id];if b.state=='complete'and(b.team or'player')=='player'and b.type==house then return b end end end
local function page(m,s,key,items,body,cols,rowHeight,render)
 local gap=6;cols=math.max(1,math.min(cols,math.floor((body.w+gap)/126)));local rows=math.max(1,math.floor((body.h+gap)/(rowHeight+gap)));local capacity=cols*rows;local count=math.max(1,math.ceil(#items/capacity));local current=clamp(num((s.pages or{})[key])>0 and s.pages[key]or 1,1,count);local first=(current-1)*capacity+1;local cw=(body.w-(cols-1)*gap)/cols
 for i=first,math.min(#items,first+capacity-1)do local k=i-first;render(items[i],body.x+(k%cols)*(cw+gap),body.y+math.floor(k/cols)*(rowHeight+gap),cw,rowHeight,i)end
 local p=m.panelRect;local yy=p.y+p.h-48;button(m,p.x+8,yy,48,48,'‹',{ui='page',panel=key,value=current-1},current>1,false,'previousPage');local a=label(m,p.x+64,yy+12,p.w-128,(#items==0 and'暂无条目'or(#items..'项 · '..current..' / '..count)),12,P.muted);a.align='center';button(m,p.x+p.w-56,yy,48,48,'›',{ui='page',panel=key,value=current+1},current<count,false,'nextPage');m.page={key=key,current=current,count=count,capacity=capacity}
end
local function bodyRect(m,toolbar)local p=m.panelRect;local y=p.y+48+(toolbar and 48 or 0)+4;return{x=p.x+12,y=y,w=p.w-24,h=p.y+p.h-56-y}end
local function title(m,value,sub)local p=m.panelRect;label(m,p.x+14,p.y+4,p.w-88,short(value,math.max(5,math.floor((p.w-88)/18))),18);if sub then label(m,p.x+14,p.y+27,p.w-88,sub,11,P.muted,18)end;button(m,p.x+p.w-56,p.y,48,48,'×',{ui='closePanel'},true,false,'closePanel')end
local function toolTabs(m,rows,current)local p=m.panelRect;local width=(p.w-24-(#rows-1)*6)/#rows;for i,r in ipairs(rows)do button(m,p.x+12+(i-1)*(width+6),p.y+48,width,48,r.text,r.action,r.enabled~=false,r.id==current,r.role or'sectionTab')end end
local function buildPanel(m,w,s)
 local p=m.panelRect;local category=s.buildCategory or'basic';local catName='基础';for _,c in ipairs(H.CATEGORIES)do if c.id==category then catName=c.name end end
 local compact=true;local farm=fieldHouse(w,s,'wheat');local vineyard=fieldHouse(w,s,'wine')
 title(m,'营建 · '..catName,'选择设施后，在地图确认位置')
 local rows={{id='category',role='categoryPicker',text='分类',action={ui='categoryPicker'}},{id='roads',role='roadMode',text='道路',action={ui='roadTools'}},{id='wheat',role='wheatField',text='麦田',action={ui='fieldMode',buildingId=farm and farm.id,fieldKind='wheat'},enabled=farm~=nil},{id='wine',role='wineField',text='葡萄田',action={ui='fieldMode',buildingId=vineyard and vineyard.id,fieldKind='wine'},enabled=vineyard~=nil}}
 toolTabs(m,rows,s.categoryPicker and'category')
 if s.categoryPicker then page(m,s,'categories',H.CATEGORIES,bodyRect(m,true),2,48,function(c,x,y,ww,hh)button(m,x,y,ww,hh,c.name,{ui='buildCategory',value=c.id},true,c.id==category,'category')end);return end
 local list={};if category=='basic'then for _,id in ipairs(BASIC_ORDER)do list[#list+1]=id end else for _,id in ipairs(Catalog.buildMenu)do if CATEGORY[id]==category then list[#list+1]=id end end end
 page(m,s,'build.'..category,list,bodyRect(m,true),p.w>=620 and 3 or 2,72,function(id,x,y,ww,hh)
  local def=D.houses[id];local unlocked,required=Commands.Unlocked(w,id);local available=def and type(def.cost)=='table'and unlocked
  local reason;if not unlocked then reason='先完成：'..name('houses',required)elseif not def or not def.cost then reason='材料信息暂不可用'end
  local b=button(m,x,y,ww,hh,name('houses',id),{ui='buildType',houseType=id},available,false,'buildCard');b.align='left';b.size=15;b.sub=def and def.cost and costs(def.cost)or'材料暂不可用';b.third=reason or((Descriptions[id]or{})[2]or('占地 '..def.width..'×'..def.height));b.thirdColor=available and P.muted or P.red;b.disabledAction={ui='panelHint',text=reason or'暂不可用'};b.houseType=id;b.category=category
 end)
end
local function stockPanel(m,w,s)
 local inventory,reserved,available=stock(w);local selected=s.stockWare;local transit=0
 for _,u in pairs(w.units or{})do if (u.team or'player')=='player'and u.carry and(not selected or u.carry.ware==selected)then transit=transit+num(u.carry.quantity)end end
 title(m,'全村物资',selected and(name('wares',selected)..'：可用 '..num(available[selected])..' · 运输中 '..transit)or'已分配及在途不计可用')
 local set={};for _,id in ipairs(Catalog.storeMenu)do set[id]=true end;for id in pairs(inventory)do set[id]=true end
 page(m,s,'stock',orderWares(set),bodyRect(m,false),m.panelRect.w>=620 and 4 or 3,72,function(id,x,y,ww,hh)
  local a=button(m,x,y,ww,hh,name('wares',id),{ui='stockWare',ware=id},true,id==selected,'stockCard');a.iconId=id;a.sub='可用 '..num(available[id]);a.third='实存 '..num(inventory[id])..' · 占用 '..(num(inventory[id])-num(available[id]));a.size=13;a.ware=id;a.quantity=num(available[id]);a.totalQuantity=num(inventory[id]);a.available=num(available[id]);a.reserved=num(reserved[id])
 end)
end
local function combatInfo(u)local def=D.units[u.type]or{};local stat=def.combat or{};local maximum=stat.hp;local ticks=stat.attackTicksByDirection and stat.attackTicksByDirection[u.direction or'S'];local ready=SOLDIERS[u.type]and maximum~=nil and stat.attack~=nil and stat.defence~=nil and ticks~=nil;if u.type=='utBowman'or u.type=='utCrossbowman'or u.type=='utRogue'then ready=ready and num(stat.rangeMax)>0 end;return maximum,ready end
local function trainingList(mode)return mode=='barracks'and Catalog.barracksMenu or mode=='townhall'and Catalog.townHallMenu or Catalog.schoolMenu end
local function retrainingPanel(m,w,s,b,body)
 local people={};for _,id in ipairs(keys(w.units))do local u=w.units[id];local d=D.units[u.type]or{};if u.alive and(u.team or'player')=='player'and d.schoolTrainable and not d.isSoldier and d.kind~='animal'and u.type~='utRecruit'then people[#people+1]=u end end
 local selected=(w.units or{})[s.retrainingUnitId]
 if not selected then
  page(m,s,'retraining.people',people,body,3,72,function(u,x,y,ww,hh)local a=button(m,x,y,ww,hh,name('units',u.type)..' #'..u.id,{ui='retrainingUnit',unitId=u.id},true,false,'retrainingResident');a.sub=Status.Unit(w,u);a.third=u.retraining and'已有转职安排'or'选择此人';a.size=13 end);return
 end
 if selected.retraining then
  lines(m,body.x,body.y,body.w,Status.Unit(w,selected),14,P.gold,2)
  button(m,body.x,body.y+52,body.w,48,'取消转职（未开训可退学费）',{kind='cancelRetraining',unitId=selected.id},true,false,'cancelRetraining');return
 end
 local fee=num(((D.chinese or{}).retrainFee or{}).amount or 5)
 local choices={};for _,id in ipairs(Catalog.schoolMenu)do local d=D.units[id]or{};if d.schoolTrainable and not d.isSoldier and d.kind~='animal'and id~='utRecruit'and id~=selected.type then choices[#choices+1]=id end end
 local destination=s.retrainingType;local yy=body.y
 button(m,body.x,yy,110,48,'← 换一位',{ui='retrainingUnit'},true,false,'retrainingBack')
 label(m,body.x+120,yy+1,body.w-120,name('units',selected.type)..' #'..selected.id..' → '..(destination and name('units',destination)or'选择新职业'),14)
 label(m,body.x+120,yy+24,body.w-120,'半价铜板 '..fee..' · 先忙完交接 → 步行到署 → 排队',11,P.gold)
 if destination then
  button(m,body.x,yy+52,body.w,48,'确认转职：'..name('units',destination)..' · 铜板 '..fee,{kind='retrainUnit',buildingId=b and b.id,unitId=selected.id,unitType=destination},b~=nil and not selected.retraining and Treasury.Available(w)>=fee,false,'confirmRetraining')
 end
 if destination then return end
 local offset=56;local area={x=body.x,y=yy+offset,w=body.w,h=body.h-offset}
 page(m,s,'retraining.types',choices,area,3,56,function(id,x,y,ww,hh)local a=button(m,x,y,ww,hh,name('units',id),{ui='retrainingType',unitType=id},true,id==destination,'retrainingProfession');a.sub='铜板 '..fee..' · 原招工价一半';a.size=13 end)
end
local ARMY_CLASSES={{id='all',text='全部兵种'},{id='melee',text='近战步兵'},{id='antiHorse',text='长兵部队'},{id='ranged',text='弓弩部队'},{id='mounted',text='骑兵部队'}}
local ARMY_CLASS_NAME={melee='近战',antiHorse='长兵',ranged='弓弩',mounted='骑兵'}
local ARMY_STATE={ready='待命',marching='行军',engaging='交战',holding='固守',regrouping='整队',empty='已散'}
local function selectedTroops(w,s)
 local ids,seen={},{}
 for _,id in ipairs(s.selectedUnits or{})do local u=(w.units or{})[id]
  if u and u.alive and SOLDIERS[u.type]and(u.team or'player')=='player'and not seen[id]then seen[id]=true;ids[#ids+1]=id end
 end
 table.sort(ids);return ids,seen
end
local function armyPanel(m,w,s)
 local p=m.panelRect;local ids,active=selectedTroops(w,s);local filter=s.armyFilter or'all';local groupView=s.armyView~='units'
 local troops={};for _,id in ipairs(keys(w.units))do local u=w.units[id]
  if u.alive and SOLDIERS[u.type]and(u.team or'player')=='player'and(filter=='all'or Formation.Class(u)==filter)then troops[#troops+1]=u end
 end
 title(m,'军队 · 已选 '..#ids..' 人',s.armyOrderMode=='attackMove'and'当前：攻击前进 · 点地图下令'or'选兵后点军令；可逐个加选或选择整队')
 toolTabs(m,{{role='armyFilterPicker',text='筛选',action={ui='armyFilterPicker'}},{role='selectArmy',text='全选',action={ui='selectArmy',class=filter}},{role='clearArmy',text='清空',action={ui='clearArmy'},enabled=#ids>0},{role='formationPanel',text='军令',action={ui='formationPanel'},enabled=#ids>0}},'army')
 local body=bodyRect(m,true)
 if s.armyPicker then
  local choices={};for _,row in ipairs(ARMY_CLASSES)do choices[#choices+1]={text=row.text,action={ui='armyFilter',value=row.id},active=filter==row.id and not groupView}end
  choices[#choices+1]={text='按队伍选择',action={ui='armyView',value='groups'},active=groupView}
  choices[#choices+1]={text='逐个选择士兵',action={ui='armyView',value='units'},active=not groupView}
  choices[#choices+1]={text='返回招工',action={ui='trainingMode',value='school'}}
  page(m,s,'army.filters',choices,body,2,52,function(row,x,y,ww,hh)button(m,x,y,ww,hh,row.text,row.action,true,row.active,'armyFilter')end);return
 end
 if #troops==0 then lines(m,body.x,body.y,body.w,'暂无符合条件的士兵。先在工曹署招募新兵，再到兵营装备。',14,P.muted,3);return end
 if groupView then
  local rows,loose={},{ }
  for _,u in ipairs(troops)do
   local group=u.squadId and(w.squads or{})[u.squadId]
   local key=group and('squad:'..group.id)or('loose:'..u.type)
   if not loose[key]then loose[key]={group=group,kind=u.type,ids={}};rows[#rows+1]=loose[key]end
   loose[key].ids[#loose[key].ids+1]=u.id
  end
  page(m,s,'army.groups.'..filter,rows,body,2,76,function(row,x,y,ww,hh)
   local all=true;for _,id in ipairs(row.ids)do if not active[id]then all=false;break end end
   local group=row.group;local a=button(m,x,y,ww,hh,(group and('队伍 #'..group.id)or name('units',row.kind))..' · '..#row.ids..' 人',{ui='toggleSquad',unitIds=row.ids},true,all,'squadCard')
   a.size=14;a.sub=group and((ARMY_CLASS_NAME[group.class or Formation.Class(w.units[row.ids[1]])]or'部队')..' · '..(ARMY_STATE[group.state]or'待命')..' · '..group.width..'列×'..math.ceil(#row.ids/group.width)..'排')or((ARMY_CLASS_NAME[Formation.Class(w.units[row.ids[1]])]or'士兵')..' · 新兵待入队')
   a.third=all and'已选中 · 再点移出'or'点选整队，可同时选多队'
  end);return
 end
 page(m,s,'army.units.'..filter,troops,body,p.w>=620 and 4 or 3,72,function(u,x,y,ww,hh)
  local maximum,ready=combatInfo(u);local a=button(m,x,y,ww,hh,name('units',u.type)..' #'..u.id,{ui='toggleTroop',unitId=u.id},true,active[u.id],'unitCard')
  a.size=14;a.sub='生命 '..tostring(u.hp or'—')..(maximum and(' / '..maximum)or'')..(u.squadId and(' · 队伍'..u.squadId)or'')
  a.third=(ARMY_CLASS_NAME[Formation.Class(u)]or'士兵')..' · '..(active[u.id]and'已选中'or ready and'点选加入指挥'or'暂不能战斗');a.thirdColor=ready and P.green or P.red
 end)
end
local function peoplePanel(m,w,s)
 local p=m.panelRect;local army=s.peoplePage=='army';local mode=s.trainingMode or'school';local kinds={school='htSchool',barracks='htBarracks',townhall='htTownHall'};if mode=='retraining'then mode='school'end;if not kinds[mode]then mode='school'end
 local compact=m.height<384 or p.w<500;local tabs={};for _,v in ipairs({{'school','工曹署'},{'retraining','转职'},{'barracks','兵营'},{'townhall','府衙'},{'army','军队'}})do tabs[#tabs+1]={id=v[1],text=v[2],action=v[1]=='army'and{ui='peoplePage',value='army'}or{ui='trainingMode',value=v[1]}}end
 if compact and s.peoplePicker then title(m,'居民与军队','选择招工地点，或进入部队指挥');page(m,s,'people.sections',tabs,bodyRect(m,false),3,48,function(row,x,y,ww,hh)button(m,x,y,ww,hh,row.text,row.action,true,false,'peopleSection')end);return end
 local pop,byType=population(w);local b=chooseBuilding(w,s,kinds[mode]);local closeX=p.x+p.w-56;local body=bodyRect(m,true)
 if army then
  armyPanel(m,w,s);return
 end
 local queue=b and(#(b.queue or{})+(b.schoolJob and 1 or 0))or 0
 title(m,({school='工曹署',barracks='兵营',townhall='府衙'})[mode],'人口 '..pop..' · 队列 '..queue..(b and' · 已建成'or' · 尚未建成'))
 local sources={};local index=1;for _,id in ipairs(keys(w.buildings))do local bb=w.buildings[id];if bb.type==kinds[mode]and(bb.team or'player')=='player'and bb.state=='complete'then sources[#sources+1]=bb;if b and bb.id==b.id then index=#sources end end end
 local nextId=#sources>0 and sources[index%#sources+1].id or nil
 toolTabs(m,{{role='peoplePicker',text=(s.trainingMode=='retraining'and'转职'or'招工')..'（切换）',action={ui='peoplePicker'}},{role='trainingSource',text='换一座',action={ui='trainingBuilding',buildingId=nextId},enabled=#sources>1}},mode)
 if s.trainingMode=='retraining'then retrainingPanel(m,w,s,b,body);return end
 local cap=b and Economy.Capabilities(w,b)or{};local can=b and b.state=='complete'and b.enabled~=false and cap[mode=='townhall'and'townHall'or mode]
 page(m,s,'people.'..mode,trainingList(mode),body,p.w>=620 and 4 or 3,72,function(id,x,y,ww,hh)
  local def=D.units[id]or{};local full=mode=='school'and queue>=num(D.constants.schoolQueueMax);local supported=mode=='school'and def.schoolTrainable or mode=='barracks'and def.equipment~=nil and def.baseRecruit~=nil or mode=='townhall'and def.mercenaryCost~=nil
  local a=button(m,x,y,ww,hh,'招募 '..name('units',id),{kind='queueUnit',buildingId=b and b.id,unitType=id},can and supported and not full and(mode~='school'or Treasury.Available(w)>=10),false,'trainingCard');a.size=14;a.sub=mode=='school'and schoolFeeText()or mode=='barracks'and(def.equipment and costs(def.equipment)or'装备暂不可用')or mercenaryFeeText(def);a.third='现有 '..(byType[id]or 0)..' · '..(not b and'先建成建筑'or full and'队列已满'or not a.enabled and'暂不可用'or'点此查看并确认');a.disabledAction={ui='panelHint',text=not b and('先建成'..name('houses',kinds[mode]))or full and'工曹署训练队列已满。'or'当前无法安排训练。'}
 end)
end
local function unitPanel(m,w,s,u)
 local p=m.panelRect;local maximum,ready=combatInfo(u);local states={idle='待命',walking='行走',working='工作中',returning='返回工房',seekingFood='寻找食物',eating='正在就餐',barracks='等待装备',fighting='战斗中',dead='已死亡'}
 title(m,name('units',u.type)..' #'..u.id,(u.team=='enemy'and'敌方单位 · 'or'己方单位 · ')..Status.Unit(w,u))
 local body=bodyRect(m,false);local width=(body.w-12)/3
 for i,row in ipairs({{'生命',tostring(u.hp or'—')..(maximum and(' / '..maximum)or'')},{'饱食',tostring(u.condition or'—')..' / '..tostring(D.constants.conditionMax)},{'位置',string.format('%.1f, %.1f',u.x or 0,u.y or 0)}})do local x=body.x+(i-1)*(width+6);panel(m,x,body.y,width,64,P.tile);label(m,x+10,body.y+6,width-20,row[1],12,P.muted);label(m,x+10,body.y+30,width-20,row[2],16,P.text)end
 if body.h>=124 then lines(m,body.x,body.y+74,body.w,SOLDIERS[u.type]and(ready and'选中士兵后，点地图移动，点敌军攻击。'or'此兵种暂不能战斗。')or(u.waitReason or'居民会按照岗位和村落需求自动工作。'),14,P.muted,2)end
 button(m,p.x+12,p.y+p.h-48,p.w-24,48,SOLDIERS[u.type]and'打开部队指挥'or'查看居民与招工',{ui='peoplePage',value=SOLDIERS[u.type]and'army'or'training'},true,false,'openPeople')
end
local function wareNames(t)
 local a={};for _,id in ipairs(orderWares(t or{}))do a[#a+1]=name('wares',id)end;return table.concat(a,'、')
end
local function processRows(w,b,def)
 local description=Descriptions[b.type]or{'安居兴业，各尽其用。','道路须接通入口。'}
 local rows={{title=description[1],text=description[2]}}
 for _,recipe in ipairs(def.recipes or{})do
  local input=wareNames(recipe.inputs);local output=wareNames(recipe.outputs)
  if output~=''then rows[#rows+1]={title=(input~=''and input or def.gather and'就地采集'or'劳动')..' → '..output,text=def.needsPlayerOrder and'下达订单后开工。'or'原料与工人齐备后自动工作。'}end
 end
 if b.type=='htForesters'then rows[#rows+1]={title='护林育苗',text='在附近空地种树，为樵夫续养林木。'}end
 if b.type=='htInn' then local occupied=0;for _,id in pairs(b.eaters or{})do if (w.units or{})[id]and w.units[id].alive then occupied=occupied+1 end end;rows[#rows+1]={title='席位 '..occupied..' / '..(D.constants.innSeats or 6),text='饥饿居民沿路到店，凭现有餐食入席用餐。'}end
 if b.construction and(b.state=='planned'or b.state=='building')then rows[#rows+1]={title='施工用料',text=costs(b.construction.required)}end
 rows[#rows+1]={title='当前状态',text=Status.Building(w,b,def)}
 if def.worker and def.worker~='utNone'and b.type~='htSchool'then
  local count=0;local seen={};for id in pairs(b.workerIds or{})do if (w.units or{})[id]and w.units[id].alive then count=count+1;seen[id]=true end end;if b.workerId and not seen[b.workerId]and(w.units or{})[b.workerId]then count=count+1 end
  local maximum=1;rows[#rows+1]={title='岗位 · '..name('units',def.worker),text='在岗 '..count..' / '..maximum..(count<maximum and' · 有空缺，可在工曹署招募。'or' · 人手齐备。')}
 end
 return rows
end
local function detailPanel(m,w,s)
 local p=m.panelRect;local u=(w.units or{})[s.selectedUnitId];if u then unitPanel(m,w,s,u);return end
 local b=(w.buildings or{})[s.selectedBuildingId or s.selectedId];if not b or b.state=='destroyed'then title(m,'建筑详情','在地图上点选建筑');local r=bodyRect(m,false);lines(m,r.x,r.y,r.w,b and'建筑已经拆除。'or'关闭面板后，在地图上点选需要管理的建筑。',15,P.muted,2);return end
 if b.team=='enemy'then
  local visible=false;for _,cell in ipairs(require('sim.Navigation').Footprint(b))do if require('sim.Exploration').IsVisible(w,cell.x,cell.y)then visible=true;break end end
  local faction='敌方据点';for _,camp in ipairs((w.exploration or{}).camps or{})do if camp.id==b.campId then faction=camp.faction or faction;break end end
  title(m,'敌方 · '..name('houses',b.type),visible and(faction..' · 无法管理')or'尚未发现此建筑')
  local r=bodyRect(m,false);if not visible then return end
  local maximum=require('sim.BuildingCombat').MaxHP(b);local hp=b.hp or maximum
  label(m,r.x,r.y,r.w,'耐久 '..num(hp)..' / '..maximum,18,P.red)
  local roles={htStore='仓储与物资周转',htSchool='训练新兵',htBarracks='消耗装备招募士兵',htInn='为据点人员供应食物',htFarm='种植谷物',htMill='将谷物磨成面粉',htBakery='烤制炊饼',htWoodcutters='砍伐有限林木',htSawmill='将原木锯成木板',htCoalMine='开采煤炭',htIronMine='开采铁矿',htIronSmithy='冶炼铁料',htWeaponWorkshop='制作木制武器',htWeaponSmithy='锻造铁制武器',htArmorSmithy='锻造护甲'}
  local effects={htStore='摧毁仓库会损失其中物资，切断据点仓储周转。',htSchool='摧毁学校会阻断据点新增劳力。',htBarracks='摧毁兵营会阻断据点招募增援。',htInn='摧毁酒馆会切断据点供餐，削弱持续生产与军队补给。'}
  local role=roles[b.type]or name('houses',b.type)
  lines(m,r.x,r.y+30,r.w,'据点职责：'..tostring(role),14,P.text,2)
  lines(m,r.x,r.y+64,r.w,b.destroyEffectText or effects[b.type]or'摧毁后停止此建筑的生产，切断相应物资供应；库存随建筑损失。',13,P.muted,2)
  local text=costs(b.inventory or{});label(m,r.x,r.y+r.h-74,r.w,short('敌方库存：'..(next(b.inventory or{})and text or'无'),math.floor(r.w/13)),13,P.gold)
  button(m,r.x,r.y+r.h-48,r.w,48,'进攻此建筑',{ui='attackEnemyBuilding',buildingId=b.id},true,false,'attackEnemyBuilding');return
 end
 local def=D.houses[b.type]or{};local mode=s.detailMode or'process'
 if b.type=='htMoneyHouse'and mode=='process'then mode='exchange'end
 local tabs=b.type=='htSchool'and{}or{{id='process',text=b.type=='htInn'and'供餐'or'用途',action={ui='detailMode',value='process'}}}
 local function tab(id,text,action)tabs[#tabs+1]={id=id,text=text,action=action or{ui='detailMode',value=id}}end
 if b.type=='htMoneyHouse'then tab('exchange','买卖物资')end
 if b.type=='htSchool'then
  tab('residents','居民');tab('training','招工',{ui='openTraining',buildingId=b.id,mode='school'});tab('transfers','转职',{ui='openTraining',buildingId=b.id,mode='retraining'})
 else
  if next(def.inputs or{})or next(def.outputs or{})or def.inventory or next(b.inventory or{})then tab('goods',b.type=='htInn'and'备粮'or'库存')end
  if b.type=='htStore'or def.needsPlayerOrder or def.requiresPlayerOrder then tab('orders',b.type=='htStore'and'目标库存'or'生产订单')end
  if b.type=='htBarracks'or b.type=='htTownHall'then tab('training','招募',{ui='openTraining',buildingId=b.id,mode=b.type=='htBarracks'and'barracks'or'townhall'})end
  tab('overview','管理')
 end
 local valid=false;local modeText;for _,t in ipairs(tabs)do if t.id==mode then valid=true;modeText=t.text end end;if not valid then mode=tabs[1].id;modeText=tabs[1].text end
 local compact=true
 local subtitle=b.type=='htSchool'and Descriptions.htSchool[1]or Status.Building(w,b,def)
 if b.hp and b.hp<require('sim.BuildingCombat').MaxHP(b)then subtitle='耐久 '..b.hp..'/'..require('sim.BuildingCombat').MaxHP(b)..' · '..subtitle end
 title(m,name('houses',b.type),short(subtitle,28))
 if mode=='exchange'and not s.detailPicker then toolTabs(m,{{role='detailPicker',text='用途',action={ui='detailPicker'}},{id='sell',text='卖出',role='exchangeSell',action={ui='exchangeMode',value='sell'}},{id='buy',text='买入',role='exchangeBuy',action={ui='exchangeMode',value='buy'}}},s.exchangeMode or'sell') else toolTabs(m,{{role='detailPicker',text=modeText..'（切换）',action={ui='detailPicker'}}},mode)end
 local body=bodyRect(m,true)
 if s.detailPicker then page(m,s,'detail.sections',tabs,body,2,48,function(row,x,y,ww,hh)button(m,x,y,ww,hh,row.text,row.action,true,row.id==mode,'detailSection')end);return end
 if mode=='exchange'then
  local buying=s.exchangeMode=='buy';local rates=buying and Exchange.BuyRates or Exchange.Rates
  -- Trade mode controls share the section toolbar so short landscape screens retain full touch rows.
  local copper=Treasury.Available(w);local list=orderWares(rates)
  if not s.exchangeWare then
   label(m,body.x,body.y,body.w,buying and('可用铜板 '..copper..' · 买入存入本钱庄')or'全村未预约库存可卖 · 留足口粮',11,P.muted);body.y=body.y+24;body.h=body.h-24
   page(m,s,'exchange.'..(buying and'buy'or'sell'),list,body,m.panelRect.w>=620 and 3 or 2,64,function(id,x,y,ww,hh)
    local available=buying and math.min(999,math.floor(copper/rates[id]))or Exchange.Available(w,id)
    local a=button(m,x,y,ww,hh,name('wares',id),{ui='exchangeWare',ware=id},true,false,'exchangeWare');a.sub='每份 '..rates[id]..' 铜板 · '..(buying and'可买 'or'可卖 ')..available;a.ware=id;a.iconId=id
   end);return
  end
  local ware=s.exchangeWare;local rate=rates[ware]or 0;local available=buying and(rate>0 and math.floor(copper/rate)or 0)or Exchange.Available(w,ware);local maximum=math.min(999,available)
  local count=math.max(1,math.floor(num(s.exchangeCount)>0 and s.exchangeCount or 1));local can,why
  if buying then can,why=Exchange.CanBuy(w,b,ware,count)else can,why=Exchange.CanSell(w,b,ware,count)end
  button(m,body.x,body.y,104,48,'← 选物资',{ui='exchangeWare'},true,false,'exchangeBack')
  label(m,body.x+116,body.y+3,body.w-116,name('wares',ware)..' · '..rate..' 铜板/份',13,P.gold)
  label(m,body.x+116,body.y+27,body.w-116,buying and('可买 '..maximum..' · 入本钱庄')or('全村可卖 '..available),11,P.muted)
  local yy=body.y+48;local bw=(body.w-18)/4
  for i,row in ipairs({{'−',math.max(1,count-1)},{'+',math.max(1,math.min(maximum,count+1))},{'+10',math.max(1,math.min(maximum,count+10))},{buying and'最多'or(available>999 and'最多999'or'全部'),math.max(1,maximum)}})do button(m,body.x+(i-1)*(bw+6),yy,bw,48,row[1],{ui='exchangeCount',count=row[2]},true,false,'exchangeQuantity')end
  local kind=buying and'buyResource'or'sellResource'
  local text=buying and('买入 '..count..' 份 · 花 '..(count*rate)..' 铜板')or('卖出 '..count..' 份 → '..(count*rate)..' 铜板')
  local a=button(m,body.x,yy+48,body.w,48,text,{kind=kind,buildingId=b.id,ware=ware,count=count},can,false,kind);a.disabledAction={ui='panelHint',text=why};return
 end
 if mode=='residents'then
  local pop,counts=population(w);local items={};for _,id in ipairs(keys(counts))do items[#items+1]=id end
  label(m,body.x,body.y,body.w,'全村居民 '..pop,15,P.gold);body.y=body.y+28;body.h=body.h-28
  page(m,s,'residents',items,body,3,56,function(id,x,y,ww,hh)panel(m,x,y,ww,hh,P.tile);label(m,x+8,y+6,ww-16,name('units',id),13);label(m,x+8,y+30,ww-16,counts[id]..' 人',14,P.gold)end);return
 end
 if mode=='process'then
  page(m,s,'detail.process.'..b.id,processRows(w,b,def),body,1,64,function(row,x,y,ww,hh)panel(m,x,y,ww,hh,P.tile);label(m,x+10,y+4,ww-20,row.title,13,P.gold);lines(m,x+10,y+27,ww-20,row.text,12,P.text,2)end);return
 end
 if mode=='overview'then
  local farm=b.type=='htFarm'or b.type=='htVineyard';local cols=farm and 3 or 2;local ww=(body.w-(cols-1)*6)/cols
  local canDemolish,demolishWhy=Commands.CanDemolish(w,b)
  button(m,body.x,body.y,ww,56,b.enabled==false and'恢复工作'or'暂停工作',{kind='setEnabled',buildingId=b.id,enabled=b.enabled==false},b.state=='complete',b.enabled~=false,'setEnabled');local dem=button(m,body.x+ww+6,body.y,ww,56,'拆除建筑',{ui='confirmDemolish',buildingId=b.id},canDemolish,false,'demolish');dem.danger=true;dem.disabledAction={ui='panelHint',text=demolishWhy};if farm then button(m,body.x+2*(ww+6),body.y,ww,56,'规划田地',{ui='fieldMode',buildingId=b.id,fieldKind=b.type=='htVineyard'and'wine'or'wheat'},b.state=='complete',false,'fieldMode')end
  local worker=(w.units or{})[b.workerId];button(m,body.x,body.y+62,body.w,48,'查看用途与岗位',{ui='detailMode',value='process'},true,false,'processInfo');label(m,p.x+14,p.y+p.h-36,p.w-28,'工人：'..(worker and name('units',worker.type)or'尚未配工'),13,P.muted)
  if body.h>=168 then local prod=b.production;local actual=prod and prod.totalDuration and prod.totalDuration>0 and clamp(num(prod.totalTicks)/prod.totalDuration,0,1)or b.state=='building'and clamp(num(b.progress),0,1)or nil;label(m,body.x,body.y+118,body.w,actual and('当前工序 '..math.floor(actual*100)..'%')or Status.Building(w,b,def),14,P.muted);if actual then local bar=add(m,'bar',body.x,body.y+146,body.w,8);bar.fraction=actual end end;return
 end
 if mode=='orders'then
  local seen={};if b.type=='htStore'then for _,id in ipairs(Catalog.storeMenu)do seen[id]=true end elseif def.needsPlayerOrder or def.requiresPlayerOrder then for id in pairs(def.outputs or{})do seen[id]=true end end;local list=orderWares(seen)
  if #list==0 then lines(m,body.x,body.y,body.w,'这座建筑按原料自动工作，不需要生产订单。',14,P.muted,2);return end
  page(m,s,'detail.orders.'..b.id,list,body,1,56,function(id,x,y,ww,hh)
   local targets=b.type=='htStore'and(b.stockTargets or{})or(b.orders or{});local default=b.type=='htStore'and((D.chinese or{}).defaultStoreTargets or{})[id]or nil;local automatic=b.type=='htStore'and targets[id]==nil and default==nil;local value=automatic and num(D.constants.MAX_WARES_ORDER)or num(targets[id]~=nil and targets[id]or default);panel(m,x,y,ww,hh,P.tile);label(m,x+10,y+4,ww-158,name('wares',id),15);label(m,x+10,y+29,ww-158,automatic and'目标：自动（默认）'or targets[id]==nil and b.type=='htStore'and('目标：'..value..'（默认）')or('数量：'..value),12,P.muted)
   local kind=b.type=='htStore'and'setStockTarget'or'setOrder';button(m,x+ww-108,y+4,48,48,'−',{kind=kind,buildingId=b.id,ware=id,count=math.max(0,value-1)},value>0,false,'orderMinus');button(m,x+ww-52,y+4,48,48,'+',{kind=kind,buildingId=b.id,ware=id,count=math.min(num(D.constants.MAX_WARES_ORDER),value+1)},value<num(D.constants.MAX_WARES_ORDER),false,'orderPlus')
  end);return
 end
 local set={};for id,q in pairs(b.inventory or{})do if num(q)>0 and (b.state~='complete' or (id~='wtTimber' and id~='wtStone') or (def.inputs or{})[id] or (def.outputs or{})[id] or def.inventory and def.inventory.kind=='store')then set[id]=true end end;if def.inventory then for _,id in ipairs(def.inventory.acceptedWares or{})do set[id]=true end end;for id in pairs(def.inputs or{})do set[id]=true end;for id in pairs(def.outputs or{})do set[id]=true end;local list=orderWares(set);if #list==0 then label(m,body.x,body.y,body.w,'当前没有存货。',15,P.muted);return end
 page(m,s,'detail.goods.'..b.id,list,body,p.w>=620 and 4 or 3,72,function(id,x,y,ww,hh)panel(m,x,y,ww,hh,P.tile);icon(m,id,x+8,y+5,20);label(m,x+34,y+5,ww-42,name('wares',id),13);local capacity=(def.outputs or{})[id]or(def.inputs or{})[id];label(m,x+8,y+27,ww-16,tostring(num((b.inventory or{})[id]))..(capacity and(' / '..capacity)or''),18,P.gold);label(m,x+8,y+51,ww-16,'待入 '..num((b.reservedIn or{})[id])..' · 待出 '..num((b.reservedOut or{})[id]),10,P.muted)end)
end
local function goalsPanel(m,w,s)
 title(m,'村落目标','发展村落，也留意最新消息');local goals=w.goals or w.objectives or require('sim.Goals').Describe(w);local list={}
 for _,id in ipairs(keys(goals))do local g=goals[id];list[#list+1]={text=message(g),done=type(g)=='table'and g.done}end
 for i=#(w.messages or{}),math.max(1,#(w.messages or{})-12),-1 do list[#list+1]={text=message(w.messages[i]),notice=true}end
 if #list==0 then list[1]={text='当前没有额外目标。'}end
 page(m,s,'goals',list,bodyRect(m,false),1,64,function(row,x,y,ww,hh)panel(m,x,y,ww,hh,P.tile);label(m,x+10,y+4,ww-20,row.notice and'村落消息'or row.done and'已完成'or'进行中',11,row.done and P.green or P.gold);lines(m,x+10,y+26,ww-20,row.text,13,P.text,2)end)
end
local function menuPanel(m,w,s)
 local help=s.tab=='help';title(m,help and'触控指南'or'游戏菜单',help and'横屏游玩 · 拖动与点按'or short(s.archiveStatus or s.cloudStatus or('边疆开拓 · '..Difficulty.Label(w)..' · 存档 '..tostring((s.cloudInfo or{}).slot or 1)..' · 自动保存'),25))
 if help then local rows={'平时单指拖动地图，双指平移和缩放。','建造：选择建筑，拖到目标位置，再点确认。','道路与田地：单指连续划格，确认整批规划。','军队：选中士兵，点地移动，点敌兵攻击。','点建筑打开详情，暂停、订单与训练都在这里。'};page(m,s,'help',rows,bodyRect(m,false),1,56,function(value,x,y,ww,hh)panel(m,x,y,ww,hh,P.tile);lines(m,x+10,y+7,ww-20,value,13,P.text,2)end);return end
 local smooth=s.powerMode=='smooth';local measured=s.displayFps and(' · 当前'..s.displayFps)or' · 点此切换'
 local saveText=s.cloudSaveQueued and'已排队保存'or s.archiveBusy and s.autosaving and'保存最新进度'or'立即保存本机'
 local saveHint=s.cloudSaveQueued and'完成后补存最新进度'or s.archiveBusy and s.autosaving and'可点击合并保存当前进度'or'保存到当前存档'
 local canSave=not s.cloudTransition and not s.renameBusy and(not s.archiveBusy or s.autosaving==true)
 local canSwitch=not s.archiveBusy and not s.cloudSaveQueued
 local entries={{'性能诊断','tab','查看实际帧率与实际倍速','diagnostics'},{'本机存档','chooseLoadSlot','查看已创建的本机存档',nil,canSwitch},{saveText,'save',saveHint,nil,canSave},{'新开局','chooseNewSlot','选择难度，新建独立存档',nil,canSwitch},{smooth and'画面：流畅'or'画面：均衡','powerMode',(smooth and'目标60帧'or'目标30帧')..measured,smooth and'balanced'or'smooth'},{'返回标题','startMenu','进度保存在当前设备'},{'操作说明','help','查看触控与规划方法'},{'回到地图','closePanel','继续当前村落'}}
 page(m,s,'menu',entries,bodyRect(m,false),3,56,function(row,x,y,ww,hh)local a=button(m,x,y,ww,hh,row[1],{ui=row[2],value=row[4],tab=row[2]=='tab'and row[4]or nil},row[5]~=false,false,'menuAction');a.sub=row[3];a.size=14 end)
end
local function diagnosticPanel(m,w,s)
 title(m,'性能诊断',s.performanceRecording and'正在采集 · 返回地图操作即可'or'最近一次记录')
 local body=bodyRect(m,false);local p=s.performance
 local rows={}
 if p then
  rows={{title=string.format('目标 %.0f 倍 · 实际 %.2f 倍',p.request,p.actual),text=string.format('画面 %.1f 帧／秒 · 采样 %.1f 秒',p.fps,p.seconds)},
   {title='更新与绘制',text=string.format('更新：平均 %.1fms / 峰值 %.1fms',p.updateMean,p.updateMax),line2=string.format('绘制：平均 %.1fms / 峰值 %.1fms',p.renderMean,p.renderMax)},
   {title='采样状态',text=(p.phase=='paused'and'暂停'or p.phase=='camera'and'拖动或缩放中'or'运行中')..' · 人物 '..p.units..' · 建筑 '..p.buildings}}
 else rows={{title='等待采样',text='返回地图运行约五秒，再打开此页。切换倍速前后的记录会分别保留。'}}end
 rows[#rows+1]={title='如何复测',text='先以1倍运行，再切4倍；期间拖动、缩放。最后复制记录发给开发者。'}
 page(m,s,'diagnostics',rows,{x=body.x,y=body.y,w=body.w,h=math.max(64,body.h-52)},1,64,function(row,x,y,ww,hh)panel(m,x,y,ww,hh,P.tile);label(m,x+8,y+4,ww-16,row.title,13,P.gold);if row.line2 then label(m,x+8,y+26,ww-16,row.text,11,P.text,16);label(m,x+8,y+43,ww-16,row.line2,11,P.text,16)else lines(m,x+8,y+26,ww-16,row.text,11,P.text,2)end end)
 local y=m.panelRect.y+m.panelRect.h-100;local bw=(body.w-6)/2
 button(m,body.x,y,bw,44,'采集30秒',{ui='performanceRecord'},true,false,'performanceRecord')
 button(m,body.x+bw+6,y,bw,44,'复制记录',{ui='performanceCopy'},p~=nil,false,'performanceCopy')
end
local function modal(m,titleText,value,confirm,cancel,canConfirm)
 block(m,0,0,m.width,m.height);panel(m,0,0,m.width,m.height,{12,19,16,210});local ww=math.min(400,m.width-32);local hh=196;local x=(m.width-ww)/2;local y=(m.height-hh)/2
 panel(m,x,y,ww,hh,P.head);label(m,x+16,y+14,ww-32,titleText,20);lines(m,x+16,y+54,ww-32,value,14,P.muted,3);local bw=(ww-40)/2;button(m,x+12,y+136,bw,48,'取消',cancel,true,false,'modalCancel');local b=button(m,x+28+bw,y+136,bw,48,'确认',confirm,canConfirm~=false,false,'modalConfirm');b.danger=confirm.kind=='demolish' or (confirm.ui=='dispatch' and confirm.command and (confirm.command.kind=='demolishRoad' or confirm.command.kind=='demolishField'))
end
local ROAD_TOOLS={{id='stone',name='石砖路',sub='无需材料 · 仍需工人施工'},{id='demolish',name='拆除道路',sub='划选已有道路并拆除'}}
local function roadPanel(m,w,s)
 title(m,'道路工具','选择工具，再在地图上划格并确认')
 page(m,s,'roads',ROAD_TOOLS,bodyRect(m,false),2,64,function(row,x,y,ww,hh)local a=button(m,x,y,ww,hh,row.name,{ui='roadMode',tool=row.id},true,false,'roadTool');a.sub=row.sub end)
end
local function roadDetailPanel(m,w,s)
 local t=s.selectedRoad;local r=t and(w.roads or{})[t.x..','..t.y]
 if not r then title(m,'道路','此处道路已移除');return end
 title(m,'石砖路','无需材料，营造匠铺设；连接各处入口，供居民和脚夫通行。')
 local body=bodyRect(m,false);local dem={kind='demolishRoad',x=t.x,y=t.y}
 local canDem,demWhy=Commands.CanRoadEdit(w,dem)
 local a=button(m,body.x,body.y,body.w,56,'拆除道路',dem,canDem,false,'demolishSelectedRoad');a.danger=true;a.disabledAction={ui='panelHint',text=demWhy}
end
local function fieldDetailPanel(m,w,s)
 local t=s.selectedField;local f=t and(w.fields or{})[t.x..','..t.y]
 if not f then title(m,'田地','此处田地已移除');return end
 title(m,f.kind=='wine'and'葡萄田'or'农田',f.state=='planned'and'已规划，等待工人开垦。'or'农户在此耕作；拆除后可重新规划用途。')
 local body=bodyRect(m,false);local command={kind='demolishField',x=t.x,y=t.y};local can,why=Commands.CanFieldEdit(w,command)
 local a=button(m,body.x,body.y,body.w,56,'拆除田地',command,can,false,'demolishSelectedField');a.danger=true;a.disabledAction={ui='panelHint',text=why}
end
local function formationPanel(m,w,s)
 local ids=selectedTroops(w,s);local first=(w.units or{})[ids[1]];local squad=first and(w.squads or{})[first.squadId];local width=squad and squad.width or math.max(1,math.ceil(math.sqrt(#ids)));local facing=squad and squad.facing or'S'
 local classes,groups,looseClasses={},{},{};local looseCount=0;for _,id in ipairs(ids)do local u=w.units[id];classes[Formation.Class(u)or'unknown']=true;if u.squadId then groups[u.squadId]=true else looseCount=looseCount+1;looseClasses[Formation.Class(u)or'unknown']=true end end
 local classCount,groupCount=0,0;for _ in pairs(classes)do classCount=classCount+1 end;for _ in pairs(groups)do groupCount=groupCount+1 end
 local formationCount=groupCount;for _ in pairs(looseClasses)do formationCount=formationCount+1 end;local independent=formationCount>1
 title(m,independent and('分'..formationCount..'队 · 已选'..#ids..'人')or(width..'列×'..math.ceil(#ids/width)..'排 · 已选'..#ids..'人'),independent and'各队独立排阵；同兵类可在「分合队」合并'or'同兵类可将新兵并入老队；点地图目的地执行军令')
 toolTabs(m,{{text='选择士兵',action={ui='peoplePage',value='army'},role='armyBack'},{text='行动',action={ui='armyCommandPage',value='orders'},id='orders'},{text='阵型',action={ui='armyCommandPage',value='formation'},id='formation'},{text='分合队',action={ui='armyCommandPage',value='groups'},id='groups'}},s.armyCommandPage or'orders')
 local rows={};local mode=s.armyCommandPage or'orders'
 if mode=='formation'then
  rows={{text='方阵 · 自动整阵',hint='一键展开为多列多排',action={kind='formation',unitIds=ids,width=math.max(1,math.ceil(math.sqrt(#ids))),facing=facing,square=true}},{text='收窄 · 减一列',hint='当前 '..width..'列×'..math.ceil(#ids/width)..'排',enabled=width>1,action={kind='formation',unitIds=ids,width=math.max(1,width-1),facing=facing}},{text='展开 · 加一列',hint='列越多，正面越宽、排数越少',enabled=width<#ids,action={kind='formation',unitIds=ids,width=math.min(#ids,width+1),facing=facing}}}
  for _,f in ipairs({'N','NE','E','SE','S','SW','W','NW'})do rows[#rows+1]={text=({N='北',NE='东北',E='东',SE='东南',S='南',SW='西南',W='西',NW='西北'})[f],action={kind='formation',unitIds=ids,width=width,facing=f},active=f==facing}end
 elseif mode=='groups'then
  rows={{text='拆分队伍',hint='拆出所选，或整队对半分',action={kind='splitSquad',unitIds=ids},enabled=groupCount==1 and squad~=nil and #Formation.Members(w,squad,true)>1},{text='新兵入队 / 合并',hint=classCount>1 and'先按兵类筛选，选同类新兵和老队'or'同类新兵与老队合成一队',action={kind='mergeSquads',unitIds=ids,targetSquadId=squad and squad.id},enabled=classCount==1 and #ids>1 and(groupCount>1 or looseCount>0)},{text='选择同类士兵',hint='筛选兵类后全选，再合并入队',action={ui='armyFilterPicker'}}}
 else
  rows={{text='行军',hint='点地图指定队伍目的地',action={ui='armyOrderMode',value='moveTroops'}},{text='攻击前进',hint='点地图推进，沿途接敌',action={ui='armyOrderMode',value='attackMove'}},{text='停止整队',hint='停止原令，重新排阵',action={kind='stop',unitIds=ids}},{text='就地固守',hint='守住阵位，限制追击',action={kind='hold',unitIds=ids}}}
 end
 page(m,s,'formation.'..mode,rows,bodyRect(m,true),mode=='formation'and 4 or 2,mode=='formation'and 48 or 72,function(row,x,y,ww,hh)
  local a=button(m,x,y,ww,hh,row.text,row.action,#ids>0 and row.enabled~=false,row.active,'formationControl');a.size=14;a.sub=row.hint
 end)
end
local function startPanel(m,w,s)
 block(m,0,0,m.width,m.height);panel(m,0,0,m.width,m.height,{19,31,26,245})
 local margin=math.max(20,math.floor(m.width*.06));local leftWidth=math.floor(m.width*.47)-margin;local right=math.floor(m.width*.51);local ww=m.width-right-margin
 local cy=m.height*.5
 label(m,margin,cy-94,leftWidth,'商人与骑士',math.min(34,m.width/22),P.gold,44)
 label(m,margin,cy-46,leftWidth,'边疆开拓',16,P.text,30)
 lines(m,margin,cy+2,leftWidth,'单人经营 · 建设与探索。从一座村落开始你的旅程',13,P.muted,3)
 label(m,margin,m.height-42,m.width-margin*2,'当前存档 '..tostring((s.cloudInfo or{}).slot or 1)..' · 保存在当前设备 · 最多六个存档',11,P.muted)
 local y=cy-96
 local info=s.cloudInfo or{};local checking=s.cloudChecking or info.state=='checking'
 local status=s.archiveStatus or s.cloudStatus
 if checking then status='正在检查本机存档…'end
 if not status or status==''then
  if info.state=='available'and info.exists then status=info.tick and('当前存档 '..tostring(info.slot or 1)..'：经营 '..math.floor(num(info.tick)/600)..' 分钟')or'当前存档已有进度，读取时校验'
  elseif info.state=='empty'then status='当前存档暂无进度'
  elseif info.state=='error'then status='本机检查失败，请重试'
  else status='本机状态尚未确认，请刷新' end
 end
 label(m,margin,cy+68,leftWidth,short(status,math.max(8,math.floor(leftWidth/11))),11,info.state=='error'and P.red or P.gold)
 local a=button(m,right,y,ww,56,'新游戏',{ui='chooseNewSlot'},not s.archiveBusy and s.canCreateSave~=false,false,'startNew');a.sub=s.canCreateSave==false and'已有六个存档，暂不能新建'or'选择难度，新建独立本机存档'
 local b=button(m,right,y+64,ww,56,'继续游戏',{ui='chooseLoadSlot'},not s.archiveBusy,false,'startContinue');b.sub='选择要继续的本机进度'
 local c=button(m,right,y+128,ww,56,'找回旧云档',{ui='openLegacyRecovery'},not s.archiveBusy,false,'legacyRecovery');c.sub='仅手动找回旧进度；日常使用本机存档'
 if s.archiveStatus and s.archiveStatus~=status then label(m,right,y+190,ww,short(s.archiveStatus,math.floor(ww/12)),11,P.gold,26)end
end
local function cloudSaveLabel(info)
 if info.state=='checking'then return'正在检查存档…'end
 if info.state=='error'then return'检查失败，请刷新'end
 if info.state=='empty'and not info.exists then return'新存档'end
 if info.exists then
  return'边疆开拓 · '..Difficulty.Label(info)..(info.tick and(' · '..math.floor(num(info.tick)/600)..'分')or'')
 end
 return'状态未确认，请刷新'
end
local function cloudSavesPanel(m,w,s)
 block(m,0,0,m.width,m.height);panel(m,0,0,m.width,m.height,P.ink)
 local x,top=20,80;local ww=m.width-40;local saves={}
 for _,info in ipairs(s.cloudSlots or{})do if info.exists==true then saves[#saves+1]=info end end
 label(m,x,10,ww-252,'本机存档',21,P.gold,30)
 button(m,m.width-244,10,112,44,'新游戏',{ui='chooseNewSlot'},not s.archiveBusy and s.canCreateSave~=false and #saves<6,false,'startNew')
 button(m,m.width-124,10,104,44,'返回',{ui='closeCloudSlots'},not s.archiveBusy,false,'closeCloudSlots')
 label(m,x,54,ww,#saves..' / 6 个存档 · 选择进度继续；新游戏先选择难度',11,P.muted,20)
 local gap=8;local cw=(ww-gap*2)/3;local ch=clamp((m.height-top-46)/2,88,102)
 if #saves==0 then lines(m,x,top,ww,'尚无本机存档。点击「新游戏」，选择难度开始经营。',15,P.muted,2)end
 for i,info in ipairs(saves)do
  local slot=info.slot;local col=(i-1)%3;local row=math.floor((i-1)/3);local xx=x+col*(cw+gap);local yy=top+row*(ch+gap)
  panel(m,xx,yy,cw,ch,P.panel)
  local current=s.hasSession==true and slot==(s.activeSlot or(s.cloudInfo or{}).slot)
  label(m,xx+10,yy+5,cw-20,short(info.name or ('存档 '..tostring(slot)),math.max(3,math.floor((cw-80)/15)))..(current and' · 当前'or''),15,P.gold,24)
  button(m,xx+cw-52,yy+ch-48,44,44,'改名',{ui='renameCloudSlot',slot=slot},not s.archiveBusy,false,'renameCloudSlot')
  label(m,xx+10,yy+26,cw-20,cloudSaveLabel(info),10,info.state=='error'and P.red or P.muted,14)
  button(m,xx+8,yy+ch-48,cw-68,44,'继续游戏',{ui='loadCloudSlot',slot=slot},not s.archiveBusy,false,'loadCloudSlot')
 end
 local status=s.archiveStatus or s.cloudStatus
 if status then label(m,x,m.height-25,ww,short(status,math.floor(ww/11)),11,P.gold,20)end
end
local function legacyRecoveryPanel(m,w,s)
 block(m,0,0,m.width,m.height);panel(m,0,0,m.width,m.height,P.ink)
 label(m,20,12,m.width-160,'找回旧云档',21,P.gold,30)
 button(m,m.width-124,10,104,44,'返回',{ui='closeLegacyRecovery'},not s.archiveBusy,false,'closeLegacyRecovery')
 label(m,20,54,m.width-40,'选择过去使用的旧云档编号，尝试复制到新本机存档；日常保存只写本机。',11,P.muted,20)
 local gap=8;local cw=(m.width-40-gap*2)/3;local hh=60
 for slot=1,6 do local xx=20+((slot-1)%3)*(cw+gap);local yy=84+math.floor((slot-1)/3)*(hh+gap)
  local a=button(m,xx,yy,cw,hh,'找回旧云档 '..slot,{ui='recoverLegacyCloud',slot=slot},not s.archiveBusy and s.canCreateSave~=false,false,'recoverLegacyCloud');a.sub='仅尝试找回，不代表已有进度'
 end
 label(m,20,m.height-40,m.width-40,short(s.archiveStatus or'找回后在本机存档列表继续游戏。',math.floor((m.width-40)/12)),12,P.gold,24)
end
local function difficultyPanel(m,w,s)
 block(m,0,0,m.width,m.height);panel(m,0,0,m.width,m.height,P.ink)
 local margin=16;local ww=m.width-margin*2
 label(m,margin,10,ww,'边疆开拓 · 选择难度',22,P.gold,30)
 label(m,margin,43,ww,'存档 '..tostring(s.pendingNewSlot or'')..' · 选择后确认开局',12,P.muted,22)
 local gap=8;local cw=(ww-gap)/2;local ch=56;local top=73
 for i,profile in ipairs(Difficulty.List())do
  local x=margin+((i-1)%2)*(cw+gap);local y=top+math.floor((i-1)/2)*(ch+gap)
  local a=button(m,x,y,cw,ch,profile.name,{ui='selectDifficulty',difficulty=profile.id},not s.archiveBusy and not s.difficultyBusy,s.pendingDifficulty==profile.id,'difficultyChoice');a.sub=profile.summary or profile.startSummary
 end
 local chosen=s.pendingDifficulty and Difficulty.Get(s.pendingDifficulty)
 local detail=chosen and((chosen.startSummary or chosen.summary or'')..' · '..(chosen.raidMinutes and('首次出兵：'..chosen.raidMinutes..'分钟（模拟时间）')or'无主动来袭'))or'请选择一个难度；确认后写入此新存档。'
 label(m,margin,top+ch*2+gap+6,ww,detail,11,P.muted,22)
 local bw=(ww-gap)/2;local y=m.height-56
 button(m,margin,y,bw,44,'返回',{ui='cancelDifficulty'},not s.archiveBusy and not s.difficultyBusy,false,'cancelDifficulty')
 button(m,margin+bw+gap,y,bw,44,'确认开局',{ui='confirmDifficulty'},s.pendingDifficulty~=nil and not s.archiveBusy and not s.difficultyBusy,false,'confirmDifficulty')
end
local function modeBar(m,w,s)
 local y=m.height-52;local painting=s.roadMode or s.fieldMode;local kind=s.buildType;local count=s.paintCount or #(s.paintTiles or{});local placement=s.placement
 local valid=(painting and count>0 and s.paintValid==true or not painting and placement and placement.valid==true)==true
 local titleText=painting and((s.roadMode and({stone='规划石砖路',demolish='拆除道路'})[s.roadTool or'stone']or(s.fieldKind=='wine'and'规划葡萄田'or'规划麦田'))..' · '..count..'格')or('放置'..name('houses',kind));local purpose=kind and (Descriptions[kind]or{})[2];local reason=painting and s.paintReason or placement and placement.reason
 if not reason or reason==''then reason=painting and(count==0 and'划过地图选格，完成后确认'or costs(s.paintCost or{}))or placement and('位置 '..tostring(placement.x)..','..tostring(placement.y)..' · '..costs(placement.cost or(D.houses[kind]or{}).cost or{}))or'拖动建筑选址，再点确认'end
 label(m,12,y+5,m.width-352,short(titleText..(purpose and(' · '..purpose)or''),math.max(8,math.floor((m.width-360)/16))),16);label(m,12,y+29,m.width-352,short(reason,math.max(8,math.floor((m.width-360)/12))),11,valid and P.muted or P.red);if painting then button(m,m.width-328,y+4,96,44,'撤销末格',{ui='undoPaint'},count>0,false,'undoPaint')end;button(m,m.width-228,y+4,96,44,'取消',{ui='cancelMode'},true,false,'cancelMode');button(m,m.width-124,y+4,112,44,painting and'确认规划'or'确认建造',{ui=painting and'confirmPaint'or'confirmPlacement'},valid,false,painting and'confirmPaint'or'confirmPlacement')
end
local function topAndBottom(m,w,s)

 local _,_,inv=stock(w);local pop=population(w);local food=0;for _,ware in ipairs((D.chinese or{}).foodWares or{'wtBread','wtCuredMeat','wtWine','wtSaltFish'})do food=food+num(inv[ware])end
 local rowX,rowY,rowWidth=m.topHudX,m.topHudY,m.topHudWidth
 local cw=(rowWidth-144)/5
 for i,r in ipairs({{'木',num(inv.wtTimber),'wtTimber'},{'石',num(inv.wtStone),'wtStone'},{'铜',num(inv.wtCopper),'wtCopper'},{'餐',food,nil},{'人',pop,'people'}})do
  local action=r[3]=='people'and{ui='tab',tab='people'}or{ui='tab',tab='stock',ware=r[3]};local a=button(m,rowX+4+(i-1)*cw,rowY,cw-2,44,tostring(r[2]),action,true,false,'resourceChip');a.size=13;a.resource=r[3];a.quantity=r[2];a.iconId=r[3]or'food';a.color=P.ink;a.visualHeight=28
 end
 local start=rowX+rowWidth-140
 local controls={{text=w.paused and'继续'or'暂停',action={ui='pause'},active=w.paused,role='pause'},{text=tostring(w.speed or 1)..'×',action={ui='speed',value=(w.speed or 1)==1 and 2 or(w.speed or 1)==2 and 4 or 1},role='speed'},{text='菜单',action={ui='tab',tab='menu'},active=s.panelOpen and s.tab=='menu',role='menu'}}
 for i,c in ipairs(controls)do local a=button(m,start+(i-1)*46,rowY,44,44,c.text,c.action,true,c.active,c.role);a.visualHeight=32;a.size=13 end
 if s.buildType or s.roadMode or s.fieldMode then modeBar(m,w,s)
 else
  for i,row in ipairs({{'建造','build'},{'库存','stock'},{'居民','people'},{'目标','goals'}})do button(m,8+(i-1)*64,m.height-48,60,44,row[1],{ui='tab',tab=row[2]},true,s.panelOpen and s.tab==row[2],'navigation')end
  if s.selectionPreview and not s.panelOpen then
   local b=(w.buildings or{})[s.selectedBuildingId];local u=(w.units or{})[s.selectedUnitId];local value=b and name('houses',b.type)or u and name('units',u.type)or'当前选择'
   local ww=math.min(240,m.width-280);local x=m.width-ww-8;panel(m,x,m.height-100,ww,48,P.ink);label(m,x+8,m.height-96,ww-112,value,13)
   button(m,x+ww-100,m.height-100,52,48,'管理',{ui='manageSelection'},true,false,'manageSelection');button(m,x+ww-48,m.height-100,48,48,'×',{ui='closeSelection'},true,false,'closeSelection')
  end
 end
end
function H.Layout(view,w,state)
 local s=state or{};local safe=view.safe or{};local left,top=num(safe.left),num(safe.top);local width=(view.width or 1024)-left-num(safe.right);local height=(view.height or 768)-top-num(safe.bottom)
 local m={nodes={},hits={},width=width,height=height,outerWidth=view.width,outerHeight=view.height,topHudX=0,topHudY=0,topHudWidth=width,sidebarWidth=0,topbarHeight=44,bottomBarHeight=52,tab=s.tab or'build',viewport={x=0,y=0,w=view.width or 1024,h=view.height or 768},safeRect={x=left,y=top,w=width,h=height}}
 -- Keep the HUD on the physical safe top edge. The host capsule excludes
 -- a rectangle at one side; it does not require a whole empty row above the HUD.
 local device=view.deviceSafe or safe;local hudLeft,hudRight=left,left+width;local hudTop=num(device.top)
 local menu=view.nativeMenuRect
 if menu and menu.w>0 and menu.h>0 and menu.y<hudTop+44 and menu.y+menu.h>hudTop and menu.x<hudRight and menu.x+menu.w>hudLeft then
  local before=math.max(0,menu.x-6-hudLeft);local after=math.max(0,hudRight-menu.x-menu.w-6)
  if math.max(before,after)>=364 then
   if before>=after then hudRight=hudLeft+before else hudLeft=hudRight-after end
  else hudTop=math.max(hudTop,menu.y+menu.h+4)end
 end
 m.topHudX=hudLeft-left;m.topHudY=hudTop-top;m.topHudWidth=hudRight-hudLeft
 m.topHudRect={x=hudLeft,y=hudTop,w=m.topHudWidth,h=44}
 if s.legacyRecoveryOpen then legacyRecoveryPanel(m,w,s)elseif s.difficultyOpen then difficultyPanel(m,w,s)elseif s.cloudSavesOpen then cloudSavesPanel(m,w,s)elseif s.startMenu then startPanel(m,w,s)else
 local hudShown=s.hudVisible~=false or s.panelOpen or s.buildType or s.roadMode or s.fieldMode
 if hudShown then topAndBottom(m,w,s)end
 if not s.panelOpen and not s.buildType and not s.roadMode and not s.fieldMode then
  local ids=selectedTroops(w,s)
  if #ids>0 then
   local x=m.width-234;local y=m.height-48;if hudShown and x<270 then y=y-48 end
   local rows={{text='军令',action={ui='formationPanel'},role='quickArmyOrders'},{text='停止',action={kind='stop',unitIds=ids},role='quickArmyStop'},{text='选兵',action={ui='peoplePage',value='army'},role='quickArmySelect'},{text='取消',action={ui='clearArmy'},role='quickArmyClear'}}
   for i,row in ipairs(rows)do button(m,x+(i-1)*58,y,52,44,row.text,row.action,true,false,row.role)end
   local hint=s.armyOrderMode=='attackMove'and'攻击前进：点地图'or('已选 '..#ids..' 人 · 点地行军，点敌攻击')
   if s.armyNotice and num(s.noticeRemaining)>0 then hint=short(s.armyNotice,19)end
   local hintNode=label(m,x,y-23,226,hint,11,P.gold,20);hintNode.backdrop=true
  end
 end
 if s.frontierNotice and num(s.frontierNoticeRemaining)>0 and not s.panelOpen then
  local a=label(m,m.topHudX+12,m.topHudY+(hudShown and 44 or 8),m.topHudWidth-24,short(s.frontierNotice,math.floor((m.topHudWidth-24)/13)),12,P.gold,26);a.backdrop=true;a.role='frontierAlert'
 elseif hudShown and s.notice and s.notice~='' and not s.panelOpen then local a=label(m,m.topHudX+12,m.topHudY+44,m.topHudWidth-24,short(message(s.notice),math.max(10,math.floor((m.topHudWidth-40)/13))),12,P.text,26);a.backdrop=true end
 if s.panelOpen then
  local pw=math.min(320,math.floor(width*.42));local ph=height-52;local px=width-pw-8;local py=48;m.panelRect={x=px,y=py,w=pw,h=ph}
  block(m,px,py,pw,ph);local back=panel(m,px,py,pw,ph,P.panel);back.shadow=true;panel(m,px,py,pw,48,P.head)
  if m.tab=='build'then buildPanel(m,w,s)elseif m.tab=='stock'then stockPanel(m,w,s)elseif m.tab=='people'then peoplePanel(m,w,s)elseif m.tab=='detail'then detailPanel(m,w,s)elseif m.tab=='goals'then goalsPanel(m,w,s)elseif m.tab=='roadDetail'then roadDetailPanel(m,w,s)elseif m.tab=='fieldDetail'then fieldDetailPanel(m,w,s)elseif m.tab=='roads'then roadPanel(m,w,s)elseif m.tab=='formation'then formationPanel(m,w,s)elseif m.tab=='diagnostics'then diagnosticPanel(m,w,s)else menuPanel(m,w,s)end
  if s.panelNotice then local p=m.panelRect;panel(m,p.x+62,p.y+p.h-43,p.w-124,38,P.panel);local notice=label(m,p.x+64,p.y+p.h-35,p.w-128,short(s.panelNotice,math.max(8,math.floor((p.w-140)/12))),11,P.gold);notice.align='center'end
 end
 end
 if s.renameCloudSlot then
  block(m,0,0,m.width,m.height);panel(m,0,0,m.width,m.height,{12,19,16,210});local ww=math.min(400,m.width-32);local hh=196;local x=(m.width-ww)/2;local y=(m.height-hh)/2
  panel(m,x,y,ww,hh,P.head);label(m,x+16,y+12,ww-32,'存档 '..s.renameCloudSlot..' · 改名',20)
  local input=button(m,x+12,y+51,ww-24,48,s.renameText or'',{ui='activateCloudNameInput'},not s.renameBusy,true,'cloudNameInput');input.align='left';input.sub='点此输入名称'
  label(m,x+16,y+105,ww-32,short(s.renameNotice or'最多二十四个字；不会改变存档进度。',math.max(12,math.floor((ww-32)/12))),12,s.renameNotice and P.red or P.muted)
  local bw=(ww-40)/2;button(m,x+12,y+136,bw,48,'取消',{ui='cancelCloudRename'},not s.renameBusy,false,'modalCancel');button(m,x+28+bw,y+136,bw,48,'保存名称',{ui='confirmCloudRename'},not s.renameBusy and s.renameText and s.renameText~='',false,'modalConfirm')
 elseif s.pendingCommand then modal(m,s.pendingTitle or'确认安排？',s.pendingDetail or'确认后立即执行。',{ui='dispatch',command=s.pendingCommand},{ui='cancelPending'})
 elseif s.confirmEdit then modal(m,'确认此操作？',s.confirmEdit.kind=='demolishRoad'and'拆除道路不返还已投入的材料。'or'此操作会取消当前安排或拆除选中的设施。',s.confirmEdit,{ui='cancelEdit'})
 elseif s.confirmCloudLoad then modal(m,'重新读取本机进度？','当前有尚未保存的进度。确认后将以本机进度替换当前村落。',{ui='commitCloudLoad'},{ui='cancelCloudLoad'})
 elseif s.confirmNewGame then modal(m,'开始新游戏？','新游戏会使用选中的新存档；已有存档进度会保留。当前未保存的进度会丢失。',{ui='commitNewGame'},{ui='cancelNewGame'})
 elseif s.confirmDemolishId then local b=(w.buildings or{})[s.confirmDemolishId];if b and b.state~='destroyed'then
  local okay,why=Commands.CanDemolish(w,b);local refund=Commands.DemolitionRefund(b)
  local detail=(next(refund)and('立即返还：'..costs(refund)..'。')or'无可返还建材。')..'已用建材返还一半，库存完整转存。'
  modal(m,'拆除'..name('houses',b.type)..'？',okay and detail or why,{kind='demolish',buildingId=b.id},{ui='cancelConfirm'},okay)
 end end
 for _,a in ipairs(m.nodes)do a.x=a.x+left;a.y=a.y+top end
 if m.panelRect then m.panelRect.x=m.panelRect.x+left;m.panelRect.y=m.panelRect.y+top end
 return m
end
function H.Hit(view,w,state,x,y)local m=H.Layout(view,w,state);for i=#m.hits,1,-1 do local a=m.hits[i];if inside(a,x,y)then local action=clone(a.enabled and a.action or a.disabledAction or{ui='consume'});if action.kind=='demolishRoad'or action.kind=='demolishField'or action.kind=='cancelBuildingUpgrade'or action.kind=='cancelRetraining'then if not state.confirmEdit then return{ui='confirmEdit',command=action}end end;if action.kind=='queueUnit'then local _,counts=population(w);local def=D.units[action.unitType]or{};local fee=(state.trainingMode=='barracks'and(def.equipment and costs(def.equipment)or'装备从兵营库存领取')or state.trainingMode=='townhall'and mercenaryFeeText(def)or schoolFeeText());return{ui='confirmCommand',command=action,title='确认招募 '..name('units',action.unitType)..'？',detail='现有 '..num(counts[action.unitType])..' 人 · 花费 '..fee..' · 确认后加入队列。'}end;if action.kind=='buyResource'or action.kind=='sellResource'then local buying=action.kind=='buyResource'
---@type table<string, number>
local rates=buying and Exchange.BuyRates or Exchange.Rates
local rate=rawget(rates,action.ware)or 0;return{ui='confirmCommand',command=action,title='确认'..(buying and'买入'or'卖出')..name('wares',action.ware)..'？',detail=action.count..' 份 · '..(buying and'花费 'or'获得 ')..(action.count*rate)..' 铜板。确认后立即交易。'}end;if action.kind=='retrainUnit'or action.kind=='cancelRetraining'then return{ui='dispatch',command=action}end;return action end end;return nil end
function H.Wheel(view,w,state,x,y,delta)local m=H.Layout(view,w,state);if m.panelRect and inside(m.panelRect,x,y)then if m.page and delta~=0 then return{ui='page',panel=m.page.key,value=clamp(m.page.current+(delta>0 and-1 or 1),1,m.page.count)}end;return{ui='consume'}end;if H.Hit(view,w,state,x,y)then return{ui='consume'}end end
local function clearMode(s)s.buildType=nil;s.roadMode=false;s.fieldMode=nil;s.fieldKind=nil;s.placement=nil;s.paintTiles=nil;s.paintValid=nil;s.paintReason=nil;s.paintCount=nil;s.paintCost=nil;s.armyOrderMode=nil end
function H.Reduce(state,action)
 if not action or not action.ui then return state,false end;local s={};for k,v in pairs(state or{})do s[k]=v end;local key=action.ui
 if key=='consume'then return state,true
 elseif key=='toggleHud'then s.hudVisible=state.hudVisible==false
 elseif key=='tab'then clearMode(s);s.panelOpen=not(s.panelOpen and s.tab==action.tab);s.tab=action.tab;s.panelNotice=nil;s.categoryPicker=false;s.confirmDemolishId=nil;if action.ware then s.stockWare=action.ware end
 elseif key=='manageSelection'then s.panelOpen=true;s.tab='detail';s.selectionPreview=false
 elseif key=='closeSelection'then s.selectedField=nil;s.selectedRoad=nil;s.selectionPreview=false;s.selectedBuildingId=nil;s.selectedId=nil;s.selectedUnitId=nil;s.selectedUnits={}
 elseif key=='closePanel'or key=='toggleSidebar'then s.panelOpen=false;s.panelNotice=nil;s.confirmDemolishId=nil
 elseif key=='page'then s.pages={};for k,v in pairs((state or{}).pages or{})do s.pages[k]=v end;s.pages[action.panel]=math.max(1,action.value);s.panelNotice=nil
 elseif key=='buildCategory'then s.buildCategory=action.value;s.categoryPicker=false;s.panelNotice=nil
 elseif key=='categoryPicker'then s.categoryPicker=not s.categoryPicker;s.panelNotice=nil
 elseif key=='buildType'then clearMode(s);s.buildType=action.houseType;s.panelOpen=false;s.panelNotice=nil
 elseif key=='formationPanel'then clearMode(s);s.tab='formation';s.panelOpen=true
 elseif key=='armyCommandPage'then s.armyCommandPage=action.value;s.tab='formation';s.panelOpen=true
 elseif key=='armyFilterPicker'then s.armyPicker=not s.armyPicker;s.peoplePage='army';s.tab='people';s.panelOpen=true
 elseif key=='armyFilter'then s.armyFilter=action.value;s.armyView='units';s.armyPicker=false
 elseif key=='armyView'then s.armyView=action.value;s.armyPicker=false;s.peoplePage='army';s.tab='people';s.panelOpen=true
 elseif key=='clearArmy'then s.selectedUnits={};s.selectedUnitId=nil;s.armyOrderMode=nil
 elseif key=='armyOrderMode'then clearMode(s);s.armyOrderMode=action.value;s.panelOpen=false;s.selectedUnitId=nil
 elseif key=='toggleTroop'or key=='toggleSquad'then
  local change=key=='toggleTroop'and{action.unitId}or(action.unitIds or{});local selected,order={},{}
  for _,id in ipairs(s.selectedUnits or{})do selected[id]=true end
  local remove=#change>0;for _,id in ipairs(change)do if not selected[id]then remove=false;break end end
  for _,id in ipairs(change)do selected[id]=not remove end
  for id,included in pairs(selected)do if included then order[#order+1]=id end end;table.sort(order)
  s.selectedUnits=order;s.selectedUnitId=nil;s.selectedBuildingId=nil;s.selectedId=nil;s.peoplePage='army';s.tab='people';s.panelOpen=true
 elseif key=='roadTools'then clearMode(s);s.tab='roads';s.panelOpen=true
 elseif key=='roadMode'then clearMode(s);s.roadMode=true;s.roadTool=action.tool=='demolish'and'demolish'or'stone';s.panelOpen=false;s.panelNotice=nil
 elseif key=='fieldMode'then clearMode(s);s.fieldMode=action.buildingId or true;s.fieldKind=action.fieldKind or 'wheat';s.panelOpen=false;s.panelNotice=nil
 elseif key=='cancelMode'then clearMode(s);s.confirmNewGame=nil;s.confirmDemolishId=nil
 elseif key=='selectField'then s.selectionPreview=false;clearMode(s);s.selectedField={x=action.x,y=action.y};s.selectedRoad=nil;s.selectedBuildingId=nil;s.selectedId=nil;s.selectedUnitId=nil;s.selectedUnits={};s.tab='fieldDetail';s.panelOpen=true;s.panelNotice=nil
 elseif key=='selectRoad'then s.selectionPreview=false;s.selectedField=nil; clearMode(s);s.selectedRoad={x=action.x,y=action.y};s.selectedBuildingId=nil;s.selectedUnitId=nil;s.selectedUnits={};s.tab='roadDetail';s.panelOpen=true;s.panelNotice=nil
 elseif key=='select'then s.selectedField=nil;s.selectedRoad=nil; clearMode(s);s.selectedBuildingId=action.buildingId;s.selectedUnitId=nil;s.selectedUnits={};s.tab='detail';s.detailMode='process';s.exchangeWare=nil;s.exchangeMode='sell';s.exchangeCount=1;s.detailPicker=false;s.panelOpen=true;s.selectionPreview=false;s.panelNotice=nil;s.confirmDemolishId=nil
 elseif key=='selectUnit'then s.selectedField=nil;s.selectedRoad=nil;clearMode(s);s.selectedUnitId=action.unitId;s.selectedUnits={action.unitId};s.selectedBuildingId=nil;s.selectedId=nil;s.tab='detail';s.panelOpen=true;s.selectionPreview=false;s.panelNotice=nil
 elseif key=='clearUnit'then s.selectedUnitId=nil
 elseif key=='peoplePage'then clearMode(s);s.peoplePage=action.value;s.peoplePicker=false;s.tab='people';s.panelOpen=true;s.panelNotice=nil
 elseif key=='peoplePicker'then s.peoplePicker=not s.peoplePicker;s.panelNotice=nil
 elseif key=='trainingMode'then s.trainingMode=action.value;s.trainingBuildingId=nil;s.peoplePage='training';s.peoplePicker=false;s.panelNotice=nil
 elseif key=='retrainingUnit'then s.retrainingUnitId=action.unitId;s.retrainingType=nil;s.panelNotice=nil
 elseif key=='retrainingType'then s.retrainingType=action.unitType;s.panelNotice=nil
 elseif key=='trainingBuilding'then s.trainingBuildingId=action.buildingId;s.panelNotice=nil
 elseif key=='openTraining'then clearMode(s);s.trainingBuildingId=action.buildingId;s.trainingMode=action.mode;s.peoplePage='training';s.peoplePicker=false;s.tab='people';s.panelOpen=true;s.panelNotice=nil
 elseif key=='detailMode'then s.detailMode=action.value;s.detailPicker=false;s.panelNotice=nil
 elseif key=='detailPicker'then s.detailPicker=not s.detailPicker;s.panelNotice=nil
 elseif key=='exchangeMode'then s.exchangeMode=action.value=='buy'and'buy'or'sell';s.exchangeWare=nil;s.exchangeCount=1;s.panelNotice=nil
 elseif key=='exchangeWare'then s.exchangeWare=action.ware;s.exchangeCount=1;s.panelNotice=nil
 elseif key=='exchangeCount'then s.exchangeCount=action.count;s.panelNotice=nil
 elseif key=='stockWare'then s.stockWare=action.ware
 elseif key=='confirmCommand'then s.pendingCommand=action.command;s.pendingTitle=action.title;s.pendingDetail=action.detail
 elseif key=='cancelPending'then s.pendingCommand=nil;s.pendingTitle=nil;s.pendingDetail=nil
 elseif key=='panelHint'then s.panelNotice=action.text
 elseif key=='confirmEdit'then s.confirmEdit=action.command
 elseif key=='cancelEdit'then s.confirmEdit=nil
 elseif key=='confirmDemolish'then s.confirmDemolishId=action.buildingId
 elseif key=='cancelConfirm'then s.confirmDemolishId=nil
 elseif key=='confirmNewGame'then s.confirmNewGame=true
 elseif key=='cancelNewGame'then s.confirmNewGame=nil
 elseif key=='help'then clearMode(s);s.tab='help';s.panelOpen=true;s.panelNotice=nil
 else return state,false end
 return s,true
end
---@param rgba number[]
---@return NVGcolor
local function color(rgba)return nvgRGBA(rgba[1],rgba[2],rgba[3],rgba[4]or 255)end
local function rect(vg,x,y,w,h,rgba,radius)nvgBeginPath(vg);nvgRoundedRect(vg,x,y,w,h,radius or 0);nvgFillColor(vg,color(rgba));nvgFill(vg)end
local function text(vg,view,a,value,x,y,size,tone,align)
 nvgSave(vg);nvgScissor(vg,a.x+2,a.y,a.w-4,a.h);if view.fontId and view.fontId>=0 then nvgFontFaceId(vg,view.fontId)else nvgFontFace(vg,view.fontFace or'misans')end;nvgFontSize(vg,size);nvgTextAlign(vg,(align=='center'and 2 or 1)+16);nvgFillColor(vg,color(tone));nvgText(vg,x,y,tostring(value or''),nil);nvgRestore(vg)
end
function H.Draw(view,w,state,model)
 local vg=view.vg;if not vg then return end;local m=model or H.Layout(view,w,state)
 for _,a in ipairs(m.nodes)do
  if a.kind=='panel'then if a.shadow then rect(vg,a.x-3,a.y+4,a.w+6,a.h+3,{9,17,12,90},12)end;rect(vg,a.x,a.y,a.w,a.h,a.color,a.h>56 and 10 or 0)
  elseif a.kind=='icon'then Icons.Draw(view,a.iconId,a.x,a.y,a.w)
  elseif a.kind=='bar'then rect(vg,a.x,a.y,a.w,a.h,P.tile,4);if a.fraction>0 then rect(vg,a.x,a.y,a.w*a.fraction,a.h,P.green,4)end
  elseif a.kind=='button'then
   local background=not a.enabled and P.disabled or a.danger and P.danger or a.active and P.active or a.color or P.tile;rect(vg,a.x+1,a.y+1,a.w-2,(a.visualHeight or a.h)-2,background,7);if a.active then rect(vg,a.x+10,a.y+(a.visualHeight or a.h)-4,a.w-20,2,P.gold,1)end
   local tone=a.enabled and P.text or P.muted;local align=a.align or'center';local x=align=='center'and a.x+a.w/2 or a.x+10
   local detailX,detailAlign=x,align
   local textY=a.y+(a.third and 15 or a.sub and 16 or (a.visualHeight or a.h)/2)
   if a.iconId and Icons.Has(a.iconId)then Icons.Draw(view,a.iconId,a.x+8,textY-10,20);align='left';x=a.x+34 end
   text(vg,view,a,a.text,x,textY,a.size or 15,tone,align)
   if a.sub then text(vg,view,a,a.sub,detailX,a.y+(a.third and 37 or 38),a.role=='resourceChip'and 17 or 11,a.role=='resourceChip'and P.gold or P.muted,detailAlign)end
   if a.third then text(vg,view,a,a.third,detailX,a.y+58,10,a.thirdColor or P.muted,detailAlign)end
  elseif a.kind=='label'then if a.backdrop then rect(vg,a.x-4,a.y,a.w+8,a.h,P.ink,5)end;text(vg,view,a,a.text,a.align=='center'and a.x+a.w/2 or a.x,a.y+a.h/2,a.size,a.color,a.align)end
 end
end
return H
