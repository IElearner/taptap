-- A separate test setup on the ordinary fixed map. No player save is touched.
local Resources=require('reborn.Resources')
local Book=require('reborn.StockBook')
local C=require('reborn.Catalog')
local Space=require('reborn.Space')
local R={}
function R.Create(api)
 local w=api.CreateReviewFoundation(24539);w.name='新版侧廊伐木屋交互检阅';w.scenario='woodcutters-review-v23'
 local targets={}
 for _,kind in ipairs({'htWoodcutters','htSawmill'})do
  local function validate(world,buildingKind,x,y)
   if not api.CanBuilding(world,buildingKind,x,y)then return false end
   if buildingKind~='htWoodcutters'then return true end
   local layout=C.buildings[buildingKind].layout
   local proposed={type=buildingKind,x=x,y=y,entrance=Space.Street({x=x,y=y,layout=layout})}
   local count=0
   for _,r in pairs(world.resources)do if r.kind=='tree'and Resources.Available(world,r)and math.abs(r.x-proposed.entrance.x)+math.abs(r.y-proposed.entrance.y)<=12 then
    local sites,spatial=Resources.Sites(world,proposed,r)
    for _,p in ipairs(sites)do if Space.Route(spatial,proposed.entrance,p,false)then count=count+1;break end end
   end end
   return count>=6
  end
  local site,path=Resources.FindBuildingSite(w,kind,validate)
  assert(site,'没有合法检阅落点：'..kind)
  local b=assert(api.AddBuilding(w,kind,site.x,site.y,1,true))
  for _,p in ipairs(path)do assert(api.AddRoad(w,p.x,p.y,'stone'))end
  targets[#targets+1]=b.id
 end
 local b=w.buildings[targets[1]];local saw=w.buildings[targets[2]];saw.enabled=false
 assert(Book.Introduce(w.book,'b:'..b.id,'wtTrunk',4,'伐木屋检阅公开初始库存'))
 w.woodcuttersReview={version=23,hutId=b.id,sawmillId=saw.id,initialLogs=4}
 w.testNotes='独立检阅档：公开预建伐木屋与锯木坊，伐木屋初始4原木。预运行到首次实际交木后的小憩；启用锯木坊可检阅脚夫实际取木，停用后可观察木堆积累。普通开局四座建筑保持。'
 w.paused=false
 for _=1,3000 do
  api.Step(w)
  if b.workerJob.phase=='rest'then break end
 end
 assert(b.workerJob.phase=='rest'and b.inventory.wtTrunk==5,'首次交木未完成')
 assert(api.Check(w));w.speed=1;w.paused=false
 return w
end
return R
