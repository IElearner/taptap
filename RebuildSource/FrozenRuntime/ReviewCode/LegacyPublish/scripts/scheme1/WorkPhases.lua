-- Workbench contents are a projection of the current job and its handoffs.
local M = {}
local timeline = require('scheme1.KamWorkTimeline')
local catalog = require('reborn.Catalog')

local function read(name)
    local stream = assert(cache:GetFile('work-rest-v2/' .. name .. '.json'))
    local data = cjson.decode(stream:ReadString())
    stream:Close()
    return data
end

local function tuple(value)
    return type(value)=='table' and table.concat(value, ',') or tostring(value or '')
end

-- Many original stages repeat the same geometry. Share the placement across
-- those stages so revisiting a batch never duplicates its drawable.
local function intern(pool, parts)
    for i,part in ipairs(parts or {}) do
        local key=table.concat({part.prop or 'original',tuple(part.origin),tuple(part.rotation),
            tuple(part.scale),part.parentNode or '',part.outputWare or '',tuple(part.ordinal),
            tuple(part.animalIndex),tuple(part.sourceWare),tuple(part.sourceOrdinal),tuple(part.unboundOnly)}, '/')
        pool[key]=pool[key] or part
        parts[i]=pool[key]
    end
end

local function compile(plan)
    local states, placements = {}, {}
    intern(placements, plan.start)
    intern(placements, plan.finished)
    for label, parts in pairs(plan.phases or {}) do
        intern(placements, parts)
        local stage, threshold = label:match('^([^@]+)@([%d.]+)$')
        stage = stage or label
        states[stage] = states[stage] or {}
        table.insert(states[stage], {from = tonumber(threshold) or 0, parts = parts})
    end
    for _, rows in pairs(states) do
        table.sort(rows, function(a,b) return a.from > b.from end)
    end
    plan.byStage = states
    return plan
end

local function bind(manifest, source)
    for name, prop in pairs(source.props or {}) do
        assert(not manifest.props[name], 'duplicate workstation prop ' .. name)
        manifest.props[name] = prop
    end
    for kind, recipes in pairs(source.buildings) do
        local bank = assert(manifest.buildings[kind]).recipes
        for key, plan in pairs(recipes) do
            local station = assert(bank[key], kind .. '/' .. key)
            assert(not station.phaseStates, 'duplicate work phases for ' .. kind .. '/' .. key)
            -- Compile fractional intervals once. Exact stage indices distinguish
            -- progressive batches whose original house animations repeat.
            station.phaseStates = compile(plan)
        end
    end
end

local function copy(t)
    local r={}
    for k,v in pairs(t) do r[k]=v end
    return r
end

local function occupyFurniture(kind, cells)
    if not cells or #cells==0 then return end
    local library=require('scheme1.Library')
    local source=library.navigation[kind]
    local result=copy(source)
    result.layers=copy(source.layers)
    for _,cell in ipairs(cells) do
        local layer,row,col=table.unpack(cell)
        if result.layers[layer]==source.layers[layer] then
            result.layers[layer]=copy(source.layers[layer])
            result.layers[layer].rows=copy(source.layers[layer].rows)
        end
        local rows=result.layers[layer].rows
        local line=assert(rows[row])
        rows[row]=line:sub(1,col-1)..'#'..line:sub(col+1)
    end
    library.navigation[kind]=result
end

-- The vineyard's front grass apron continues past the opened ground doors.
-- The original room mask ended at z=5.4, forcing a full lap around the house
-- to reach its real outdoor stairs when the open leaf was made solid.
local function extendFrontApron(kind,minX,maxX)
    local library=require('scheme1.Library')
    local source=library.navigation[kind]
    local result=copy(source);result.layers=copy(source.layers)
    local ground=copy(source.layers[1]);ground.rows=copy(ground.rows);result.layers[1]=ground
    local last=math.floor((6.0-source.z0)/source.step+.5)+1
    local width=#ground.rows[1]
    -- Replace the old all-blocked boundary at 5.6 as well as appending rows;
    -- otherwise the new grass remains an isolated strip behind that boundary.
    local first=math.floor((5.6-source.z0)/source.step+.5)+1
    for row=first,last do
        local line={}
        for col=1,width do
            local x=source.x0+(col-1)*source.step
            line[col]=(x>=minX-1e-6 and x<=maxX+1e-6)and'.'or'#'
        end
        ground.rows[row]=table.concat(line)
    end
    library.navigation[kind]=result
end

