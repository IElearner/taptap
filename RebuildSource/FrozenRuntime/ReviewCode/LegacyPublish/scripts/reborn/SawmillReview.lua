local Resources = require('reborn.Resources')
local StockBook = require('reborn.StockBook')
local Review = {}

function Review.Create(game)
    local world = game.CreateReviewFoundation(24539)
    world.name = '锯木坊实景检阅'
    world.scenario = 'sawmill-review-v30'
    local site, path = Resources.FindBuildingSite(world, 'htSawmill', function(w, kind, x, y)
        if x < 8 or y < 10 then return false end
        return game.CanBuilding(w, kind, x, y)
    end)
    assert(site, '没有可达的锯木坊落点')
    local sawmill = assert(game.AddBuilding(world, 'htSawmill', site.x, site.y, 1, true))
    for _,point in ipairs(path) do assert(game.AddRoad(world, point.x, point.y, 'stone')) end
    assert(StockBook.Introduce(world.book, 'b:' .. sawmill.id, 'wtTrunk', 4, '锯木坊检阅开局原木'))
    world.sawmillReview = {buildingId = sawmill.id, initialLogs = 4, version = 30}
    world.paused = false
    for _ = 1, 1000 do
        game.Step(world)
        if sawmill.production and (sawmill.production.stageTicks or 0) >= 40 then break end
    end
    assert(sawmill.production, '锯木坊工人尚未进入真实生产状态')
    assert(game.Check(world))
    return world
end

return Review
