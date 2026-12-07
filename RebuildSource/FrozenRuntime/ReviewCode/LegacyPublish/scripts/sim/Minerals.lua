-- Remake balance, deliberately independent of the original KaM ore quantities.
local policy=require('data.ChineseRules').minerals
local M={}
local updateCaches=setmetatable({},{__mode='k'})
function M.Initialize(r)
 local kind=r.kind or r.type
 if not policy.quantities[kind]then return end
 -- Old saves keep every remaining unit. A missing baseline adopts the remaining
 -- amount; it must never upgrade the deposit to the new-world starting stock.
 if r.initialQuantity==nil then r.initialQuantity=math.max(0,r.quantity or 0)end
 if r.maxQuantity==nil then r.maxQuantity=kind=='brine'and math.max(policy.quantities.brine,r.initialQuantity)or r.initialQuantity end
 r.renewable=kind=='brine'
end
function M.New(r)
 local amount=policy.quantities[r.kind or r.type]
 if amount then r.quantity=amount;r.initialQuantity=amount;r.maxQuantity=amount;r.renewable=(r.kind or r.type)=='brine'end
 return r
end
function M.Update(w)
 local cache=updateCaches[w]
 if not cache or cache.objects~=w.resources or cache.revision~=(w.resourceRevision or 0)then
  cache={objects=w.resources,revision=w.resourceRevision or 0,brine={}}
  for _,r in pairs(w.resources)do M.Initialize(r);if(r.kind or r.type)=='brine'then cache.brine[#cache.brine+1]=r end end
  updateCaches[w]=cache
 end
 -- Ordinary deposits have no per-tick work. Only renewable brine needs a
 -- clock; new/replaced deposits initialize on resource membership revisions.
 for _,r in ipairs(cache.brine)do
  if r.renewable and(r.kind or r.type)=='brine'then
   -- Start the clock on first observation, including an old save. Never award
   -- elapsed offline time or replenish an empty legacy deposit on load.
   if r.brineRegenTick==nil then r.brineRegenTick=w.tick end
   local elapsed=w.tick-r.brineRegenTick
   if elapsed>=policy.brineRegenTicks then
    local n=math.floor(elapsed/policy.brineRegenTicks)
    r.brineRegenTick=r.brineRegenTick+n*policy.brineRegenTicks
    local quantity=math.min(r.maxQuantity or 0,(r.quantity or 0)+n)
    if quantity~=(r.quantity or 0)then r.quantity=quantity;w.resourceRevision=(w.resourceRevision or 0)+1 end
   elseif elapsed<0 then r.brineRegenTick=w.tick end
  end
 end
end
return M
