-- The same measured recipe drives the route, workpiece, tools and baked body pose.
local Catalog=require('reborn.Catalog')
local M={}
local manifest
local interiorPrefabs=require('data.InteriorsV1')
function M.Data()
    if not manifest then
        local f=assert(cache:GetFile('tripo-cast-v1/workstation-profiles.json'))
        manifest=cjson.decode(f:ReadString())
        f:Close()
        require('scheme1.WorkPhases').Bind(manifest)
    end
    return manifest
end
-- Catalogue recipes and reviewed station definitions are immutable. Keep this
-- derived lookup outside both saved worlds and mutable presentation snapshots.
local stations=setmetatable({},{__mode='k'})
function M.Station(kind,recipe)
    local building=M.Data().buildings[kind]
    if not building then return nil end
    if recipe then
        local byRecipe=stations[building]
        if not byRecipe then byRecipe=setmetatable({},{__mode='k'});stations[building]=byRecipe end
        local found=byRecipe[recipe]
        if found~=nil then return found or nil end
        for _,ware in ipairs(Catalog.Keys(recipe.outputs or {})) do
            if building.recipes[ware] then found=building.recipes[ware];break end
        end
        found=found or building.recipes.service or building.recipes.dining
        byRecipe[recipe]=found or false
        return found
    end
    return building.recipes.service or building.recipes.dining
end
function M.Key(kind,recipe)
    recipe=recipe and(recipe.productionBase or recipe)
    for key,row in pairs(M.Data().buildings[kind].recipes)do if row==recipe then return key end end
end
-- Stock can remain on another recipe's shelf after a producer switches jobs.
-- Retain the authored station key together with the exact ordinal and hands.
local typedSlots=setmetatable({},{__mode='k'})
function M.StockSlots(kind,station,group,ware)
    if not station then return end
    local cached=typedSlots[station] or {};typedSlots[station]=cached
    local key=group..'/'..ware
    if cached[key]==nil then
        local bank=M.Data().buildings[kind].recipes
        local function match(recipeKey,recipe)
            local slots={}
            for _,slot in ipairs(recipe.slots and recipe.slots[group] or {})do
                if slot.ware==ware and slot.origin and slot.transfer then slots[#slots+1]=slot end
            end
            if #slots>0 then return {slots=slots,recipeKey=recipeKey} end
        end
        local found=match(M.Key(kind,station),station)
        if not found then
            for _,other in ipairs(Catalog.Keys(bank))do
                if bank[other]~=station then found=match(other,bank[other]);if found then break end end
            end
        end
        cached[key]=found or false
    end
    local row=cached[key]
    if row then return row.slots,row.recipeKey end
end
-- Pre-key saves retain the ware, handoff ordinal and actual modeled origin.
function M.RecoverStockSlot(kind,slot)
    if not slot or slot.sourceRecipe or not slot.origin or not slot.ware then return end
    local building=M.Data().buildings[kind]
    if not building then return end
    for _,key in ipairs(Catalog.Keys(building.recipes))do
        local slots=building.recipes[key].slots
        local row=slots and slots[slot.group] and slots[slot.group][slot.index]
        if row and row.ware==slot.ware and row.origin and (not slot.prop or slot.prop==row.prop)then
            local error=0
            for i=1,3 do error=error+math.abs(row.origin[i]-slot.origin[i])end
            if error<.0001 then slot.sourceKind=kind;slot.sourceRecipe=key;return end
        end
    end
end
function M.Prop(name)
    return M.Data().props[name]
end
local function copy(t)
    local result={}
    for key,value in pairs(t or {}) do result[key]=value end
    return result
end
local function facing(y)
    return ({'S','E','N','W'})[(math.floor(y/90+.5)%4)+1]
end
local built=setmetatable({},{__mode='k'})
function M.Definition(model,recipe)
    if not model then return nil end
    local station=M.Station(model.kind,recipe)
    if not station then return model end
    if not built[model] then built[model]={} end
    if built[model][station] then return built[model][station] end
    local at=copy(model.anchors)
    at.work=station.feet;at.contact=station.contact
    at.input=station.inputFeet or at.input;at.output=station.outputFeet or at.output
    local animalWork=station.animalWork
    if animalWork and animalWork.anchors then at.animals=animalWork.anchors end
    local rest=station.rest or {}
    at.rest=rest.feet or at.rest;at.restContact=rest.contact or at.restContact
    at.restSeat=rest.seat or at.restSeat
    local building=M.Data().buildings[model.kind]
    local interior=interiorPrefabs[model.kind]
    local details=type(interior)=='table' and interior or {}
    local roofNodes=copy(model.roofNodes)
    for _,name in ipairs(details.cutawayNodes or {})do roofNodes[#roofNodes+1]=name end
    local lights=copy(model.lights)
    for _,light in ipairs(details.lights or {})do lights[#lights+1]=light end
    local prefab=details.prefab or (type(interior)=='string' and interior) or building.prefab or model.prefab
    local dining=station.dining or model.tableSettings
    if model.kind=='htInn' and dining and model.tableSettings then
        local adjusted={}
        for i,setting in ipairs(dining)do
            local row=copy(setting)
            local visual=model.tableSettings[i]
            -- Station geometry remains authoritative for the seats and dishes.
            -- Only the shared Blender parking pose of each spoon is replaced.
            if visual and visual.spoonRotation then
                row.spoon=visual.spoon;row.spoonRotation=visual.spoonRotation
            end
            adjusted[i]=row
        end
        dining=adjusted
    end
    local d=setmetatable({anchors=at,prefab=prefab,roofNodes=roofNodes,lights=lights,tableSettings=dining,castRecipe=station,facing=facing(station.yawDeg or 0),
        animalWork=model.animalWork and (animalWork or model.animalWork),
        workKind=station.workKind,restMode=rest.mode or model.restMode,benchTransfer=station.phaseStates and station.phaseStates.transfer,seatHeight=rest.seatTopY or model.seatHeight,restFacing=rest.yawDeg and facing(rest.yawDeg) or model.restFacing,
        toolStations={},motions=building.motions or model.motions}, {__index=model})
    for i,s in ipairs(station.tools or {}) do
        local t=copy(s)
        -- Game ownership and stock use the original catalogue key (e.g. saw).
        t.prop=s.id or s.prop;t.nativeProp=s.prop;t.nativeRotation=s.parkRotation
        t.hand=s.side;t.nativeScale=s.scale;t.facing=s.facing or facing(s.yawDeg or 0)
        d.toolStations[i]=t
    end
    if type(station.workpiece)=='table' and station.workpiece.origin then
        local w=station.workpiece
        local scale=w.scale or 1
        if type(scale)=='number' then scale={scale,scale,scale} end
        d.workpiece={prop=w.prop,position=w.origin,rotation=w.rotation or {0,0,0},scale=1,
            nativeCentered=true,nativeScale=scale,display=(model.workpiece or model.workpieceSlot or {}).display}
    end
    built[model][station]=d
    return d
end
return M
