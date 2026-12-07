-- A release freezes each reviewed building appearance in its own registry.
-- Per-actor candidate files may exist before a release and are never consulted here.
local appearances=require('scheme1.OccupationAppearance')
local M={}
local registryPath='occupation-characters-v1/actors.json'
local reviewed

local function belongs(path,root)
    return type(path)=='string' and path:sub(1,#root)==root
        and not path:find('..',1,true) and not path:find('\\',1,true)
end

local function valid(entry,role,id,building)
    if type(entry)~='table' or entry.nativeReviewed~=true then return false end
    local d=entry.definition
    local root='occupation-characters-v1/'..id..'/'
    if type(d)~='table' or d.role~=id or d.buildingKind~=building or d.simulationRole~=role
        or type(d.sourceSHA256)~='string' or #d.sourceSHA256~=64 or not d.sourceSHA256:match('^%x+$')
        or entry.sourceSHA256~=d.sourceSHA256 or d.assetRoot~=root or d.animationRoot~=root
        or not belongs(d.model,root) or not belongs(d.lodModel,root) or not belongs(d.lodMaterial,root)
        or type(d.materials)~='table' or #d.materials==0 or type(d.clips)~='table'
        or type(d.clipAliases)~='table' or type(d.sockets)~='table' then return false end
    for _,material in ipairs(d.materials) do if not belongs(material,root) then return false end end
    for _,clip in pairs(d.clips) do
        if type(clip)~='table' or (clip.file and not belongs(clip.file,root)) then return false end
    end
    local bank=d.rackBank
    return type(bank)=='table' and bank.sourceSHA256==d.sourceSHA256
        and belongs(bank.manifest,root) and belongs(bank.animation,root)
end

local function loadReviewed()
    local approved={}
    if not cache:Exists(registryPath) then return approved end
    local file=cache:GetFile(registryPath)
    if not file then return approved end
    local raw=file:ReadString()
    file:Close()
    local ok,data=pcall(cjson.decode,raw)
    if not ok or type(data)~='table' or data.version~=1 or type(data.roles)~='table' then return approved end
    for building,job in pairs(appearances.jobs) do
        local entry=data.roles[job[2]]
        if valid(entry,job[1],job[2],building) then approved[building]=entry.definition end
    end
    return approved
end

function M.Definition(role,building)
    local job=appearances.jobs[building]
    if not job or job[1]~=role then return nil end
    if not reviewed then reviewed=loadReviewed() end
    return reviewed[building]
end
return M
