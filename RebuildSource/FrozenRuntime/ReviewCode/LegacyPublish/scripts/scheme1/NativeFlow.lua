-- Presentation snapshots of the original sim.Game world. Values belong to the caller.
local Codec = require("platform.Codec")
local Navigation = require("sim.Navigation")
local Timeline = require("scheme1.KamWorkTimeline")
local MotionPath = require('scheme1.MotionPath')
local Library = require('scheme1.Library')
local Deposits = require('sim.DepositBinding')
local Flow = {}

-- Reuse the clone routine and one cycle-check scratch table for a projected
-- record. Previously every nested field created a fresh closure and scratch
-- table via Codec.Clone, hundreds of times per tick on a busy town.
local function copyField(value,seen,reuse)
    if type(value)~='table'then return value end
    assert(not seen[value],'cyclic game state')
    seen[value]=true
    local result=type(reuse)=='table'and reuse or{}
    for key in pairs(result)do if value[key]==nil then result[key]=nil end end
    for key,item in pairs(value)do result[key]=copyField(item,seen,result[key])end
    seen[value]=nil
    return result
end
local function fields(source, names,reuse)
    if not source then return nil end
    local result = reuse or{}
    local seen
    for _, name in ipairs(names) do
        local value=source[name]
        if value~=nil then
            if type(value)=='table'then seen=seen or{};result[name]=copyField(value,seen,result[name])
            else result[name]=value end
        else result[name]=nil end
    end
    return result
end

local unitFields = {
    "id", "type", "team", "x", "y", "previousX", "previousY", "direction", "alive",
    "action", "state", "condition", "waitReason", "workplaceId", "inBuildingId", "doorHouseId",
    "inDoorway", "deliveryId", "workAnimation", "restUntil", "carry", "visualAnimation",
    "saplingCarry", "hungerTask", "trainedAt", "barracksId", "retraining", "walkAnimationTicks", "walkOffset"
}
local taskFields = {
    "id", "kind", "unitId", "buildingId", "stage", "phase", "phaseTicks", "constructionTaskId",
    "recipeIndex", "stageIndex", "stageTicks", "totalTicks", "totalDuration", "elapsed",
    "key", "spot", "hitsAtSpot", "work", "workTicks", "resourceId", "fieldKey", "target",
    "inputCommitted", "inputs", "outputs", "action", "workPoint", "plantPoint", "mineResourceId",
    "preTicks", "postTicks", "direction", "script", "acquired", "materialConsumed", "pavingStarted", "resumePhase",
    "resumePhaseTicks", "waitTicks", "moveTicks", "nurseryCare", "nurserySlots", "nurserySlot", "nurseryPicked", "nurseryDelivered", "fieldTripCount"
}
local deliveryFields = {
    "id", "phase", "state", "ware", "progress", "transportMode", "sourceId", "destId",
    "destKind", "destKey", "targetUnitId", "workerTaskKey", "pickupCommitted",
    "quantity", "schoolFeeBundle", "pickupTick", "handoverCommitted", "handoverTick", "sourceReserved", "destReserved"
}
local buildingFields = {
    "id", "type", "team", "x", "y", "state", "level", "enabled", "waitReason", "workerId",
    "boundDepositId", "boundDepositIds", "workerIds", "inventory", "reservedIn", "reservedOut", "production", "progress",
    "nursery", "completedBatches", "beasts", "troughFeed", "previousTroughFeed", "lastBeastSlot", "construction", "orders", "queue",
    "schoolJob", "eaters", "recruits", "foundationHeight", "tradeOrders", "tradeRevision"
}

local unitProjectionKeys={task=true,delivery=true,walkPath=true,activity=true}
for _,name in ipairs(unitFields)do unitProjectionKeys[name]=true end
function Flow.Unit(w,u,reuse)
    -- Clear derived per-tick presentation fields without touching actor objects
    -- they may reference. Only owned snapshot fields are copied in place.
    if reuse then for key in pairs(reuse)do if not unitProjectionKeys[key]then reuse[key]=nil end end end
    local result = fields(u,unitFields,reuse)
    result.walkPath = MotionPath.FromGrid(Navigation.TickPath(w,u),Library.cellSize,result.walkPath)
    result.task = fields(u.task,taskFields,result.task)
    result.delivery = fields(u.deliveryId and (w.deliveries or {})[u.deliveryId],deliveryFields,result.delivery)
    local t = u.task
    if not u.alive then result.activity = "dead"
    elseif u.hungerTask then result.activity = "meal"
    elseif result.delivery then result.activity = "delivery"
    elseif t then result.activity = t.kind
    elseif u.restUntil and u.restUntil > w.tick then result.activity = "rest"
    else result.activity = u.action or "idle" end
    return result
