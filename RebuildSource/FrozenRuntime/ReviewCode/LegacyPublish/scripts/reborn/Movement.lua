-- Shared movement tuning of the active Reborn simulation and character review.
-- Preserve the game's existing .22 tile step, .1s tick and 40px map cell.
local M={tilesPerStep=.22,stepSeconds=.1,tilePixels=40}
function M.PixelsPerSecond()
    -- Game.move clamps each tile's final step and discards its remainder.
    -- At normal speed a straight 1-tile path takes five .1s ticks.
    return M.tilePixels/(math.ceil(1/M.tilesPerStep)*M.stepSeconds)
end
return M
