local Paint = require('art.Draw')
local Art = {
    root = 'art/buildings/sawmill-v30/',
    width = 256,
    height = 256,
    footprintLeft = 8,
    footprintTop = 145,
    workerX = 117,
    workerY = 191,
}

local function atlas(view, path, width, height, columns, column, x, y, scale)
    local image = Paint.Image(view, path)
    nvgBeginPath(view.vg)
    nvgRect(view.vg, x, y, width * scale, height * scale)
    nvgFillPaint(view.vg, nvgImagePattern(view.vg,
        x - column * width * scale, y, width * columns * scale, height * scale, 0, image, 1))
    nvgFill(view.vg)
end

function Art.Applies(building)
    return building.type == 'htSawmill' and building.geometryVersion == 30
end

function Art.Items(building)
    return {
        {kind = 'building', entity = building, layer = 'sawmillBody', depth = building.y - .5},
        {kind = 'building', entity = building, layer = 'sawmillWork', depth = building.y + 1.01},
    }
end

function Art.Draw(view, building, world, state, layer)
    local groundX, groundY = view.project(building.x - .5, building.y - .5)
    local scale = view.zoom
    local ratio = view.dpr or 1
    local left = math.floor((groundX - Art.footprintLeft * scale) * ratio + .5) / ratio
    local top = math.floor((groundY - Art.footprintTop * scale) * ratio + .5) / ratio
    local function sprite(path, x, y, width, height)
        Paint.Sprite(view, path, left + x * scale, top + y * scale, width * scale, height * scale)
    end
    if layer == 'sawmillBody' then
        sprite(Art.root .. 'building.png', 0, 0, Art.width, Art.height)
        return
    end
    if layer ~= 'sawmillWork' then return end

    local inventory = building.inventory or {}
    local production = building.production
    local active = production and production.action == 'work' and production.stage == 'processing'
    local input = math.max(0, math.floor(inventory.wtTrunk or 0))
    local output = math.max(0, math.floor(inventory.wtTimber or 0))
    local workLog = active and input > 0
    local rackLogs = input - (workLog and 1 or 0)
    for index = 1, math.min(6, rackLogs) do
        sprite('art/buildings/sawmill-v28/log.png', 42, 192 - index * 5, 29, 9)
    end
    for index = 1, math.min(10, output) do
        sprite('art/buildings/sawmill-v28/plank.png', 198, 198 - index * 3, 17, 4)
    end
    if workLog then
        sprite('art/buildings/sawmill-v28/log.png', 138, 170, 31, 10)
    end

    local worker = building.workerId and world.units[building.workerId]
    if worker and worker.alive and worker.inBuildingId == building.id then
        -- The simulation owns this indoor worker. Its visible workplace is on the deck.
        local workerLeft = left + (Art.workerX - 32) * scale
        local workerTop = top + (Art.workerY - 56) * scale
        if active then
            local frame = math.floor((production.stageTicks or 0) / 3) % 2
            atlas(view, 'art/buildings/sawmill-v28/work.png', 96, 64, 2, frame, workerLeft, workerTop, scale)
            local handX = Art.workerX - 32 + (frame == 0 and 44 or 46)
            local handY = Art.workerY - 16
            sprite('art/buildings/sawmill-v28/saw.png', handX - 4, handY - 4, 20, 7)
            Paint.Rect(view.vg, left + (handX - 1) * scale, top + (handY - 1) * scale,
                3 * scale, 3 * scale, {241, 179, 131})
        else
            atlas(view, 'art/people-clarity-v14/utCarpenter-idle.png', 64, 64, 4, 1,
                workerLeft, workerTop, scale)
        end
    end
end

return Art
