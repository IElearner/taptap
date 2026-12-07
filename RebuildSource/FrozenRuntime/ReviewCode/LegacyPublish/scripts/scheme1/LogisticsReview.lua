-- Read the live source ledger and the saved presentation actor for each unit.
-- Quantities already issued to a job and cargo still held by a carrier are
-- separate from a building's current inventory.
local D=require('data.Definitions')
local R={}
R.chains={
 {name='木石与营造',houses={'htForesters','htWoodcutters','htSawmill','htQuarry','htStoneWorks','htSiegeWorkshop'}},
 {name='谷物与面食',houses={'htFarm','htMill','htBakery','htInn'}},
 {name='畜产与皮革',houses={'htFarm','htSwine','htButchers','htTannery','htStables'}},
 {name='鱼盐与酒',houses={'htFishermans','htSaltWell','htSaltWorks','htVineyard','htBrewery','htInn'}},
 {name='采矿与冶炼',houses={'htCoalMine','htIronMine','htGoldMine','htIronSmithy','htMetallurgists','htMoneyHouse'}},
 {name='装备与军需',houses={'htWeaponWorkshop','htArmorWorkshop','htWeaponSmithy','htArmorSmithy','htStables','htBarracks','htWatchTower'}},
 {name='仓储与服务',houses={'htStore','htMoneyHouse','htSchool','htInn','htTownHall'}}
}
local function liveUnit(u)return u and u.alive and (u.team or 'player')=='player'end
function R.Houses(w,chain)
 local rows={}
 for _,kind in ipairs(R.chains[chain].houses)do
  local group={}
  for id,b in pairs(w.buildings)do
   if b.type==kind and (b.team or'player')=='player'and b.state~='destroyed'then group[#group+1]=id end
  end
  table.sort(group)
  for _,id in ipairs(group)do rows[#rows+1]=id end
 end
 return rows
end
local function copyAmounts(t)
 local amounts={};for ware,n in pairs(t or{})do amounts[ware]=n end;return amounts
end
function R.Inspect(session,id)
 local w=session.authority
 local b=w.buildings[id]
 if not b then return end
 local def=D.houses[b.type]
 local result={id=b.id,kind=b.type,tick=w.tick,enabled=b.enabled~=false,waitReason=b.waitReason,
  sourceInventory=copyAmounts(b.inventory),inputs={},outputs={},other={},processes={},deliveries={},workers={},diners={}}
 for ware in pairs(def.inputs or{})do result.inputs[ware]=b.inventory[ware]or 0 end
 for ware in pairs(def.outputs or{})do
  if result.inputs[ware]==nil then result.outputs[ware]=b.inventory[ware]or 0 end
 end
 for ware,n in pairs(b.inventory)do
  if n>0 and result.inputs[ware]==nil and result.outputs[ware]==nil then result.other[ware]=n end
 end
 for uid,u in pairs(w.units)do if liveUnit(u)then
  local d=u.deliveryId and w.deliveries[u.deliveryId]
  if d and d.state=='active'and(d.sourceId==id and d.sourceKind~='ground'or d.destId==id and (not d.destKind or d.destKind=='house'))then
   result.deliveries[#result.deliveries+1]={id=d.id,unit=uid,from=d.sourceId,to=d.destId,destKind=d.destKind,
    targetUnitId=d.targetUnitId,ware=d.ware,phase=d.phase,carried=u.carry and u.carry.ware==d.ware or false,
    returning=d.returning==true or d.phase=='return',pickupCommitted=d.pickupCommitted==true,
    handoverCommitted=d.handoverCommitted==true or d.handoverTick~=nil or (d.phase=='exitDest'and u.carry==nil)}
  end
  local a=session.actors[uid]
  if u.workplaceId==id or b.workerIds and b.workerIds[uid] or b.workerId==uid then
   local t=u.task
   local activity=u.hungerTask and 'meal' or (a and a.house==id and a.mode) or
    (u.restUntil and u.restUntil>w.tick and 'rest') or (t and (t.stage or t.kind)) or u.action or 'idle'
   result.workers[#result.workers+1]={unit=uid,kind=u.type,activity=activity,inside=u.inBuildingId==id}
   if t and t.kind=='production'and t.buildingId==id and t.inputs then
    result.processes[#result.processes+1]={unit=uid,stage=t.stage,inputCommitted=t.inputCommitted==true,inputs=copyAmounts(t.inputs),outputs=copyAmounts(t.outputs)}
   end
  end
  if u.hungerTask and u.hungerTask.innId==id and u.inBuildingId==id then result.diners[#result.diners+1]=uid end
 end end
 for _,v in ipairs({result.deliveries,result.workers,result.processes})do table.sort(v,function(a,b)return a.unit<b.unit end)end
 table.sort(result.diners)
 return result
end
local RoadTiles=require('art.KamRoadTiles')
local StoneRoad=require('scheme1.KamStoneRoad')
R.roadNames={straight='直路',bend='转弯',s='S 形',t='丁字',cross='十字'}
local function completed(w,x,y)
 local key=x..','..y;local r=w.roads[key]
 return w.terrain[key]~='water' and (r==true or r=='complete' or type(r)=='table'and r.state=='complete'and r.roadType~='bridge')
end
local directions={{0,-1,1},{1,0,2},{0,1,4},{-1,0,8}}
local function has(mask,bit)return math.floor(mask/bit)%2==1 end
local function inflection(w,x,y,mask)
 for i,d in ipairs(directions)do if has(mask,d[3])then
  local side=directions[i%4+1][3]
  for n=1,4 do
   local nx,ny=x+d[1]*n,y+d[2]*n
   if not completed(w,nx,ny)then break end
   local other=StoneRoad.Mask(w,nx,ny);local tile=RoadTiles.Get(other)
   if tile==250 then if has(mask,side)~=has(other,side)then return true end;break end
   if tile~=248 or not has(other,d[3])then break end
  end
 end end
 return false
end
R.roadSampleBounds={minX=10,maxX=14,minY=16,maxY=21}
function R.Roads(w,bounds)
 local result={straight={},bend={},s={},t={},cross={}}
 for key in pairs(w.roads)do
  local x,y=key:match('^(%d+),(%d+)$');x,y=tonumber(x),tonumber(y)
  if x and (not bounds or x>=bounds.minX and x<=bounds.maxX and y>=bounds.minY and y<=bounds.maxY) and completed(w,x,y)then
   local mask=StoneRoad.Mask(w,x,y);local tile=RoadTiles.Get(mask)
   local kind=({[250]='bend',[252]='t',[254]='cross'})[tile]or((mask==5 or mask==10)and'straight')
   if kind then
    local point={x=x,y=y,mask=mask};result[kind][#result[kind]+1]=point
    if kind=='bend' and inflection(w,x,y,mask)then result.s[#result.s+1]=point end
   end
  end
 end
 for _,rows in pairs(result)do table.sort(rows,function(a,b)return a.y==b.y and a.x<b.x or a.y<b.y end)end
 return result
end
return R
