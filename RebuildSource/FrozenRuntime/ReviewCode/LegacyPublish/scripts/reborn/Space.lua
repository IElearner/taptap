-- Original spatial contract. Diagnostic coordinates, not finished game assets.
-- Example mask: ##.   # = occupied, D = door, . = unoccupied.
--               #D.   street is immediately south of D; only door actions enter D.
local Space = {}
local directions = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }

function Space.Key(x, y) return x .. ':' .. y end
function Space.AlignRoute(unit,route)
 local x,y=math.floor(unit.x+.5),math.floor(unit.y+.5)
 if math.abs(unit.x-x)<1e-8 and math.abs(unit.y-y)<1e-8 then return route end
 local aligned={{x=x,y=y}};for _,p in ipairs(route)do aligned[#aligned+1]=p end;return aligned
end
function Space.Level(world,x,y)return(world.levels or{})[Space.Key(x,y)]or 0 end
function Space.CanStep(world,a,b)
 local dx,dy=b.x-a.x,b.y-a.y;if math.abs(dx)+math.abs(dy)~=1 then return false end
 local cells=world.rampCells or{};local ai,bi=cells[Space.Key(a.x,a.y)],cells[Space.Key(b.x,b.y)]
 if ai or bi then
  if ai and bi and ai~=bi then return false end
  local r=world.ramps[ai or bi]
  if dx*r.dy-dy*r.dx~=0 then return false end
  local ta=(a.x-r.lowX)*r.dx+(a.y-r.lowY)*r.dy;local tb=(b.x-r.lowX)*r.dx+(b.y-r.lowY)*r.dy
  return ta>=-1 and ta<=2 and tb>=-1 and tb<=2
 end
 return Space.Level(world,a.x,a.y)==Space.Level(world,b.x,b.y)
end

function Space.Layout(rows)
    local shape, door, width = {}, {}, #rows[1]
    local count = 0
    for y, row in ipairs(rows) do
        assert(#row == width, 'inconsistent layout width')
        for x = 1, width do
            local ch = row:sub(x, x)
            assert(ch == '#' or ch == 'D' or ch == '.', 'invalid layout cell')
            if ch ~= '.' then shape[#shape + 1] = { x = x - 1, y = y - 1 } end
            if ch == 'D' then door = { x = x - 1, y = y - 1 }; count = count + 1 end
        end
    end
    assert(count == 1, 'exactly one door required')
    for _, p in ipairs(shape) do assert(p.x ~= door.x or p.y ~= door.y + 1, 'blocked door frontage') end
    return { cells = shape, door = door, width = width, height = #rows }
end

function Space.Door(building)
    return { x = building.x + building.layout.door.x, y = building.y + building.layout.door.y }
end

function Space.Street(building)
    local p = Space.Door(building)
    return { x = p.x, y = p.y + 1 }
end

function Space.Occupancy(world)
    local occupied = {}
    for _, b in pairs(world.buildings) do
        if not b.destroyed then
            for _, p in ipairs(b.layout.cells) do occupied[Space.Key(b.x + p.x, b.y + p.y)] = b.id end
        end
    end
    return occupied
end

function Space.CanPlace(world, layout, x, y,allowedSource)
    if type(x) ~= 'number' or type(y) ~= 'number' or x % 1 ~= 0 or y % 1 ~= 0 then return false, 'grid coordinates' end
    local b = { x = x, y = y, layout = layout }
    local occupied, cells = Space.Occupancy(world), {}
    local rank=Space.Level(world,x+layout.door.x,y+layout.door.y)
    local function valid(px, py,footprint)
        local node=(world.resourceBlocks or{})[Space.Key(px,py)]
        return px >= 1 and py >= 1 and px <= world.width and py <= world.height
            and not occupied[Space.Key(px, py)] and not world.blocked[Space.Key(px, py)]
            and not(footprint and(world.noBuild or{})[Space.Key(px,py)])
            and(not node or footprint and allowedSource and node.source==allowedSource)
            and(not world.levels or Space.Level(world,px,py)==rank and not(world.rampCells or{})[Space.Key(px,py)])
    end
    for _, p in ipairs(layout.cells) do
        local px, py = x + p.x, y + p.y
        if not valid(px, py,true) or world.roads[Space.Key(px, py)] then return false, 'footprint blocked' end
        cells[Space.Key(px, py)] = true
    end
    local e = Space.Street(b)
    if not valid(e.x, e.y,false) then return false, 'entrance blocked' end
    for _, other in pairs(world.buildings) do
        if not other.destroyed then
            local front = Space.Street(other)
            if cells[Space.Key(front.x, front.y)] then return false, 'existing entrance blocked' end
        end
    end
    return true
end

function Space.Route(world, from, target, roadsOnly)
    local occupied = Space.Occupancy(world)
    local function free(p)
        local key = Space.Key(p.x, p.y)
        return p.x >= 1 and p.y >= 1 and p.x <= world.width and p.y <= world.height
            and not occupied[key] and not world.blocked[key]
            and not(world.resourceBlocks or{})[key]
            and (not roadsOnly or world.roads[key] == 'complete')
    end
    if not free(from) or not free(target) then return nil end
    local start = Space.Key(from.x, from.y)
    local queue, parent, head = { { x = from.x, y = from.y } }, { [start] = false }, 1
    while queue[head] do
        local p = queue[head]; head = head + 1
        if p.x == target.x and p.y == target.y then
            local backwards, route = {}, {}
            while parent[Space.Key(p.x, p.y)] do
                backwards[#backwards + 1] = p
                p = parent[Space.Key(p.x, p.y)]
            end
            for i = #backwards, 1, -1 do route[#route + 1] = backwards[i] end
            return route
        end
        for _, d in ipairs(directions) do
            local nextPoint = { x = p.x + d[1], y = p.y + d[2] }
            local key = Space.Key(nextPoint.x, nextPoint.y)
            if parent[key] == nil and free(nextPoint) and Space.CanStep(world,p,nextPoint)then
                parent[key] = p
                queue[#queue + 1] = nextPoint
            end
        end
    end
    return nil
end

-- A town frontage serves many delivery destinations. One road search per
-- origin avoids repeating a breadth-first traversal for every consignment.
function Space.RoadTree(world,from)
 local occupied=Space.Occupancy(world)
 local function free(x,y)
  local k=Space.Key(x,y)
  return x>=1 and y>=1 and x<=world.width and y<=world.height
   and world.roads[k]=='complete'and not occupied[k]and not world.blocked[k]and not(world.resourceBlocks or{})[k]
 end
 if not free(from.x,from.y)then return nil end
 local root=Space.Key(from.x,from.y);local parents={[root]=false};local queue={{x=from.x,y=from.y}};local head=1
 while queue[head]do local p=queue[head];head=head+1
  for _,d in ipairs(directions)do local x,y=p.x+d[1],p.y+d[2];local k=Space.Key(x,y)
   if parents[k]==nil and free(x,y)and Space.CanStep(world,p,{x=x,y=y})then
    parents[k]=p;queue[#queue+1]={x=x,y=y}
   end
  end
 end
 return{parents=parents,root=root}
end
function Space.TreeRoute(tree,target)
 if not tree then return nil end
 local key=Space.Key(target.x,target.y)
 if tree.parents[key]==nil then return nil end
 local backwards={};local p={x=target.x,y=target.y}
 while tree.parents[Space.Key(p.x,p.y)]do backwards[#backwards+1]=p;p=tree.parents[Space.Key(p.x,p.y)]end
 local path={};for i=#backwards,1,-1 do path[#path+1]=backwards[i]end
 return path
end

return Space
