-- SPDX-License-Identifier: AGPL-3.0-only
-- Run from Game after preparation with source, bundle, or checked as the
-- first argument. Compare the resulting exact checkpoints across all modes.
local mode = assert(arg[1], 'Expected source, bundle or checked')
assert(mode == 'source' or mode == 'bundle' or mode == 'checked')
local output = assert(arg[2], 'Pass an existing local evidence directory')
local legacy = '../LegacyPrivate/LegacyPublish'
local function read(path)
    local file = assert(io.open(path, 'rb'))
    local data = file:read('a')
    file:close()
    return data
end
local function write(name, data)
    local file = assert(io.open(output .. '/' .. mode .. '-' .. name, 'wb'))
    file:write(data)
    file:close()
end

if mode == 'source' then
    package.path = legacy .. '/scripts/?.lua;' .. package.path
    cjson = dofile('../LegacyPrivate/BackupBundle/LegacySource/tests/campaign-v1/json.lua')
    cache = {
        Exists = function(_, name)
            local file = io.open(legacy .. '/assets/' .. name, 'rb')
            if not file then return false end
            file:close()
            return true
        end,
        GetFile = function(_, name)
            local file = io.open(legacy .. '/assets/' .. name, 'rb')
            if not file then return end
            return {ReadString = function() return file:read('a') end, Close = function() file:close() end}
        end,
    }
    dofile('Tools/gameplay_combat_camp_compatibility.lua').Install(legacy .. '/scripts/sim/Combat.lua')
    local storage = dofile('Tools/storage_compatibility.lua')
    storage.ConfigureCodec(256 * 1024 * 1024)
    storage.InstallWarehouseDoorMarker()
else
    dofile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt')
    __mk_files['saves/peace-population-300.json'] = read(legacy .. '/assets/saves/peace-population-300.json')
end
dofile('Tools/spatial_math.lua')

local Native = require('scheme1.NativeSession')
local Navigation = require('sim.Navigation')
local Codec = require('platform.Codec')
local Game = require('sim.Game')
local checkedPairs = 0
if mode == 'checked' then
    -- Grounded route parity on the same map with dry sand, fractions and a
    -- mutable bridge. Both implementations see every topology invalidation.
    local Original = dofile(legacy .. '/scripts/sim/Navigation.lua')
    local map = {
        width = 10, height = 10, roads = {}, buildings = {}, resources = {}, terrain = {},
        bridges = {}, heightMap = {}, mapStyle = 'river-valley-relief-v1',
    }
    for y = 1, 11 do
        for x = 1, 11 do map.heightMap[x .. ',' .. y] = 7 end
    end
    for x = 2, 8 do map.roads[x .. ',5'] = true end
    map.terrain['5,5'] = 'sand'
    local left, right = {x = 2.0, y = 5.0}, {x = 8, y = 5}
    local function checkPair(from, to, certified)
        assert(Navigation.CertifiedRoadPair(map, from, to) == certified)
        local expected, expectedJoin = Original.ApproachRoute(map, from, to)
        local actual, actualJoin = Navigation.ApproachRoute(map, from, to)
        assert(Codec.Exact(expected, actual) and Codec.Exact(expectedJoin, actualJoin))
    end
    local function invalidate()
        Navigation.Invalidate(map)
        Original.Invalidate(map)
    end
    checkPair(left, right, true)
    checkPair(right, left, true)
    checkPair({x = 2.25, y = 5}, right, false)
    checkPair(left, {x = 8, y = 6}, false)
    map.roads['5,5'] = nil
    invalidate()
    checkPair(left, right, false)
    map.roads['5,5'] = true
    map.heightMap['5,5'], map.heightMap['5,6'] = 0, 0
    map.heightMap['6,5'], map.heightMap['6,6'] = 0, 0
    invalidate()
    checkPair(left, right, false)
    map.terrain['5,5'] = 'water'
    map.roads['5,5'] = {state = 'complete', roadType = 'bridge', bridgeId = 1}
    map.bridges[1] = {id = 1, state = 'complete', x0 = 5, x1 = 5, y0 = 5, y1 = 5}
    invalidate()
    checkPair(left, right, true)
    map.bridges[1].state = 'destroyed'
    invalidate()
    checkPair(left, right, false)

    local certified = Navigation.CertifiedRoadPair
    Navigation.CertifiedRoadPair = function(world, from, to)
        local valid = certified(world, from, to)
        if valid then
            assert(Original.ApproachRoute(world, from, to), 'Frozen route rejected a certified pair')
            checkedPairs = checkedPairs + 1
        end
        return valid
    end
end

local presentation = dofile('Tools/presentation_adapter.lua')
local session = assert(require('game.Persistence').ReadPeace300Review())
presentation.Attach(session)
session.authority.speed = 2
local ticks = {}
local function clock() return os.clock() * 1000 end
for index = 1, 600 do
    local row = {}
    presentation.BeforeStep()
    local started = clock()
    assert(Native.Step(session, {
        coarse = true, now = clock,
        record = function(key, ms) row[key] = (row[key] or 0) + ms end,
    }))
    row.stepTime = clock() - started
    row.tick = session.authority.tick
    ticks[index] = row
    if index == 166 or index == 600 then
        assert(Native.Check(session))
        write('tick-' .. row.tick .. '.json', Codec.Encode({
            world = Game.Snapshot(session.authority), actors = session.actors, cargo = session.cargo,
        }, 1))
    end
end
if mode == 'checked' then assert(checkedPairs >= 62, 'Replay did not exercise both dispatch spikes') end
write('timing.json', cjson.encode({ticks = ticks, pairChecks = checkedPairs}))
print('MOBILE_ROAD_DEFERRAL_PASS', mode, session.authority.tick, checkedPairs)
