-- These consumers use different rigs. The optional release is selected as one set,
-- so a new stable horse never runs the legacy handler/brush contact animation.
local base=require('data.Scheme1Characters').animals
local M={}
local loaded=false
local selected
local riderViews=setmetatable({},{__mode='k'})

local function owned(path)
    return type(path)=='string' and path:sub(1,17)=='tripo-animals-v1/' and not path:find('..',1,true)
end
local function ready(d)
    if type(d)~='table' or d.version~=1 or type(d.pens)~='table' or type(d.led)~='table'
        or type(d.riderProxies)~='table' or type(d.mounted)~='table' or type(d.grooming)~='table' then return false end
    for _,key in ipairs({'horse','pig'}) do
        local p,lead=d.pens[key],d.led[key]
        if not p or not lead or not owned(p.prefab) or not owned(p.lodModel)
          or not owned(lead.prefab) or not owned(lead.gait) or not owned(lead.lodModel) then return false end
    end
    if not owned(d.mounted.prefab) or not owned(d.mounted.gait) or not owned(d.mounted.lodModel) then return false end
    local skin=require('scheme1.SkinnedActors')
    for _,key in ipairs({'utScout','utKnight','utVagabond'}) do
        local rider=d.riderProxies[key]
        local person=skin.Definition(key)
        if not rider or not owned(rider.lodModel) or not person or rider.sourceMeshSHA256~=person.sourceSHA256 then return false end
    end
    local g=d.grooming
    local breeder=skin.Definition('utAnimalBreeder')
    local brush=require('scheme1.Assets').PropDefinition('brush')
    return g.stableActor=='utAnimalBreeder' and breeder and g.baseSHA256==breeder.sourceSHA256
        and brush and g.brush==brush.model and owned(g.manifest) and owned(g.animation)
end

function M.Data()
    if not loaded then
        loaded=true
        local path='tripo-animals-v1/active.json'
        if cache:Exists(path) then
            local f=assert(cache:GetFile(path));local raw=f:ReadString();f:Close()
            local ok,d=pcall(cjson.decode,raw)
            if ok and ready(d) then selected=d end
        end
    end
    return selected
end
function M.Pen(kind)
    local d=M.Data()
    return d and d.pens[kind] or base[kind]
end
function M.Led(kind)
    local d=M.Data()
    return d and d.led[kind]
end
function M.Mount(person)
    local d=M.Data()
    return d and d.riderProxies[person.role] and d.mounted
end
function M.RiderLOD(person)
    local d=M.Data()
    local proxy=d and d.riderProxies[person.role]
    if not proxy then return person end
    if not riderViews[person] then
        riderViews[person]=setmetatable({lodModel=proxy.lodModel,lodMaterial=proxy.lodMaterial,lodSockets=proxy.lodSockets},{__index=person})
    end
    return riderViews[person]
end
function M.Grooming(person)
    local d=M.Data()
    if d and person.role==d.grooming.stableActor then return d.grooming end
    return person.groomingBank
end
return M
