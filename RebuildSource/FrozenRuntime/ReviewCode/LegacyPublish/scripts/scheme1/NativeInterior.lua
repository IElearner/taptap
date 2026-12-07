-- Routes and poses are saved alongside, but never inside, the authoritative world.
local Nav = require('scheme1.Navigation')
local Library = require('scheme1.Library')
local W = require('scheme1.World')
local C = require('reborn.Catalog')
local Shelf = require('scheme1.ShelfAccess')
local ServiceStock = require('scheme1.ServiceStock')
local Rest = require('scheme1.RestSlots')
local Grid = require('sim.Navigation')
local MotionPath = require('scheme1.MotionPath')
local ProductionMotion = require('scheme1.ProductionMotion')
local Farmer = require('scheme1.FarmerMotion')
local I = {}
local ppm = Library.PixelsPerMetre()
local function stepMetres(u,world)
    -- Indoor navigation is cardinal. Source road acceleration applies only on completed roads.
    local tiles=Grid.EffectiveSpeed(u.type,false,world)
    return tiles*Library.cellSize
end
local function row(session, u, b)
    local a = session.actors[u.id]
    if not a or a.house ~= b.id then
        local p = W.Definition(b).anchors.door
        a = {house=b.id, point={p[1],p[2],p[3]}, distance=0, toolsHeld={},equipmentVersion=2, mode='idle', timer=0,frontLayoutVersion=1}
        session.actors[u.id] = a
    end
    return a
end
local function sync(a)
    a.x, a.y, a.floorY = a.point[1]*ppm, a.point[3]*ppm, a.point[2]
end
local function movement(a, kind, target, speed, tick)
    if not a.path then
        local route,why
        if a.shelfAccess and a.shelfAccess.counterOrder then
            route,why=require('scheme1.InnCounter').Route(Library.navigation[kind],a.point,target,a.shelfAccess.departing)
        else route,why=Nav.Route(Library.navigation[kind],a.point,target)end
        if not route then
            error(('%s %s walking from (%.4f,%.4f,%.4f) to (%.4f,%.4f,%.4f): %s'):format(
                kind,tostring(a.key),a.point[1],a.point[2],a.point[3],target[1],target[2],target[3],tostring(why)))
        end
        a.path, a.index=route,1
    end
    a.traversal=MotionPath.New(tick,'local')
    local budget=speed
    while budget>0 and a.index<=#a.path do
        local nextPoint=a.path[a.index]
        local dx,dy,dz=nextPoint[1]-a.point[1],nextPoint[2]-a.point[2],nextPoint[3]-a.point[3]
        local distance=math.sqrt(dx*dx+dy*dy+dz*dz)
        if distance<.00001 then a.index=a.index+1
        else
            local step=math.min(distance,budget)
            if math.abs(dx)>1e-5 then a.direction=dx>0 and 'E' or 'W'
            elseif math.abs(dz)>1e-5 then a.direction=dz>0 and 'S' or 'N' end
            local prior=a.point
            a.point={a.point[1]+dx*step/distance,a.point[2]+dy*step/distance,a.point[3]+dz*step/distance}
            MotionPath.Add(a.traversal,prior,a.point,step/speed)
            if dx*dx+dz*dz>1e-10 then a.walkYaw=math.deg(math.atan(dx,dz))end
            a.distance=a.distance+step*ppm;budget=budget-step
            Shelf.Moved(a,a.point[1],a.point[2],a.point[3])
            Rest.Moved(a)
            if step>=distance then a.index=a.index+1 end
        end
    end
    a.mode='walk';sync(a)
    if a.index<=#a.path then return false end
    a.point={target[1],target[2],target[3]};a.path=nil;sync(a)
    return true
