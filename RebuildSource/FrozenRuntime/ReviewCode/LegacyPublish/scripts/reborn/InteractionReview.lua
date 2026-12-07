-- Same normal map and simulation, with a separate, disclosed inspection setup.
local Resources=require('reborn.Resources')
local Book=require('reborn.StockBook')
local M={}
function M.FindSite(w,kind,validate)return Resources.FindBuildingSite(w,kind,validate)end
function M.Create(api)
 local w=api.CreateReviewFoundation(24539);w.name='地形与造路检阅';w.reviewPurpose=w.fixedMap and'fixed-map-interaction-v8'or'terrain-interaction-v6'
 local stock=w.buildings[w.warehouseId].inventory
 for ware,quantity in pairs({wtTimber=80,wtStone=60,wtBread=80,wtCuredMeat=40})do
  if(stock[ware]or 0)<quantity then Book.Introduce(w.book,'b:'..w.warehouseId,ware,quantity-(stock[ware]or 0),'检阅档公开开局物资')end
 end
 w.reviewTargets={}
 for _,kind in ipairs({'htWoodcutters','htQuarry','htFishermans','htCoalMine','htIronMine','htGoldMine','htSawmill','htIronSmithy','htMetallurgists'})do
  local proposed,path=M.FindSite(w,kind,api.CanBuilding);assert(proposed,'检阅建筑没有合法可达落点：'..kind)
  local b=assert(api.AddBuilding(w,kind,proposed.x,proposed.y,1,false))
  for _,p in ipairs(path)do assert(api.AddRoad(w,p.x,p.y,'stone'))end
  w.reviewTargets[#w.reviewTargets+1]=b.id
 end
 w.testNotes='与普通开局相同的地图、资源与规则。检阅档公开配置80木材、60石料、80面包、40肉；建筑实际收料施工，预先运行6500步。存档与普通游戏隔离。'
 w.paused=false
 for _=1,6500 do api.Step(w)end
 for _,id in ipairs(w.reviewTargets)do local b=w.buildings[id];assert(b.state=='complete','检阅建筑施工未完成：'..b.type)end
 -- Leave a few genuine road plans ready for inspection after resuming.
 w.roadReviewTargets={}
 local added=0
 for y=18,23 do for x=11,18 do
  if added<3 and not w.roads[x..','..y]and api.CanRoad(w,x,y)then
   assert(api.PlanRoad(w,x,y));w.roadReviewTargets[#w.roadReviewTargets+1]={x=x,y=y};added=added+1
  end
 end end
 assert(added==3,'missing free road review cells')
 w.testNotes=w.testNotes..' 另附单格道路规划，继续游戏后可检阅营造匠挖地、脚夫运石、铺路完成。'
 assert(api.Check(w));w.paused=true;w.speed=1;return w
end
return M