end

function Flow.Building(w,b,reuse)
    local result = fields(b,buildingFields,reuse)
    local producer = b.production and w.units[b.production.unitId]
    local worker=w.units[b.workerId]
    local task=worker and worker.task
    local pendingRecipe=task and task.kind=='production'and task.buildingId==b.id and task.recipeIndex
    -- The previous batch remains in b.production until inputs are committed.
    -- Preparation already belongs to the worker's newly assigned recipe.
    result.recipeIndex = pendingRecipe or b.production and b.production.recipeIndex or b.economyRecipeCursor or 1
    local deposits=Deposits
    result.depositMode=deposits.Mode(b)
    if b.boundDepositId then result.depositRemaining,result.depositInitial=deposits.Amount(w,b)
    else result.depositRemaining,result.depositInitial=nil,nil end
    result.kamWork = Timeline.FromNative(b, producer)
    result.door = Navigation.Door(w, b)
    result.entrance = Navigation.Entrance(w, b)
    return result
end

-- The source grid uses inclusive 1-based XY. The selected model is authored in X/Y-up/Z metres.
function Flow.Placement(w, b, model, cell)
    assert(type(cell) == "number" and cell > 0, "positive presentation cell size required")
    local door = Navigation.Door(w, b)
    local localDoor = model.anchors.door
    return {
        origin = {door.x * cell - localDoor[1], -localDoor[2], door.y * cell - localDoor[3]},
        door = door, entrance = Navigation.Entrance(w, b), footprint = Navigation.Footprint(b), groundwork = Navigation.SourceFootprint(b)
    }
end

-- The recipe stations alter furniture. All recipes retain the selected exterior
-- bound and public door, so the same query works in both the SDK and host Lua.
local function box(w,b)
    local library=require('scheme1.Library')
    local model=library.buildings[b.type]
    local door=Navigation.Door(w,b)
    local x=door.x*library.cellSize-model.anchors.door[1]
    local z=door.y*library.cellSize-model.anchors.door[3]
    local x0,x1=model.bounds.min[1],model.bounds.max[1]
    local z0,z1=model.bounds.min[3],model.bounds.max[3]
    local rock=(b.boundDepositId or b.previewDeposit)and require('data.DepositsV1')[b.type]
    if rock then
        x0,x1=math.min(x0,rock.coreBounds[1][1]),math.max(x1,rock.coreBounds[2][1])
        z0,z1=math.min(z0,rock.coreBounds[1][3]),math.max(z1,rock.coreBounds[2][3])
    end
    return {id=b.id,kind=b.type,xmin=x+x0,xmax=x+x1,zmin=z+z0,zmax=z+z1}
end

