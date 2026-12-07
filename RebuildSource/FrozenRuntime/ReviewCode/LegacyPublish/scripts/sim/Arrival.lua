-- A presentation session may require a physical arrival before a source transaction.
-- The native-art game has no observer. Callbacks and visual paths stay outside its save.
local M = {}
local observers = setmetatable({}, {__mode="k"})
function M.Bind(world, observer)
    observers[world] = observer
end
function M.Ready(world, event, unit, house, task)
    local observer = observers[rawget(world,"_navigationWorld") or world]
    if not observer or (unit.team or "player") ~= "player" then return true end
    return observer(event, unit, house, task)
end
return M
