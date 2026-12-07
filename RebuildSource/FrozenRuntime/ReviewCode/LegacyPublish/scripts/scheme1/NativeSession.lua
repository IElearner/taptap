-- The original sim.Game owns this session. All records in view serve the 3D client.
local Game=require('sim.Game')
local Arrival=require('sim.Arrival')
local Nav=require('sim.Navigation')
local Codec=require('platform.Codec')
local Flow=require('scheme1.NativeFlow')
local Interior=require('scheme1.NativeInterior')
local W=require('scheme1.World')
local C=require('reborn.Catalog')
local Roads=require('sim.Roads')
-- One source tick represents .1 simulation seconds. The 2.8 m 3D tiles
-- use twice the wall time, keeping a natural gait without changing any
-- production, hunger, delivery or training ratios inside the original sim.
local N={wallStepSeconds=.2}
local phaseNames={complete='待命',planned='已规划',building='施工中',processing='加工中',returning='返岗',training='培训中',exitWait='等待出校',outbound='赶往作业点',outside='野外作业',prepare='准备',post='收工',afterDelay='整理'}
local function friendly(o)return (o.team or'player')=='player' end
local function visible(w,o)
    return friendly(o) or require('sim.Exploration').IsExplored(w,math.floor(o.x+.5),math.floor(o.y+.5))
end
local function syncMap(s)
    local v,w=s.view,s.authority
    v.resourceRevision=w.resourceRevision
    v.depositGround=w.depositGround
    if v.heightRevision~=w.heightRevision or v.sourceHeightMap~=w.heightMap then
        v.heightMap=w.heightMap and Codec.Clone(w.heightMap)or nil
        v.heightRevision=w.heightRevision;v.sourceHeightMap=w.heightMap
    end
    local exploration=w.exploration
    if exploration and exploration.revision~=v.fogRevision then
        v.explored=Codec.Clone(exploration.explored);v.fogRevision=exploration.revision
    end
    if v.navigationRevision~=w.navigationRevision then
        v.navigationRevision=w.navigationRevision;v.roadRevision=w.navigationRevision;v.spatial.roads={}
        for key,r in pairs(w.roads) do if r==true or r.state=='complete' then v.spatial.roads[key:gsub(',',':')]=true end end
    end
    -- Environment only reads these immutable snapshots. Tiles are mutable in the source.
    for key,r in pairs(w.roads) do
        local old=v.roads[key];local phase=type(r)=='table' and(r.workTicks or 0)or 0
        local state=type(r)=='table'and r.state or'complete'
        if not old or old.state~=state or old.workTicks~=phase or type(r)=='table'and (old.roadType~=r.roadType or (old.inventory or{}).wtStone~=(r.inventory or{}).wtStone) then
            local record=type(r)=='table'and Codec.Clone(r)or{}
            local x,y=key:match('^(%d+),(%d+)$')
            record.x,record.y=tonumber(x),tonumber(y);record.state=state;record.workTicks=phase
            record.buildPhase=math.min(4,math.floor(phase/8))
            v.roads[key]=record
        end
    end
    for key in pairs(v.roads) do if not w.roads[key] then v.roads[key]=nil end end
    for key,f in pairs(w.fields) do
        local r=v.fields[key] or {};v.fields[key]=r
        r.x,r.y,r.kind,r.age,r.state=f.x,f.y,f.kind,f.age or 0,f.state
        r.harvestedAt,r.sownAt=f.harvestedAt,f.sownAt
        r.stage=r.age==0 and'bare'or r.age>=255 and'ripe'or'growing'
    end
    for key in pairs(v.fields) do if not w.fields[key] then v.fields[key]=nil end end
    for id,r in pairs(w.resources) do
        local p=v.resources[id] or {id=id,x=r.x,y=r.y,initialQuantity=r.initialQuantity or r.maxQuantity or r.quantity};v.resources[id]=p
        p.initialQuantity=r.initialQuantity or r.maxQuantity or p.initialQuantity
        p.kind=r.kind or r.type;p.age=r.age;p.state=r.state;p.quantity=r.quantity;p.removed=r.removed
        p.depleted=r.depleted;p.x=r.x;p.y=r.y;p.boundBuildingId=r.boundBuildingId
        p.depositGeometryVersion=(r.team or'player')=='player'and(r.depositGeometryVersion or w.depositGeometryVersion)or nil
    end
    for id in pairs(v.resources) do if not w.resources[id] then v.resources[id]=nil end end
