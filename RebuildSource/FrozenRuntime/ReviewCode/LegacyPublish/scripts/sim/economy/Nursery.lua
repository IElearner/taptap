-- Finite seedlings belong to the forester, not to decorative table props.
local R=require('sim.economy.Runtime')
local M={capacity=18,ticksPerSeedling=40}
function M.State(b)
 if not b.nursery then local slots={};for i=1,M.capacity do slots[i]={state='empty',growth=0}end;b.nursery={version=1,slots=slots,produced=0,picked=0,planted=0,lost=0}end
 return b.nursery
end
function M.HasReady(b)
 for _,slot in ipairs(M.State(b).slots)do if slot.state=='ready'and not slot.reservedBy then return true end end
 return false
end
function M.Start(w,b,u,index)
 local n=M.State(b);local slots={}
 for i,slot in ipairs(n.slots)do if slot.state=='empty'then slots[#slots+1]=i end end
 if #slots==0 then b.waitReason='等待苗圃中的树苗';return false end
 local t=R.Task(u,'production',b);t.nurseryCare=true;t.nurserySlots=slots;t.recipeIndex=index
 if not R.Reserve(b,u,t,{}, {})then return false end
 local recipe={inputs={},outputs={},houseStages={{action='haIdle',ticks=M.ticksPerSeedling*#slots}}}
 if not require('sim.economy.Production').Start(w,b,u,index,recipe,t)then R.Release(b,t);return false end
 for _,i in ipairs(slots)do local slot=n.slots[i];slot.state='growing';slot.growth=0;slot.careTask=t.id end
 R.Event(w,'nurseryCareStarted',nil,#slots,b.id,t.id,u,'real seedling cultivation');return true
end
function M.Tick(b,t)
 if not t.nurseryCare then return end
 local n=M.State(b);local span=math.max(1,t.totalDuration-(#t.nurserySlots-1)*8)
 for order,i in ipairs(t.nurserySlots)do local slot=n.slots[i]
  if slot.careTask==t.id then slot.growth=math.max(0,math.min(1,((t.totalTicks or 0)-(order-1)*8)/span))end
 end
end
function M.Finish(w,b,u,t)
 if not t.nurseryCare then return end
 local n=M.State(b);local made=0
 for _,i in ipairs(t.nurserySlots)do local slot=n.slots[i]
  if slot.careTask==t.id then slot.state='ready';slot.growth=1;slot.careTask=nil;made=made+1 end
 end
 n.produced=n.produced+made;R.Event(w,'seedlingsProduced',nil,made,t.id,b.id,u,'cultivation complete')
end
function M.Reserve(b,t)
 for i,slot in ipairs(M.State(b).slots)do if slot.state=='ready'and not slot.reservedBy then slot.reservedBy=t.id;t.nurserySlot=i;t.nurseryVersion=1;return true end end
 return false
end
function M.Pick(w,b,u,t)
 if t.nurseryPicked then return true end
 if not t.nurseryVersion then return true end -- a pre-update plant already in transit
 local n=M.State(b);local slot=n.slots[t.nurserySlot]
 if not slot or slot.state~='ready'or slot.reservedBy~=t.id then return false end
 slot.state='empty';slot.growth=0;slot.reservedBy=nil;n.picked=n.picked+1;t.nurseryPicked=true
 u.saplingCarry={buildingId=b.id,slot=t.nurserySlot,taskId=t.id};R.Event(w,'seedlingPicked',nil,1,b.id,u.id,u,'same seedling leaves its nursery slot');return true
end
function M.Plant(w,b,u,t)
 if not t.nurseryVersion then return true end
 if not t.nurseryPicked or not u.saplingCarry or u.saplingCarry.taskId~=t.id then return false end
 if not t.nurseryDelivered then M.State(b).planted=M.State(b).planted+1;t.nurseryDelivered=true;u.saplingCarry=nil;R.Event(w,'seedlingPlanted',nil,1,u.id,b.id,u,'carried seedling becomes a real growing tree')end
 return true
end
function M.Cancel(w,b,u,t)
 if b.type~='htForesters'or not b.nursery then return end
 if t.nurseryCare and t.inputCommitted then return end -- the committed care task remains adoptable
 local n=b.nursery
 for _,slot in ipairs(n.slots)do
  if slot.reservedBy==t.id then slot.reservedBy=nil end
  if slot.careTask==t.id then slot.state='empty';slot.growth=0;slot.careTask=nil end
 end
 if u.saplingCarry and u.saplingCarry.taskId==t.id then n.lost=n.lost+1;u.saplingCarry=nil end
end
function M.Check(w,check)
 for _,b in pairs(w.buildings)do local n=b.nursery
  if n then local ready,carried=0,0
   check(n.version==1 and #n.slots==M.capacity,'invalid nursery '..b.id)
   for _,slot in ipairs(n.slots)do check(slot.state=='empty'or slot.state=='growing'or slot.state=='ready','invalid seedling stage '..b.id);check(type(slot.growth)=='number'and slot.growth>=0 and slot.growth<=1,'invalid seedling growth '..b.id);if slot.state=='ready'then ready=ready+1 end end
   for _,u in pairs(w.units)do if u.saplingCarry and u.saplingCarry.buildingId==b.id then carried=carried+1 end end
   check(n.produced==ready+carried+n.planted+n.lost,'seedling conservation '..b.id)
   check(n.picked==carried+n.planted+n.lost,'picked seedling conservation '..b.id)
  end
 end
end
return M
