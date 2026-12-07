-- Hard receiving limits and recommended reserves are separate policies.
local UI=require('urhox-libs/UI')
local D=require('data.Definitions')
local L=require('sim.Logistics')
local Reserves=require('sim.WarehouseReserves')
local Names=require('ui.Labels')
local S={}
function S.Available(b)
 return b and(b.team or'player')=='player'and b.state=='complete'and(b.type=='htStore'or b.type=='htInn')
end
local function wares(b)
 return b.type=='htStore'and D.houses.htStore.inventory.acceptedWares or D.chinese.foodWares
end
function S.Accepts(b,ware)
 if not S.Available(b)then return false end
 for _,id in ipairs(wares(b))do if id==ware then return true end end
 return false
end
local function policy(w,b,ware)
 local auto=setmetatable({stockTargets={},enabled=true},{__index=b})
 local default=L.StockTarget(auto,ware,w)
 local suggestion=b.type=='htStore'and Reserves.Suggestion(w,b,ware)or default
 local limit=math.min(D.constants.MAX_WARES_ORDER or 999,L.StockCapacity(b,ware))
 return b.stockTargets and b.stockTargets[ware],default,L.StockTarget(b,ware,w),limit,suggestion
end
function S.Build(h,b,label)
 h.stockRows={}
 local function set(ware,value,auto)h.action('stockTarget',{buildingId=b.id,ware=ware,count=value,auto=auto})end
 for _,ware in ipairs(wares(b))do
  local row={title=label(Names.wares[ware]or ware,14),numbers=label('',12),policy=label('',12),buttons={}}
  h.stockRows[ware]=row
  h.list:AddChild(row.title);h.list:AddChild(row.numbers);h.list:AddChild(row.policy)
  local controls={}
  for _,amount in ipairs({-5,-1,1,5})do
   local item=h.button((amount>0 and '＋'or'－')..math.abs(amount),function()
    local world=h.state.native.authority;local current=world.buildings[b.id]
    if not S.Accepts(current,ware)then return end
    local configured,default,_,limit=policy(world,current,ware)
    set(ware,math.max(0,math.min(limit,(configured or default)+amount)))
   end,'23%')
   row.buttons[amount]=item;controls[#controls+1]=item
  end
  row.controls=UI.Panel{height=36,flexDirection='row',gap=4,children=controls}
  h.list:AddChild(row.controls)
  if b.type=='htStore'then
   row.custom=h.button('设置收货上限',function()
    local w=h.state.native.authority;local current=w.buildings[b.id]
    if not S.Accepts(current,ware)then return end
    local _,_,_,limit,suggestion=policy(w,current,ware)
    set(ware,math.min(limit,math.max(1,suggestion)))
   end)
   h.list:AddChild(row.custom)
  end
  row.restore=h.button(b.type=='htStore'and'恢复持续收货'or'恢复默认',function()set(ware,nil,true)end)
  h.list:AddChild(row.restore)
 end
end
function S.Refresh(h)
 if not h.stockRows then return end
 local w=h.state.native.authority;local b=w.buildings[h.state.selectedId]
 if not S.Available(b)then return end
 local carried={}
 for _,u in pairs(w.units)do
  local t=u.deliveryId and(w.deliveries or{})[u.deliveryId]
  if u.alive and u.carry and t and t.destReserved and t.destId==b.id and not t.destKind and u.carry.ware==t.ware then
   carried[t.ware]=(carried[t.ware]or 0)+(u.carry.quantity or 1)
  end
 end
 for ware,row in pairs(h.stockRows)do
  local configured,default,effective,limit,suggestion=policy(w,b,ware)
  local moving=carried[ware]or 0;local incoming=(b.reservedIn or{})[ware]or 0
  local numbers=string.format('在库 %d   在运 %d   待取 %d',b.inventory[ware]or 0,moving,math.max(0,incoming-moving))
  if numbers~=row.lastNumbers then row.numbers:SetText(numbers);row.lastNumbers=numbers end
  local text
  if b.type=='htStore'then
   text=configured~=nil and('收货上限 '..configured)or('持续收货 · 储备目标 '..suggestion)
  else text=configured~=nil and('收货上限 '..configured..' · 默认 '..default)or('默认 '..default)end
  if effective~=(configured or default)then text=text..' · 已暂停收货' end
  if text~=row.lastPolicy then row.policy:SetText(text);row.lastPolicy=text end
  local custom=b.type=='htStore'and configured==nil
  if row.custom then row.custom:SetVisible(custom);row.controls:SetVisible(not custom)end
  row.restore:SetVisible(configured~=nil)
  local base=configured or default
  for delta,button in pairs(row.buttons)do
   local disabled=delta<0 and base<=0 or delta>0 and base>=limit
   if button.props.disabled~=disabled then button:SetDisabled(disabled)end
  end
 end
end
return S
