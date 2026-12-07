local Motion=require('scheme1.ProductionMotion')
local M={}
local kind='htWeaponWorkshop'
local overlays={}
local definitions=setmetatable({},{__mode='k'})
local function overlay()
    local bank=Motion.Bank(kind)
    local path=bank and bank.carrierRepairs
    if not path then return end
    assert(type(path)=='string' and path:sub(1,21)=='production-motion-v3/' and not path:find('..',1,true))
    if not overlays[path] then
        local file=assert(cache:GetFile(path))
        local raw=file:ReadString()
        file:Close()
        local data=cjson.decode(raw)
        assert(data.buildingKind==kind and data.role=='utSerf')
        overlays[path]=data
    end
    return overlays[path]
end
local function copy(t)
    local out={}
    for k,v in pairs(t) do out[k]=v end
    return out
end
function M.Definition(base)
    if not base or base.role~='utSerf' or not base.blenderActions then return base end
    local data=overlay()
    if not data then return base end
    assert(base.model==data.model and base.sourceSHA256==data.sourceSHA256,'carrier skeleton source differs')
    local entry=definitions[base]
    if entry and entry.data==data then return entry.definition end
    local d=copy(base)
    d.clips=copy(base.clips)
    d.blenderActions=copy(base.blenderActions)
    for name,motion in pairs(data.clips) do
        assert(not d.clips[name] and not d.blenderActions[name],'duplicate carrier clip '..name)
        local clip=copy(motion)
        assert(clip.transferTicks==12 and clip.fullBody)
        clip.productionForward=true
        d.clips[name]=clip
        d.blenderActions[name]=clip
    end
    definitions[base]={data=data,definition=d}
    return d
end
function M.Shelf(at,slot,take)
    if not take or not slot or slot.sourceKind~=kind or slot.group~='output' then return at,slot end
    local data=overlay()
    local recipe=data and data.carrierSlotOverrides[slot.sourceRecipe]
    local row=recipe and recipe.output[tostring(slot.index)]
    if not row then return at,slot end
    local result=copy(slot)
    result.clip,result.carryClip=row.clip,row.carryClip
    result.handL,result.handR,result.yawDeg=row.handL,row.handR,row.yawDeg
    return row.feet,result
end
return M
