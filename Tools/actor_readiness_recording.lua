-- SPDX-License-Identifier: AGPL-3.0-only
-- The source function alone determines required current pose and optional warm
-- dependencies. Share DistantActors' original Request/Pump queue and callbacks.
local M={};local SDK,stream,bound;local actors={}
local Skin=require('scheme1.SkinnedActors');local Resources=require('scheme1.ViewResources')
function M.Configure(sdk,data,options)
 SDK=assert(sdk);if data then SDK.AddResources(data)end
 stream=assert(options and options.stream,'Configure near readiness with the shared distant resource stream')
 assert(stream.ResourceState and stream.WithResources and stream.ResourcesReady and stream.ResourceRequests,'Shared stream API unavailable')
 M.Reset()
end
function M.Reset()actors={};bound=nil;Skin.ClearReadiness()end
function M.Begin(s)
 assert(stream,'Configure original actor readiness first');stream.ResourceState()
 if bound~=s.world then bound=s.world;Skin.ClearReadiness()end;actors={}
end
function M.Probe(id,definition,pose)
 assert(stream and bound,'Call far.Begin(s), then near.Begin(s), before ReadyPose')
 local required,optional={},{};local resources=stream.ResourceState()
 local original=Resources.Request
 Resources.Request=function(state,kind,path,priority)
  if state==resources and path then local row={kind=kind,path=path,key=kind..':'..path,priority=priority or 0}
   if (priority or 0)<1 then required[row.key]=row else optional[row.key]=row end
  end
  return original(state,kind,path,priority)
 end
 local okay,result=pcall(function()return stream.WithResources(function()return Skin.ReadyPose(definition,pose,resources)end)end)
 Resources.Request=original;if not okay then error(result,0)end
 local function rows(values)local out={};for _,row in pairs(values)do out[#out+1]=row end;table.sort(out,function(a,b)return a.key<b.key end);return out end
 local row={ready=result==true,required=rows(required),optional=rows(optional)};actors[tostring(id)]=row;return row.ready,row
end
function M.WarmDiningBridge(definition,seat)
 return stream.WithResources(function()return Skin.WarmDiningBridge(definition,seat,stream.ResourceState())end)
end
function M.ResourcesReady(keys)return stream.ResourcesReady(keys)end
function M.Frame()
 local r=stream.ResourceState()
 return{actors=actors,requests=stream.ResourceRequests(),resources={queued=#r.queue,started=r.started,completed=r.completed,active=r.active},originalReadyPose=true,sharedOriginalRequestPump=true}
end
return M
