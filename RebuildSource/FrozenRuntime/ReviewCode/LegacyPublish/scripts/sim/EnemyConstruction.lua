-- Enemy policy uses the same material ledger, levelling and hammer clocks as
-- player construction. Only the decision to rebuild/extend is AI-specific.
local D=require('data.Definitions')
local N=require('sim.Navigation')
local W=require('sim.World')
local C=require('sim.Construction')
local F=require('sim.FactionWorld')
local E={}
local function stamp(v,c)v.team='enemy';v.factionId=c.factionId;v.campId=c.id;return v end
local function legal(w,b)
 local cells=N.Footprint(b)
 if not require('sim.Terrain').CanBuild(w,b,cells)then return false end
 local reserved={}
 for _,r in pairs(w.resources)do if r.enemyAccess then
  reserved[r.x..','..r.y]=true;reserved[r.enemyAccess.x..','..r.enemyAccess.y]=true
 end end
 for _,p in ipairs(cells)do
  local key=p.x..','..p.y
  if reserved[key]or not N.Passable(w,p.x,p.y,false)or w.roads[key]or w.fields[key]then return false end
 end
 local entry=N.Entrance(w,b)
 return not reserved[entry.x..','..entry.y]and N.Passable(w,entry.x,entry.y,false)
end
local function route(w,c,b)
 local e=N.Entrance(w,b)
 local blocked={};for _,p in ipairs(N.Footprint(b))do blocked[p.x..','..p.y]=true end
 for _,r in pairs(w.resources)do if r.enemyAccess then blocked[r.x..','..r.y]=true end end
 local queue={{x=e.x,y=e.y}};local seen={[e.x..','..e.y]=true};local parent={};local head=1
 while queue[head]do local p=queue[head];head=head+1
  local road=w.roads[p.x..','..p.y]
  if type(road)=='table'and road.campId==c.id and road.state~='destroyed'then
   local path={};local v=p
   while v do path[#path+1]=v;v=parent[v.x..','..v.y]end
   return path
  end
  for _,d in ipairs({{0,-1},{1,0},{0,1},{-1,0}})do local x,y=p.x+d[1],p.y+d[2];local key=x..','..y
   if not seen[key]and not blocked[key]and not w.fields[key]and N.Passable(w,x,y,false)then
    seen[key]=true;parent[key]=p;queue[#queue+1]={x=x,y=y}
   end
  end
 end
end
local function connect(w,c,path)
 for _,v in ipairs(path)do local k=v.x..','..v.y
  if not w.roads[k]then w.roads[k]=stamp({x=v.x,y=v.y,state='planned',roadType='stone',inventory={},reservedIn={},reservedOut={},construction={required={},consumed={}}},c)end
 end
 N.Invalidate(w)
end
local function plan(w,c,kind,x,y,old)
 local b={type=kind,x=x,y=y}
 if c.base.developing then N.SetPhysicalFootprint(b,require('scheme1.NativeGeometry').Cells(w,b))end
 if not legal(w,b)then return end
 local path=route(w,c,b);if not path then return end
 local cells=N.Footprint(b)
 b=stamp(W.AddBuilding(w,kind,x,y,false),c);b.enemyBase=true;b.replacesId=old and old.id
 if c.base.developing then N.SetPhysicalFootprint(b,cells)end
 c.base.buildingIds[#c.base.buildingIds+1]=b.id;c.base[kind]=b.id
 connect(w,c,path)
 w.events[#w.events+1]={tick=w.tick,kind='buildingPlanned',destId=b.id,reason='enemy settlement',replacesId=b.replacesId}
 return b
end
local function feedBuilders(w,c)
 for _,id in ipairs(c.base.builderIds or{})do local u=w.units[id]
  if u and u.alive and c.base.developing then
   local H=require('sim.Hunger');local scope=F.Settlement(w,c)
   if not u.hungerTask and(u.condition or 0)<800 then H.BeginMeal(scope,u)end
   if u.hungerTask then H.AdvanceMeal(scope,u)end
  elseif u and u.alive and(u.enemyBuilderMeal or(u.condition or 0)<400)then
   local inn=w.buildings[c.base.htInn]
   if inn and inn.state=='complete'then
    u.enemyBuilderMeal=true;u.hungerTask={enemy=true,innId=inn.id,phase='travel'}
    if u.inBuildingId and u.inBuildingId~=inn.id then
     local b=w.buildings[u.inBuildingId];if b then N.WalkDoor(w,u,b,false)end
    elseif u.inBuildingId==inn.id or N.Walk(w,u,N.Entrance(w,inn),false)then
     if(inn.inventory.wtBread or 0)>0 then
      inn.inventory.wtBread=inn.inventory.wtBread-1
      u.condition=c.base.developing and math.min(D.constants.conditionMax,(u.condition or 0)+math.floor(D.constants.conditionMax*D.chinese.foodRestore.wtBread))or 2700
      u.enemyBuilderMeal=nil;u.hungerTask=nil
      w.events[#w.events+1]={tick=w.tick,kind='consume',sourceId=inn.id,ware='wtBread',quantity=1,unitId=id,reason='enemy settlement'}
     end
    end
   end
  end
 end
end
local extensionTypes={'htForesters','htFarm','htMill','htBakery','htGoldMine','htMetallurgists'}
local function plots(w,c,b)
 local Commands=require('sim.Commands');local scope=F.Settlement(w,c);local n=0
 for _,f in pairs(w.fields)do if f.campId==c.id and f.buildingId==b.id and f.kind=='corn'and f.state~='destroyed'then n=n+1 end end
 for dy=3,9 do for dx=0,5 do
  local x,y=b.x+dx,b.y+dy;local key=x..','..y
  local command={kind='planField',buildingId=b.id,x=x,y=y,fieldKind='corn'}
  if n<12 and Commands.CanPlanTile(scope,command)then
   local accepted=Commands.Apply(scope,command)
   local f=accepted and w.fields[key]
   if f then stamp(f,c);f.buildingId=b.id;f.quantity=0;f.growth=0;f.age=0
    c.base.fields[#c.base.fields+1]={x=x,y=y};n=n+1
   end
  end
 end end
 return n
end
local function develop(w,c)
 local d=c.base.development;if not d then return end
 local index=d.index;local id=d.planned[index]
 if id then
  local b=w.buildings[id]
  if b and b.state=='complete'then
   if b.type=='htFarm'then
    local count=plots(w,c,b);d.plannedFieldCounts=d.plannedFieldCounts or{};d.plannedFieldCounts[index]=count
    if count<12 then d.waitReason='等待规划农场田地';return end
   end
   d.waitReason=nil
   d.completed[index]=id;d.index=index+1
   w.events[#w.events+1]={tick=w.tick,kind='enemyExtensionCompleted',campId=c.id,buildingId=id,extensionIndex=index}
  end
  return
 end
 local kind=(d.types or extensionTypes)[index];if not kind then return end
 local candidates={{c.base.x+18,c.base.y+18}}
 for _,offset in ipairs({26,30,-6})do for v=0,24,6 do
  candidates[#candidates+1]={c.base.x+offset,c.base.y+v}
  candidates[#candidates+1]={c.base.x+v,c.base.y+offset}
 end end
 for _,p in ipairs(candidates)do
  local b=plan(w,c,kind,p[1],p[2])
  if b then d.planned[index]=b.id;b.enemyExtension=index
   w.events[#w.events].extensionIndex=index;return
  end
 end
end
function E.Update(w,c)
 local base=c.base
 -- Older saves did not have enemy builders. Preserve them without spawning
 -- free replacement crews during load; new scenarios allocate the crew once.
 if not base.builderIds then return end
 feedBuilders(w,c)
 local scope=F.Settlement(w,c)
 C.Update(scope)
 -- Surviving specialists return to their trade after a workshop is rebuilt.
 for _,bid in ipairs(base.buildingIds)do local b=w.buildings[bid]
  if b and b.state=='complete'and not b.enemyWorkerId then
   local kind=D.houses[b.type].worker
   if kind and kind~='utNone'and b.type~='htBarracks'then
    for _,uid in ipairs(base.workerIds)do local u=w.units[uid]
     if u and u.alive and u.type==kind and not u.enemyWorkplaceId then b.enemyWorkerId=uid;u.enemyWorkplaceId=bid;break end
    end
   end
  end
 end
 if w.tick%100~=c.id%100 then return end
 local store=w.buildings[base.htStore]
 if not store or store.state~='complete'then return end
 local builders=0;for _,id in ipairs(base.builderIds)do if w.units[id]and w.units[id].alive then builders=builders+1 end end
 if builders==0 then return end
 -- Rebuild economic houses from real on-site materials. Never recreate the
 -- victory fortress, treasury or labour school after the player destroys them.
 for _,kind in ipairs({'htInn','htFarm','htMill','htBakery','htWoodcutters','htSawmill','htCoalMine','htIronMine','htIronSmithy','htWeaponWorkshop','htWeaponSmithy','htArmorSmithy','htForesters'})do
  local old=base[kind]and w.buildings[base[kind]]
  if old and old.state=='destroyed'and plan(w,c,kind,old.x,old.y,old)then return end
 end
 for _,bid in ipairs(base.buildingIds)do local b=w.buildings[bid];if b and b.state~='complete'and b.state~='destroyed'then return end end
 if base.developing then develop(w,c)
 -- Legacy settlements retain their original one-extension policy.
 elseif not base.htForesters then plan(w,c,'htForesters',base.x+18,base.y+18)end
end
return E