end
local function building(s,b)
    local v=s.view;local id=b.id;local fresh=not v.buildings[id]
    local p=v.buildings[id]or{}
    local previousRecipe=p.recipeIndex
    local projected=p.nativeKeys
    if projected then for k in pairs(projected)do p[k]=nil end end
    local row=Flow.Building(s.authority,b,projected)
    local modelChanged=previousRecipe~=row.recipeIndex
    for k,value in pairs(row) do p[k]=value end
    p.nativeKeys=row
    v.buildings[id]=p
    if fresh or modelChanged then
        p.workflow3dProfile=W.PresentationProfile(p)
        local m=W.Definition(p)
        p.nativePlacement=Flow.Placement(s.authority,b,m,W.cell)
        local d=p.nativePlacement.door;local layout={cells={},door={x=d.x-b.x,y=d.y-b.y}}
        -- The original groundwork cursor visits the footprint from its last tile.
        for i=#p.nativePlacement.footprint,1,-1 do
            local at=p.nativePlacement.footprint[i];layout.cells[#layout.cells+1]={x=at.x-b.x,y=at.y-b.y}
        end
        layout.groundworkCells={}
        for i=#p.nativePlacement.groundwork,1,-1 do
            local at=p.nativePlacement.groundwork[i];layout.groundworkCells[#layout.groundworkCells+1]={x=at.x-b.x,y=at.y-b.y}
        end
        v.spatial.buildings[id]={id=id,x=b.x,y=b.y,layout=layout}
    end
    if (b.type=='htStables' or b.type=='htSwine') and b.state=='complete' and not p.beasts then
        -- Production.Finish lazily creates these five age-zero slots on its first feed.
        p.beasts={{age=0},{age=0},{age=0},{age=0},{age=0}}
    end
    local c=b.construction
    if c then
        p.required=Codec.Clone(c.required)
        local effort,reserve=c.progressEffort or 0,c.reserve
        if not c.version and c.activeWare then
            -- The source finishes the material already paid for in older saves.
            -- Its progress fraction includes partially completed legacy hammering.
            local unit=require('data.ConstructionRules').reservePerMaterial
            effort=(b.progress or 0)*((c.required.wtTimber or 0)+(c.required.wtStone or 0))*unit
            reserve=math.max(0,((c.consumed.wtTimber or 0)+(c.consumed.wtStone or 0))*unit-effort)
        end
        p.site={stage=c.phase=='prepare'and'prepare'or'build',cell=#p.nativePlacement.groundwork-(c.prepareIndex or #p.nativePlacement.groundwork)+1,
            ticks=c.prepareTicks or 0,effort=effort,reserve=reserve,spent=Codec.Clone(c.consumed),crew={}}
        if c.groundwork then
            p.site.preparedMap={};p.site.digMap={};local keys={}
            for i,cell in ipairs(v.spatial.buildings[id].layout.groundworkCells)do
                local key=(b.x+cell.x)..','..(b.y+cell.y)
                p.site.preparedMap[i]=c.groundwork.done[key]==true
                p.site.digMap[i]=(c.groundwork.ticks[key]or 0)/(require('data.ConstructionRules').prepareHitsPerTile*require('data.ConstructionRules').prepareHitTicks)
                keys[i]=p.site.preparedMap[i]and'D'or tostring(math.floor(p.site.digMap[i]*4))
            end
            p.site.preparationSignature=table.concat(keys,',')
        end
    else p.site=nil end
    if p.schoolJob then p.schoolJob.kind=p.schoolJob.unitType or p.schoolJob.kind end
    if b.type=='htSchool' then
        for index,ticket in ipairs(p.queue or{})do
            p.queue[index]={id=index,kind=type(ticket)=='table'and(ticket.unitType or ticket.kind)or ticket}
        end
    end
    p.workerId=b.workerId;p.presentationWorkerId=nil;p.sourceId=b.boundDepositId;p.workflowActor=nil;p.workflowInputsConsumed=false;p.nativeBench=false;p.shelfAway={};p.shelfAdded={};p.diningServed=nil;p.nativePicked=nil
    p.task=nil;p.phase=b.waitReason or phaseNames[b.production and b.production.stage or b.state]or'作业中'
    p.visualWorkTicks=b.production and b.production.totalTicks or p.visualWorkTicks or 0
    return p
end
local function sync(s,advance)
    local w,v=s.authority,s.view
    v.tick=w.tick;v.nextId=w.nextId;v.carriers={}
    syncMap(s)
    for id,b in pairs(w.buildings)do
        if b.state~='destroyed' and C.buildings[b.type] and visible(w,b)then building(s,b)
        else v.buildings[id]=nil;v.spatial.buildings[id]=nil end
    end
    for id in pairs(v.buildings) do if not w.buildings[id] then v.buildings[id]=nil;v.spatial.buildings[id]=nil end end
    if s.restoreSlots then Interior.RestoreRests(s)end
    for id,unit in pairs(w.units)do
        if visible(w,unit)then
            local u=Flow.Unit(w,unit,v.units[id]);v.units[id]=u
            if u.task and u.task.kind=='construction' and u.action=='build' and u.task.spot and (u.task.phase=='windup' or u.task.phase=='recover') then u.state='hammer' end
            local b=v.buildings[u.workplaceId or u.barracksId]
            if not u.workplaceId and u.barracksId then u.workplaceId=u.barracksId end
            if s.restoreSlots then Interior.RestoreSlots(s,unit)end
            if s.hydrate then Interior.Hydrate(s,unit,b)end
            -- Post-step routes and construction footwork consume one real game tick.
            -- Attach and commands only project the saved position into the scene.
            if advance then Interior.After(s,unit,b)end
            local a=s.actors[id];u.nativeActor=a
            if a and a.siteFoot then
                local foot=a.siteFoot;u.siteFeet={unit.x*W.cell+foot.dx*foot.offset,0,unit.y*W.cell+foot.dz*foot.offset}
                if u.task and u.task.phase=='face'then u.action='walk';u.direction=foot.direction end
            end
            if u.type=='utSerf' then v.carriers[#v.carriers+1]=id end
            if b then
                if b.workerId==id and not b.workflowActor or a and a.stationOwner then b.workflowActor=a;b.presentationWorkerId=id end
                if a and a.inputTask and unit.task and unit.task.id==a.inputTask and not unit.task.inputCommitted then
                    for ware,n in pairs(a.takenInputs or{}) do b.shelfAway[ware]=(b.shelfAway[ware]or 0)+n end
                end
                if a and a.materialPlaced and unit.task and a.inputTask==unit.task.id then b.nativeBench=true end
                if a and a.logPlaced and unit.task and a.logPlaced==unit.task.id then
                    b.shelfAdded.wtTrunk=(b.shelfAdded.wtTrunk or 0)+1
                end
                if a and a.outputTask and unit.task and unit.task.id==a.outputTask then
                    for ware,count in pairs(a.outputsPlaced or{})do b.shelfAdded[ware]=(b.shelfAdded[ware]or 0)+count end
                end
                b.sourceId=u.task and(u.task.mineResourceId or u.task.resourceId)or b.sourceId
                if u.task and u.task.stage=='processing'then b.workflowInputsConsumed=u.task.inputCommitted end
            end
            u.meal=nil
            if u.hungerTask then
                local t=u.hungerTask;local seated=t.phase=='eat' or t.phase=='select'and a and a.finished and a.key:match('^seat:')
                u.meal={innId=t.innId,phase=seated and'eat'or t.phase,seat=t.seat,foodWare=t.foodWare,
                    elapsedTicks=t.elapsed or 0,durationTicks=(t.elapsed or 0)+(t.remaining or 0)}
                if not seated and a and u.inBuildingId==a.house then u.meal.room=a.house;u.meal.position=a.point;u.action=a.mode end
                if t.phase=='eat' and t.seat then local inn=v.buildings[t.innId]
                    if inn then
                        inn.diningServed=inn.diningServed or{}
                        inn.diningServed[t.seat]={ware=t.foodWare,tick=w.tick-(t.elapsed or 0),unitId=id,
                            elapsedTicks=t.elapsed or 0,durationTicks=(t.elapsed or 0)+(t.remaining or 116)}
                    end
                end
            elseif u.delivery and unit.inBuildingId and a then
                u.scheme1DoorPose={buildingId=a.house,position=a.point,mode=a.mode,direction=a.direction,
                    timer=a.timer,transferSlot=a.transferSlot,nativeYaw=a.mode=='walk' and a.walkYaw or a.transferSlot and a.transferSlot.yawDeg}
            end
            if not unit.carry and (not u.delivery or u.delivery.handoverCommitted or u.delivery.phase=='exitDest')then s.cargo[id]=nil end
            if u.delivery then
                local order=u.delivery
                -- During the source handover wait the same carried unit is
                -- already resting on this board. Project it from the delivery
                -- until the ledger accepts it or that delivery is interrupted.
                local doorPose=u.scheme1DoorPose
                if doorPose and order.phase=='putdown' and a.key=='putdown:'..order.id..':' and
                    unit.carry and (not unit.carry.deliveryId or unit.carry.deliveryId==order.id) and unit.carry.ware==order.ware then
                    local live=w.deliveries[order.id]
                    local room=v.buildings[live.returning and live.sourceId or live.destId]
                    local goal=a.queue and a.queue[#a.queue]
                    local slot=a.transferSlot or goal and goal.data and goal.data.slot
                    if room and room.id==a.house and room.state=='complete' and slot and slot.ware==order.ware then
                      if a.mode=='put' and a.timer>=6 then
                        doorPose.cargoOnShelf=true
                        room.shelfAdded[order.ware]=(room.shelfAdded[order.ware]or 0)+1
                      elseif slot.serviceBay and slot.displayIndex<=(room.inventory[order.ware]or 0) then
                        -- Keep a receiving space in a full display. ServiceStock
                        -- counts the displaced stock in the back of this bay.
                        room.nativePicked=room.nativePicked or {}
                        room.nativePicked[order.ware]=slot.displayIndex
                      end
                    end
                end
                if a and a.transferSlot and a.transferSlot.serviceBay and a.mode=='take' and order.pickupCommitted and unit.inBuildingId==order.sourceId then
                    local src=v.buildings[order.sourceId]
                    if src then src.nativePicked=src.nativePicked or {};src.nativePicked[order.ware]=a.transferSlot.displayIndex end
                end
                local door=u.scheme1DoorPose or a and a.shelfAccess and{buildingId=a.house}
                if door then door.shelfAccess=a and a.shelfAccess end
                u.job={sourceId=u.delivery.sourceId,phase=u.delivery.phase,door=door,cargoVisual=s.cargo[id]}
                if a and a.admission then u.waitPosition=a.admission.at;u.waitDirection=a.admission.direction end
            end
            if u.task and u.task.kind=='construction' then
                local site=v.buildings[u.task.buildingId]
                if site and site.site then
                    local spot=u.task.spot;u.constructionId=site.id
                    if spot then site.site.crew[id]={spot=spot,phase=u.task.phase,working=not u.hungerTask and(u.task.phase=='windup'or u.task.phase=='recover'),ticks=(u.task.phase=='recover'and require('data.ConstructionRules').windupTicks or 0)+(u.task.phaseTicks or 0)}end
                end
            end
            if u.task and u.task.kind=='gather' and u.task.stage=='outside'then u.action='work' end
            u.squadId=unit.squadId
        else v.units[id]=nil end
    end
    for id in pairs(v.units) do if not w.units[id]then v.units[id]=nil;s.actors[id]=nil end end
    for i=s.cursor+1,#w.events do local e=w.events[i]
        if e.kind=='delivery'then v.metrics.delivered=v.metrics.delivered+1
        elseif e.kind=='foodConsumed' and not e.deliveryId then v.metrics.meals=v.metrics.meals+1 end
    end
    s.cursor=#w.events
end
function N.Attach(world, savedActors, savedCargo)
    Nav.SetMovementScale(world,1)
    Nav.SetTraffic(world,true)
    Roads.Normalize(world)
    require('sim.Upgrades').Normalize(world)
    require('scheme1.NativeGeometry').RepairLegacy(world)
    local relocated=require('scheme1.NativeGeometry').TakeRelocations(world)
    for id in pairs(relocated or{})do if savedActors then savedActors[id]=nil end end
    local s={authority=world,hydrate=savedActors==nil,restoreSlots=savedActors~=nil or savedCargo~=nil,actors=savedActors or{},cargo=savedCargo or{},cursor=0,view={nativeFlow=true,normalVersion='original-sim',
        width=world.width,height=world.height,seed=world.seed,mapStyle=world.mapStyle,bridges=Codec.Clone(world.bridges),terrain=Codec.Clone(world.terrain),buildings={},units={},
        roads={},resources={},fields={},metrics={meals=0,delivered=0},spatial={buildings={},roads={},resourceBlocks={}}}}
    sync(s);s.hydrate=nil;s.restoreSlots=nil
    Arrival.Bind(world,function(event,u,b,t)return Interior.Ready(s,event,u,b,t)end)
    return s
end
function N.New(seed)
 local options=type(seed)=='table'and seed or{seed=seed or 17}
 return N.Attach(Game.New(options))
end
function N.Step(s,profile)
    require('scheme1.NativeGeometry').Bind(s.authority)
    s.authority.paused=false
    if Game.Step(s.authority,profile)then sync(s,true);return true end
    return false
end
function N.Check(s)return Game.Check(s.authority)end
function N.Close(s)Arrival.Bind(s.authority,nil)end
local function home(w,kind)
    local found
    for id,b in pairs(w.buildings) do
        if friendly(b) and b.type==kind and b.state=='complete' and(not found or id<found)then found=id end
    end
    return found
end
local function command(w,kind,a)
    if kind=='build' then return {kind='planBuilding',houseType=a.buildingType,x=a.x,y=a.y}
    elseif kind=='road' then return {kind=a.erase and'demolishRoad'or'planRoad',roadType='stone',x=a.x,y=a.y}
    elseif kind=='field' then return {kind='planField',fieldKind=a.fieldKind,x=a.x,y=a.y}
    elseif kind=='recruit' or kind=='train' then
        local role=a.unitType or a.troopType;if not role or not C.definitions.units[role]then return nil end;local house=kind=='recruit'and'htSchool'or C.definitions.units[role].mercenaryCost and'htTownHall'or'htBarracks'
        return {kind='queueUnit',buildingId=a.buildingId or home(w,house),unitType=role}
    elseif kind=='moveTroops' or kind=='stopTroops' then
        return {kind=kind=='stopTroops' and 'stop' or 'moveTroops',unitIds=a.unitIds,x=a.x,y=a.y}
    elseif kind=='stockTarget' then
        local b=w.buildings[a.buildingId]
        if not require('scheme1.StockTargets').Accepts(b,a.ware)then return nil end
        return {kind='setStockTarget',buildingId=b.id,ware=a.ware,count=a.count,auto=a.auto}
    elseif kind=='cancelRecruit' then return {kind='cancelQueuedUnit',buildingId=a.buildingId or a.schoolId,index=a.index or a.ticketId}
    elseif kind=='toggleBuilding' then local b=w.buildings[a.buildingId];return {kind='setEnabled',buildingId=a.buildingId,enabled=b and b.enabled==false}
    elseif kind=='recipe' then
        local b=w.buildings[a.buildingId];local r=b and C.definitions.houses[b.type].recipes[a.recipeIndex]
        if r then local ware=C.Keys(r.outputs or{})[1];if ware then return {kind='setOrder',buildingId=b.id,ware=ware,count=(b.orders[ware]or 0)+1}end end
    elseif kind=='exchange' or kind=='buy' or kind=='sell' then
        return {kind=kind=='buy' and'buyResource'or'sellResource',buildingId=a.buildingId or home(w,'htMoneyHouse'),ware=a.ware or'wtGoldOre',count=a.count or 1}
    end
    return nil
end
-- The historical command tape can enter through this same boundary as the HUD.
function N.SourceCommand(s,c)
    if type(c)~='table' or c.houseType=='htMarket' then return false,'无法执行此命令'end
    local kind=c.kind or c.type
    if kind=='planBuilding' then
        local valid,why=Flow.CanPlanVisual(s.authority,c.houseType,c.x,c.y)
        if not valid then return false,why end
    end
    if kind=='planRoad' or kind=='planField'then
        local valid,why=Flow.CanPlanTileSpace(s.authority,kind,c.x,c.y)
        if not valid then return false,why end
    end
    local ok,result=Game.Command(s.authority,c)
    if ok then require('scheme1.NativeGeometry').Bind(s.authority);sync(s)end
    return ok,result
end
function N.Command(s,kind,args)
    if type(args)~='table'then return false,'无效命令参数'end
    if kind=='moveTroops' or kind=='stopTroops' then
        local army=require('scheme1.ArmyOrders')
        local okay,why=army.Selection(s.authority,args.unitIds)
        if not okay then return false,why end
        if kind=='moveTroops'then
            okay,why=army.Destination(s.authority,args.x,args.y)
            if not okay then return false,why end
        end
    end
    local c=command(s.authority,kind,args)
    if not c then return false,'无法执行此命令'end
    local ok,info=N.SourceCommand(s,c)
    if not ok then return false,info end
    return true,nil,kind=='build'and s.view.buildings[info]or info
end
function N.Preview(s,p,x,y)
    local w=s.authority
    if p.kind=='moveTroops'or p.kind=='armyPoint'then
        local ok,why=require('scheme1.ArmyOrders').Destination(w,x,y)
        return ok,why,{{x=0,y=0}}
    elseif p.kind=='build'then
        local ok,why=Flow.CanPlanVisual(s.authority,p.value,x,y)
        local cells=require('scheme1.NativeGeometry').Cells(w,{type=p.value,x=x,y=y,previewDeposit=true})
        local relative={};for _,at in ipairs(cells)do relative[#relative+1]={x=at.x-x,y=at.y-y}end
        return ok,why,relative
    end
    local kind=p.kind=='road'and'road'or'field'
    local c=command(w,kind,{x=x,y=y,fieldKind=p.value,erase=p.value=='erase'})
    local commands=require('sim.Commands')
    local valid=c.kind=='demolishRoad' and commands.CanRoadEdit or commands.CanPlanTile
    local ok,why=valid(require('sim.FactionWorld').Player(w),c)
    if ok and c.kind~='demolishRoad'then ok,why=Flow.CanPlanTileSpace(w,c.kind,x,y)end
    return ok,why,{{x=0,y=0}}
end
return N
