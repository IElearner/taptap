local Ground=require('sim.DepositGround')
local sites=require('data.DepositSites')
local D={sites=sites}
local kinds={}
for _,profile in pairs(sites)do kinds[profile.resourceKind]=profile end
local indexes=setmetatable({},{__mode='k'})
local center={{x=0,y=0}}
local function key(x,y)return x..','..y end
function D.Mode(b)return b.depositMode or(sites[b.type] and 'legacyArea')end
function D.Index(w)
 w=rawget(w,'_navigationWorld')or w
 local old=indexes[w]
 if old and old.resources==w.resources and old.rev==w.resourceRevision then return old end
 local map={resources=w.resources,rev=w.resourceRevision,roots={},cells={}}
 for id,r in pairs(w.resources)do
  local kind=r.kind or r.type;local profile=kinds[kind]
  if profile and not r.removed then
   map.roots[key(r.x,r.y)]=id
   local modern=(r.team or 'player')=='player'and r.depositGeometryVersion~=0 and(w.depositGeometryVersion==1 or r.depositGeometryVersion==1)
   if modern or kind=='stone' and(r.quantity or 0)>0 then
    local offsets=modern and profile.collisionCells or center
    local natural=Ground.Cells(w,id)
    local building=r.boundBuildingId and w.buildings[r.boundBuildingId]
    if natural then
     offsets={}
     for _,p in ipairs(natural)do if not Ground.IsExcavated(w,p.x,p.y) then
      local k=key(p.x,p.y);local ids=map.cells[k] or {};map.cells[k]=ids;ids[#ids+1]=id
     end end
     if building and building.boundDepositId==id and (building.state=='complete' or building.construction and building.construction.phase~='prepare')then offsets=profile.coreCollisionCells end
    elseif r.boundBuildingId then
     local b=w.buildings[r.boundBuildingId]
     if b then offsets=b.boundDepositId==id and profile.coreCollisionCells or{}end
    end
    for _,offset in ipairs(offsets)do
     local k=key(r.x+offset.x,r.y+offset.y)
     local ids=map.cells[k]or{};map.cells[k]=ids;ids[#ids+1]=id
    end
   end
  end
 end
 map.topologyToken=old and old.topologyToken or{}
 if old then
  for k in pairs(map.cells)do if not old.cells[k]then map.topologyToken={};break end end
  if map.topologyToken==old.topologyToken then
   for k in pairs(old.cells)do if not map.cells[k]then map.topologyToken={};break end end
  end
 end
 indexes[w]=map
 return map
end
function D.Footprint(b)
 local cells=require('sim.Navigation').Footprint(b)
 local profile=sites[b.type]
 if not profile then return cells end
 local present={};for _,cell in ipairs(cells)do present[key(cell.x,cell.y)]=true end
 for _,offset in ipairs(profile.coreCollisionCells)do
  local x=b.x+profile.oreTile.x+offset.x;local y=b.y+profile.oreTile.y+offset.y
  if not present[key(x,y)]then cells[#cells+1]={x=x,y=y};present[key(x,y)]=true end
 end
 return cells
end
function D.Site(w,b)
 local profile=sites[b.type]
 if not profile then return nil end
 local map=D.Index(w);local x,y=b.x+profile.oreTile.x,b.y+profile.oreTile.y
 local root=map.roots[key(x,y)];local r=root and w.resources[root]
 if not r or(r.kind or r.type)~=profile.resourceKind or(r.quantity or 0)<=0 then return nil,'必须覆盖该矿场所需的未耗尽原矿'end
 local seen,claimed,ids={},{},{}
 local function include(id,inside)
  if inside and not claimed[id]then ids[#ids+1]=id;claimed[id]=true end
  if seen[id]then return true end
  local other=w.resources[id]
  if (other.team or 'player')~='player' or (other.kind or other.type)~=profile.resourceKind or other.boundBuildingId or other.economyReservedBy then return false end
  seen[id]=true;return true
 end
 local ownFoot={};for _,p in ipairs(require('sim.Navigation').Footprint(b))do ownFoot[key(p.x,p.y)]=true end
 for _,p in ipairs(D.Footprint(b))do
  local k=key(p.x,p.y);local centerId=map.roots[k]
  if centerId and not include(centerId,ownFoot[k])then return nil,'占地与其他矿体或已有矿权冲突'end
  for _,id in ipairs(map.cells[k]or{})do if not include(id)then return nil,'占地与其他矿体或已有矿权冲突'end end
 end
 if not claimed[root]then return nil,'矿脉不在原占地内'end
 table.sort(ids,function(a,other)if a==other then return false elseif a==root then return true elseif other==root then return false end;return a<other end)
 return {root=root,ids=ids,allows=seen}
end
function D.Amount(w,b)
 local quantity,total=0,0
 for _,id in ipairs(b.boundDepositIds or{})do
  local r=w.resources[id]
  if r then quantity=quantity+(r.quantity or 0);total=total+(r.initialQuantity or r.maxQuantity or r.quantity or 0)end
 end
 return quantity,total
end
function D.Claim(w,b,selection)
 b.boundDepositId=selection.root;b.boundDepositIds=selection.ids;b.depositMode='onDeposit'
 for _,id in ipairs(selection.ids)do local r=w.resources[id];assert(not r.boundBuildingId);r.boundBuildingId=b.id;r.depositGeometryVersion=1 end
 w.resourceRevision=(w.resourceRevision or 0)+1
end
function D.Active(w,b)
 for _,id in ipairs(b.boundDepositIds or{})do
  local r=w.resources[id]
  if r and r.boundBuildingId==b.id and(r.quantity or 0)>0 then
   if not r.economyReservedBy then return r end
   return nil,'矿面正在开采'
  end
 end
 return nil,'矿脉已耗尽'
end
function D.Release(w,b)
 if not b.boundDepositId then return end
 for _,id in ipairs(b.boundDepositIds)do local r=w.resources[id];if r and r.boundBuildingId==b.id then r.boundBuildingId=nil end end
 b.boundDepositId=nil;b.boundDepositIds=nil;b.depositMode=nil;w.resourceRevision=(w.resourceRevision or 0)+1
end
function D.Check(w,check)
 for id,b in pairs(w.buildings)do
  if b.boundDepositId or b.depositMode=='onDeposit' then
   local p=sites[b.type];local r=w.resources[b.boundDepositId]
   check(b.state~='destroyed' and p and r and r.boundBuildingId==id and(r.kind or r.type)==p.resourceKind and r.x==b.x+p.oreTile.x and r.y==b.y+p.oreTile.y,'矿场主矿源失配 '..id)
   local footprint={};if p then for _,cell in ipairs(require('sim.Navigation').Footprint(b))do footprint[key(cell.x,cell.y)]=true end end
   local seen={};for _,rid in ipairs(b.boundDepositIds or{})do local section=w.resources[rid]
    check(not seen[rid] and section and footprint[key(section.x,section.y)] and section.boundBuildingId==id and p and(section.kind or section.type)==p.resourceKind,'矿场矿权失配 '..id);seen[rid]=true
   end
   check(seen[b.boundDepositId],'矿场未登记主矿源 '..id)
  end
 end
 for id,r in pairs(w.resources)do if r.boundBuildingId then
  local b=w.buildings[r.boundBuildingId];local found=false
  for _,rid in ipairs(b and b.boundDepositIds or{})do if rid==id then found=true;break end end
  check(found and b.state~='destroyed','矿源所有者失配 '..id)
  if r.economyReservedBy then check(b and b.economyReservations and b.economyReservations[r.economyReservedBy],'矿源批次预留不存在 '..id)end
 end end
end
return D
