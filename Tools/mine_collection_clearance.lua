-- SPDX-License-Identifier: AGPL-3.0-only
-- Keep the authored collection timing and move the displayed pickup clear of
-- the bound lode. The route, inventory, and save stay under NativeInterior.
local World = require('scheme1.World')
local M = {}
local layouts = {
    htQuarry = {feet = {-1.18, .045, .43}, secondZ = .707, dz = .22},
    htCoalMine = {feet = {0, .045, -1.35}, dz = .12, prop = 'coal'},
    htIronMine = {feet = {0, 2.44, -.83}, dz = .12, prop = 'ironOre'},
    htGoldMine = {
        feet = {-.34, .06, 3.54}, dx = -.06, dz = .35, yaw = 155,
        prop = 'goldOre', pieceOffset = {.062893728, -.82, .488563411},
    },
}
local gold = layouts.htGoldMine
local blendRadius = .58
local goldClip = 'collectOutput_htGoldMine_wtGoldOre_1'
local ironClip = 'collectOutput_htIronMine_wtIronOre_1'
local goldDefinition

function M.PieceOrigin(building, part)
    local at = part.origin
    local layout = building.boundDepositId and layouts[building.type]
    if not layout or part.parentNode then return at end
    if layout.prop and part.prop ~= layout.prop then return at end
    if not layout.prop and (part.outputWare ~= 'wtRawStone' or not part.ordinal) then return at end

    local offset = layout.pieceOffset
    if offset then return {at[1] + offset[1], at[2] + offset[2], at[3] + offset[3]} end
    return {at[1], at[2], at[3] + layout.dz}
end

function M.ApplyPose(world, unit, pose)
    local layout = layouts[pose.buildingKind]
    local actor = unit.nativeActor
    if not layout or not actor then return end
    local room = unit.inBuildingId and world.buildings[unit.inBuildingId]
    if not room or not room.boundDepositId or actor.house ~= room.id or room.type ~= pose.buildingKind then return end

    local weight = 0
    if actor.mode == 'collectOutput' and pose.transferSlot and pose.transferSlot.group == 'bench' then
        weight = 1
        pose.nativeYaw = layout.yaw or pose.nativeYaw
    elseif actor.mode == 'walk' and actor.key and actor.key:match('^finish:') then
        local x, z = World.Center(room)
        local y = World.BaseY(world, room)
        local feet, at = layout.feet, pose.position
        local dx, dy = at[1] - x - feet[1], at[2] - y - feet[2]
        local localZ = at[3] - z
        local dz = math.abs(localZ - feet[3])
        if layout.secondZ then dz = math.min(dz, math.abs(localZ - layout.secondZ)) end
        local near = math.max(0, 1 - math.sqrt(dx * dx + 4 * dy * dy + dz * dz) / blendRadius)
        weight = near * near * (3 - 2 * near)
    end

    if weight > 0 then
        local at = pose.position
        pose.position = {at[1] + weight * (layout.dx or 0), at[2], at[3] + weight * layout.dz}
    end
    return layout == gold and unit.type == 'utMiner'
end

local function withClip(clips, clip)
    local result = {}
    for name, entry in pairs(clips) do result[name] = entry end
    result[goldClip] = clip
    return result
end

function M.GoldFloorDefinition(base, donor)
    if goldDefinition then return goldDefinition end
    assert(base.model == donor.model and base.sourceSHA256 == donor.sourceSHA256, 'Ore pickup requires identical rigs')
    -- The original raised gold grip is embedded in the face. The original
    -- iron floor pickup uses this same miner rig and the same contact tick.
    local clip = assert(donor.clips[ironClip])
    assert(base.clips[goldClip].events.attach == clip.events.attach, 'Ore pickup contact timing differs')
    local definition = {}
    for key, value in pairs(base) do definition[key] = value end
    definition.clips = withClip(base.clips, clip)
    definition.blenderActions = withClip(base.blenderActions, clip)
    goldDefinition = definition
    return goldDefinition
end

return M
