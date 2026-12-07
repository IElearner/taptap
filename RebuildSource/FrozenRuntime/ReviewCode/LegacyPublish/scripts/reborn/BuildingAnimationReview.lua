-- All indoor/on-site animation assets, real entities, separate inspection save.
local Data=require('data.BuildingInteractionsV34')
local Plan=require('reborn.FixedTerrainV8')
local Space=require('reborn.Space')
local Book=require('reborn.StockBook')
local Resources=require('reborn.Resources')
local C=require('reborn.Catalog')
local Review={}
function Review.Layout(kind)
 local d=assert(Data.buildings[kind]);local width,height=d.footprint[1],d.footprint[2]
 local col=math.max(0,math.min(width-1,math.floor((width-1)*.5+(d.door[1]-192)/40+.5)))
 local rows={};for y=1,height do rows[y]=string.rep('#',width)end
 rows[height]=string.rep('#',col)..'D'..string.rep('#',width-col-1)
 return Space.Layout(rows)
end
function Review.Phase(w)
 local review=w.buildingAnimationReview
 if review.forcedPhase then return review.forcedPhase end
 local t=(w.tick or 0)%180
 return t<60 and'work'or t<90 and'leave'or t<150 and'rest'or'enter'
end
function Review.Step(w)
 local review=w.buildingAnimationReview
 for _,b in pairs(w.buildings)do
  b.enabled=review.forcedPhase~='rest'and not(review.completeOnce and(b.cycles or 0)>0)
 end
 -- Execute the normal production, ledger and meal code. There is no synthetic
 -- work clock and no manufactured stock change in the animation scenario.
 w.buildingAnimationReview=nil
 w.buildingSceneReviewContext=review
 local okay,why=pcall(require('reborn.Game').Step,w)
 w.buildingSceneReviewContext=nil
 w.buildingAnimationReview=review
 if not okay then error(why)end
 review.phase=review.forcedPhase or'auto'
end
function Review.Create(game,addUnit)
 local w=game.New();w.width,w.height=120,160;w.spatial.width,w.spatial.height=120,160
 w.name='全建筑工作与休息';w.scenario='building-animation-v34';w.geographyVersion=8;w.mapArtVersion=8
 w.fixedMap={id=Plan.id,version=34,masterSha256=Plan.source_sha256}
 w.groundLevels={};w.waterKinds={};w.ramps={};w.bridges={};w.spatial.levels={};w.spatial.ramps={};w.spatial.rampCells={};w.spatial.noBuild={}
 w.buildingAnimationReview={version=35,group=1,phase='auto',groups={},origins={}}
 local review=w.buildingAnimationReview
 for gi,g in ipairs(Data.groups)do
  local bx=((gi-1)%2)*60;local by=math.floor((gi-1)/2)*40
  local group={id=gi,name=g.name,buildingIds={},camera={bx+15,by+12.5,1}}
  review.groups[#review.groups+1]=group;review.origins[#review.origins+1]={bx,by}
  for yy,row in ipairs(Plan.rows)do for xx=1,60 do
   local x,y=bx+xx,by+yy;local key=x..','..y;local sk=Space.Key(x,y);local mark=row:sub(xx,xx)
   w.terrain[key]=mark=='.'and'grass'or mark=='~'and'water'or'mountain'
   w.groundLevels[key]=mark=='~'and-1 or 0;w.spatial.levels[sk]=0
   if mark~='.'then w.spatial.blocked[sk]=true end
   if mark=='~'then w.waterKinds[key]='river'end
  end end
  for _,r in ipairs(Plan.resources)do
   local lx,ly=r.x,r.y
   -- Keep the authored forest/ore around four cleared inspection plots.
   if r.kind~='tree'or lx<3 or lx>29 or ly<2 or ly>24 then
    local a=Resources.Add(w,r.kind,bx+lx,by+ly,r.quantity)
    a.artVariant=r.artVariant;a.artOffsetX=r.artOffsetX;a.artOffsetY=r.artOffsetY
   end
  end
  for i,kind in ipairs(g.buildings)do
   if kind~='htMarket' then
   local d=Data.buildings[kind];local layout=Review.Layout(kind)
   local canvasX=(bx+5+(i-1)%2*10)*40;local canvasY=(by+2+math.floor((i-1)/2)*10)*40
   local x=math.floor((canvasX+d.door[1])/40+.5)-layout.door.x
   local y=math.floor((canvasY+d.door[2])/40+.5)-layout.door.y
   local b=assert(game.AddBuilding(w,kind,x,y,1,true,true,34))
   if kind~='htStore' and not b.workerId then
    local u=addUnit(w,d.role,b.entrance.x,b.entrance.y,'design');b.designPersonId=u.id
   end
   local u=w.units[b.workerId or b.designPersonId];local door=Space.Door(w.spatial.buildings[b.id])
   if u then u.x,u.y=door.x,door.y;u.hidden=true;u.inside=true;u.inBuildingId=b.id;u.direction='S';u.action='idle';u.route=nil end
   group.buildingIds[#group.buildingIds+1]=b.id
   if kind=='htStore'then w.warehouseId=b.id end
   local recipe=C.Recipe(b)
   for ware,n in pairs(recipe and recipe.inputs or{})do Book.Introduce(w.book,'b:'..b.id,ware,n*3,'动画检阅原料')end
   if kind=='htSaltWell'then b.sourceId=Resources.Add(w,'brine',b.x+2,b.y+1,600).id end
   if kind=='htStore'then
    for ware,n in pairs({wtCorn=3,wtTimber=3,wtStone=2})do Book.Introduce(w.book,'b:'..b.id,ware,n,'检阅陈列库存')end
   end
   if kind=='htSchool'or kind=='htMoneyHouse'or kind=='htTownHall'then Book.Introduce(w.book,'b:'..b.id,'wtCopper',6,'检阅服务库存')end
   if kind=='htInn'then Book.Introduce(w.book,'b:'..b.id,'wtBread',12,'检阅供餐库存')end
   if kind=='htInn'then
    b.eaters={};local roles={'utSerf','utCarpenter','utBaker','utSmith','utStonecutter','utMiner'}
    for seat=1,6 do local guest=addUnit(w,roles[seat],door.x,door.y,'design')
     guest.inBuildingId=b.id;guest.inside=true;guest.hidden=true;guest.action='eat';guest.seat=seat;b.eaters[seat]=guest.id
    end
   end
   assert(game.AddRoad(w,b.entrance.x,b.entrance.y,'stone'))
   end
  end
  local first=w.buildings[group.buildingIds[1]]
  for j=2,#group.buildingIds do
   local b=w.buildings[group.buildingIds[j]]
   local path=Space.Route(w.spatial,first.entrance,b.entrance,false)
   if path then for _,p in ipairs(path)do
    local r=Resources.At(w,p.x,p.y)
    if not(r and Resources.Available(w,r))then game.AddRoad(w,p.x,p.y,'stone')end
   end end
  end
 end
 w.paused=false;Review.Step(w);assert(game.Check(w));return w
end
return Review
