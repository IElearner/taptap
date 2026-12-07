-- Custom settlement exchange: only existing, uncommitted stock can be sold.
local R=require('sim.economy.Runtime')
local D=require('data.Definitions')
local E={Rates={
 wtTrunk=1,wtTimber=3,wtRawStone=1,wtStone=3,wtBrine=1,wtSalt=2,
 wtCorn=1,wtFlour=2,wtFish=2,wtRawMeat=2,wtBread=3,wtSaltFish=4,
 wtCuredMeat=4,wtSausage=4,wtGrapes=2,wtWine=4,wtPig=3,wtSkin=2,
 wtLeather=3,wtCoal=2,wtIronOre=3,wtIron=5,wtGold=8,wtGoldOre=10,
 wtWoodenShield=3,wtIronShield=6,wtLeatherArmor=4,wtIronArmor=7,
 wtAxe=4,wtSword=6,wtLance=4,wtPike=6,wtBow=4,wtCrossbow=6,wtHorse=6,
}}
-- Imports cost twice their resale value, so buying then selling always loses copper.
E.BuyRates={};for ware,price in pairs(E.Rates)do E.BuyRates[ware]=price*2 end
-- One trunk yields two boards at the sawmill. Imported raw materials cost
-- more than their entire processed resale yield.
E.BuyRates.wtTrunk=7;E.BuyRates.wtRawStone=4
local function friendly(b)return b.state=='complete'and(b.team or'player')=='player'end
local function available(b,ware)return math.max(0,((b.inventory or{})[ware]or 0)-((b.reservedOut or{})[ware]or 0))end
local function pending(w,ware)
 local n=0
 for _,b in pairs(w.buildings)do if friendly(b)then local here=0;for _,o in ipairs(b.tradeOrders or{})do
  if o.kind=='sell'and o.ware==ware then here=here+o.remaining
  elseif o.kind=='buy'and ware=='wtCopper'then here=here+o.remaining*o.price end
 end
  n=n+math.max(0,here-((b.reservedIn or{})[ware]or 0))
 end end
 return n
end
-- Inputs promised to this counter cannot be offered back to the warehouse.
function E.Held(b,ware)
 local n=0;for _,o in ipairs(b.tradeOrders or{})do
  if o.kind=='sell'and o.ware==ware then n=n+o.remaining
  elseif o.kind=='buy'and ware=='wtCopper'then n=n+o.remaining*o.price end
 end;return n
end
function E.Inputs(b)
 local t={};for _,o in ipairs(b.tradeOrders or{})do local ware=o.kind=='sell'and o.ware or'wtCopper';t[ware]=true end;return t
end
function E.Target(b,ware)
 local n=E.Held(b,ware);return math.min(n,math.max(20,(b.tradeOrders or{})[1]and b.tradeOrders[1].price or 0))
end
local function deliverable(w,ware)
 local n=0
 for _,b in pairs(w.buildings)do if friendly(b)and R.OffersWare(b,ware)then n=n+available(b,ware)end end
 return math.max(0,n-pending(w,ware))
end
-- Accepted imports own the uncollected funds too. School queues are unpaid
-- plans; they may only request coins left after those trade commitments.
function E.UncommittedCash(w)return deliverable(w,'wtCopper')end
function E.RequestedAt(b,ware,fallback)
 local first=fallback
 for _,o in ipairs(b.tradeOrders or{})do
  if(o.kind=='sell'and o.ware==ware or o.kind=='buy'and ware=='wtCopper')then first=math.min(first,o.createdTick or fallback)end
 end
 return first
end
function E.Available(w,ware)
 return E.Rates[ware]and deliverable(w,ware)or 0
end
local function valid(w,b,ware,count)
 if not b or w.buildings[b.id]~=b or b.type~='htMoneyHouse'or not friendly(b)then return false,'需要已建成的己方钱庄'end
 if b.enabled==false then return false,'钱庄已停用'end
 if not E.Rates[ware]or type(count)~='number'or count~=count or count<1 or count>999 or count%1~=0 then return false,'无效交易物资或数量'end
 if #(b.tradeOrders or{})>=32 then return false,'交易队列已满'end
 return true
end
function E.CanSell(w,b,ware,count)
 local ok,why=valid(w,b,ware,count);if not ok then return false,why end
 if E.Available(w,ware)<count then return false,'可出售库存不足（含已预约交易）'end
 return true,count*E.Rates[ware]
end
function E.CanBuy(w,b,ware,count)
 local ok,why=valid(w,b,ware,count);if not ok then return false,why end
 local cost=count*E.BuyRates[ware]
 if deliverable(w,'wtCopper')<cost then return false,'可用铜板不足'end
 return true,cost
