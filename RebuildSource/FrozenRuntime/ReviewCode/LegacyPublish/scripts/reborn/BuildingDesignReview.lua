-- A private architectural fixture in the REAL game, with real building entities.
-- Existing save files, opening buildings, recipes and production clocks are untouched.
local Data=require('data.BuildingsV31')
local Space=require('reborn.Space')
local Review={}
function Review.Layout(kind)
 local d=assert(Data.buildings[kind]);local width,height=d.footprint[1],d.footprint[2]
 local rows={};for y=1,height do rows[y]=string.rep('#',width)end
 local column=math.max(0,math.min(width-1,math.floor((width-1)*.5+(d.siteEntrance[1]-128)/40+.5)))
 rows[height]=string.rep('#',column)..'D'..string.rep('#',width-column-1)
 return Space.Layout(rows)
end
function Review.Create(game,addPerson)
 local w=game.New();w.name='全建筑设计检阅';w.scenario='building-design-v31'
 w.buildingDesignReview={version=31,group=1,placement='entrance',groups={},sockets=false}
 for index,g in ipairs(Data.groups)do
  local baseX=5+((index-1)%2)*44;local baseY=9+math.floor((index-1)/2)*23
  local group={id=g.id,name=g.name,buildingIds={},camera={baseX+11,baseY+2.7,1}}
  for j,kind in ipairs(g.buildings)do
   if kind~='htMarket' then
   local d=Data.buildings[kind];local width,height=d.footprint[1],d.footprint[2]
   local x=baseX+((j-1)%3)*8;local y=baseY+math.floor((j-1)/3)*8
   local b=assert(game.AddBuilding(w,kind,x,y,1,true,true,31))
   b.enabled=false;b.phase='建筑空间与人物比例检阅'
   if kind~='htStore' and not b.workerId then local u=addPerson(w,d.role,b.entrance.x,b.entrance.y,'design');b.designPersonId=u.id end
   local u=w.units[b.designPersonId or b.workerId];if u then u.hidden=true;u.inside=true;u.inBuildingId=b.id
   local door=Space.Door(w.spatial.buildings[b.id]);u.x,u.y=door.x,door.y end
   group.buildingIds[#group.buildingIds+1]=b.id
   for xx=x-1,x+width do assert(game.AddRoad(w,xx,y+height))end
   end
  end
  w.buildingDesignReview.groups[#w.buildingDesignReview.groups+1]=group
 end
 assert(game.Check(w));return w
end
return Review
