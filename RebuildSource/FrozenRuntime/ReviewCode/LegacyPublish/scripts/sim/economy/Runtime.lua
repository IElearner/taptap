-- Shared count/ownership operations. No presentation code or engine objects.
local D=require('data.Definitions')
local R={D=D}
function R.Copy(v)if type(v)~='table'then return v end;local x={};for k,a in pairs(v)do x[k]=R.Copy(a)end;return x end
function R.Keys(t)local keys={};for k in pairs(t or{})do keys[#keys+1]=k end;table.sort(keys,function(a,b)if type(a)==type(b)then return a<b end;return tostring(a)<tostring(b)end);return keys end
function R.Event(w,kind,ware,n,source,dest,u,reason)
 w.events[#w.events+1]={tick=w.tick,kind=kind,ware=ware,quantity=n,sourceId=source,destId=dest,unitId=u and u.id,reason=reason}
end
function R.Task(u,kind,b)
 u.economySerial=(u.economySerial or 0)+1
 return{id='economy:'..u.id..':'..u.economySerial,kind=kind,buildingId=b.id,unitId=u.id,stage='return',elapsed=0}
end
function R.Round(v)local f=math.floor(v);local frac=v-f;if frac>.5 or frac==.5 and f%2~=0 then return f+1 end;return f end
function R.Stages(h,recipe)
 local stages={};local total=0
 for _,s in ipairs(recipe.houseStages or{})do local n=s.ticks or(h.animationCounts and h.animationCounts[s.action]and R.Round(h.animationCounts[s.action]*s.cycles))
  if not n then return nil,'missing original house animation count '..tostring(s.action)end
  if n>0 then stages[#stages+1]={action=s.action,ticks=n};total=total+n end
 end
 if #stages==0 and not recipe.outside then
  local n=recipe.insideTicks or recipe.ticks;if not n then return nil,'missing original recipe time'end
  if n>0 then stages[1]={action='work',ticks=n};total=n end
 end
 return stages,total
end
function R.Outputs(recipe)
 if not recipe.outputs then return nil,'missing verified original production multiplier'end
 for _,n in pairs(recipe.outputs)do if type(n)~='number'or n<1 or n%1~=0 then return nil,'invalid original output count'end end
 return R.Copy(recipe.outputs)
end
function R.Capacity(b,ware,kind)
 local h=D.houses[b.type];return(h[kind or 'outputs']or{})[ware]or 0
end
-- A pre-existing metallurgist can hold real copper from the earlier enemy
-- recipe. Offer that stock without adding copper to today's gold recipe or
-- changing its production capacity. Callers still check ownership, quantities,
-- reservations and an actual route before collecting anything.
function R.OffersWare(b,ware)
 local outputs=(D.houses[b.type]or{}).outputs or{}
 return b.type=='htStore'or b.type=='htMoneyHouse'or not not outputs[ware]
  or b.type=='htMetallurgists'and ware=='wtCopper'
end
function R.SpeedStages(b,stages)
 return stages
end
function R.Reserve(b,u,t,inputs,outputs)
 for ware,n in pairs(inputs)do if(b.inventory[ware]or 0)-(b.reservedOut[ware]or 0)<n then return false,'waiting for '..ware end end
 local h=D.houses[b.type]
 for ware,n in pairs(outputs)do if(b.inventory[ware]or 0)+(b.reservedIn[ware]or 0)+n>R.Capacity(b,ware,'outputs')then return false,'output full: '..ware end end
 b.economyReservations=b.economyReservations or{};assert(not b.economyReservations[t.id],'duplicate production reservation')
 for ware,n in pairs(inputs)do b.reservedOut[ware]=(b.reservedOut[ware]or 0)+n end
 for ware,n in pairs(outputs)do b.reservedIn[ware]=(b.reservedIn[ware]or 0)+n end
 t.inputs=R.Copy(inputs);t.outputs=R.Copy(outputs);t.outputReserved=true
 b.economyReservations[t.id]={unitId=u.id,inputs=R.Copy(inputs),outputs=R.Copy(outputs),inputCommitted=false}
 return true
end
function R.Consume(w,b,u,t)
 if t.inputCommitted then return true end
 for ware,n in pairs(t.inputs)do if(b.inventory[ware]or 0)<n or(b.reservedOut[ware]or 0)<n then return false end end
 for _,ware in ipairs(R.Keys(t.inputs))do local n=t.inputs[ware];b.inventory[ware]=b.inventory[ware]-n;b.reservedOut[ware]=b.reservedOut[ware]-n;R.Event(w,'consume',ware,n,b.id,t.id,u,'original production input')end
 t.inputCommitted=true;b.economyReservations[t.id].inputCommitted=true
 return true
end
function R.Release(b,t)
 local record=b.economyReservations and b.economyReservations[t.id];if not record then return end
 if not t.inputCommitted then for ware,n in pairs(record.inputs)do assert((b.reservedOut[ware]or 0)>=n,'production input reservation underflow');b.reservedOut[ware]=b.reservedOut[ware]-n end end
 if t.outputReserved then for ware,n in pairs(record.outputs)do assert((b.reservedIn[ware]or 0)>=n,'production output reservation underflow');b.reservedIn[ware]=b.reservedIn[ware]-n end end
 t.outputReserved=false;b.economyReservations[t.id]=nil
end
function R.Random(w,n)
 w.randomState=((w.randomState or w.seed or 1)*48271)%2147483647
 return w.randomState%n+1
end
function R.Publish(b,u,t,paused)
 local step=t.stages and t.stages[t.stageIndex or 1]
 b.production={taskId=t.id,unitId=u.id,recipeIndex=t.recipeIndex,stage=t.stage,stageTicks=t.stageTicks or 0,stageDuration=step and step.ticks or t.workTicks or 0,totalTicks=t.totalTicks or 0,totalDuration=t.totalDuration or 0,action=step and step.action or t.action,paused=paused or false,inputCommitted=t.inputCommitted or false}
 b.progress=(t.totalDuration or 0)>0 and math.min(1,(t.totalTicks or 0)/t.totalDuration)or 0
end
-- Frame numbers are source animation indices, never a renderer's four-frame approximation.
-- KM_UnitActionStay.Execute advances AnimStep once per fixed simulation tick.
function R.Visual(u,t,phase,action,elapsed,duration,options)
 options=options or{}
 local counts=D.units[u.type]and D.units[u.type].animationCounts
 local directions=counts and counts[action]
 local count=type(directions)=='table'and directions[u.direction]or directions
 count=type(count)=='number'and math.max(1,count)or 1
 local still=options.stillFrame
 u.visualAnimation={version=1,owner='economy',taskId=t and t.id,phase=phase,action=action,
  direction=u.direction,elapsedTicks=elapsed or 0,durationTicks=duration or 0,
  frameIndex0=still or math.max(0,(elapsed or 1)-1)%count,frameCount=count,
  loop=still==nil,stillFrame=still,paused=options.paused or false,
  visibility=options.visibility or(u.inBuildingId and'inside'or'world'),
  carryWare=u.carry and u.carry.ware,toolSemantic=options.toolSemantic or action,
  sourceRef=options.sourceRef or'src/units/tasks/KM_UnitTaskMining.pas'}
end
function R.WalkVisual(w,u,t,target,action,phase)
 local nav=require('sim.Navigation')
 local reached
 if phase=='return'and not u.carry then reached=nav.WalkCommute(w,u,target)
 else reached=nav.Walk(w,u,target,false)end
 R.Visual(u,t,phase,action,u.walkAnimationTicks or 0,0)
 return reached
end
function R.DoorVisual(w,u,t,b,goingIn,action)
 local nav=require('sim.Navigation')
 local reached=nav.WalkDoor(w,u,b,goingIn)
 R.Visual(u,t,goingIn and'enterHouse'or'exitHouse',action or'uaWalk',u.walkAnimationTicks or 0,0,
  {visibility=u.inBuildingId and'inside'or'door',sourceRef='src/units/actions/KM_UnitActionGoInOut.pas'})
 return reached
end
function R.EnterHouse(w,u,t,b,action)
 if u.inBuildingId==b.id then return true end
 local nav=require('sim.Navigation')
 if u.doorHouseId==b.id or R.At(u,nav.Entrance(w,b))then return R.DoorVisual(w,u,t,b,true,action)end
 R.WalkVisual(w,u,t,nav.Entrance(w,b),action or'uaWalk','return')
 return false
end
function R.HouseVisual(b,step,elapsed,stageIndex)
 if not b.production or not step then return end
 local count=D.houses[b.type].animationCounts and D.houses[b.type].animationCounts[step.action]or 1
 b.production.animation={version=1,action=step.action,stageIndex=stageIndex,
  elapsedTicks=elapsed,durationTicks=step.ticks,frameCount=count,
  frameIndex0=math.max(0,elapsed-1)%math.max(1,count),loop=true,
  sourceRef='src/units/KM_UnitWorkPlan.pas'}
end
function R.At(u,p)return math.abs(u.x-p.x)<.00001 and math.abs(u.y-p.y)<.00001 end
return R