end
local function enqueue(w,b,kind,ware,count,price)
 w.tradeSerial=(w.tradeSerial or 0)+1
 local o={id=w.tradeSerial,kind=kind,ware=ware,count=count,remaining=count,price=price,state='waiting',progress=0,createdTick=w.tick}
 b.tradeOrders=b.tradeOrders or{};b.tradeOrders[#b.tradeOrders+1]=o;b.tradeRevision=(b.tradeRevision or 0)+1
 w.events[#w.events+1]={tick=w.tick,kind='tradeQueued',buildingId=b.id,orderId=o.id,ware=ware,quantity=count}
 return true,o.id
end
function E.Sell(w,b,ware,count)
 local ok,why=E.CanSell(w,b,ware,count);if not ok then return false,why end
 return enqueue(w,b,'sell',ware,count,E.Rates[ware])
end
function E.Buy(w,b,ware,count)
 local ok,why=E.CanBuy(w,b,ware,count);if not ok then return false,why end
 return enqueue(w,b,'buy',ware,count,E.BuyRates[ware])
end
function E.Cancel(w,b,orderId)
 if not b or b.type~='htMoneyHouse'then return false,'钱庄不存在'end
 for i,o in ipairs(b.tradeOrders or{})do if orderId==nil or o.id==orderId then
  table.remove(b.tradeOrders,i);o.state='cancelled';b.tradeHistory=b.tradeHistory or{};b.tradeHistory[#b.tradeHistory+1]=o
  if #b.tradeHistory>16 then table.remove(b.tradeHistory,1)end
  b.tradeRevision=(b.tradeRevision or 0)+1
  w.events[#w.events+1]={tick=w.tick,kind='tradeCancelled',buildingId=b.id,orderId=o.id};return true
 end end
 return false,'没有该交易'
end
function E.Update(w)
 for _,b in pairs(w.buildings)do if b.type=='htMoneyHouse'and b.state=='complete'and b.enabled~=false then
  local o=b.tradeOrders and b.tradeOrders[1]
  if o then
   local input=o.kind=='sell'and o.ware or'wtCopper';local required=o.kind=='sell'and 1 or o.price
   if available(b,input)>=required then
    o.state='processing';o.progress=o.progress+1
    if o.progress>=20 then
     b.inventory[input]=b.inventory[input]-required
     local output=o.kind=='sell'and'wtCopper'or o.ware;local n=o.kind=='sell'and o.price or 1
     b.inventory[output]=(b.inventory[output]or 0)+n
     R.Event(w,'consume',input,required,b.id,b.id,nil,o.kind=='buy'and'money house resource purchase'or'money house resource sale')
     R.Event(w,'produce',output,n,b.id,b.id,nil,o.kind=='buy'and'money house resource purchase'or'money house resource sale')
     w.events[#w.events+1]={tick=w.tick,kind=o.kind=='sell'and'resourceSold'or'resourceBought',ware=o.ware,quantity=1,copper=o.price,buildingId=b.id,orderId=o.id}
     o.remaining=o.remaining-1;o.progress=0;o.state='waiting';b.tradeRevision=(b.tradeRevision or 0)+1
     if o.remaining==0 then
      table.remove(b.tradeOrders,1);o.state='complete';o.finishedTick=w.tick
      b.tradeHistory=b.tradeHistory or{};b.tradeHistory[#b.tradeHistory+1]=o;if #b.tradeHistory>16 then table.remove(b.tradeHistory,1)end
     end
    end
   else o.state='waiting';o.progress=0 end
  end
 end end
end
function E.Check(w,check)
 local seen={}
 local function integer(v,lo,hi)return type(v)=='number'and v==v and v%1==0 and v>=lo and v<=hi end
 for _,b in pairs(w.buildings)do
  if b.tradeOrders~=nil then
   check(type(b.tradeOrders)=='table','交易队列无效')
   if type(b.tradeOrders)=='table'then
    check(b.type=='htMoneyHouse'and #b.tradeOrders<=32,'钱庄交易数量无效')
    for _,o in ipairs(b.tradeOrders)do
     local validOrder=type(o)=='table'and integer(o.id,1,2147483647)and not seen[o.id]
      and(o.kind=='buy'or o.kind=='sell')and E.Rates[o.ware]~=nil
      and integer(o.count,1,999)and integer(o.remaining,1,o.count)
      and integer(o.price,1,1000000)and integer(o.progress,0,19)
      and(o.createdTick==nil or integer(o.createdTick,0,w.tick))
      and(o.state=='waiting'or o.state=='processing')
     check(validOrder,'交易订单无效')
     if validOrder then seen[o.id]=true end
    end
   end
  end
 end
end
return E
