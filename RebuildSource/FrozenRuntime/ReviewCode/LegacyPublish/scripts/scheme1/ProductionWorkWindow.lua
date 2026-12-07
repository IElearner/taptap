-- Renderer-only windows over the authoritative task's immutable stage plan.
-- A station may bind different Blender clips to repeated actions or to the
-- actual intermediate object's fractions. Compiled plans live outside saves.
local M={}
local plans=setmetatable({},{__mode='k'})
-- HouseVisual publishes completed ticks as 1..N (its first drawable is
-- elapsed-1). The fallback/legacy timelines already start at zero. Normalize
-- only the published clock before interpolating a display interval.
function M.ElapsedTicks(phase,fraction)
 local ticks=phase.stageElapsedTicks
 if phase.sourceClock=='native-published-house-animation'then ticks=ticks-1 end
 return math.max(0,ticks)+(fraction or 0)
end
local function resolve(d,name)
 name=d.clipAliases and d.clipAliases[name]or name
 assert(name and d.clips[name],'missing authored production segment '..tostring(name))
 return name
end
local function compile(task,job,d,rules)
 local plan={job=job,definition=d,rules=rules,starts={},segments={}}
 for _,rule in ipairs(rules)do
  assert(rule.clip and type(rule.stageIndex)=='number','segment requires native stage index and clip')
  local stage=assert(task.stages[rule.stageIndex],'authored segment stage missing')
  assert(not rule.action or rule.action==stage.action,'authored segment action differs from native stage')
  assert((rule.from or 0)>=0 and(rule.to or 1)<=1 and(rule.from or 0)<(rule.to or 1),'invalid production fraction')
  resolve(d,rule.clip)
 end
 local at=0
 for index,stage in ipairs(task.stages)do
  plan.starts[index]=at
  local edges={0,1};local rows={}
  for _,rule in ipairs(rules)do if rule.stageIndex==index then
   rows[#rows+1]=rule;edges[#edges+1]=rule.from or 0;edges[#edges+1]=rule.to or 1
  end end
  table.sort(edges);local unique={}
  for _,edge in ipairs(edges)do if #unique==0 or edge-unique[#unique]>.00000001 then unique[#unique+1]=edge end end
  for i=1,#unique-1 do
   local first,last=unique[i],unique[i+1];local mid=(first+last)*.5;local selected
   for _,rule in ipairs(rows)do if mid>=(rule.from or 0)and mid<(rule.to or 1)then
    assert(not selected or selected==rule.clip,'ambiguous production clips in same native window')
    selected=rule.clip
   end end
   selected=resolve(d,selected or job.phaseClips and job.phaseClips[stage.action]or job.clip)
   local startTick,endTick=at+first*stage.ticks,at+last*stage.ticks
   local previous=plan.segments[#plan.segments]
   if previous and previous.clip==selected then previous.endTick=endTick
   else plan.segments[#plan.segments+1]={clip=selected,startTick=startTick,endTick=endTick}end
  end
  at=at+stage.ticks
 end
 plan.totalTicks=at;return plan
end
function M.At(task,job,d,recipeKey,index,elapsed)
 local bank=d and d.productionBank
 local rules=bank and bank.stageWorkBindings and bank.stageWorkBindings[recipeKey]
 if not rules then return end
 assert(task and task.stages and task.stages[index],'missing native work stage')
 local plan=plans[task]
 if not plan or plan.job~=job or plan.definition~=d or plan.rules~=rules then
  plan=compile(task,job,d,rules);plans[task]=plan
 end
 local duration=task.stages[index].ticks
 local clock=plan.starts[index]+math.max(0,math.min(duration-.0000001,elapsed))
 local low,high=1,#plan.segments
 while low<high do
  local mid=(low+high)//2
  if clock<plan.segments[mid].endTick then high=mid else low=mid+1 end
 end
 local row=plan.segments[low]
 return row.clip,clock-row.startTick,row.endTick-row.startTick
end
return M
