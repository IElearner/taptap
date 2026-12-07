-- One town, one ledger and one transport network. No per-building demo worlds.
local C=require('reborn.Catalog')
local Book=require('reborn.StockBook')
local Space=require('reborn.Space')
local R=require('reborn.Resources')
local Data=require('data.WorkflowsV43')
local T={}
local districts={
 {name='村镇与公共服务',kinds={'htStore','htInn','htSchool','htMoneyHouse','htTownHall','htBarracks','htWatchTower'}},
 {name='林业与石作',kinds={'htWoodcutters','htForesters','htSawmill','htQuarry','htStoneWorks','htSawmill'}},
 {name='田园与餐食',kinds={'htFarm','htFarm','htFarm','htMill','htMill','htBakery','htFarm','htFarm','htMill','htBakery','htBakery','htBakery'}},
 {name='畜牧、渔盐与酿造',kinds={'htSwine','htButchers','htStables','htVineyard','htBrewery','htTannery','htSaltWell','htSaltWorks','htFishermans','htBakery','htBakery'}},
 {name='矿业与冶炼',kinds={'htCoalMine','htCoalMine','htCoalMine','htIronMine','htIronMine','htGoldMine','htIronSmithy','htIronSmithy','htIronSmithy','htMetallurgists'}},
 {name='军械与加工',kinds={'htWeaponWorkshop','htWeaponWorkshop','htWeaponWorkshop','htArmorWorkshop','htArmorWorkshop','htSiegeWorkshop','htWeaponSmithy','htWeaponSmithy','htWeaponSmithy','htArmorSmithy','htArmorSmithy'}},
}
function T.Create(game,addUnit)
 local w=game.New();w.name='全城工作与物流 · V43';w.scenario='workflow-town-v43'
 w.width,w.height=84,104;w.spatial.width,w.spatial.height=w.width,w.height
 w.workflowTown={version=43,groups={},buildingIds={},initialUnits=0,completed={},startingStock={}}
 w.mapArtVersion=23;w.decoration={};w.resourceRevision=0;w.navigationRevision=0
 local variants={};local row=0;local rows={}
 for _,district in ipairs(districts)do
  local g={name=district.name,buildingIds={}};local minY,maxY
  for i,kind in ipairs(district.kinds)do
   local column=(i-1)%6;if column==0 and i>1 then row=row+1 end
   local x=8+column*12;local street=11+row*9
   rows[street]=true
   local layout=C.Layout({type=kind,geometryVersion=43});local y=street-layout.height
   variants[kind]=(variants[kind]or 0)+1
   local d=C.buildings[kind];local index=math.min(math.max(1,#d.recipes),variants[kind])
   local b=assert(game.AddBuilding(w,kind,x,y,index,true,true,43));g.buildingIds[#g.buildingIds+1]=b.id
   w.workflowTown.buildingIds[#w.workflowTown.buildingIds+1]=b.id
   if kind=='htStore'then w.warehouseId=b.id end
   if kind=='htInn'then
    b.diners={};local door=Space.Door(w.spatial.buildings[b.id])
    for seat=1,6 do
     local u=addUnit(w,seat%2==1 and'utSerf'or'utFarmer',door.x,door.y,'guest')
     u.inBuildingId=b.id;u.hidden=true;u.inside=true;b.diners[seat]=u.id
    end
   end
   minY=math.min(minY or street,street);maxY=math.max(maxY or street,street)
   if d.source then
    local sourceKind=({cornField='corn',wineField='wine',fishWater='fish',goldOre='gold',ironOre='iron'})[d.source]or d.source
    local rx,ry=x+layout.width,y+1
    if d.source=='tree'then
     for yy=y-2,y+2 do for xx=x+7,x+9 do
      if not R.At(w,xx,yy)then local r=R.Add(w,'tree',xx,yy,kind=='htForesters'and 0 or 1);r.artVariant=(xx+yy)%2+1 end
     end end
    elseif d.source=='cornField'or d.source=='wineField'then
     for yy=y-1,y+1 do for xx=x+8,x+10 do
      w.fields[xx..','..yy]={x=xx,y=yy,kind=sourceKind,state='complete',stage='ripe',age=255}
      R.Add(w,sourceKind,xx,yy,1)
     end end
    elseif d.source=='fishWater'then
     rx,ry=x+9,y
     for yy=y-2,y+2 do for xx=x+8,x+10 do w.terrain[xx..','..yy]='water';w.spatial.blocked[Space.Key(xx,yy)]=true end end
     b.sourceId=R.Add(w,'fish',rx,ry,2000).id
    else
     -- Deposits touch the real footprint, with an unobstructed road frontage.
     b.sourceId=R.Add(w,sourceKind,rx,ry,2000).id
    end
   end
  end
  g.camera={41,(minY+maxY)/2-2,.75};w.workflowTown.groups[#w.workflowTown.groups+1]=g;row=row+1
 end
 w.height=math.max(40,16+row*9);w.spatial.height=w.height
 -- Public streets and short front-door spurs are actual grid roads.
 for y in pairs(rows)do for x=4,80 do assert(game.AddRoad(w,x,y),'street collision '..x..','..y)end end
 for y=3,w.height-3 do for _,x in ipairs({4,79})do assert(game.AddRoad(w,x,y),'trunk collision')end end
 for _,b in pairs(w.buildings)do
  local e=b.entrance;local gy=11+math.floor((e.y-11)/9+.5)*9
  for yy=math.min(e.y,gy),math.max(e.y,gy)do assert(game.AddRoad(w,e.x,yy))end
 end
 -- No end products or recipe inputs are prefilled at individual workshops.
 local initial={wtTimber=80,wtStone=80,wtCopper=300,wtBread=60,wtCuredMeat=40,wtWine=40,wtSaltFish=40}
 for ware,n in pairs(initial)do Book.Introduce(w.book,'b:'..w.warehouseId,ware,n,'V43测试城公开开局库存');w.workflowTown.startingStock[ware]=n end
 for i=1,112 do addUnit(w,'utSerf',4,4+i%(w.height-8),'carrier')end
 for _,u in pairs(w.units)do if u.alive then w.workflowTown.initialUnits=w.workflowTown.initialUnits+1 end end
 -- Producers dispatch surplus stock through the town's ordinary warehouse orders.
 w.paused=true;game.PrimeRoads(w);assert(game.Check(w));return w
end
function T.Update(w)
 if not w.workflowTown then return end
 if w.tick%240==0 then
  for _,b in pairs(w.buildings)do
   if b.type=='htMoneyHouse'and Book.Available(w.book,'b:'..b.id,'wtGold')>0 then
    assert(Book.Consume(w.book,'b:'..b.id,'wtGold',1,'钱庄兑换金锭'));assert(Book.Introduce(w.book,'b:'..b.id,'wtCopper',10,'钱庄铸币'))
    w.metrics.exchange=w.metrics.exchange+1
   end
  end
 end
end
function T.Meal(w,b,ware)
 if not w.workflowTown or not b.diners then return end
 b.diningCursor=(b.diningCursor or 0)%6+1
 b.diningServed=b.diningServed or{}
 b.diningServed[b.diningCursor]={tick=w.tick,ware=ware}
end
return T
