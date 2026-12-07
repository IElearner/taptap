-- Remake enemy settlement policy. Shares real world geometry and DAT recipes;
-- no virtual stock, free reinforcements, offline catchup, or timer-only armies.
local D=require('data.Definitions')
local W=require('sim.World')
local N=require('sim.Navigation')
local B={}
local function keys(t)local a={}for k in pairs(t or{})do a[#a+1]=k end;table.sort(a);return a end
local function event(w,kind,b,ware,n,u)
 w.events[#w.events+1]={tick=w.tick,kind=kind,sourceId=b and b.id,ware=ware,quantity=n,unitId=u and u.id,
  campId=b and b.campId or u and u.campId,factionId=b and b.factionId or u and u.factionId,reason='enemy settlement'}
end
local function destination(w,id)local b=w.buildings[id];return b and b.state~='destroyed'and b.enabled~=false and b end
local function live(w,id)local b=w.buildings[id];return b and b.state=='complete'and b.enabled~=false and b end
local function stamp(o,c)o.team='enemy';o.factionId=c.factionId;o.campId=c.id;o.settlementId=c.id;return o end
local layout={'htStore','htSchool','htBarracks','htInn','htFarm','htMill','htBakery','htWoodcutters','htSawmill','htCoalMine','htIronMine','htIronSmithy','htWeaponWorkshop','htWeaponSmithy','htArmorSmithy'}
function B.IsBaseBuilding(b)return b and b.team=='enemy'and b.enemyBase==true end
function B.Initialize(w,c,p)
 if c.base then return c.base end
 p=p or{};c.factionId=c.factionId or('enemy-'..c.id)
 local annexation=w.campaign and w.campaign.rules and w.campaign.rules.annexation
 local x=math.max(2,math.min(w.width-26,math.floor(c.x)-12))
 local y=math.max(2,math.min(w.height-27,math.floor(c.y)-12))
 local base={version=1,buildingIds={},workerIds={},carrierIds={},builderIds={},resourceIds={},trained=0,recruitLimit=p.recruitLimit or((p.campSize or 6)*4),populationRemaining=p.recruitLimit or((p.campSize or 6)*4),garrisonLimit=(p.campSize or 6)*2,x=x,y=y}
 c.base=base
 base.developing=p.developing or nil;base.totalArmyLimit=p.totalArmyLimit
 if p.developing then base.development={index=1,planned={},completed={}};base.goldIncome=0;base.tuitionPaid=0 end
 if annexation and base.development then
  base.development.types={'htFarm','htMill','htBakery','htForesters','htGoldMine','htMetallurgists'}
  if(p.campSize or 0)>=70 then base.development.types={'htFarm','htMill','htBakery','htFarm','htMill','htBakery','htForesters','htGoldMine','htMetallurgists'}end
 end
 -- Scenario foundations reserve actual land once, never on load. Existing
 -- player structures are never deleted or overwritten.
 local occupied={}
 for _,b in pairs(w.buildings)do if b.state~='destroyed'then for _,v in ipairs(N.Footprint(b))do occupied[v.x..','..v.y]=true end end end
 for yy=y,y+25 do for xx=x,x+24 do if not occupied[xx..','..yy]then w.terrain[xx..','..yy]='grass' end end end
 for _,rid in ipairs(keys(w.resources))do local r=w.resources[rid];if r.x>=x and r.x<=x+24 and r.y>=y and r.y<=y+25 then
  -- Preserve every pre-existing resource unit; move obstructing scenery to
  -- the reserved outer margin before laying scenario foundations.
  local placed=false
  for yy=y+28,w.height do for xx=x,math.min(w.width,x+24)do local k=xx..','..yy;local taken=occupied[k]
   if not taken then for _,other in pairs(w.resources)do if other~=r and other.x==xx and other.y==yy and(other.quantity or 0)>0 then taken=true;break end end end
   if not taken and not placed then r.x,r.y=xx,yy;w.terrain[k]='grass';placed=true;break end
  end;if placed then break end end
 end end
 for i,kind in ipairs(layout)do
  local bx,by=x+((i-1)%4)*6,y+math.floor((i-1)/4)*6
  local candidate={type=kind,x=bx,y=by};local clear=true
  if p.developing then
   local Geo=require('scheme1.NativeGeometry');local cells=Geo.Cells(w,candidate);local north=by
   for _,v in ipairs(cells)do north=math.min(north,v.y)end
   -- A measured roof/prop can extend north of its source DAT footprint.
   -- Keep it inside its six-cell plot instead of blocking the cross street.
   by=by+(by-north);candidate.y=by;N.SetPhysicalFootprint(candidate,Geo.Cells(w,candidate))
  end
  for _,v in ipairs(N.Footprint(candidate))do if occupied[v.x..','..v.y]then clear=false end end
  if clear then
   local b=stamp(W.AddBuilding(w,kind,bx,by,true),c);b.enemyBase=true;b.baseRole=D.houses[kind].name;b.destroyEffectText=kind=='htBarracks'and'摧毁后无法装备新兵'or kind=='htSchool'and'摧毁后无法训练新兵'or kind=='htStore'and'摧毁后失去储备与转运'or kind=='htInn'and'摧毁后断绝驻军补给'or'摧毁后停止此处生产';base.buildingIds[#base.buildingIds+1]=b.id;base[kind]=b.id
   if p.developing then N.SetPhysicalFootprint(b,N.Footprint(candidate))end
   for _,v in ipairs(N.Footprint(b))do occupied[v.x..','..v.y]=true end
   local e=N.Entrance(w,b)
   if D.houses[kind].worker and D.houses[kind].worker~='utNone'and kind~='htBarracks'then local u=stamp(W.AddUnit(w,D.houses[kind].worker,e.x,e.y),c);u.enemyWorkplaceId=b.id;base.workerIds[#base.workerIds+1]=u.id;b.enemyWorkerId=u.id end
  end
 end
 -- Grid roads avoid every footprint; entrance spurs connect to this grid.
 for yy=y,y+24 do for xx=x,x+24 do if(xx-x)%6==5 or(yy-y)%6==5 then w.roads[xx..','..yy]={x=xx,y=yy,state='complete',team='enemy',campId=c.id}end end end
 for _,bid in ipairs(base.buildingIds)do local b=w.buildings[bid];local e=N.Entrance(w,b);for xx=e.x,b.x+5 do w.roads[xx..','..e.y]={x=xx,y=e.y,state='complete',team='enemy',campId=c.id}end end
 c.x,c.y=x+11,y+23
 w.resourceRevision=(w.resourceRevision or 0)+1;N.Invalidate(w)
 local source=N.Entrance(w,assert(w.buildings[base.htStore]))
 local resourceCenters={}
 for _,r in pairs(w.resources)do resourceCenters[r.x..','..r.y]=true end
 local function accessibleSite(cx,cy)
  local key=cx..','..cy
  if occupied[key]or resourceCenters[key]or w.roads[key]or w.fields[key]
   or cy==y+10 and cx>=x and cx<=x+3 or not N.Passable(w,cx,cy,false)then return nil end
  for _,d in ipairs({{0,-1},{1,0},{0,1},{-1,0}})do
   local point={x=cx+d[1],y=cy+d[2]}
   if N.Passable(w,point.x,point.y,false)and N.Find(w,source,point,false)then return point end
  end
 end
 -- Finite trees and seams are ordinary world resources, visible on exploration.
 for i=1,(p.developing and 14 or 12)do
  local kind=i<=8 and'tree'or(i<=10 and'iron'or i<=12 and'coal'or'gold')
  local rx=x+((i-1)%8)*3;local ry=y+25+math.floor((i-1)/8)
  local access
  if p.developing then
   -- A visible resource centre can still be enclosed by the expanded collision
   -- surface of an existing neutral seam. Choose legal scenario land before
   -- the game starts; never move or erase those original rocks during play.
   for radius=0,24 do
    for dy=-radius,radius do for dx=-radius,radius do
     if not access and math.max(math.abs(dx),math.abs(dy))==radius then
      local point=accessibleSite(rx+dx,ry+dy)
      if point then rx,ry=rx+dx,ry+dy;access=point end
     end
    end end
    if access then break end
   end
   assert(access,'enemy scenario has no reachable resource site')
  end
  local free=ry<=w.height and not occupied[rx..','..ry]
  for _,r in pairs(w.resources)do if r.x==rx and r.y==ry and(r.quantity or 0)>0 then free=false end end
  if free then
   local id=w.nextId;w.nextId=id+1;local n=kind=='tree'and 4 or 120
   w.terrain[rx..','..ry]='grass'
   w.resources[id]=stamp({id=id,kind=kind,type=kind,x=rx,y=ry,quantity=n,initialQuantity=n,maxQuantity=n,renewable=false,enemyAccess=access},c);base.resourceIds[#base.resourceIds+1]=id
   resourceCenters[rx..','..ry]=true
   w.resourceRevision=(w.resourceRevision or 0)+1;N.Invalidate(w)
  end
 end
 N.Invalidate(w)
 -- Preserve legal scenario positions, otherwise spread the roster over actual
 -- free tiles. Never stack a whole wave on three guard coordinates.
 local standing={}
 for _,u in pairs(w.units)do if u.alive and not u.inBuildingId and u.campId~=c.id then standing[math.floor(u.x+.5)..','..math.floor(u.y+.5)]=true end end
 for _,uid in ipairs(base.workerIds)do local u=w.units[uid];standing[u.x..','..u.y]=true end
 local function place(u,keep)
  local k=math.floor(u.x+.5)..','..math.floor(u.y+.5)
  if keep and not standing[k]and(not p.developing or not w.roads[k])and N.Passable(w,math.floor(u.x+.5),math.floor(u.y+.5),false)then standing[k]=true;return end
  for radius=0,24 do for dy=-radius,radius do for dx=-radius,radius do
   local xx,yy=c.x+dx,c.y+dy;local key=xx..','..yy
   if math.max(math.abs(dx),math.abs(dy))==radius and not standing[key]and(not p.developing or not w.roads[key])and N.Passable(w,xx,yy,false)then u.x,u.y=xx,yy;standing[key]=true;return end
  end end end
  error('enemy settlement has no legal standing place')
 end
 for _,uid in ipairs(c.unitIds)do local u=w.units[uid];if u then stamp(u,c);place(u,true);u.guardX,u.guardY=u.x,u.y end end
 local carriers=annexation and((p.campSize or 0)>=70 and 12 or(p.campSize or 0)>=45 and 9 or(p.campSize or 0)>=30 and 8 or 6)or 6
 base.initialCarriers=carriers
 for i=1,carriers+2 do local u=stamp(W.AddUnit(w,i<=carriers and'utSerf'or'utBuilder',c.x,c.y),c);place(u,false);local ids=i<=carriers and base.carrierIds or base.builderIds;ids[#ids+1]=u.id end
 local store=w.buildings[base.htStore];if store then store.inventory={wtCopper=p.startCopper or base.recruitLimit*10,wtBread=annexation and math.max(24,(p.campSize or 6)*3)or 24,wtTimber=24,wtStone=20}end
 local inn=w.buildings[base.htInn];if inn then inn.inventory.wtBread=12 end
 -- Four real plots let one farmer rotate harvesting while the other crops
 -- mature. Mill/bakery DAT recipes and actual delivery remain the bottleneck.
 base.field={x=x,y=y+10};base.fields={}
 for i=0,3 do local plot={x=x+i,y=y+10};base.fields[#base.fields+1]=plot
  w.fields[plot.x..','..plot.y]={x=plot.x,y=plot.y,buildingId=base.htFarm,quantity=0,growth=0,age=1,stage='growing',state='complete',kind='corn',team='enemy',campId=c.id}
 end
 w.resourceRevision=(w.resourceRevision or 0)+1;N.Invalidate(w);return base
end
local function field(w,base,key)if key then return w.fields[key]end;return base.field and w.fields[base.field.x..','..base.field.y]end
local function count(b,ware)return b and(b.inventory[ware]or 0)or 0 end
local function eatBread(w,c,b,u)
 if count(b,'wtBread')<=0 then return false end
 b.inventory.wtBread=b.inventory.wtBread-1;event(w,'consume',b,'wtBread',1,u)
 if c.base.developing then
  local max=D.constants.conditionMax or 2700
  local restore=D.chinese and D.chinese.foodRestore.wtBread or .4
  u.condition=math.min(max,(u.condition or 0)+math.floor(max*restore))
 else u.condition=2700 end
 return true
end
local function meal(w,c,u,threshold)
 if not c.base.developing then return false end
 local H=require('sim.Hunger');local scope=require('sim.FactionWorld').Settlement(w,c)
 if not u.hungerTask and(u.condition or 0)<threshold then H.BeginMeal(scope,u)end
 if u.hungerTask then H.AdvanceMeal(scope,u);return true end
 return false
end
local function guardPoint(w,c,u)
 local used={}
 for _,id in ipairs(c.unitIds)do local other=w.units[id]
  if other and other.alive and other.id~=u.id and other.guardX and other.guardY then used[other.guardX..','..other.guardY]=true end
 end
 for _,r in pairs(w.resources)do used[r.x..','..r.y]=true end
 for radius=0,16 do for dy=-radius,radius do for dx=-radius,radius do
  local x,y=c.x+dx,c.y+dy;local key=x..','..y
  if math.max(math.abs(dx),math.abs(dy))==radius and not used[key]and not w.roads[key]and not w.fields[key]
   and N.Passable(w,x,y,false)and N.Find(w,u,{x=x,y=y},false)then return x,y end
 end end end
 return u.x,u.y
end
local function move(w,u,p,road)
 if u.inBuildingId or u.inDoorway then local b=w.buildings[u.inBuildingId or u.doorHouseId];if b and b.state=='complete'then N.WalkDoor(w,u,b,false);return false end;u.inBuildingId=nil;u.inDoorway=nil;u.doorHouseId=nil end
 if road=='source'then return N.WalkSource(w,u,p)end
 return N.Walk(w,u,p,road)
end
local function enter(w,u,b,road)
 if u.inBuildingId==b.id then return true end
 if u.inDoorway and u.doorHouseId==b.id then return N.WalkDoor(w,u,b,true)end
 if move(w,u,N.Entrance(w,b),road or false)then return N.WalkDoor(w,u,b,true)end
 return false
end
local function available(b,inputs)for ware,n in pairs(inputs)do if count(b,ware)<n then return false end end;return true end
local function consume(w,b,inputs,u)for _,ware in ipairs(keys(inputs))do local n=inputs[ware];b.inventory[ware]=count(b,ware)-n;event(w,'consume',b,ware,n,u)end end
local function produce(w,b,outputs,u)for _,ware in ipairs(keys(outputs))do local n=outputs[ware];b.inventory[ware]=count(b,ware)+n;event(w,'produce',b,ware,n,u)end end
local function recipe(b)
 local recipes=D.houses[b.type].recipes or{}
 if b.type=='htWeaponWorkshop'then return recipes[1]end
 if b.type=='htWeaponSmithy'then return recipes[1]end
 if b.type=='htArmorSmithy'then for _,r in ipairs(recipes)do for ware in pairs(r.outputs)do if count(b,ware)<4 then return r end end end;return nil end
 return recipes[1]
end
local gatherKinds={htWoodcutters={'tree','wtTrunk'},htCoalMine={'coal','wtCoal'},htIronMine={'iron','wtIronOre'},htGoldMine={'gold','wtGoldOre'}}
local function resourceApproach(w,u,r)
 if r.enemyAccess and N.Passable(w,r.enemyAccess.x,r.enemyAccess.y,false)and N.Find(w,u,r.enemyAccess,false)then return{x=r.enemyAccess.x,y=r.enemyAccess.y}end
 -- A seam or tree can be worked from any reachable cardinal edge. The north
 -- edge may contain another real resource, even when the seam is accessible.
 for _,d in ipairs({{0,-1},{1,0},{0,1},{-1,0}})do
  local point={x=r.x+d[1],y=r.y+d[2]}
  if N.Passable(w,point.x,point.y,false)and N.Find(w,u,point,false)then return point end
 end
end
local function work(w,c,u)
 local base=c.base;local b=live(w,u.enemyWorkplaceId);if not b then return end
 local t=u.enemyTask
 if not t and meal(w,c,u,800)then return end
 if t and t.kind=='plant'then
  local tree=w.resources[t.resourceId]
  if not tree then u.enemyTask=nil;return end
  if t.phase=='out'then if move(w,u,t.point,false)then t.phase='work' end
  elseif t.phase=='work'then
   u.action='work';t.progress=t.progress+1
   if t.progress>=90 then tree.state='growing';tree.age=1;tree.quantity=0;tree.plantedTick=w.tick;w.resourceRevision=(w.resourceRevision or 0)+1;event(w,'treePlanted',b,nil,1,u);t.phase='home' end
  elseif enter(w,u,b)then u.enemyTask=nil end
  return
 end
 if t and t.kind=='gather'then
  local r=t.resourceId and w.resources[t.resourceId]or field(w,base,t.fieldKey)
  if t.phase=='out'then if move(w,u,t.point,false)then t.phase='work';t.progress=0 end
  elseif t.phase=='work'then
   u.action='work';t.progress=t.progress+1
   if t.progress>=t.duration then
    if t.resourceId then if not r or(r.quantity or 0)<=0 then u.enemyTask=nil;return end;r.quantity=r.quantity-1;w.resourceRevision=(w.resourceRevision or 0)+1 end
    if not t.resourceId then r.quantity=0;r.growth=0;r.age=1;r.stage='growing' end
    u.carry={ware=t.ware,quantity=1,sourceId=t.resourceId or b.id,enemy=true};t.phase='home'
   end
  elseif enter(w,u,b)then produce(w,b,{[t.ware]=1},u);u.carry=nil;u.enemyTask=nil end
  return
 end
 if not enter(w,u,b)then return end
 if t then t.progress=t.progress+1;u.action='work';if t.progress>=t.duration then produce(w,b,t.outputs,u);u.enemyTask=nil end;return end
 -- Workers consume actual local food. No food means work stops until supplied.
 if not base.developing and(u.condition or 0)<400 then
  if count(b,'wtBread')<=0 then b.waitReason='等待军粮';return end
  eatBread(w,c,b,u)
 end
 if b.type=='htFarm'then
  if count(b,'wtCorn')>=8 then return end
  for _,p in ipairs(base.fields or{base.field})do local key=p.x..','..p.y;local f=field(w,base,key)
   if f and(not f.buildingId or f.buildingId==b.id)and f.quantity>=1 then u.enemyTask={kind='gather',phase='out',point={x=p.x,y=p.y},fieldKey=key,ware='wtCorn',duration=90,progress=0};return end
  end
  return
 end
 if b.type=='htForesters'then
  local growing=0
  for _,id in ipairs(base.resourceIds)do local tree=w.resources[id];if tree and tree.state=='growing'then growing=growing+1 end end
  if growing>=4 then return end
  for _,id in ipairs(base.resourceIds)do local tree=w.resources[id]
   if tree and tree.kind=='tree'and tree.quantity<=0 and tree.state~='growing'then
    local point=resourceApproach(w,u,tree)
    if point then u.enemyTask={kind='plant',phase='out',resourceId=id,point=point,progress=0};return end
   end
  end
  return
 end
 local gather=gatherKinds[b.type]
 if gather then
  if count(b,gather[2])>=8 then return end
  for _,rid in ipairs(base.resourceIds)do local r=w.resources[rid];if r and r.kind==gather[1]and r.quantity>0 then
   local point=resourceApproach(w,u,r);if point then u.enemyTask={kind='gather',phase='out',point=point,resourceId=rid,ware=gather[2],duration=300,progress=0};return end
  end end;return
 end
 local r=recipe(b);if not r then return end
 for ware,n in pairs(r.outputs)do if count(b,ware)+n>8 then return end end
 if available(b,r.inputs)then consume(w,b,r.inputs,u);local out={}for ware,n in pairs(r.outputs)do out[ware]=n end;u.enemyTask={kind='produce',progress=0,duration=r.ticks or 300,outputs=out}end
end
local function demand(b,ware,base)
 if b.state~='complete'then
  local t=b.construction;if not t or t.phase=='prepare'then return 0 end
  return math.max(0,(t.required[ware]or 0)-(t.consumed[ware]or 0))
 end
 if ware=='wtBread'then
  if base and base.developing then return b.type=='htInn'and 16 or b.type=='htBarracks'and base.recruitId and 1 or 0 end
  return b.type=='htInn'and 16 or b.type=='htBarracks'and 8 or b.enemyWorkerId and 2 or 0
 end
 if b.type=='htSchool'and ware=='wtCopper'then return 10 end
 if b.type=='htBarracks'then
  if ware=='wtAxe'or ware=='wtSword'or ware=='wtIronShield'or ware=='wtIronArmor'then return 6 end;return 0
 end
 return(D.houses[b.type].inputs or{})[ware]or 0
end
local function carrier(w,c,u)
 if u.deliveryId then
  require('sim.Logistics').AdvanceCarrier(require('sim.FactionWorld').Settlement(w,c),u);return
 end
 local t=u.enemyDelivery
 if not t and not u.carry and meal(w,c,u,800)then return end
 if t then
  local s,d=live(w,t.sourceId),destination(w,t.destId)
  if not s and not u.carry then
   local old=w.buildings[t.destId];if old then old.reservedIn[t.ware]=math.max(0,(old.reservedIn[t.ware]or 0)-1)end
   u.enemyDelivery=nil;return
  end
  if not d then
   -- Keep the same physical cargo and find a surviving same-base store.
   d=live(w,c.base.htStore);if not d then u.waitReason='仓库已毁，保留携货';return end
   local old=w.buildings[t.destId];if old then old.reservedIn[t.ware]=math.max(0,(old.reservedIn[t.ware]or 0)-1)end
   d.reservedIn[t.ware]=(d.reservedIn[t.ware]or 0)+1;t.destId=d.id
  end
  if t.phase=='source'then
   if enter(w,u,s,'source')then
    if count(s,t.ware)<=0 then s.reservedOut[t.ware]=math.max(0,(s.reservedOut[t.ware]or 0)-1);d.reservedIn[t.ware]=math.max(0,(d.reservedIn[t.ware]or 0)-1);u.enemyDelivery=nil;return end
    s.inventory[t.ware]=count(s,t.ware)-1;s.reservedOut[t.ware]=math.max(0,(s.reservedOut[t.ware]or 0)-1)
    u.carry={ware=t.ware,quantity=1,sourceId=s.id,destId=d.id,enemy=true};t.phase='dest';event(w,'pickup',s,t.ware,1,u)
   end
  elseif(d.state=='complete'and enter(w,u,d,true)or d.state~='complete'and move(w,u,N.Entrance(w,d),true))then d.inventory[t.ware]=count(d,t.ware)+1;d.reservedIn[t.ware]=math.max(0,(d.reservedIn[t.ware]or 0)-1);event(w,'delivery',d,t.ware,1,u);u.carry=nil;u.enemyDelivery=nil end
  return
 end
 if not c.base.developing and(u.condition or 0)<400 then
  local inn=live(w,c.base.htInn)
  if not inn or count(inn,'wtBread')<=0 then return end
  if enter(w,u,inn)then eatBread(w,c,inn,u)end;return
 end
 if(w.tick+u.id)%20~=0 then return end
 -- Inventories cannot change during this synchronous search. Keep each source's
 -- original sorted ware order, sharing that work across destination candidates.
 local sourceWares={}
 local best
 local last=c.base.deliveryLast or{};c.base.deliveryLast=last
 local readyFood=0
 for _,id in ipairs(c.base.buildingIds)do local house=live(w,id)
  if house then readyFood=readyFood+math.max(0,count(house,'wtBread')-(house.reservedOut.wtBread or 0))end
 end
 local function prefer(priority,score)
  if not best then return true end
  if c.base.developing then
   -- Ordinary expansion still shares service by age. Only real food/tuition
   -- emergencies form strict tiers, so old iron jobs cannot outrank famine
   -- while normal first-crop inputs remain eligible beside construction.
   local urgent,previous=priority>=2000,best.priority>=2000
   if urgent~=previous then return urgent end
   if urgent and priority~=best.priority then return priority>best.priority end
  end
  return score>best.score
 end
 -- KaM warriors OrderFood once and a serf delivers one real item. Do not make
 -- a garrison compete with residents for six Inn seats or abandon its post.
 if c.base.developing then
  local max=D.constants.UNIT_MAX_CONDITION or 2700
  for _,id in ipairs(c.unitIds)do local soldier=w.units[id]
   if soldier and soldier.alive and not soldier.foodDeliveryId and not soldier.hungerTask
    and not soldier.inBuildingId and not soldier.inDoorway and not soldier.enemyRecruitExit
    and soldier.condition<max*(D.constants.TROOPS_FEED_MAX or .55)then
    for _,sid in ipairs(c.base.buildingIds)do local s=live(w,sid)
     if s and count(s,'wtBread')-(s.reservedOut.wtBread or 0)>demand(s,'wtBread',c.base)then
      local priority=soldier.condition<=400 and 4500 or 2500
      local entry=N.Entrance(w,s)
      local home=u.inBuildingId and w.buildings[u.inBuildingId]
      local origin=home and N.Entrance(w,home)or u
      local score=-soldier.condition-(N.LengthDiag(entry,soldier)+N.LengthDiag(origin,entry))*3
      if prefer(priority,score)and N.ApproachRoute(w,entry,soldier)and N.SourceRoute(w,origin,entry,true)then
       best={s=s,soldier=soldier,ware='wtBread',priority=priority,score=score}
      end
     end
    end
   end
  end
 end
 for _,did in ipairs(c.base.buildingIds)do local d=destination(w,did)
  if d then for _,sid in ipairs(c.base.buildingIds)do local s=live(w,sid)
   if s and s.id~=d.id then
    local wares=sourceWares[sid];if not wares then wares=keys(s.inventory);sourceWares[sid]=wares end
    for _,ware in ipairs(wares)do local target=demand(d,ware,c.base)
     if count(d,ware)+(d.reservedIn[ware]or 0)<target and count(s,ware)-(s.reservedOut[ware]or 0)>demand(s,ware,c.base)then
      local key=d.id..':'..ware
      local priority=d.state~='complete'and 600 or(d.type=='htSchool'or ware=='wtBread')and 400 or 0
      -- Food and income crews need their real tuition before another ordinary
      -- workshop. Ready-to-eat emergency food remains the higher tier.
      if c.base.developing and d.type=='htSchool'and ware=='wtCopper'
       and(c.base.pendingEssentialHire or c.base.pendingFoodHire)then priority=3000 end
      if c.base.developing and readyFood<12 and(d.type=='htMill'and ware=='wtCorn'
       or d.type=='htBakery'and ware=='wtFlour')then priority=2000 end
      if c.base.developing and d.type=='htInn'and ware=='wtBread'and count(d,ware)<=1 then
       for _,actor in pairs(w.units)do if actor.alive and actor.campId==c.id and(actor.condition or 0)<=800 then priority=5000;break end end
      end
      local score=priority+w.tick-(last[key]or 0)-N.LengthDiag(N.Entrance(w,s),N.Entrance(w,d))*3
      if prefer(priority,score)and N.RoadConnected(w,N.Entrance(w,s),N.Entrance(w,d))then best={s=s,d=d,ware=ware,key=key,priority=priority,score=score}end
     end
    end
   end
  end end
 end
 if best then
  if best.soldier then
   require('sim.Logistics').TryAssignTroopFood(require('sim.FactionWorld').Settlement(w,c),u,best.s,best.soldier,best.ware)
   return
  end
  local s,d,ware=best.s,best.d,best.ware
  s.reservedOut[ware]=(s.reservedOut[ware]or 0)+1;d.reservedIn[ware]=(d.reservedIn[ware]or 0)+1
  last[best.key]=w.tick;u.enemyDelivery={sourceId=s.id,destId=d.id,ware=ware,phase='source'}
 end
end
local essentialHirePriority={htBakery=300,htMill=200,htFarm=100,htGoldMine=90,htMetallurgists=80}
local foodCrew={htBakery=true,htMill=true,htFarm=true}
local function incomeTuition(w,base,chosen)
 local reserved=0
 for _,kind in ipairs({'htGoldMine','htMetallurgists'})do
  local id=base[kind];local b=id and live(w,id)
  local worker=b and b.enemyWorkerId and w.units[b.enemyWorkerId]
  local funded=base.schoolJob and id and base.schoolJob.workplaceId==id
  if not(worker and worker.alive)and not funded and not(chosen and chosen==id)then
   reserved=reserved+10
  end
 end
 return reserved
end
local function actualCopper(w,base)
 local coins=0
 for _,id in ipairs(base.buildingIds)do local b=w.buildings[id]
  if b and b.state~='destroyed'then coins=coins+count(b,'wtCopper')end
 end
 for _,id in ipairs(base.carrierIds)do local u=w.units[id]
  if u and u.alive and u.carry and u.carry.ware=='wtCopper'then coins=coins+u.carry.quantity end
 end
 return coins
end
local function recruit(w,c)
 local base=c.base;local school,barracks=live(w,base.htSchool),live(w,base.htBarracks)
 base.pendingFoodHire=nil;base.pendingEssentialHire=nil
 if not school then return end
 if base.recruitId then
  if not barracks then return end
  local u=w.units[base.recruitId]
  if not u or not u.alive then base.recruitId=nil;return end
  if not enter(w,u,barracks)then return end
  local kind=available(barracks,D.units.utSwordFighter.equipment)and'utSwordFighter'or'utMilitia'
  if count(barracks,'wtBread')<1 or not available(barracks,D.units[kind].equipment)then return end
  consume(w,barracks,D.units[kind].equipment,u);consume(w,barracks,{wtBread=1},u)
  u.type=kind;u.hp=D.units[kind].hp;u.condition=2700;u.guardX,u.guardY=c.x,c.y;u.enemyRecruitExit=barracks.id
  if base.developing then u.guardX,u.guardY=guardPoint(w,c,u);u.enemyGuardReturning=true end
  c.unitIds[#c.unitIds+1]=u.id;base.recruitId=nil;base.trained=base.trained+1;event(w,'equip',barracks,nil,1,u);return
 end
 -- Developing towns recruit against their living roster and actual funds.
 -- The legacy finite pool is retained only for old non-developing camps.
 if not base.developing and base.populationRemaining<=0 and not base.schoolJob then return end
 local coins=base.developing and actualCopper(w,base)or 0
 local hire
 for _,id in ipairs(base.buildingIds)do local b=live(w,id);local kind=b and D.houses[b.type].worker
  if kind and kind~='utNone'and b.type~='htBarracks'
   and not(base.schoolJob and base.schoolJob.workplaceId==id)
   and not(b.enemyWorkerId and w.units[b.enemyWorkerId]and w.units[b.enemyWorkerId].alive)
   and(not base.developing or coins>=10+(foodCrew[b.type]and 0 or incomeTuition(w,base,id)))then
   local priority=base.developing and(essentialHirePriority[b.type]or 0)or 0
   if not hire or priority>hire.priority then hire={unitType=kind,workplaceId=b.id,priority=priority,food=foodCrew[b.type]}end
  end
 end
 base.pendingEssentialHire=base.developing and hire and hire.priority>0 or nil
 local living=0;for _,id in ipairs(c.unitIds)do if w.units[id]and w.units[id].alive then living=living+1 end end
 if not base.schoolJob and not hire and(not barracks or living>=(base.totalArmyLimit or base.garrisonLimit or 24))then return end
 if base.schoolJob then
  base.schoolJob.progress=base.schoolJob.progress+1
  local duration=D.constants.schoolTrainTicks+(base.developing and D.constants.schoolExitDelay or 0)
  if base.schoolJob.progress>=duration then
   local job=base.schoolJob;local e=base.developing and N.Door(w,school)or N.Entrance(w,school);local u=stamp(W.AddUnit(w,job.unitType or'utRecruit',e.x,e.y),c);u.condition=2700
   if base.developing then u.inBuildingId=school.id;u.trainedAt=school.id;u.enemyTrainingReceipt=job.receiptId end
   if job.workplaceId then local b=live(w,job.workplaceId);if b then b.enemyWorkerId=u.id;u.enemyWorkplaceId=b.id end;base.workerIds[#base.workerIds+1]=u.id else base.recruitId=u.id end
   base.schoolJob=nil;event(w,'trained',school,nil,1,u)
   local record=w.events[#w.events];record.receiptId=job.receiptId;record.startedTick=job.startedTick;record.trainTicks=duration
  end
 elseif count(school,'wtCopper')>=10 and(not base.developing or coins>=10+(hire and hire.food and 0 or incomeTuition(w,base,hire and hire.workplaceId)))then
  consume(w,school,{wtCopper=10});base.populationRemaining=math.max(0,base.populationRemaining-1)
  base.feeSerial=(base.feeSerial or 0)+1;local receipt='enemy-tuition:'..c.id..':'..base.feeSerial
  w.events[#w.events].receiptId=receipt
  base.tuitionPaid=(base.tuitionPaid or 0)+10
  base.schoolJob={progress=base.developing and 1 or 0,unitType=hire and hire.unitType or'utRecruit',workplaceId=hire and hire.workplaceId,startedTick=w.tick,receiptId=receipt}
  w.events[#w.events+1]={tick=w.tick,kind='enemyTrainingStarted',sourceId=school.id,campId=c.id,factionId=c.factionId,
   unitType=base.schoolJob.unitType,workplaceId=base.schoolJob.workplaceId,receiptId=receipt,copper=10}
 end
end
-- Finish only work/cargo that was already paid for before surrender. New
-- production and dispatch belong to the player's ordinary region economy.
function B.AdvanceAnnexed(w,c,u)
 if u.enemyTask then work(w,c,u)
 elseif u.enemyDelivery or u.deliveryId then carrier(w,c,u)end
end
function B.Update(w)
 if w.paused then return end
 -- Hunger has no observable work between condition ticks. In particular avoid
 -- globally sorting units and looking up their camp on those ticks.
 if w.tick%(D.constants.UNIT_CONDITION_PACE or 8)==0 then
  local baseCamps={}
  for _,c in ipairs((w.exploration or{}).camps or{})do if c.base then baseCamps[c.id]=true end end
  for _,id in ipairs(keys(w.units))do local u=w.units[id]
   if u.alive and u.team=='enemy'and u.campId then
    if baseCamps[u.campId]then
     if not(u.hungerTask and u.hungerTask.seat)then u.condition=math.max(0,(u.condition or 0)-1)end
     if u.condition<=0 then B.OnUnitDeath(w,u);u.alive=false;u.deathTick=w.tick;u.state='dead';u.action='die';u.path=nil;u.combatOrder=nil;event(w,'hungerDeath',nil,nil,0,u)end
    end
   end
  end
 end
 for _,c in ipairs((w.exploration or{}).camps or{})do if c.base and c.owner~='player'and not c.base.defeated then
  for _,id in ipairs(c.base.resourceIds)do local tree=w.resources[id];if tree and tree.state=='growing'then
   tree.age=math.min(255,1+math.floor((w.tick-tree.plantedTick)*254/2400))
   if tree.age>=255 then tree.state=nil;tree.quantity=tree.maxQuantity or 4;w.resourceRevision=(w.resourceRevision or 0)+1;N.Invalidate(w)end
  end end
  for _,p in ipairs(c.base.fields or{c.base.field})do local f=p and w.fields[p.x..','..p.y]
   local farm=f and live(w,f.buildingId or c.base.htFarm);local farmer=farm and w.units[farm.enemyWorkerId]
   if f and f.state=='complete'and farmer and farmer.alive and f.quantity==0 then f.growth=f.growth+1;f.age=math.min(255,1+math.floor(f.growth*254/900));if f.growth>=900 then f.quantity=1;f.stage='ripe' end end
  end
  if c.base.developing then
   local mint=live(w,c.base.htMetallurgists);local amount=count(mint,'wtGold')
   if mint and amount>0 then
    local price=require('sim.Exchange').Rates.wtGold;consume(w,mint,{wtGold=amount})
    mint.inventory.wtCopper=count(mint,'wtCopper')+amount*price;c.base.goldIncome=c.base.goldIncome+amount*price
    w.events[#w.events+1]={tick=w.tick,kind='enemyGoldExchanged',sourceId=mint.id,campId=c.id,factionId=c.factionId,ware='wtGold',quantity=amount,copper=amount*price}
   end
  end
  for _,id in ipairs(c.base.workerIds)do local u=w.units[id];if u and u.alive then
   if u.hungerTask then meal(w,c,u,800)else work(w,c,u)end
  end end
  for _,id in ipairs(c.base.carrierIds)do local u=w.units[id];if u and u.alive then carrier(w,c,u)
   elseif u and(u.enemyDelivery or u.carry)then B.OnUnitDeath(w,u)
   end end
  for _,id in ipairs(c.unitIds)do local u=w.units[id];if u and u.alive then
   if u.enemyRecruitExit then local b=live(w,u.enemyRecruitExit);if not b or N.WalkDoor(w,u,b,false)then u.enemyRecruitExit=nil end
   elseif c.base.developing then
    if u.enemySupplyTask then u.enemySupplyTask=nil;u.enemyGuardReturning=true end
    if not u.raidId and u.state~='fighting'then
     if u.hungerTask then meal(w,c,u,1700);u.enemyGuardReturning=true
     elseif u.enemyGuardReturning then
      if move(w,u,{x=u.guardX,y=u.guardY},false)then u.enemyGuardReturning=nil;u.path=nil;u.action='idle';u.state='idle'end
     end
    end
   elseif u.enemySupplyTask or(u.condition or 0)<400 then
    -- Supply owns the complete walk to the inn and back to the guard point.
    -- The soldier becomes raid-ready only after physically returning home.
    local inn=live(w,c.base.htInn)
    if u.raidId or u.state=='fighting'then u.enemySupplyTask=nil
    else
     local task=u.enemySupplyTask
     if task==true then task={phase=(u.condition or 0)>=400 and'return'or'inn'};u.enemySupplyTask=task end
     if not task and inn and count(inn,'wtBread')>0 then task={phase='inn'};u.enemySupplyTask=task end
     if task then
      if task.phase=='return'then
       if move(w,u,{x=u.guardX or c.x,y=u.guardY or c.y},false)then u.enemySupplyTask=nil;u.path=nil;u.action='idle' end
      elseif not inn then task.phase='return'
      elseif move(w,u,N.Entrance(w,inn),false)and count(inn,'wtBread')>0 then
       eatBread(w,c,inn,u);task.phase='return';event(w,'enemySupplyConsumed',inn,'wtBread',1,u)
      end
     end
    end
   end
  end end
  require('sim.EnemyConstruction').Update(w,c)
  recruit(w,c);B.Defeated(w,c)
 end end
end
function B.OnUnitDeath(w,u)
 if u.team~='enemy'and not u.annexedLegacy then return end
 if u.deliveryId then
  require('sim.Logistics').OnUnitDeath(w,u)
 end
 if u.hungerTask then require('sim.Hunger').OnDeath(w,u)end
 local t=u.enemyDelivery
 if t then
  local s,d=w.buildings[t.sourceId],w.buildings[t.destId]
  if s and t.phase=='source'then s.reservedOut[t.ware]=math.max(0,(s.reservedOut[t.ware]or 0)-1)end
  if d then d.reservedIn[t.ware]=math.max(0,(d.reservedIn[t.ware]or 0)-1)end
 end
 if u.carry then
  w.groundCargo=w.groundCargo or{};local id=w.nextId;w.nextId=id+1
  w.groundCargo[id]={id=id,x=u.x,y=u.y,carry=u.carry,state='ground',team=u.team or'enemy',campId=u.campId,settlementId=u.settlementId,factionId=u.factionId,buildingId=u.inBuildingId or u.doorHouseId}
  event(w,'cargoDropped',nil,u.carry.ware,1,u);u.carry=nil
 end
 u.enemyDelivery=nil;u.enemyTask=nil;u.enemySupplyTask=nil;u.annexedLegacy=nil
end
function B.OnBuildingDestroyed(w,b)
 local annexed=w.settlementVersion and b.campId and(b.team or'player')=='player'
 if not B.IsBaseBuilding(b)and not annexed then return end
 if b.type=='htSchool'then
  for _,camp in ipairs((w.exploration or{}).camps or{})do if camp.id==b.campId and camp.base and camp.base.schoolJob then
   local job=camp.base.schoolJob;camp.base.schoolJob=nil
   w.events[#w.events+1]={tick=w.tick,kind='enemyTrainingCancelled',sourceId=b.id,campId=camp.id,receiptId=job.receiptId,reason='school destroyed'}
  end end
 end
 local u=b.enemyWorkerId and w.units[b.enemyWorkerId]
 if u and(not annexed or u.annexedLegacy)then
  if u.annexedLegacy and u.carry then B.OnUnitDeath(w,u)end
  u.enemyTask=nil;u.enemyWorkplaceId=nil;u.annexedLegacy=nil;u.inBuildingId=nil;u.inDoorway=nil;u.path=nil
 end
 for _,id in ipairs(keys(w.units))do local actor=w.units[id];local t=actor.enemyDelivery
  if t and(t.sourceId==b.id or t.destId==b.id)then
   local src,dest=w.buildings[t.sourceId],w.buildings[t.destId]
   if t.phase=='source'then
    if src then src.reservedOut[t.ware]=math.max(0,(src.reservedOut[t.ware]or 0)-1)end
    if dest then dest.reservedIn[t.ware]=math.max(0,(dest.reservedIn[t.ware]or 0)-1)end
    actor.enemyDelivery=nil;actor.path=nil
   elseif t.destId==b.id then
    if dest then dest.reservedIn[t.ware]=math.max(0,(dest.reservedIn[t.ware]or 0)-1)end
    t.destId=nil;t.phase='stranded';actor.path=nil
    for _,c in ipairs((w.exploration or{}).camps or{})do if c.id==actor.campId and c.base then
     local store=live(w,c.base.htStore)
     if store and store.id~=b.id then t.destId=store.id;t.phase='dest';store.reservedIn[t.ware]=(store.reservedIn[t.ware]or 0)+1 end
    end end
   end
  end
 end
end
function B.Defeated(w,c)
 if c.owner=='player'then return true end
 if not c.base then return false end
 for _,id in ipairs(c.base.buildingIds)do local b=w.buildings[id];if b and b.state~='destroyed'then return false end end
 for _,id in ipairs(c.unitIds)do local u=w.units[id];if u and u.alive then return false end end
 if not c.base.defeated then
  c.base.defeated=true
  for _,collection in ipairs({w.resources,w.fields or{},w.roads,w.groundCargo or{}})do for _,o in pairs(collection)do
   if type(o)=='table'and o.campId==c.id and o.team=='enemy'then o.team=nil;o.factionId=nil end
  end end
  w.resourceRevision=(w.resourceRevision or 0)+1
 end
 return true
end
function B.Check(w,check)
 for _,c in ipairs((w.exploration or{}).camps or{})do local b=c.base;if b then
  local valid=b.version==1 and type(b.populationRemaining)=='number'and type(b.recruitLimit)=='number'and b.populationRemaining>=0 and b.populationRemaining<=b.recruitLimit
  check(valid,'敌营人口记录无效')
  local f=field(w,b);check(b.defeated or type(f)=='table'and type(f.growth)=='number'and type(f.quantity)=='number','敌营农田记录无效')
  for _,name in ipairs({'buildingIds','workerIds','carrierIds','resourceIds'})do check(type(b[name])=='table','敌营名册无效')end
  for _,id in ipairs(b.buildingIds or{})do local house=w.buildings[id];check(house and house.campId==c.id and(c.owner=='player'and(house.team or'player')=='player'or B.IsBaseBuilding(house)),'敌营建筑归属无效')end
 end end
end
return B
