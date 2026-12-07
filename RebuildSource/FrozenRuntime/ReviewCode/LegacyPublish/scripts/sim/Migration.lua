-- Upgrade existing saves without replacing people, resetting condition or
-- discarding paid work. The new opening balance applies only to a new game.
local M={}
function M.Upgrade(raw)
 local w=require('platform.Codec').Clone(raw)
 local aliases={wtSausage='wtCuredMeat',wtFish='wtSaltFish'}
 local function rename(value)
  if type(value)~='table'then return aliases[value]or value end
  local out={};for k,v in pairs(value)do out[aliases[k]or k]=rename(v)end;return out
 end
 w=rename(w)
 for _,b in pairs(w.buildings or{})do
  local j=b.schoolJob
  if j and j.goldReserved then j.feeWare='wtGold';j.feeAmount=1;j.feeReserved=true;j.goldReserved=nil end
  if b.type=='htStore'then
   local free=math.max(0,(b.inventory.wtGold or 0)-(b.reservedOut.wtGold or 0))
   b.inventory.wtGold=(b.inventory.wtGold or 0)-free
   b.inventory.wtCopper=(b.inventory.wtCopper or 0)+free*10
  end
 end
 w.saveVersion=2;w.economyVersion=1;w.messages=w.messages or{}
 w.messages[#w.messages+1]={tick=w.tick,text='旧档已迁移：现有熟食保留，空闲金锭折铜板；已付款工序继续。新开局的紧缺物资与体力只对新局生效。'}
 require('sim.Navigation').Invalidate(w)
 return w
end
return M