local function frontStations(manifest)
    local layouts=read('front-facing-stations')
    local library=require('scheme1.Library')
    for kind,layout in pairs(layouts)do
        library.navigation[kind]=layout.navigation
        local x,z=layout.pivot[1],layout.pivot[3]
        local shift=layout.shift
        local seen={}
        local function point(p)
            if p and not seen[p]then
                seen[p]=true;p[1],p[3]=2*x-p[1]+shift[1],2*z-p[3]+shift[3]
            end
        end
        local function rotation(r)
            if r and not seen[r]then seen[r]=true;r[2]=(r[2]+180)%360 end
        end
        local function inBench(p)
            if not p then return false end
            local lo,hi=layout.workBounds.min,layout.workBounds.max
            return p[1]>=lo[1]and p[1]<=hi[1]and p[2]>=lo[2]and p[2]<=hi[2]and p[3]>=lo[3]and p[3]<=hi[3]
        end
        local function parts(rows)
            for _,part in ipairs(rows or{})do
                if not seen[part]then
                    seen[part]=true
                    if inBench(part.origin)then point(part.origin);rotation(part.rotation)end
                end
            end
        end
        for _,key in ipairs(layout.recipes)do
            local s=assert(manifest.buildings[kind].recipes[key])
            point(s.feet);point(s.contact);s.yawDeg=(s.yawDeg+180)%360
            s.frontLayout=1
            s.frontTransform={pivot=layout.pivot,shift=layout.shift}
            local piece=s.workpiece
            if piece then point(piece.origin);rotation(piece.rotation)end
            for _,tool in ipairs(s.tools or{})do
                -- Racks and pickup poses stay where they are. Only the
                -- measured working grips follow the opposite bench edge.
                for _,field in ipairs({'workGrip','workOrigin','workTarget','workSecondaryGrip','strikeFaceAtWork'})do point(tool[field])end
            end
            local phase=s.phaseStates
            if phase then
                parts(phase.start);parts(phase.finished)
                for _,rows in pairs(phase.phases or{})do parts(rows)end
                local transfer=phase.transfer
                if transfer then
                    point(transfer.feet);point(transfer.contact)
                    transfer.yawDeg=(transfer.yawDeg+180)%360;transfer.facing='S'
                end
            end
        end
    end
end

-- Correct the local working frame against the installed furniture. The
-- front-facing layout must not move an ingredient away from its real support.
local function supportedStations(manifest)
    local stream=cache:GetFile('production-motion-v3/station-repairs.json')
    if not stream then return end
    local data=cjson.decode(stream:ReadString());stream:Close()
    for kind,recipes in pairs(data.buildings or {})do
        for key,repair in pairs(recipes)do
            local station=assert(manifest.buildings[kind].recipes[key])
            for _,field in ipairs({'feet','yawDeg','contact','workpiece'})do
                if repair[field]~=nil then station[field]=repair[field]end
            end
            station.frontLayout=nil;station.frontTransform=nil
            if repair.phaseStates then station.phaseStates=compile(repair.phaseStates)end
            for _,tool in ipairs(station.tools or {})do
                local corrected=repair.tools and repair.tools[tool.id]
                if corrected then
                    for field,value in pairs(corrected)do tool[field]=value end
                end
            end
        end
    end
end

local function authoredStations(manifest)
    local motion=require('scheme1.ProductionMotion')
    for kind,building in pairs(manifest.buildings)do
        local bank=motion.Bank(kind)
        for key,repair in pairs(bank and bank.stationRepairs or{})do
            local station=assert(building.recipes[key],'missing reviewed recipe '..kind..'/'..key)
            for _,field in ipairs({'feet','yawDeg','contact','workpiece','animalWork','carryClip'})do
                if repair[field]~=nil then station[field]=repair[field]end
            end
            station.frontLayout=nil;station.frontTransform=nil
            if repair.phaseStates then station.phaseStates=compile(repair.phaseStates)end
            for group,changes in pairs(repair.stockSlotRepairs or{})do
                local slots=assert(station.slots and station.slots[group],'missing repaired stock group')
                for _,slot in ipairs(slots)do
                    local delta=changes[tostring(slot.index)] or changes[slot.index]
                    if delta then
                        assert(not delta.ware or delta.ware==slot.ware,'repaired shelf ware changed')
                        for field,value in pairs(delta)do
                            if field=='transfer' then
                                local transfer=copy(slot.transfer)
                                for name,entry in pairs(value)do transfer[name]=entry end
                                slot.transfer=transfer
                            else slot[field]=value end
                        end
                    end
                end
            end
            for _,tool in ipairs(station.tools or{})do
                local corrected=repair.tools and repair.tools[tool.id]
                if corrected then for field,value in pairs(corrected)do tool[field]=value end end
            end
        end
    end
