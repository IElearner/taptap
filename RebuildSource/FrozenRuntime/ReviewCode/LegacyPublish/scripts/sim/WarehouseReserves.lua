-- A reserve is a restocking preference. The ordinary delivery limit is independent.
local D = require('data.Definitions')
local Navigation = require('sim.Navigation')
local R = {}

local caches = setmetatable({}, {__mode = 'k'})
local store = D.houses.htStore.inventory
local reserve = D.chinese.warehouseReserve
local military = {}
for _, ware in ipairs(D.houses.htBarracks.inventory.acceptedWares) do military[ware] = true end

local function world(w)
 return rawget(w, '_navigationWorld') or w
end

local function owner(o)
 if o.team == 'enemy' then return 'enemy:' .. tostring(o.campId or 0) end
 return o.team or 'player'
end

local function district(o)
 return owner(o) .. ':' .. tostring(o.settlementId or 0)
end

local function component(w, cache, p)
 local key = math.floor(p.x + .5) .. ',' .. math.floor(p.y + .5)
 local id = cache.roadTiles[key]
 if id == nil then
  id = Navigation.RoadComponent(w, p) or false
  cache.roadTiles[key] = id
 end
 return id or nil
end

local directions = {{0, -1}, {1, 0}, {0, 1}, {-1, 0}}
local function adjacentComponent(w, cache, p)
 local match
 local x, y = math.floor(p.x + .5), math.floor(p.y + .5)
 for _, step in ipairs(directions) do
  local id = component(w, cache, {x = x + step[1], y = y + step[2]})
  if id then
   if match and match ~= id then return nil end
   match = id
  end
 end
 return match
end

local function roadKey(o, id)
 return owner(o) .. ':road:' .. id
end

