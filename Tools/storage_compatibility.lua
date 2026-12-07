-- SPDX-License-Identifier: AGPL-3.0-only
-- Explicit migration adapter for confirmed frozen-source storage defects.
-- No frozen file is edited. Install before creating a NativeSession.
local M={};local installed=setmetatable({},{__mode='k'})
function M.ConfigureCodec(maxPayloadBytes)
    assert(maxPayloadBytes==256*1024*1024,'only the audited bounded256MiB capacity repair is supported')
    require('platform.Codec').maxPayloadBytes=maxPayloadBytes
end
function M.InstallWarehouseDoorMarker()
    local interior=require('scheme1.NativeInterior')
    if installed[interior]then return false end
    -- All private row() calls in the frozen module are reached by Ready or
    -- Hydrate; After uses the public Ready entry. Stamp only a new row identity
    -- constructed by these current-layout functions. Existing loaded rows go
    -- through the original, unwrapped RestoreSlots compatibility migration.
    for name,unitIndex in pairs({Ready=3,Hydrate=2})do
        local original=assert(interior[name])
        interior[name]=function(...)
            local args=table.pack(...);local session,u=args[1],args[unitIndex]
            local before=session.actors[u.id]
            local result=table.pack(original(table.unpack(args,1,args.n)))
            local after=session.actors[u.id]
            if after and after~=before then
                local room=session.authority.buildings[after.house]
                if room and room.type=='htStore'then
                    after.warehouseDoorVersion=1
                end
            end
            return table.unpack(result,1,result.n)
        end
    end
    installed[interior]=true
    return true
end
return M
