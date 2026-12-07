-- Tuition and retraining consume only coins physically delivered to their school.
local R=require('sim.economy.Runtime')
local T={}
local function friendly(b)return b.state=='complete'and(b.team or'player')=='player'end
function T.Available(w)
 local n=0;for _,b in pairs(w.buildings)do if friendly(b)then n=n+math.max(0,(b.inventory.wtCopper or 0)-(b.reservedOut.wtCopper or 0))end end;return n
end
local function event(w,kind,r,reason)
 R.Event(w,kind,'wtCopper',r.amount,r.sourceId,r.unitId,nil,reason or r.reason)
 w.events[#w.events].receiptId=r.id
end
function T.Pay(w,amount,reason,sourceId,unitId)
 assert(type(amount)=='number'and amount>=0 and amount%1==0,'invalid tuition')
 if T.Available(w)<amount then return nil,'铜板不足'end
 local source=w.buildings[sourceId]
 if not source or not friendly(source)or math.max(0,(source.inventory.wtCopper or 0)-(source.reservedOut.wtCopper or 0))<amount then return nil,'等待铜板送达'end
 w.treasurySerial=(w.treasurySerial or 0)+1
 local r={id='tuition:'..w.treasurySerial,amount=amount,reason=reason,sourceId=sourceId,unitId=unitId,status='paid'}
 source.inventory.wtCopper=source.inventory.wtCopper-amount;r.localPayment=true
 event(w,'consume',r);return r
end
function T.Consume(w,r)
 if r and r.status=='paid'then r.status='consumed';return true end
 return r and r.status=='consumed'or false
end
local function deposit(w,r)
 local home=w.buildings[r.sourceId]
 if r.localPayment and home and friendly(home)then home.inventory.wtCopper=(home.inventory.wtCopper or 0)+r.amount;r.status='refunded';event(w,'refund',r,r.refundReason);return true end
 for _,id in ipairs(R.Keys(w.buildings))do local b=w.buildings[id]
  if friendly(b)and(b.type=='htStore'or b.type=='htMoneyHouse')then b.inventory.wtCopper=(b.inventory.wtCopper or 0)+r.amount;r.status='refunded';event(w,'refund',r,r.refundReason);return true end
 end
 return false
end
function T.Refund(w,r,reason)
 if not r or r.status~='paid'then return false end
 r.refundReason=reason;r.status='refundPending'
 if not deposit(w,r)then w.treasuryRefunds=w.treasuryRefunds or{};w.treasuryRefunds[#w.treasuryRefunds+1]=r end
 return true
end
-- A destroyed last Store must not erase a refundable payment. Retry on sim updates.
function T.FlushRefunds(w)
 local pending={};for _,r in ipairs(w.treasuryRefunds or{})do if r.status=='refundPending'and not deposit(w,r)then pending[#pending+1]=r end end;w.treasuryRefunds=#pending>0 and pending or nil
end
return T
