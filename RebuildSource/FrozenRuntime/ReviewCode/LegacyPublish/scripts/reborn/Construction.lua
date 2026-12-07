-- Construction advances only with delivered stock and an actual builder on site.
local C=require('reborn.Catalog')
local Clock=require('reborn.TaskClock')
local Book=require('reborn.StockBook')
local M={}
local function release(w,b)
 local u=b.builderId and w.units[b.builderId]
 if u and u.constructionId==b.id then u.constructionId=nil;u.route=nil;u.action='idle';u.state='idle'end
 b.builderId=nil
end
function M.Update(w,b,api)
 if b.site then return require('reborn.ConstructionSite').Update(w,b,api)end
 if not b.enabled then release(w,b);b.phase='已停工';return end
 if not api.allInputs(w,b,b.required)then b.phase='等待建材运输';return end
 local u=b.builderId and w.units[b.builderId]
 if not u or not u.alive or u.constructionId~=b.id then
  b.builderId=nil;u=nil
  for _,id in ipairs(C.Keys(w.units))do local candidate=w.units[id]
   if candidate.role=='builder'and candidate.alive and not candidate.constructionId and not candidate.roadTaskKey and not candidate.roadCooldown and api.setRoute(w,candidate,b.entrance,true)then
    u=candidate;b.builderId=id;u.constructionId=b.id;break
   end
  end
 end
 if not u then b.phase='等待营造匠与连通道路';return end
 if u.route and not api.move(u)then b.phase='营造匠前往施工点';return end
 if math.abs(u.x-b.entrance.x)>1e-7 or math.abs(u.y-b.entrance.y)>1e-7 then release(w,b);return end
 u.action='work';u.state='working';b.phase='营造匠施工中'
 if not b.buildTask then b.buildTask=Clock.New('construction',{{name='build',ticks=120,contact=120}})end
 Clock.Step(b.buildTask,function()
  for ware,n in pairs(b.required)do assert(Book.Consume(w.book,api.aid(b),ware,n,'建筑施工'))end
  b.state='complete';b.required=nil;w.metrics.constructed=w.metrics.constructed+1;release(w,b);return true
 end)
end
return M
