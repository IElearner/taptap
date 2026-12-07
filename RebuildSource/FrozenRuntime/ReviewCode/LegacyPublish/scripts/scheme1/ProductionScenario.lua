local Codec=require('platform.Codec')
local Game=require('sim.Game')
local Session=require('scheme1.NativeSession')

local function read(folder,name)
    local file=assert(cache:GetFile('scenarios/'..folder..'/'..name..'.json'),'实测存档资源未就绪')
    local bytes=file:ReadString()
    file:Close()
    return Codec.Decode(bytes)
end

local function open(folder,checkpoint)
    if folder=='production-nine'then folder='production-nine-v2'end
    if folder=='kam-road-review'then folder='kam-road-review-v2'end
    local world=assert(Game.Restore(read(folder,checkpoint or 'world')))
    if folder=='kam-road-review-v2' then return Session.Attach(world)end
    local visual=read(folder,'visual')
    return Session.Attach(world,visual.actors,visual.cargo)
end

return {Open=open}
