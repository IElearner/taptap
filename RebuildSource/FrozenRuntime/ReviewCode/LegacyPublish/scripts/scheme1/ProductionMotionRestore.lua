-- Re-resolve saved presentation appointments without executing a queue step.
local Cast=require('scheme1.CastStations')
local Motion=require('scheme1.ProductionMotion')
local Navigation=require('scheme1.Navigation')
local Library=require('scheme1.Library')
local W=require('scheme1.World')
local M={}
local function same(a,b)
    return a and b and math.abs(a[1]-b[1])+math.abs(a[2]-b[2])+math.abs(a[3]-b[3])<1e-7
end
function M.Appointments(session,u,a,room,model,shelf,carrierShelf,addBench)
    local buildings=session.view.buildings
    local delivery=u.deliveryId and (session.authority.deliveries or {})[u.deliveryId]
    local source=delivery and buildings[delivery.sourceId]
    local function stock(slot,b,take)
        if not (slot and b and Motion.Bank(b.type)) or slot.serviceBay
            or (slot.group~='input' and slot.group~='output') or not slot.ware then return end
        if slot.sourceKind and slot.sourceKind~=b.type then return end
        local m=W.Definition(b)
        -- An alternate recipe's unsold shelf keeps its original ordinal.
        local bank=Cast.Data().buildings[b.type]
        local recipe=bank and bank.recipes[slot.sourceRecipe] or m.castRecipe
        local options=Cast.StockSlots(b.type,recipe,slot.group,slot.ware)
        for ordinal,s in ipairs(options or {}) do
            if s.index==slot.index then
                local selected=setmetatable({castRecipe=recipe},{__index=m})
                if delivery then
                    return carrierShelf(selected,b,{ware=slot.ware},take,ordinal)
                end
                return shelf(selected,slot.group,slot.ware,ordinal,true)
            end
        end
    end
    if source and session.cargo[u.id] then
        local _,slot=stock(session.cargo[u.id],source,true)
        if slot then session.cargo[u.id]=slot end
    end
    if a and source then
        for _,field in ipairs({'cargoVisual','transferSourceVisual'}) do
            local _,slot=stock(a[field],source,true)
            if slot then a[field]=slot end
        end
    end
    if not room or room.type=='htFarm' or not Motion.Bank(room.type) then return end
    local b=buildings[room.id]
    local queue=a.queue or {}
    local current=a.step or 1
    local benchOrdinals={}
    local incoming,prior,active,activeMoved,currentAuthored,lastAuthored
    for i,s in ipairs(queue) do
        local d=s.data or {}
        local at,slot
        if s.mode=='work' and not model.animalWork then
            at=model.benchTransfer and model.benchTransfer.feet or model.anchors.work
            d.facing=model.benchTransfer and model.benchTransfer.facing or model.facing
        elseif s.mode=='takeTool' or s.mode=='returnTool' then
            local station=(model.toolStations or {})[d.index]
            if station then at=station.feet;d.facing=station.facing end
        elseif s.mode=='machineOn' or s.mode=='machineOff' then
            if model.machine then at=model.machine.feet;d.facing=model.machine.facing end
        elseif (s.mode=='collectOutput' or s.mode=='placeMaterial') and d.ware then
            local key=s.mode..d.ware
            benchOrdinals[key]=(benchOrdinals[key] or 0)+1
            local ordinal=d.slot and d.slot.group=='bench' and d.slot.index or benchOrdinals[key]
            local rebuilt={}
            -- Fresh data avoids overwriting markers in the saved appointment.
            addBench(rebuilt,b,model,s.mode,d.ware,ordinal,s.at,s.duration,
                {animalIndex=d.animalIndex,animalAge=d.animalAge})
            local row=rebuilt[1]
            slot=row.data.slot
            if slot then
                at=row.at
                if s.mode=='collectOutput' then d.cargoVisual=slot end
            end
        elseif s.mode=='take' or s.mode=='put' then
            at,slot=stock(d.slot,b,s.mode=='take')
        end
        if slot then d.slot=slot end
        if at then
            lastAuthored=s
            if i==current then currentAuthored=true;activeMoved=not same(s.at,at) end
            s.at=at;s.data=d
        end
        if i==current then active=s;prior=incoming end
        if s.mode=='collectOutput' or s.mode=='take' then
            incoming=d.cargoVisual or d.slot
        elseif s.mode=='placeMaterial' or s.mode=='put' then incoming=nil end
    end
    local function refresh(slot)
        if not slot then return end
        local _,updated=stock(slot,source or b,true)
        return updated or slot
    end
    local activeData=active and active.data or {}
    if a.cargoVisual then
        local acquired=active and a.atStep and (active.mode=='take' or active.mode=='collectOutput') and (a.timer or 0)>=6
        a.cargoVisual=(acquired and (activeData.cargoVisual or activeData.slot)) or prior or refresh(a.cargoVisual)
    end
    if a.transferSourceVisual or (active and a.atStep and prior and (active.mode=='put' or active.mode=='placeMaterial')) then
        a.transferSourceVisual=prior or refresh(a.transferSourceVisual)
    end
    local pose=active and a.atStep and active or a.finished and queue[#queue]
    if pose and (pose==active and currentAuthored or pose==lastAuthored and pose.mode==a.mode) then
        local d=pose.data or {}
        if d.slot then a.transferSlot=d.slot end
        a.direction=d.facing or a.direction
        if not same(a.point,pose.at) then
            a.point={table.unpack(pose.at)};activeMoved=true
        end
    elseif not active and a.mode=='work' and a.finished and not model.animalWork then
        local at=model.benchTransfer and model.benchTransfer.feet or model.anchors.work
        if not same(a.point,at) then a.point={table.unpack(at)};activeMoved=true end
        a.direction=model.benchTransfer and model.benchTransfer.facing or model.facing
    elseif not active and a.transferSlot and (a.mode=='take' or a.mode=='put') then
        local at,slot=stock(a.transferSlot,b,a.mode=='take')
        if slot then a.transferSlot=slot
            if not same(a.point,at) then a.point={table.unpack(at)};activeMoved=true end
        end
    end
    if active and (active.mode=='take' or active.mode=='put') and a.shelfAccess and not a.shelfAccess.departing then
        a.shelfAccess.feet=active.at
    end
    if activeMoved then
        if active and not a.atStep then
            local plan=Library.navigation[room.type]
            if not Navigation.Route(plan,a.point,active.at) then
                local reachable=Navigation.Nearest(plan,a.point,active.at)
                if reachable then a.point=reachable end
            end
        end
        a.path=nil;a.index=nil;a.traversal=nil;return true
    end
end
return M
