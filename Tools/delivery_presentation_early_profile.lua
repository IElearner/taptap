-- SPDX-License-Identifier: AGPL-3.0-only
__mk_profile_probe=function(ctx)
 local function beforeFunction(path,key,current)
  local api=assert(loadfile(path))();local fn=assert(api[key]);local cells={}
  for i=1,100 do local name=debug.getupvalue(current,i);if not name then break end;cells[name]=i end
  for i=1,100 do local name=debug.getupvalue(fn,i);if not name then break end;assert(cells[name],'Unmatched original renderer upvalue '..name);debug.upvaluejoin(fn,i,current,cells[name])end
  return fn
 end
 local currentFar,currentMount=ctx.Far.Actor,ctx.Mounted.UpdateActor
 local oldFar=beforeFunction('.local-evidence/presentation-early-staging/Tools/distant_actor_recording.before.lua','Actor',currentFar)
 local oldMount=beforeFunction('.local-evidence/presentation-early-staging/Tools/mounted_recording.before.lua','UpdateActor',currentMount)
 local function samples(count,expect)
  local values={};local total,heapMin,heapMax=0,math.huge,0;local heapStart=collectgarbage('count')
  for i=1,count do local start=os.clock();local bytes=ctx.frame();local ms=(os.clock()-start)*1000;values[i]=ms;total=total+ms;assert(bytes==expect,'Complete projection wire changed');local heap=collectgarbage('count');heapMin=math.min(heapMin,heap);heapMax=math.max(heapMax,heap)end
  table.sort(values);return{frames=count,mean=total/count,median=values[math.floor(count/2)+1],p95=values[math.ceil(count*.95)],max=values[#values],heapStartKiB=heapStart,heapEndKiB=collectgarbage('count'),heapMinKiB=heapMin,heapMaxKiB=heapMax,allWireBytesEqual=true}
 end
 ctx.Far.Actor=oldFar;ctx.Mounted.UpdateActor=oldMount;local baseline=samples(60,ctx.stable)
 ctx.Far.Actor=currentFar;ctx.Mounted.UpdateActor=currentMount;local optimized=samples(60,ctx.stable)
 assert(ctx.before==ctx.saved(),'Early path changed authority/actors/cargo')
 local report={schema='presentation-early-complete-frame-profile-1',passed=true,baseline=baseline,optimized=optimized,sharedLiveViewUpvalueCells=true,wireBytes=#ctx.stable,completeFrameByteUnchanged=true,authorityExactUnchanged=true,viewEngineDelta=0,worldAdvanced=false,UnityLaunched=false,GPU=false}
 local f=assert(io.open('Docs/validation/delivery-presentation-early-profile.json','wb'));f:write(cjson.encode(report));f:close();print('EARLY_COMPLETE_FRAME_BYTEEXACT',baseline.mean,optimized.mean)
 -- Diagnostic only. Never enable either mode in production from this tool.
 local mode=collectgarbage('incremental');local incremental=samples(300,ctx.stable)
 local start=os.clock();collectgarbage('generational',20,100);local switchMs=(os.clock()-start)*1000
 local generational=samples(300,ctx.stable);collectgarbage('incremental')
 assert(ctx.before==ctx.saved(),'GC mode changed authority/actors/cargo')
 local gc={schema='presentation-gc-cpu-diagnostic-1',passed=true,originalMode=mode,incremental=incremental,generational=generational,generationalParameters={minor=20,major=100},generationalSwitchMilliseconds=switchMs,sourceSnapshotRetainedBytes=#ctx.before,sourceResourceAndWeakBehavior='Every complete original Frame, including ready/groups/props/room/dining fields, byte-identical for all600 samples; this stationary snapshot does not cover moving-world weak lifetimes',forcedPerFrameCollection=false,worldAdvanced=false,productionModeChanged=false,authorityExactUnchanged=true,UnityLaunched=false,GPU=false}
 local f=assert(io.open('Docs/validation/delivery-presentation-gc.json','wb'));f:write(cjson.encode(gc));f:close();print('GC_COMPLETE_FRAME_BYTEEXACT',incremental.mean,incremental.p95,incremental.max,generational.mean,generational.p95,generational.max)
end
return assert(loadfile('Tools/delivery_presentation_profile.lua'))()