local function storesInRegion(w, cache)
 local regions, byHouse, byDistrict, isolatedAt = {}, {}, {}, {}
 for id, b in pairs(w.buildings) do
  if b.state ~= 'destroyed' then
   local p = Navigation.Entrance(w, b)
   local road = component(w, cache, p)
   if not road and b.state ~= 'complete' then road = adjacentComponent(w, cache, p) end
   local key = road and roadKey(b, road) or owner(b) .. ':house:' .. id
   local group = regions[key]
   if not group then
    group = {stores = {}, population = 0, soldiers = 0, building = {}, equipped = {}, planned = {}}
    regions[key] = group
   end
   byHouse[id] = group
   if b.type == 'htStore' and b.state == 'complete' and b.enabled ~= false then
    group.stores[#group.stores + 1] = b
    local localDistrict = district(b)
    local previous = byDistrict[localDistrict]
    if previous == nil then byDistrict[localDistrict] = group
    elseif previous ~= group then byDistrict[localDistrict] = false end
    if not road then isolatedAt[owner(b) .. ':' .. p.x .. ',' .. p.y] = group end
   end
  end
 end
 return regions, byHouse, byDistrict, isolatedAt
end

local function countWares(to, amounts)
 for ware, count in pairs(amounts or {}) do to[ware] = (to[ware] or 0) + count end
end

local function houseOf(w, u, id)
 local b = id and w.buildings[id]
 if b and b.state ~= 'destroyed' and owner(b) == owner(u) then return b end
end

local function residents(w, cache, regions, byHouse, byDistrict, isolatedAt)
 for _, u in pairs(w.units) do
  local definition = D.units[u.type]
  if u.alive and not u.annexedLegacy and definition and definition.kind ~= 'animal' then
   local house = houseOf(w, u, u.workplaceId) or houseOf(w, u, u.inBuildingId)
   local shipment = u.deliveryId and (w.deliveries or {})[u.deliveryId]
   if not house and shipment then house = houseOf(w, u, shipment.sourceId) or houseOf(w, u, shipment.destId) end
   local group = house and byHouse[house.id]
   if not group then
    local road = component(w, cache, u) or adjacentComponent(w, cache, u)
    group = road and regions[roadKey(u, road)]
     or isolatedAt[owner(u) .. ':' .. math.floor(u.x + .5) .. ',' .. math.floor(u.y + .5)]
    -- A resident away from the roads only counts when their own district has
    -- one unambiguous store network. Never allot the same resident twice.
    if not road and not group then group = byDistrict[district(u)] end
   end
   if group and #group.stores > 0 then
    group.population = group.population + 1
    if definition.isSoldier then
     group.soldiers = group.soldiers + 1
     countWares(group.equipped, definition.equipment)
    end
   end
  end
 end
end

local function outstanding(group, site)
 local construction = site.construction
 if not construction then return end
 for ware, required in pairs(construction.required or {}) do
  local need = required - ((construction.consumed or {})[ware] or 0)
   - ((site.inventory or {})[ware] or 0) - ((site.reservedIn or {})[ware] or 0)
  if need > 0 then group.building[ware] = (group.building[ware] or 0) + need end
 end
end

local function plans(w, cache, regions, byHouse)
 for id, b in pairs(w.buildings) do
  local group = byHouse[id]
  if group and #group.stores > 0 and b.enabled ~= false then
   if b.state ~= 'complete' then outstanding(group, b) end
   if b.state == 'complete' and b.type == 'htBarracks' then
    for _, role in ipairs(b.queue or {}) do
     local definition = D.units[role]
     if definition then countWares(group.planned, definition.equipment) end
    end
   end
  end
 end
 for _, sites in ipairs({w.roads, w.fields}) do
  for _, site in pairs(sites) do
   if type(site) == 'table' and site.construction and (site.state ~= 'complete' or site.upgrading) then
    local id = component(w, cache, site) or adjacentComponent(w, cache, site)
    local group = id and regions[roadKey(site, id)]
    if group and #group.stores > 0 then outstanding(group, site) end
   end
  end
 end
end

local function goals(regions)
 local result = {}
 for _, group in pairs(regions) do
  local shops = group.stores
  table.sort(shops, function(a, b) return a.id < b.id end)
  if #shops > 0 then
   for _, b in ipairs(shops) do result[b.id] = {} end
   local automatic = {}
   for _, ware in ipairs(store.acceptedWares) do
    local n = 0
    for _, b in ipairs(shops) do
     if not b.stockTargets or b.stockTargets[ware] == nil then
      n = n + 1
      automatic[n] = b
     end
    end
    if n > 0 then
     local rate = reserve[ware]
     local target = rate[1] + rate[2] * group.population + (group.building[ware] or 0)
     if military[ware] then
      target = target + .15 * group.soldiers + .35 * (group.equipped[ware] or 0) + (group.planned[ware] or 0)
     end
     target = math.min(n * store.capacityPerWare, math.ceil(target))
     local share, extra = math.floor(target / n), target % n
     for i = 1, n do result[automatic[i].id][ware] = share + (i <= extra and 1 or 0) end
    end
   end
  end
 end
 return result
end

function R.Invalidate(w)
 local cache = caches[world(w)]
 if cache then cache.tick = nil end
end

function R.Snapshot(w)
 w = world(w)
 local cache = caches[w]
 if cache and cache.tick == w.tick and cache.revision == w.navigationRevision
     and cache.ownership == w.ownershipRevision and cache.resources == w.resourceRevision
     and cache.buildings == w.buildings and cache.units == w.units then
  return cache.goals, cache.groupsByHouse
 end
 if not cache then cache = {}; caches[w] = cache end
 local topology = Navigation.RouteRevision(w)
 if topology ~= cache.topology then cache.roadTiles = {}; cache.topology = topology end
 local regions, byHouse, byDistrict, isolatedAt = storesInRegion(w, cache)
 residents(w, cache, regions, byHouse, byDistrict, isolatedAt)
 plans(w, cache, regions, byHouse)
 cache.tick, cache.revision, cache.ownership = w.tick, w.navigationRevision, w.ownershipRevision
 cache.resources, cache.buildings, cache.units = w.resourceRevision, w.buildings, w.units
 cache.goals, cache.groupsByHouse = goals(regions), byHouse
 return cache.goals, cache.groupsByHouse
end

function R.Suggestion(w, b, ware)
 local house = R.Snapshot(w)[b.id]
 return house and house[ware] or 0
end

return R