end
local function add(q,at,mode,duration,data)
    q[#q+1]={at=at,mode=mode,duration=duration or 0,data=data}
end
local function shelf(model, group, ware, count, worker)
    local options,recipe=require('scheme1.CastStations').StockSlots(model.kind,model.castRecipe,group,ware)
    if not options then return model.anchors[group],nil end
    local s=options[(math.max(1,math.min(6,count or 1))-1)%#options+1]
    local transfer=s.transfer
    if worker~=false then
        local bank=ProductionMotion.Bank(model.kind)
        local repair=bank and bank.stationRepairs and bank.stationRepairs[recipe]
        local slots=repair and repair.workerSlotTransfers and repair.workerSlotTransfers[group]
        transfer=slots and (slots[tostring(s.index)] or slots[s.index]) or transfer
    end
    return transfer.feet,{group=group,index=s.index,ware=ware,sourceKind=model.kind,sourceRecipe=recipe,
        origin=s.origin,rotation=s.rotation,scale=s.scale,prop=s.prop,
        handL=transfer.handL,handR=transfer.handR,yawDeg=transfer.yawDeg}
end
local constructionReceiving=require('data.ConstructionReceiving')
local function carrierShelf(m,b,t,take,quantity)
    if not take and b.state~='complete' then
        local apron=constructionReceiving[b.type]
        if apron and apron[t.ware] then return apron[t.ware].feet,nil end
    end
    quantity=quantity or (b.inventory[t.ware] or 0)+(take and 0 or 1)
    local bay=b.state=='complete' and ServiceStock.Slot(b.type,t.ware,quantity)
    if bay then return bay.feet,bay end
    local group=take and 'output' or 'input'
    local at,slot=shelf(m,group,t.ware,quantity,false)
    if not slot then
        local other=group=='input' and'output'or'input'
        local otherAt,otherSlot=shelf(m,other,t.ware,quantity,false)
        if otherSlot then return otherAt,otherSlot end
    end
    return require('scheme1.CarrierMotion').Shelf(at,slot,take)
end
local function showRequest(session,b,u,a)
    local person=session.view.units[u.id]
    if not person then return end
    person.job=person.job or {}
    person.job.door=person.job.door or{buildingId=b.id}
    person.job.door.buildingId=b.id;person.job.door.shelfAccess=a.shelfAccess
end
-- Wait to one side of the doorway on the source street. Each grid tile is 2.8m.
-- Only reachable, free street tiles contribute positions further down the line.
local function waitingPoint(session,house,u,a)
    local occupied={}
    for id,other in pairs(session.actors)do
        if id~=u.id and other.house==house.id and other.admission and other.admission.slot then occupied[other.admission.slot]=true end
    end
    local request=a.admission
    local index=request.slot or 1
    while occupied[index]do index=index+1 end
    request.slot=index
    local w=session.authority;local entry=Grid.Entrance(w,house)
    local offsets={{-.70,0},{.70,0},{-.70,.66},{0,.66},{.70,.66},{-.7,-.66},{.7,-.66}}
    local block=math.floor((index-1)/#offsets)+1
    local cells={entry};local visited={[entry.x..','..entry.y]=true}
    local i=1
    while #cells<block and i<=#cells do
        local cell=cells[i];i=i+1
        for _,dir in ipairs({{0,1},{1,0},{-1,0},{0,-1}})do
            local x,y=cell.x+dir[1],cell.y+dir[2];local key=x..','..y
            if not visited[key] and Grid.Passable(w,x,y,true)then cells[#cells+1]={x=x,y=y};visited[key]=true end
        end
    end
    local cell=cells[block] or entry;local offset=offsets[(index-1)%#offsets+1]
    return {cell.x*W.cell+offset[1],0,cell.y*W.cell+offset[2]}
end
local function approachQueue(request,target,speed)
    local p=request.at
    for _,axis in ipairs({1,3})do
        local diff=target[axis]-p[axis]
        if math.abs(diff)>.000001 then
            local delta=math.min(math.abs(diff),speed)*(diff>0 and 1 or -1)
            p[axis]=p[axis]+delta
            request.direction=axis==1 and(delta>0 and'E'or'W')or(delta>0 and'S'or'N')
            return false
        end
    end
    return true
end
local function admit(session,u,house,b)
    local t=u.deliveryId and (session.authority.deliveries or{})[u.deliveryId]
    if not t or(t.phase~='enterSource' and t.phase~='enterDest')then return true end
    local a=row(session,u,b)
    if not a.admission or a.admission.deliveryId~=t.id then
        a.admission={deliveryId=t.id,at={u.x*W.cell,0,u.y*W.cell}}
    end
    local request=a.admission
    local at=carrierShelf(W.Definition(b),b,t,t.phase=='enterSource')
    local acquired=Shelf.Enter(session.view,b,u,a,at,session.authority.units)
    showRequest(session,b,u,a)
    if acquired then
        if approachQueue(request,{u.x*W.cell,0,u.y*W.cell},stepMetres(u,session.authority))then a.admission=nil;return true end
    else approachQueue(request,waitingPoint(session,house,u,a),stepMetres(u,session.authority))end
    return false
end
local function tools(q,a,m,take)
    local stations=m.toolStations or{}
    for n=1,#stations do
        local i=take and n or #stations+1-n
        if take~=not not a.toolsHeld[i] then add(q,stations[i].feet,take and'takeTool'or'returnTool',12,{index=i,facing=stations[i].facing}) end
    end
end
local function logging(b,t)
    return b.type=='htWoodcutters' and t and t.acquired and t.outputs and t.outputs.wtTrunk==1
end
-- The arrival observer reaches the stock at timer 6. Original logistics then
-- holds the same stance through progress 1..5 before walking. Sample both
-- halves of the authored clip without extending either source appointment.
function I.TransferTime(a,order,alpha)
    local fraction=math.max(0,math.min(1,alpha or 0))
    local timer=a.timer or 0
    if not order or timer<6 or (a.mode~='take' and a.mode~='put') then
        return math.min(12,timer+fraction)
    end
    local progress=math.max(1,math.min(5,order.progress or 0))
    local held=0
    if a.mode=='take' then
        -- Older source orders debit at the end of the hold. Keep the hands at
        -- stock until that debit, then settle during the remaining stance.
        if order.phase=='pickup' and not order.pickupCommitted and order.sourceReserved~=false then return 6 end
        if a.updated and order.pickupTick then held=math.max(0,math.min(4,order.pickupTick-a.updated))end
    end
    return 6+6*(math.max(0,progress-1-held)+fraction)/(5-held)
end
local function addBench(q,b,m,mode,ware,ordinal,at,duration,data)
    local recipe=C.Keys(m.castRecipe and m.castRecipe.outputs or{})[1]
    data=data or{}
    local stationOrdinal=Farmer.BenchOrdinal(b.type,mode,ware,ordinal,data)
    local mark=stationOrdinal and ProductionMotion.Bench(b.type,recipe,mode,ware,stationOrdinal,data.animalIndex,data.animalAge)
    if mark then
        at=mark.feet
        local slot={clip=mark.clip,group='bench',index=stationOrdinal or 1,ware=ware,sourceKind=b.type,sourceRecipe=recipe,
            origin=mark.origin,rotation=mark.rotation or{0,0,0},scale=mark.scale or 1,prop=mark.prop,
            handL=mark.handL,handR=mark.handR,yawDeg=mark.yawDeg,placeFromInput=mark.placeFromInput}
        data.slot=slot
        if mode=='collectOutput'then data.cargoVisual=slot end
    end
    add(q,at,mode,duration,data)
end
local function queue(event,u,b,t,a,m)
    local q={}
    if event=='prepare' then
        if m.nursery and t.nurseryCare then
            local n=m.nursery
            if not a.holdsNurseryCan then add(q,n.wateringCanFeet,'nurseryTake',12,{facing=n.wateringCanFacing})end
            add(q,n.work,'nurseryCare',0,{facing=n.facing});return q
        end
        if logging(b,t) and u.carry and u.carry.raw then
            local at,slot=shelf(m,'output','wtTrunk',(b.inventory.wtTrunk or 0)+1)
            add(q,at,'put',12,{ware='wtTrunk',slot=slot,gathered=true})
            tools(q,a,m,false)
            return q
        end
        local work=m.benchTransfer and m.benchTransfer.feet or m.anchors.work
        if m.animalWork and b.beasts and #b.beasts>0 then
            local target=((b.completedBatches or 0)%#b.beasts)+1
            local plan=require('scheme1.OutdoorMotion').AnimalPose(nil,b,m,nil,0,target)
            if plan then local x,z=W.Center(b);work={plan.feet[1]-x,plan.feet[2],plan.feet[3]-z};a.animalPlan=plan end
        end
        if u.carry and u.carry.raw then
            local bench=m.benchTransfer
            addBench(q,b,m,'placeMaterial',u.carry.ware,1,bench and bench.feet or m.anchors.work,12,{ware=u.carry.ware,facing=bench and bench.facing,fieldHarvestBundle=Farmer.Raw(u,b) or nil})
        end
        for _,ware in ipairs(C.Keys(t.inputs or{})) do
            for n=1,t.inputs[ware] do
                local at,slot=shelf(m,'input',ware,(b.inventory[ware] or 0)-n+1)
                add(q,at,'take',12,{slot=slot,ware=ware})
                local animal=a.animalPlan
                addBench(q,b,m,'placeMaterial',ware,n,m.anchors.work,10,{ware=ware,
                    animalIndex=animal and animal.index,animalAge=animal and animal.age})
            end
        end
        tools(q,a,m,true)
        if m.machine then add(q,m.machine.feet,'machineOn',12,{facing=m.machine.facing}) end
        add(q,work,'work',0,{facing=m.benchTransfer and m.benchTransfer.facing or m.facing})
    elseif event=='finish' then
        a.farmOutputCount=Farmer.FinishCount(u,b,t)
        if m.nursery and t.nurseryCare then
            local n=m.nursery
            if a.holdsNurseryCan then add(q,n.wateringCanFeet,'nurseryReturn',12,{facing=n.wateringCanFacing})end
            return q
        end
        if m.machine then add(q,m.machine.feet,'machineOff',12,{facing=m.machine.facing}) end
        tools(q,a,m,false)
        -- Capacity is reserved; the original task alone commits the finished lot.
        -- Livestock maturity is decided at that commit and has no predicted output here.
        if not t.conditionalBeastGrowth and not (logging(b,t) and a.logPlaced==t.id) then
            local wares=C.Keys(t.outputs or{})
            for index,ware in ipairs(wares)do
                for n=1,t.outputs[ware]do
                    local at,slot=shelf(m,'output',ware,(b.inventory[ware] or 0)+n)
                    addBench(q,b,m,'collectOutput',ware,n,m.benchTransfer and m.benchTransfer.feet or m.anchors.work,12,{ware=ware,facing=m.benchTransfer and m.benchTransfer.facing or m.facing,cargoVisual=slot,lastPiece=index==#wares and n==t.outputs[ware]})
                    add(q,Farmer.StockFeet(b,u,ware,slot,at),'put',12,{slot=slot,ware=ware})
                end
            end
        end
    elseif event=='pickup' or event=='putdown' then
        local take=event=='pickup'
        local at,slot=carrierShelf(m,b,t,take)
        add(q,at,take and 'take' or 'put',6,{slot=slot,ware=t.ware})
    elseif event=='seat' then
        local approach=m.anchors.seatApproaches and m.anchors.seatApproaches[t.seat]
        if approach then a.diningSeat=t.seat;add(q,approach,'dineStart',6)end
    elseif event=='duty' then
        tools(q,a,m,true);add(q,m.anchors.work,'work',0,{facing=m.facing})
    elseif event=='rest' then
        local rest=assert(a.restProfile)
        if rest.seatTopY then
            add(q,rest.feet,'restStart',rest.clip=='rest_cot_doze'and 8 or 6,{facing=rest.facing})
        end
        add(q,rest.feet,'rest',0,{facing=rest.facing})
    elseif event=='leave' then
        if t and t.kind=='gather' and(t.stage=='outbound' or t.stage=='exitHouse') and not u.hungerTask then
            if m.nursery then
                local n=m.nursery
                local slot=t.nurserySlot and n.saplingSlots[t.nurserySlot]
                local feet,facing=n.plantPickup,'N';local plan=Library.navigation[b.type]
                if slot then
                    feet=nil
                    for _,side in ipairs({{0,1,'N'},{0,-1,'S'},{1,0,'W'},{-1,0,'E'}})do
                        local candidate={slot[1]+side[1]*.60,n.plantPickup[2],slot[3]+side[2]*.60}
                        if Nav.Route(plan,a.point,candidate)then feet=candidate;facing=side[3];break end
                    end
                    if not feet and t.nurserySlot==8 then feet={1.6,0,slot[3]+.60};assert(Nav.Route(plan,a.point,feet),'side seedling has no aisle')end
                    assert(feet,'seedling has no reachable pickup aisle')
                end
                add(q,feet,'nurseryPick',12,{facing=facing,nurserySlot=t.nurserySlot,nurseryPickupLow=slot and slot[2]<.4,nurseryPickupSide=t.nurserySlot==8})
            end
            tools(q,a,m,true)
        else tools(q,a,m,false) end
        add(q,m.anchors.door,'idle')
    end
    return q
end
local function field(session,event,u,b,t)
    local a=session.actors[u.id]
    if event=='fromField' and (not a or not a.outdoorPlan) then return true end
    a=a or row(session,u,b)
    if not a.outdoorPlan then
        local r=session.view.resources[t.resourceId] or session.view.fields[t.resourceId] or t.plantPoint
        if not r then return true end
        local resource={id=r.id or math.floor(r.y)*session.view.width+math.floor(r.x),x=r.x,y=r.y,
            state=r.state,quantity=r.quantity,initialQuantity=r.initialQuantity,age=r.age}
        local function passable(x,z)return Grid.Passable(session.authority,x,z,false)end
        local plan=require('scheme1.OutdoorMotion').Plan(session.view,b,u,W.Definition(b),resource,passable)
        if not plan then return true end
        a.outdoorPlan=plan;a.fieldIndex=1;a.fieldEntering=true
        a.field={x=u.x*Library.cellSize*ppm,y=u.y*Library.cellSize*ppm,floorY=0,direction=u.direction}
    end
    local route=a.outdoorPlan.waypoints
    if event=='fromField' and not a.fieldReturning then
        a.fieldReturning=true;a.fieldEntering=false;a.fieldIndex=#route
    elseif event=='field' and not a.fieldEntering then return true end
    if a.fieldTick==session.authority.tick then return false end
    a.fieldTick=session.authority.tick
    local f=a.field
    local speed=stepMetres(u,session.authority);local budget=speed
    a.fieldTraversal=MotionPath.New(session.authority.tick,'world')
    while budget>.00001 do
        local goal=route[a.fieldIndex]
        if not goal then
            if a.fieldReturning then a.field=nil;a.outdoorPlan=nil;a.fieldReturning=false
            else a.fieldEntering=false end
            return true
        end
        local dx,dz=goal[1]-f.x/ppm,goal[3]-f.y/ppm
        local length=math.sqrt(dx*dx+dz*dz)
        if length>.00001 then
            local step=math.min(length,budget)
            local prior={f.x/ppm,f.floorY or 0,f.y/ppm}
            f.x=f.x+dx/length*step*ppm;f.y=f.y+dz/length*step*ppm;a.distance=a.distance+step*ppm
            MotionPath.Add(a.fieldTraversal,prior,{f.x/ppm,f.floorY or 0,f.y/ppm},step/speed)
            f.direction=math.abs(dx)>math.abs(dz) and(dx>0 and'E'or'W') or(dz>0 and'S'or'N')
            budget=budget-step
            if step<length then return false end
        end
        a.fieldIndex=a.fieldIndex+(a.fieldReturning and -1 or 1)
    end
    return false
end
-- Declare the real next production appointment before its public door leg.
-- Door rendering consumes this path read-only; the material queue and stock
-- are still committed by the normal prepare event after entering the house.
local function entryApproach(session,u,b,t)
    if u.deliveryId or u.hungerTask or not t then return end
    local preparing=t.kind=='production'and t.stage~='processing'
        or t.kind=='gather'and t.stage=='return'and not t.sowingOnly
    if not preparing then return end
    if t.recipeIndex and b.recipeIndex~=t.recipeIndex then
        b.recipeIndex=t.recipeIndex;b.workflow3dProfile=W.PresentationProfile(b)
    end
    local a=row(session,u,b);local m=W.Definition(b)
    local preview={};for k,v in pairs(a)do preview[k]=v end
    local steps=queue('prepare',u,b,t,preview,m)
    local first=steps[1]and steps[1].at
    local path=first and Nav.Route(Library.navigation[b.type],m.anchors.door,first)
    a.entryApproach=path and{house=b.id,unit=u.id,path=path,task=t.id,source='prepare'}or nil
end
function I.Ready(session,event,u,house,t)
    local b=session.view.buildings[house.id]
    if not b then return true end
    if event=='hammerSpot' then
        local a=row(session,u,b)
        local spot=t.spot
        local axis=({N={0,-1},E={1,0},S={0,1},W={-1,0}})[spot.direction]
        local length=W.cell*.5-.42
        local previous=a.siteFoot and a.siteFoot.offset or 0
        local n=math.min(length,previous+stepMetres(u,session.authority))
        a.siteFoot={offset=n,direction=spot.direction,dx=axis[1],dz=axis[2],room=b.id}
        return n>=length
    end
    if event=='enter'then
        entryApproach(session,u,b,t)
        return admit(session,u,house,b)
    end
    if event=='field' or event=='fromField' then return field(session,event,u,b,t)end
    if event=='restComplete' then
        local prior=session.actors[u.id]
        return not prior or not prior.restDuration or prior.restArrival and session.authority.tick-prior.restArrival>=prior.restDuration
    end
    local a=row(session,u,b)
    if event=='prepare' or event=='duty' or event=='leave' and t and t.kind=='gather' and not u.hungerTask then
        for otherId,other in pairs(session.actors)do
            if otherId~=u.id and other.house==b.id and other.stationOwner then
                local resident=session.authority.units[otherId]
                if resident and resident.alive and resident.workplaceId==b.id and (resident.task or next(other.toolsHeld))then
                    sync(a);return false
                end
                other.stationOwner=nil
            end
        end
        a.stationOwner=true
    end
    local key=event..':'..tostring(t and(t.id or t.constructionTaskId)or'')..':'..tostring(t and t.seat or'')
    if a.key~=key then
        -- Arrival may run before the post-step view sync. Resolve the new
        -- job now, rather than constructing a queue with last batch's station.
        if t and t.kind=='production'and t.recipeIndex and b.recipeIndex~=t.recipeIndex then
            b.recipeIndex=t.recipeIndex;b.workflow3dProfile=W.PresentationProfile(b)
        end
        local data=W.Definition(b)
        if event=='rest' then
            Rest.Acquire(session,u,b,a,data)
        elseif a.restSlot then
            a.restDeparting=true;a.restDuration=nil;a.restArrival=nil
        end
        local rest=a.restProfile or {}
        local rise
        if event~='rest' and rest.seatTopY and (a.mode=='rest' or a.mode=='restStart' or a.mode=='rise')then
            local ticks=rest.clip=='rest_cot_doze' and 8 or 6
            -- An interrupted sit-down is only partly seated. A second command
            -- during a rise resumes the remaining motion before the new walk.
            local elapsed=0
            if a.mode=='restStart' then elapsed=ticks-math.min(ticks,a.timer or 0)
            elseif a.mode=='rise' then elapsed=math.min(ticks,a.timer or 0) end
            if elapsed<ticks then
                rise={at={table.unpack(a.point)},mode='rise',duration=ticks,startTimer=elapsed,data={facing=rest.facing}}
            end
        end
        local diningRise=a.diningSeat and a.key and a.key:match('^seat:') and event=='leave'
        if event=='prepare' then
            a.restDuration=nil;a.restArrival=nil;a.materialPlaced=false
            if u.carry and u.carry.raw then a.rawItem=t.id;a.carryWare=u.carry.ware end
        end
        if event=='finish' and a.outputTask~=t.id then a.outputTask=t.id;a.outputsPlaced={}end
        if event=='prepare' and a.inputTask~=t.id then a.inputTask=t.id;a.takenInputs={}end
        a.key=key;a.queue=queue(event,u,b,t,a,data);a.step=1;a.path=nil;a.timer=0;a.atStep=false;a.finished=false
        if rise then
            table.insert(a.queue,1,rise)
        elseif diningRise then
            table.insert(a.queue,1,{at={table.unpack(a.point)},mode='dineRise',duration=6})
        end
        a.transferSlot=nil;a.transferSourceVisual=nil
    end
    if a.finished then return true end
    if a.updated==session.authority.tick then return false end
    a.updated=session.authority.tick
    local s=a.queue[a.step]
    if not s then a.finished=true;return true end
    if not a.atStep then
        if s.mode=='take' or s.mode=='put' then
            local acquired=Shelf.Enter(session.view,b,u,a,s.at,session.authority.units)
            if u.deliveryId then showRequest(session,b,u,a)end
            if not acquired then a.mode='idle';sync(a);return false end
            a.shelfAccess.departing=nil
        elseif a.shelfAccess and not a.shelfAccess.departing then Shelf.Leave(a) end
        if not movement(a,b.type,s.at,stepMetres(u,session.authority),session.authority.tick) then return false end
        a.atStep=true;a.timer=s.startTimer or 0
        -- Keep the incoming grasp identity through the entire put clip,
        -- including its release half after the authoritative cargo is cleared.
        a.transferSourceVisual=(s.mode=='put'or s.mode=='placeMaterial')and a.cargoVisual or nil
        -- Finish the arrival before starting a stationary action. This keeps
        -- the last stair/approach segment visible for the entire current tick.
        if a.traversal and a.traversal.tick==session.authority.tick and #a.traversal.parts>0 then return false end
    end
    local d=s.data or{}
    a.mode=s.mode;if s.mode=='nurseryPick'then a.nurseryPickupLow=d.nurseryPickupLow;a.nurseryPickupSide=d.nurseryPickupSide end;a.direction=d.facing or a.direction;a.activeTool=d.index;a.transferSlot=d.slot
    a.motionDuration=s.duration
    a.timer=a.timer+1
    if a.timer==6 then
        if s.mode=='takeTool' then a.toolsHeld[d.index]=true
        elseif s.mode=='returnTool' then a.toolsHeld[d.index]=false
        elseif s.mode=='nurseryTake' then a.holdsNurseryCan=true
        elseif s.mode=='nurseryReturn' then a.holdsNurseryCan=false
        elseif s.mode=='nurseryPick' then
            assert(require('sim.economy.Nursery').Pick(session.authority,session.authority.buildings[b.id],u,t),'reserved seedling disappeared before pickup')
            a.carrySapling=true;a.nurseryPickupLow=d.nurseryPickupLow
        elseif s.mode=='take' or s.mode=='collectOutput' then
            a.carryWare=d.ware;a.cargoVisual=d.cargoVisual or d.slot
            if d.lastPiece then a.materialPlaced=false end
            if event=='pickup' and d.slot then session.cargo[u.id]=d.slot end
            if event=='prepare' then a.takenInputs[d.ware]=(a.takenInputs[d.ware]or 0)+1 end
        elseif s.mode=='put' or s.mode=='placeMaterial' then
            a.carryWare=nil;a.cargoVisual=nil
            if d.gathered then a.logPlaced=t.id;a.rawItem=nil end
            if s.mode=='placeMaterial' then a.materialPlaced=true end
            if s.mode=='placeMaterial' and a.rawItem then a.rawItem=nil end
            if event=='finish' then
                a.outputTask=t.id;a.outputsPlaced=a.outputsPlaced or{}
                a.outputsPlaced[d.ware]=(a.outputsPlaced[d.ware]or 0)+1
            end
        end
    end
    if a.timer>=s.duration then
        if s.mode=='machineOn' then a.machineOn=true elseif s.mode=='machineOff' then a.machineOn=false end
        if s.mode=='placeMaterial' then a.materialPlaced=true end
        a.step=a.step+1;a.atStep=false
        if not a.queue[a.step] then
            a.finished=true
            if event=='finish' or event=='leave' and (not t or t.kind~='gather' or u.hungerTask)then a.stationOwner=nil end
            return true
        end
    end
    return false
end
-- A native-art save can start in the middle of paid work with no 3D poses.
-- Derive its location from the already committed source task exactly once.
I.RestoreRests=Rest.Restore
local function restoredBay(kind,slot)
    if slot and slot.serviceBay then
        return ServiceStock.Slot(slot.serviceKind or kind,slot.ware,slot.displayIndex) or slot
    end
    return slot
end
local function movedBay(before,after)
    if not before or not after or before==after then return false end
    local old,new=before.feet,after.feet
    return old and new and (old[1]~=new[1] or old[2]~=new[2] or old[3]~=new[3])
end
function I.RestoreSlots(session,u)
    local w=session.authority;local a=session.actors[u.id]
    if a and a.outdoorPlan then
        Farmer.RestoreField(session,a,u,ppm)
        local plan=a.outdoorPlan
        require('scheme1.OutdoorMotion').RefreshFishingContact(session.view,plan,w.resources[plan.sourceId])
    end
    local order=u.deliveryId and (w.deliveries or{})[u.deliveryId]
    local source=order and w.buildings[order.sourceId]
    local room=a and w.buildings[a.house]
    local bind=require('scheme1.CastStations').RecoverStockSlot
    if source then
        session.cargo[u.id]=restoredBay(source.type,session.cargo[u.id])
        bind(source.type,session.cargo[u.id])
        if u.carry and not session.cargo[u.id] and source.state=='complete' then
            session.cargo[u.id]=ServiceStock.Slot(source.type,u.carry.ware,(source.inventory[u.carry.ware] or 0)+1)
        end
    end
    local appointments=require('scheme1.ProductionMotionRestore').Appointments
    if not room then
        appointments(session,u,a,nil,nil,shelf,carrierShelf,addBench)
        return
    end
    if room.type=='htInn' and room.state=='complete' and order and a.shelfAccess then
        a.shelfAccess.counterOrder=order.id
    end
    local old=a.transferSlot
    a.transferSlot=restoredBay(room.type,old)
    a.cargoVisual=restoredBay(source and source.type or room.type,a.cargoVisual)
    if movedBay(old,a.transferSlot) and (a.mode=='take' or a.mode=='put') then
        -- A stationary transfer saved against the old board resumes at the
        -- same phase and the contact frame now used to draw its piece.
        a.point={table.unpack(a.transferSlot.feet)};sync(a);a.traversal=nil
        if a.shelfAccess then a.shelfAccess.feet=a.transferSlot.feet end
    end
    for i,step in ipairs(a.queue or {})do
        local data=step.data
        if data and data.slot and data.slot.serviceBay then
            local previous=data.slot
            data.slot=restoredBay(room.type,previous);step.at=data.slot.feet
            if i==a.step and movedBay(previous,data.slot) then
                a.path=nil;a.index=nil
                if a.shelfAccess then a.shelfAccess.feet=data.slot.feet end
            end
        end
    end
    if order and room.state=='complete' and ServiceStock.Handles(room.type) then
        -- A legacy transfer that already committed must continue with the same
        -- cargo. An unpaid transfer walks from its saved point to its new bay.
        local pickup=order.phase=='pickup' and not order.pickupCommitted
        local put=order.phase=='putdown' and not order.handoverCommitted
        local step=a.queue and a.queue[a.step or 1]
        if (pickup or put) and step and step.data and not step.data.slot and (step.mode=='put' or step.mode=='take')then
            local slot=ServiceStock.Slot(room.type,order.ware,(room.inventory[order.ware]or 0)+(pickup and 0 or 1))
            if slot then
                step.data.slot=slot;step.at=slot.feet
                a.path=nil;a.shelfAccess=nil;a.transferSlot=nil;a.atStep=false;a.timer=0;a.finished=false
            end
        end
    end
    local model=W.Definition(session.view.buildings[room.id])
    if room.type=='htStore'and a.warehouseDoorVersion~=1 then
        local oldThreshold={-5.6,.09,4.2};local door=model.anchors.door
        local function former(p)return p and math.abs(p[1]-oldThreshold[1])<.001 and math.abs(p[3]-oldThreshold[3])<.001 end
        for _,step in ipairs(a.queue or{})do if former(step.at)then step.at={table.unpack(door)}end end
        if former(a.point)then a.point={table.unpack(door)}end
        a.path=nil;a.index=nil;a.traversal=nil;a.warehouseDoorVersion=1;sync(a)
    end
    local transform=model.castRecipe and model.castRecipe.frontTransform
    if transform and a.frontLayoutVersion~=1 then
        local function work(mode)return mode=='work'or mode=='placeMaterial'or mode=='collectOutput'end
        local workFeet=model.benchTransfer and model.benchTransfer.feet or model.anchors.work
        for _,step in ipairs(a.queue or{})do
            if work(step.mode)then step.at={table.unpack(workFeet)};if step.data then step.data.facing=model.facing end end
        end
        if work(a.mode)then a.point={table.unpack(workFeet)};a.direction=model.facing end
        a.path=nil;a.traversal=nil;a.index=nil
        local current=a.queue and a.queue[a.step or 1]
        local goal=current and current.at or a.point
        local plan=Library.navigation[room.type]
        if not Nav.Route(plan,a.point,goal)then
            a.point=assert(Nav.Nearest(plan,a.point,current and goal or model.anchors.door),'updated workstation has no connected floor: '..room.type..' '..u.id)
        end
        a.frontLayoutVersion=1;sync(a)
    end
    if room.type=='htFarm' then Farmer.RestoreQueue(a,u,room);sync(a) end
    if appointments(session,u,a,room,model,shelf,carrierShelf,addBench) then sync(a) end
    bind(room.type,a.transferSlot)
    bind(source and source.type or room.type,a.cargoVisual)
    for _,step in ipairs(a.queue or{})do
        local data=step.data
        if data then bind(room.type,data.slot);bind(room.type,data.cargoVisual)end
    end
end
function I.Hydrate(session,u,b)
    if not u.alive then return end
    local world=session.authority
    local delivery=u.deliveryId and (world.deliveries or{})[u.deliveryId]
    if delivery and u.carry then
        local src=session.view.buildings[delivery.sourceId]
        if src then
            local _,slot=carrierShelf(W.Definition(src),src,delivery,true,(src.inventory[delivery.ware] or 0)+1)
            session.cargo[u.id]=slot
        end
    end
    local room=u.inBuildingId and session.view.buildings[u.inBuildingId]
    if u.hungerTask then
        local t=u.hungerTask
        if room and room.id==t.innId and t.seat then
            local m=W.Definition(room);local at=m.anchors.seatApproaches[t.seat]
            local a=row(session,u,room);a.point={at[1],at[2],at[3]};sync(a)
            a.key='seat:'..tostring(t.id or '')..':'..t.seat;a.finished=true;a.diningSeat=t.seat;a.mode='dineStart';a.timer=6
        end
        return
    end
    if delivery and room and (delivery.phase=='pickup' or delivery.phase=='putdown' or delivery.phase=='exitSource' or delivery.phase=='exitDest')then
        local take=delivery.phase=='pickup'or delivery.phase=='exitSource'
        local arrived=(delivery.progress or 0)>0 or take and u.carry or delivery.phase=='exitDest'
        local a=row(session,u,room)
        if not arrived then
            -- The source has no coordinates inside the room. Start at the
            -- recorded entrance and let the pending appointment walk to stock.
            sync(a);return
        end
        local quantity=room.inventory[delivery.ware] or 0
        if take and u.carry or not take and delivery.phase=='putdown' then quantity=quantity+1 end
        local at,slot=carrierShelf(W.Definition(room),room,delivery,take,quantity)
        a.point={at[1],at[2],at[3]};sync(a)
        -- Source-only saves can be inside the original five-tick hold, with
        -- no serialized indoor queue. Its arrival already succeeded.
        a.transferSlot=slot;a.mode=take and'take'or'put'
        a.key=(take and 'pickup:' or 'putdown:')..delivery.id..':';a.finished=true;a.timer=6
        a.updated=world.tick-math.max(0,(delivery.progress or 0)-1)
        return
    end
    if not b then return end
    local t=u.task
    if t and (t.kind=='gather'and not room or t.kind=='production'and t.stage=='processing'and t.inputCommitted)then
        local a=row(session,u,b);local m=W.Definition(b)
        for i in ipairs(m.toolStations or{})do a.toolsHeld[i]=true end
        a.stationOwner=true
        if t.kind=='gather'then sync(a);return end
        a.point={table.unpack(m.anchors.work)};a.mode='work';a.direction=m.facing
        if m.animalWork and b.beasts and #b.beasts>0 then
            local plan=require('scheme1.OutdoorMotion').AnimalPose(session.view,b,m,nil,0,(b.completedBatches or 0)%#b.beasts+1)
            if plan then local x,z=W.Center(b);a.animalPlan=plan;a.point={plan.feet[1]-x,plan.feet[2],plan.feet[3]-z}end
        end
        sync(a);a.materialPlaced=true;a.machineOn=m.machine~=nil
        a.key='prepare:'..t.id..':';a.finished=true;a.timer=t.stageTicks or 0
    elseif room and room.id==b.id and not t and u.restUntil and u.restUntil>world.tick then
        local a=row(session,u,b);local m=W.Definition(b)
        local rest=Rest.Acquire(session,u,b,a,m)
        a.point={table.unpack(rest.feet)};sync(a);a.mode='rest';a.direction=rest.facing
        a.key='rest::';a.finished=true;a.restDuration=u.restUntil-world.tick;a.restArrival=world.tick
    end
end
function I.After(session,u,b)
    if not u.alive then session.actors[u.id]=nil;session.cargo[u.id]=nil;return end
    local a=session.actors[u.id]
    local held=a and a.shelfAccess
    if held and held.counterOrder and held.counterOrder~=u.deliveryId then
        a.shelfAccess=nil;a.admission=nil
    end
    Rest.CheckResident(session,u,a)
    if a and a.carrySapling and u.task and u.task.script=='gsWoodCutterPlant' and (u.task.stage=='afterDelay' or u.task.stage=='return')then a.carrySapling=nil end
    if a and a.siteFoot then
        local t=u.task;local active=t and t.kind=='construction'and t.buildingId==a.siteFoot.room
           and(t.phase=='windup'or t.phase=='recover'or t.phase=='face')and not u.hungerTask
        if not active then
            a.siteFoot.offset=math.max(0,a.siteFoot.offset-stepMetres(u,session.authority))
            if a.siteFoot.offset==0 then a.siteFoot=nil else return end
        else return end
    end
    if b and u.inBuildingId==b.id and not u.hungerTask and not u.deliveryId then
        if (b.type=='htWatchTower' or b.type=='htBarracks') then
            I.Ready(session,'duty',u,b,nil)
        elseif not u.task then
            if a and u.restUntil and u.restUntil>session.authority.tick and a.key and a.key:match('^finish:') then
                a.restDuration=u.restUntil-session.authority.tick;a.restArrival=nil
            end
            if I.Ready(session,'rest',u,b,nil) then
                a=session.actors[u.id]
                if not a.restArrival then a.restArrival=session.authority.tick end
                a.timer=session.authority.tick-a.restArrival
            end
        elseif a and u.task and u.task.stage=='processing' and a.finished and a.key:match('^prepare:') then
            a.mode=u.task.nurseryCare and'nurseryCare'or a.logPlaced==u.task.id and'idle'or'work';a.materialPlaced=a.logPlaced~=u.task.id;a.timer=u.task.stageTicks
            if a.rawItem==u.task.id and not u.carry then a.rawItem=nil;a.carryWare=nil end
        end
    elseif a and not u.inBuildingId and not u.inDoorway then
        local d=u.deliveryId and(session.authority.deliveries or{})[u.deliveryId]
        if a.admission and d and d.id==a.admission.deliveryId and(d.phase=='enterSource'or d.phase=='enterDest')and u.alive then return end
        -- The next real door crossing starts at its own threshold.
        a.key=nil;a.path=nil;a.finished=false;a.animalPlan=nil;a.entryApproach=nil
        if not u.task or u.task.kind~='gather' then session.actors[u.id]=nil end
    end
end
return I
