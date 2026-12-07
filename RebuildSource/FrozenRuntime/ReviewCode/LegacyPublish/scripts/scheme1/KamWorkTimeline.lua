-- Read-only animation timing. Recipe ownership, input consumption and output
-- commits remain in the simulation. haWork describes the original house art;
-- it is never implicitly treated as a humanoid uaWork animation.
local D=require('data.Definitions')
local Runtime=require('sim.economy.Runtime')
local K={}
local timelines=setmetatable({},{__mode='k'})
function K.Describe(kind,recipe)
 if not recipe then return nil end
 if timelines[recipe]then return timelines[recipe]end
 local house=assert(D.houses[kind],'unknown house timing')
 local stages,total=Runtime.Stages(house,recipe)
 if not stages then return nil,total end
 local rows={};local at=0
 for i,stage in ipairs(stages)do
  rows[i]={action=stage.action,startTick=at,endTick=at+stage.ticks,ticks=stage.ticks,
   frameCount=(house.animationCounts or{})[stage.action]}
  at=at+stage.ticks
 end
 local result={kind=kind,stages=rows,totalTicks=total,
  source=recipe.source or'src/units/KM_UnitWorkPlan.pas:FindPlan',
  timingProvider='sim.economy.Runtime.Stages',outside=recipe.outside==true,
  avatarAnimationIsIndependent=true}
 timelines[recipe]=result;return result
end
function K.At(kind,recipe,ticks)
 local timeline,why=K.Describe(kind,recipe);if not timeline then return nil,why end
 if timeline.totalTicks<=0 then return nil end
 local clock=math.max(0,math.min(timeline.totalTicks-.000001,ticks))
 for index,stage in ipairs(timeline.stages)do if clock<stage.endTick then
  local elapsed=clock-stage.startTick;local frames=stage.frameCount
  return {action=stage.action,stageIndex=index,stageElapsedTicks=elapsed,stageTicks=stage.ticks,
   frameCount=frames,frameIndex0=frames and math.floor(elapsed)%frames or nil,
   totalTicks=timeline.totalTicks,source=timeline.source,avatarAnimationIsIndependent=true}
 end end
end
function K.FromNative(building,unit)
 local task=unit and unit.task;local production=building.production
 if not task or task.kind~='production'or not production then return nil end
 local shown=production.animation
 if shown then
  return {action=shown.action,stageIndex=shown.stageIndex,stageElapsedTicks=shown.elapsedTicks,
   stageTicks=shown.durationTicks,frameCount=shown.frameCount,frameIndex0=shown.frameIndex0,
   source=shown.sourceRef,sourceClock='native-published-house-animation',avatarAnimationIsIndependent=true}
 end
 local recipe=D.houses[building.type].recipes[task.recipeIndex]
 local phase=K.At(building.type,recipe,production.totalTicks or 0)
 if not phase then return nil end
 -- Upgrades may change stage duration. The already-running task is the
 -- authority; expose its clock rather than starting a second timer.
 local index=production.stageIndex or task.stageIndex or 1
 local stage=task.stages and task.stages[index]
 phase.stageIndex=index;phase.action=production.action or stage and stage.action or phase.action
 phase.stageElapsedTicks=production.stageTicks or task.stageTicks or 0
 phase.stageTicks=production.stageDuration or stage and stage.ticks or phase.stageTicks
 local count=(D.houses[building.type].animationCounts or{})[phase.action]
 phase.frameCount=count;phase.frameIndex0=count and math.floor(phase.stageElapsedTicks)%count or nil
 phase.sourceClock='native-production';return phase
end
function K.FromClock(kind,recipe,task,fractionalTick)
 if not task or task.done then return nil end
 local active=task.phases and task.phases[task.index]
 if not active or(active.name~='work'and active.name~='process')then return nil end
 local timeline,why=K.Describe(kind,recipe);if not timeline then return nil,why end
 local fraction=math.max(0,math.min(1,((task.elapsed or 0)+(fractionalTick or 0))/active.ticks))
 local phase=K.At(kind,recipe,fraction*timeline.totalTicks)
 if phase then phase.sourceClock='legacy-production-normalized';phase.normalized=true end
 return phase
end
return K