-- Build once per candidate scan; refresh after a plan, demolition or newly
-- revealed settlement. Planned buildings reserve the same space as complete ones.
function Flow.VisualSites(w)
    local models=require('scheme1.Library').buildings
    local explored=require('sim.Exploration').IsExplored
    local result={}
    for id,b in pairs(w.buildings)do
        if b.type~='htMarket' and models[b.type] and b.state~='destroyed' and
           ((b.team or'player')=='player' or explored(w,b.x,b.y))then
            result[#result+1]=box(w,b)
        end
    end
    table.sort(result,function(a,b)return a.id<b.id end)
    return result
end

function Flow.CanPlanVisual(w,kind,x,y,sites)
    if kind=='htMarket' or not require('scheme1.Library').buildings[kind]then return false,'没有可建的房屋模型' end
    local valid,why,site=require('sim.Commands').CanPlan(require('sim.FactionWorld').Player(w),kind,x,y)
    if not valid then return false,why end
    local plan={type=kind,x=x,y=y,previewDeposit=true}
    local at=box(w,plan)
    for _,other in ipairs(sites or Flow.VisualSites(w))do
        local dx=math.min(at.xmax,other.xmax)-math.max(at.xmin,other.xmin)
        local dz=math.min(at.zmax,other.zmax)-math.max(at.zmin,other.zmin)
        if dx>.02 and dz>.02 then return false,'房屋实景占用相邻房屋空间',other.id end
    end
    local footprint=require('scheme1.NativeGeometry').Cells(w,plan)
    if w.mapStyle=='river-valley-relief-v1'then
        local level,reason=require('sim.Terrain').CanBuild(w,plan,footprint)
        if not level then return false,reason end
    end
    for _,p in ipairs(footprint)do
        if w.roads[p.x..','..p.y]or w.fields[p.x..','..p.y]then return false,'房屋实景会占用道路或田地' end
        if not Navigation.Passable(w,p.x,p.y,false,nil,site)then
            local original=false
            for _,q in ipairs(require('sim.DepositBinding').Footprint(plan))do if q.x==p.x and q.y==p.y then original=true;break end end
            if not original then return false,'房屋实景边缘被阻挡' end
        end
    end
    local cell=require('scheme1.Library').cellSize
    local entry=Navigation.Entrance(w,plan)
    for _,tiles in ipairs({w.roads,w.fields})do
        for key in pairs(tiles)do
            local tx,ty=key:match('^(%d+),(%d+)$');tx,ty=tonumber(tx),tonumber(ty)
            if tx and not(tiles==w.roads and tx==entry.x and ty==entry.y)then
                local dx=math.min(at.xmax,(tx+.5)*cell)-math.max(at.xmin,(tx-.5)*cell)
                local dz=math.min(at.zmax,(ty+.5)*cell)-math.max(at.zmin,(ty-.5)*cell)
                if dx>.02 and dz>.02 then return false,'房屋实景边缘会占用道路或田地' end
            end
        end
    end
    if not w.roads[entry.x..','..entry.y]then
        local accessible,reason=Flow.CanPlanTileSpace(w,'planRoad',entry.x,entry.y)
        if not accessible then return false,'房屋入口没有足够的铺路空间：'..reason end
    end
    return require("scheme1.PlacementAccess").Allows(w,footprint)
end

-- Full parcels reserve their visual area as well as their walkable centre.
-- A house's public doorstep remains the one allowed road connection.
function Flow.CanPlanTileSpace(w,kind,x,y)
    if type(x)~='number' or type(y)~='number'then return false,'无效地块' end
    local cell=require('scheme1.Library').cellSize
    for _,at in ipairs(Flow.VisualSites(w))do
        local b=w.buildings[at.id];local entry=Navigation.Entrance(w,b)
        if not(kind=='planRoad' and x==entry.x and y==entry.y)then
            local dx=math.min(at.xmax,(x+.5)*cell)-math.max(at.xmin,(x-.5)*cell)
            local dz=math.min(at.zmax,(y+.5)*cell)-math.max(at.zmin,(y-.5)*cell)
            if dx>.02 and dz>.02 then return false,'地块会与房屋实体边缘相交' end
        end
    end
    return true
end

-- Use at map creation or on the tile/resource actually changed, outside per-unit updates.
function Flow.Tile(w, x, y)
    local key = x .. "," .. y
    return {x=x, y=y, terrain=w.terrain[key], road=Codec.Clone(w.roads[key]),
            field=Codec.Clone(w.fields[key])}
end

function Flow.Resource(w, id)
    return Codec.Clone(w.resources[id])
end

-- Drain after original Step; a consumer stores the returned cursor outside the world.
-- Old restored branches may have a different event history: reset the cursor on load.
function Flow.Events(w, cursor)
    local source = w.events or {}
    local result = {}
    for i = (cursor or 0) + 1, #source do result[#result + 1] = Codec.Clone(source[i]) end
    return result, #source
end

function Flow.Frame(w)
    local result = {tick = w.tick, width = w.width, height = w.height, units = {}, buildings = {}}
    for id, u in pairs(w.units) do result.units[id] = Flow.Unit(w, u) end
    for id, b in pairs(w.buildings) do result.buildings[id] = Flow.Building(w, b) end
    return result
end

return Flow
