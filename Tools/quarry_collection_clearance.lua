-- SPDX-License-Identifier: AGPL-3.0-only
-- The frozen quarry's first and third collection clips cross the same rock
-- face. Translate the displayed collection point and its stones together.
local World = require('scheme1.World')
local Q = {}
local clearance = .22
local collectionX, collectionY = -1.18, .045
local outerCollectionZ, innerCollectionZ = .43, .707
local blendRadius = .58

function Q.PieceOrigin(building, part)
    local at = part.origin
    if building.type == 'htQuarry' and part.outputWare == 'wtRawStone' and part.ordinal and not part.parentNode then
        return {at[1], at[2], at[3] + clearance}
    end
    return at
end

function Q.ApplyPose(world, unit, pose)
    if pose.buildingKind ~= 'htQuarry' or not unit.nativeActor then return end
    local actor = unit.nativeActor
    local room = unit.inBuildingId and world.buildings[unit.inBuildingId]
    if not room or actor.house ~= room.id or room.type ~= 'htQuarry' then return end

    local weight
    if actor.mode == 'collectOutput' and pose.transferSlot and pose.transferSlot.group == 'bench' then
        weight = 1
    elseif actor.mode == 'walk' and actor.key and actor.key:match('^finish:') then
        local x, z = World.Center(room)
        local y = World.BaseY(world, room)
        local dx = pose.position[1] - (x + collectionX)
        local dy = pose.position[2] - (y + collectionY)
        local localZ = pose.position[3] - z
        local dz = math.min(math.abs(localZ - outerCollectionZ), math.abs(localZ - innerCollectionZ))
        local near = math.max(0, 1 - math.sqrt(dx * dx + 4 * dy * dy + dz * dz) / blendRadius)
        weight = near * near * (3 - 2 * near)
    else
        return
    end

    if weight > 0 then
        local at = pose.position
        pose.position = {at[1], at[2], at[3] + weight * clearance}
    end
end

return Q