end

function M.Bind(manifest)
    bind(manifest, read('work-phases'))
    bind(manifest, read('gather-phases'))
    for kind, room in pairs(read('rest-furniture').buildings) do
        local fixture=room.rest.fixture
        occupyFurniture(kind,fixture and fixture.blockCells)
        for _, station in pairs(assert(manifest.buildings[kind]).recipes) do
            station.rest = room.rest
        end
    end
    frontStations(manifest)
    supportedStations(manifest)
    authoredStations(manifest)
    extendFrontApron('htVineyard',-5.2,1.6)
    extendFrontApron('htStables',-5.2,5.2)
    for kind,cells in pairs(require('data.InteriorNavCorrectionsV3'))do occupyFurniture(kind,cells)end
end

local function interval(rows, fraction)
    for _, row in ipairs(rows or {}) do
        if fraction >= row.from then return row.parts end
    end
end

function M.Parts(b, state, plan, world)
    local actor = state.actor
    local unit = state.person
    local task = unit and unit.task
    local production = b.production
    local committed = b.nativePlacement and production and production.stage=='processing' and production.inputCommitted
    -- Picked-up outputs belong either to the hands or to their paid shelf slot.
    if actor and ((actor.key or ''):match('^finish:') or actor.pendingAction == 'output' or actor.outClaim) then
        if actor.materialPlaced then return plan.finished end
        return
    end
    if not committed then
        if not actor or not state.present or not actor.materialPlaced then return end
        if b.nativePlacement and (not task or task.kind ~= 'production') then return end
        local account = world.book and world.book.accounts['work:' .. b.id]
        if not (b.nativeBench or b.workflowInputsConsumed or account and next(account.stock)) then return end
    end
    if b.nativePlacement and plan.requiresGathered and task and not task.acquired and
        not (b.boundDepositId and task.mineResourceId) then return end
    if not state.active and not committed then return plan.start end
    local recipe = catalog.Recipe(b)
    local phase = b.kamWork or timeline.FromClock(b.type, recipe, b.task, 0)
    if not phase and committed and production.paused then
        -- A paid orphan keeps its accumulated ticks until a replacement arrives.
        local clock=timeline.Describe(b.type,recipe)
        if clock and production.totalDuration and production.totalDuration>0 then
            phase=timeline.At(b.type,recipe,production.totalTicks*clock.totalTicks/production.totalDuration)
        end
    end
    if not phase then return plan.start end
    local elapsed = phase.stageElapsedTicks
    local bank = require('scheme1.ProductionMotion').Bank(b.type)
    for ware in pairs(recipe.outputs or {}) do
        if bank and bank.stageWorkBindings and bank.stageWorkBindings[ware] then
            -- Workpiece switches and the actor use the same published interval.
            elapsed = require('scheme1.ProductionWorkWindow').ElapsedTicks(phase, 0)
            break
        end
    end
    local fraction = elapsed / math.max(1, phase.stageTicks)
    local states = plan.byStage
    local index='#' .. phase.stageIndex
    return (b.boundDepositId and interval(states['bound' .. index], fraction))
        or interval(states[index], fraction)
        or interval(states[phase.action], fraction) or plan.start
end

function M.Visible(part, actor, bound)
    if part.sequentialFarmOutput then
        local shown=require('scheme1.FarmerMotion').FinishedVisible(part,actor)
        if shown~=nil then return shown end
    end
    if bound and (part.original or part.unboundOnly) then return false end
    if part.sourceWare and actor and actor.takenInputs and (actor.key or ''):match('^prepare:') then
        local count=actor.takenInputs[part.sourceWare] or 0
        if actor.carryWare==part.sourceWare then count=count-1 end
        if count<(part.sourceOrdinal or 1) then return false end
    end
    if part.animalIndex and (not actor or not actor.animalPlan or actor.animalPlan.index ~= part.animalIndex) then return false end
    if part.outputWare and part.ordinal and actor and (actor.key or ''):match('^finish:') then
        local picked = (actor.outputsPlaced or {})[part.outputWare] or 0
        if actor.carryWare == part.outputWare then picked = picked + 1 end
        return picked < part.ordinal
    end
    return true
end

return M
