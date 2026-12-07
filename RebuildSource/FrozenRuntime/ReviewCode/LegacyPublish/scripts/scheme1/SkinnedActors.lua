-- The city simulator owns each actor, ware and tool. This module renders its current state.
local A=require('scheme1.Assets')
local Stations=require('scheme1.CastStations')
local OccupationActors=require('scheme1.OccupationActors')
local AnimalModels=require('scheme1.AnimalModels')
local MountMotion=require('scheme1.MountMotion')
local DiningRepairs=require('scheme1.DiningRepairs')
local ProductionMotion=require('scheme1.ProductionMotion')
local FishingLine=require('scheme1.FishingLine')
local M={}
local definitions
local motionRoot='tripo-cast-v1/body-motion/'
local motionWindows

local function motionSet(d)
    if not motionWindows then
        local stream=assert(cache:GetFile(motionRoot..'windows.json'))
        motionWindows=cjson.decode(stream:ReadString());stream:Close()
    end
    local id=d.role
    if d.sockets.SawSocket then id='sawmill' end
    return motionWindows[id],id
end
local playtestMotion
local function gripPose(id,name)
    if not playtestMotion then
        local stream=assert(cache:GetFile('tripo-cast-v1/playtest-motion/poses.json'))
        playtestMotion=cjson.decode(stream:ReadString());stream:Close()
    end
    return playtestMotion[id] and playtestMotion[id][name]
end
local headings={S=0,SE=45,E=90,NE=135,N=180,NW=225,W=270,SW=315}
local riders={utScout=true,utKnight=true,utVagabond=true}
local function catalog()
    if not definitions then
        local f=assert(cache:GetFile('tripo-cast-v1/actors.json'))
        definitions=cjson.decode(f:ReadString())
        f:Close()
    end
    return definitions
end
local woodActions
local authoredActions
local function authoredDefinition(d)
    if not d then return d end
    if not authoredActions then
        local path='tripo-cast-v1/playtest-blender-v2/actions.json'
        if not cache:Exists(path)then return d end
        local file=assert(cache:GetFile(path));authoredActions=cjson.decode(file:ReadString());file:Close()
    end
    local entry=authoredActions.roles[d.role]
    if entry and entry.model==d.model and not d.blenderActions then
        assert(entry.sourceSHA256==d.sourceSHA256,'authored motion source differs from '..d.role)
        d.blenderActions=entry.clips
        for name,motion in pairs(entry.clips)do
            local clip=d.clips[name]or{mode='transfer'}
            -- The new whole-body bake owns its stance, including foot support.
            clip.stanceAdjustmentLocalNative=nil
            for key,value in pairs(motion)do clip[key]=value end
            clip.blenderStairs=d.role=='utSerf'and motion.mode=='walk'and(name:sub(-3)=='_up'or name:sub(-5)=='_down')
            clip.fullBody=true;d.clips[name]=clip
        end
    end
    return require('scheme1.CarrierMotion').Definition(DiningRepairs.Definition(d))
end
local function installWoodActions(d)
    if woodActions then return end
    local f=assert(cache:GetFile('tripo-cast-v1/woodcutter-blender-v1/actions.json'))
    woodActions=cjson.decode(f:ReadString());f:Close()
    local chopFile=assert(cache:GetFile('tripo-cast-v1/woodcutter-chop-v3/actions.json'))
    local chopBank=cjson.decode(chopFile:ReadString());chopFile:Close()
    woodActions.fell_tree=assert(chopBank.fell_tree)
    d.clips.fell_tree.events.contact=woodActions.fell_tree.contact
    woodActions.carry_trunk=woodActions.carry_generic;woodActions.carry_generic=nil
    for name,entry in pairs(woodActions)do
        local clip=d.clips[name] or {mode='transfer'}
        clip.file=entry.file;clip.duration=entry.duration;clip.fullBody=true
        clip.contact=entry.contact or clip.contact
        if entry.supportHeight then clip.supportHeight=entry.supportHeight end
        d.clips[name]=clip
    end
end
local function woodRackAction(d,s)
    if d.role~='utWoodcutter' or (s.mode~='put' and s.mode~='take') then return end
    local slot=s.transferSlot
    if not slot or slot.group~='output' or (slot.sourceKind or s.buildingKind)~='htWoodcutters' then return end
    local index=tonumber(slot.index)
    if index and index>=1 and index<=6 then return index==6 and 'rack_put_6' or index>=4 and 'rack_put_4' or 'rack_put_1' end
end
function M.Definition(role,buildingKind)
    local data=catalog()
    if role=='utWoodcutter' then installWoodActions(data.roles.utWoodcutter) end
    if role=='utCarpenter' and buildingKind=='htSawmill' and data.sawmill then return ProductionMotion.Definition(data.sawmill,buildingKind)end
    return ProductionMotion.Definition(require('scheme1.WorkRepairs').Definition(authoredDefinition(OccupationActors.Definition(role,buildingKind)or data.roles[role])),buildingKind)
end
function M.InteractionDefinition(d,s)
    if (d.productionBase or d)~=catalog().sawmill then return d end
    if s.mode=='dine' or s.dineProgress~=nil or s.dineInterior or s.buildingKind=='htInn'then
        return authoredDefinition(catalog().roles.utCarpenter)
    end
    if s.transferSlot or s.carry or s.mode=='take' or s.mode=='put' or s.mode=='placeMaterial'then
        return ProductionMotion.Definition(authoredDefinition(catalog().roles.utCarpenter),s.buildingKind)
    end
    return d
end
function M.Mounted(d)
    return d and riders[d.role] and d.mount and d.mount.seatLocalNative and d.clips.ride_idle
        and ((Stations.Data().mobileRoles[d.role] or {}).mounted==true)
end
function M.Create(scene,role,buildingKind)
    local d=M.Definition(role,buildingKind)
    if not d then return nil end
    local root=scene:CreateChild(role,LOCAL)
    local rig=root
    local horse
    if M.Mounted(d) then
        local mount=AnimalModels.Mount(d)
        if mount then
            horse=MountMotion.Create(scene,root,mount)
        else
            local horseDef=require('data.Scheme1Characters').animals.horse
            local n=A.Prefab(scene,horseDef.prefab,root,'Horse')
            horse={node=n,legs={}}
            for _,part in ipairs({'LegFrontL','LegFrontR','LegHindL','LegHindR'})do
                horse.legs[#horse.legs+1]=assert(n:GetChild(part,true))
            end
        end
        rig=root:CreateChild('Rider',LOCAL)
        rig.position=A.V(d.mount.riderRootOffsetNative)
    end
    local model=rig:CreateComponent('AnimatedModel')
    model.model=assert(cache:GetResource('Model',d.model))
    for i,material in ipairs(d.materials)do
        assert(model:SetMaterial(i-1,assert(cache:GetResource('Material',material))))
    end
    model.castShadows=true;model.updateInvisible=false;model.animationLodBias=0
    return {skinned=true,role=role,scene=scene,node=root,model=model,definition=d,visualPath=d.model,
        sawmill=role=='utCarpenter' and buildingKind=='htSawmill',controller=rig:CreateComponent('AnimationController'),horse=horse,rig=rig,attachments={},proxies={},tools={},contactError=0}
end
local function clipFor(d,traits)
    for _,key in ipairs(traits)do
        local name=d.clipAliases[key] or key
        if d.clips[name] then return name end
    end
    return 'idle'
end
local function held(s)
    for _,v in pairs(s.toolsHeld or {})do if v then return true end end
    return s.nurseryCan==true
end
local function fieldAction(s)
    local action=s.fieldAction or (s.outdoorWork and s.outdoorPlan and s.outdoorPlan.action)
    if action=='sow' and s.buildingKind=='htVineyard' then return 'plantVine' end
    return action
end
local fieldClips={sow='scatter_seed',harvest='reap_wheat',pickGrapes='snip_grapes',plantVine='plant_vine',cultivate='loosen_soil'}
local carrierGrips
local function carrierLibrary(d)
    if d.role~='utSerf'or not(d.blenderActions and d.blenderActions.walk)then return end
    if not carrierGrips then
        local file=assert(cache:GetFile('tripo-cast-v1/playtest-blender-v2/carrier/grips.json'))
        carrierGrips=cjson.decode(file:ReadString());file:Close()
        for _,item in pairs(carrierGrips.carries)do
            item.socketSpec={prop=item.prop,scale=item.scale,grip={0,0,0},authored=true}
        end
    end
    return carrierGrips
end
local function carrierSelection(d,s)
    local bank=carrierLibrary(d)
    if not bank then return end
    local slot=(s.mode=='take'or s.mode=='put'or s.mode=='placeMaterial')and s.transferSlot or s.cargoVisual
    local transfer=slot and slot.clip
    if slot and not(transfer and d.clips[transfer])then
        local kind=slot.sourceKind or s.cargoSourceKind or s.buildingKind
        local recipe=slot.sourceRecipe or s.cargoSourceRecipe
        local house=kind and bank.slots[kind]
        local group=house and house[recipe]and house[recipe][slot.group]
        transfer=group and(group[tostring(slot.index)]or group[slot.index])
    end
    local spec=transfer and bank.transfers[transfer]
    local carry=slot and slot.carryClip or spec and spec.carry or bank.carryByWare[s.carry]
    return bank,transfer,carry
end
local function carrierClip(d,s)
    local bank,transfer,carry=carrierSelection(d,s)
    if not bank then return end
    local mode=s.mode
    if mode=='take'or mode=='put'or mode=='placeMaterial'then
        local name=transfer or(mode=='take'and'take_generic'or'put_generic')
        return d.clips[name]and name
    end
    if mode=='walk'then
        local name=s.carry and(carry or'carry_generic')or'walk'
        if s.stairDirection then name=s.carry and name..'_'..s.stairDirection or'stairs_'..s.stairDirection end
        return d.clips[name]and name
    end
    if s.carry and carry and d.clips[carry]then
        local idle=carry..'_idle'
        return d.clips[idle]and idle or carry
    end
end
function M.CargoSpec(d,s)
    local output=d and d.productionBank
    if d and d.role=='utFarmer' and output and output.rawCarryBinding and s.carry=='wtCorn' then
        local name=ProductionMotion.Choose(d,s)
        local clip=name and output.clips[name]
        if clip and clip.cargoSocketOrigin=='mesh' then
            return (name==output.rawCarryBinding.clip or name=='place_raw_field_sheaf')
                and output.rawCarrySocketSpec or output.finishedSackSocketSpec
        end
    end
    local bank,_,carry=carrierSelection(d,s)
    local spec=bank and bank.carries[carry]
    return spec and spec.socketSpec
end
local function diningBridge(d,s)
    if not d or not d.clips or not s.dineSwitch or s.dineProgress~=nil then return end
    local even=(s.dineSeat or 1)%2==0
    local name=even and'dine_course_even'or'dine_course_odd'
    local bridgeName=d.diningBridges and d.diningBridges[name]or name
    local bridge=d.clips[bridgeName]
    if not bridge or not bridge.courseBridge then return end
    local foodName=even and'dine'or'dine_left'
    local wineName=even and'dine_drink_left'or'dine_drink'
    local food=d.clips[d.diningLoops and d.diningLoops[foodName]or foodName]
    local wine=d.clips[d.diningLoops and d.diningLoops[wineName]or wineName]
    if food and wine and bridge.foodSHA256==food.animationSHA256 and bridge.wineSHA256==wine.animationSHA256 then
        return bridge,bridgeName
    end
end
M.DiningBridge=diningBridge
function M.WarmDiningBridge(d,seat,resources)
    if not d or not d.clips or not resources then return end
    local key=(seat or 1)%2==0 and'dine_course_even'or'dine_course_odd'
    local clip=d.clips[d.diningBridges and d.diningBridges[key]or key]
    if not clip or not clip.frames then return end
    local loader=require('scheme1.ViewResources')
    loader.Request(resources,'Animation',clip.file,1)
    loader.Request(resources,'Model',clip.frames[1].model,1)
    loader.Request(resources,'Model',clip.frames[#clip.frames].model,1)
end
local function choose(a,s)
    local mode=s.mode
    local d=a.definition
    local production=ProductionMotion.Choose(d,s)
    if production then return production end
    local carrier=carrierClip(d,s)
    if carrier then return carrier end
    local recipe=s.stationProfile or {}
    local rack=woodRackAction(d,s)
    if rack then return rack end
    if d.role=='utWoodcutter' and s.carry=='wtTrunk' and (mode=='walk' or mode=='idle') then return 'carry_trunk' end
    local tool=recipe.tools and recipe.tools[s.activeTool or 1] or {}
    if mode=='dine' or s.dineProgress~=nil then
        local bridge,key=diningBridge(d,s)
        if bridge and (s.dineClockAge or s.dineAge or 0)<bridge.duration then return key end
        local wine=s.dineWare=='wtWine' or not s.dineWare and s.dineEntryWine
        local even=(s.dineSeat or 1)%2==0
        local left=wine and even or not wine and not even
        local name=(wine and'dine_drink'or'dine')..(left and'_left'or'')
        if s.dineProgress~=nil and d.diningTransitions and d.diningTransitions[name]then return d.diningTransitions[name]end
        if s.dineProgress==nil and d.diningLoops and d.diningLoops[name]then return d.diningLoops[name]end
        return clipFor(d,{name,'dine','rest_sit','rest'})
    end
    if s.military then
        if a.horse then
            return clipFor(d,{'ride_'..mode,mode=='walk' and 'ride_patrol' or 'ride_idle',mode})
        end
        if mode=='walk' then return clipFor(d,{'patrol','walk'}) end
        return clipFor(d,{mode,'idle'})
    end
    if(mode=='walk'or mode=='idle')and s.nurseryCan then return clipFor(d,{'carry_wateringCan','carry_tool','idle'})end
    if(mode=='walk'or mode=='idle')and s.nurseryCarry then return clipFor(d,{held(s)and'carry_sapling'or'carry_seedling_both','carry_generic','idle'})end
    if mode=='walk' then
        if a.role=='utBuilder' and held(s) then return clipFor(d,{'carry_tool','walk'}) end
        if s.carry or s.nurseryCarry then return clipFor(d,{'carry_generic','walk'}) end
        if held(s) then return clipFor(d,{recipe.carryClip or '', 'carry_tool','walk'}) end
        return clipFor(d,{'walk'})
    end
    if mode=='work' or mode=='nurseryCare' then
        local action=mode=='work' and fieldAction(s)
        local field=fieldClips[action]
        if field then
            if action=='cultivate' and a.role=='utBuilder' then field='dig_foundation' end
            if d.productionBank then field=d.clipAliases[field]or field end
            assert(d.clips[field],a.role..' lacks field motion '..field)
            return field
        end
        local job=mode=='nurseryCare' and recipe.nursery or s.outdoorWork and recipe.field or recipe
        local phases=type(job)=='table'and job.phaseClips
        return clipFor(d,{phases and s.kamWork and phases[s.kamWork.action]or'',type(job)=='table' and job.clip or '',recipe.clip or '', 'work_'..(s.work or ''),'work'})
    end
    if mode=='nurseryTake' or mode=='nurseryReturn' then
        local nursery=recipe.nursery or {}
        tool=(nursery.tools or {})[1] or {}
    end
    if mode=='takeTool' or mode=='nurseryTake' then return clipFor(d,{tool.takeClip or '', 'take_tool','take_generic'}) end
    if mode=='returnTool' or mode=='nurseryReturn' then return clipFor(d,{tool.returnClip or '', 'return_tool','put_generic'}) end
    if mode=='nurseryPick'then return clipFor(d,{s.nurseryPickupSide and'take_seedling_side'or s.nurseryPickupLow and'take_seedling_low'or'take_seedling','take_generic','idle'})end
    if mode=='take'then return clipFor(d,{'take_generic','idle'})end
    if mode=='put' or mode=='placeMaterial' then return clipFor(d,{'put_generic','idle'}) end
    if mode=='machineOn' or mode=='machineOff' then
        local key=mode=='machineOn' and 'machine_on' or 'machine_off'
        return clipFor(d,{key..'@'..(s.buildingKind or ''),key, 'work'})
    end
    if mode=='rest' or mode=='restStart' or mode=='rise' then
        local rest=recipe.rest or {}
        if rest.clip=='rest_cot_doze' and mode~='rest' then
            local transfer=mode=='restStart' and 'rest_cot_enter' or 'rest_cot_exit'
            assert(d.clips[transfer],a.role..' lacks bed transfer '..transfer)
            return transfer
        end
        return clipFor(d,{rest.clip or '', 'rest_'..(s.rest or 'idle'),'rest'})
    end
    if s.carry then return clipFor(d,{'carry_generic','idle'}) end
    if held(s) then
        local carry=recipe.carryClip or d.clipAliases and d.clipAliases.carry_tool or 'carry_tool'
        return clipFor(d,{carry..'_idle',carry,'carry_tool','idle'})
    end
    return 'idle'
end
function M.WalkStride(d,s)
    d=M.InteractionDefinition(d,s)
    if not d then return .94 end
    local actor={definition=d,role=d.simulationRole or d.role,horse=M.Mounted(d)}
    local clip=d.clips[choose(actor,s)]
    if clip and clip.blenderStairs and clip.strideM then return clip.strideM end
    local stairs=s.stairDirection and d.clips['stairs_'..s.stairDirection]
    if stairs and stairs.strideM then return stairs.strideM end
    local set=motionSet(d)
    return clip and clip.strideM or set and set.stride or .94
end
local function rackLibrary(a)
    if a.rackLibrary==nil then
        local d=a.definition
        local dir=d.assetRoot or d.model:match('^(.*/)')
        local bank=d.rackBank
        local resource=bank and bank.manifest or dir..'rack-transfer.json'
        if d.sockets.CargoSocket and cache:Exists(resource) then
            local f=assert(cache:GetFile(resource));local lib=cjson.decode(f:ReadString());f:Close()
            assert((lib.baseSHA256 or lib.sourceSHA256)==d.sourceSHA256,'rack pose source differs from active actor')
            a.rackLibrary=lib;a.rackFile=bank and bank.animation or dir..'rack_transfer.ani'
            a.rackCarryFile=bank and bank.carryAnimation
            a.rackCarryDuration=0
            for _,recipes in pairs(lib.slots or {})do for _,groups in pairs(recipes)do for _,slots in pairs(groups)do for _,row in pairs(slots)do
                a.rackCarryDuration=math.max(a.rackCarryDuration,row.carryEnd or 0)
            end end end end
        else a.rackLibrary=false end
    end
    return a.rackLibrary
end
local function shelfPose(a,s,carrying)
    if ProductionMotion.SlotClip(a.definition,s)then return end
    if carrying and ProductionMotion.CarryClip(a.definition,s)then return end
    if carrierClip(a.definition,s)then return end
    if woodRackAction(a.definition,s) then return end
    if carrying and s.carry=='wtTrunk' then return end
    local slot=carrying and s.cargoVisual or s.transferSlot
    if not slot or (not carrying and s.mode~='take' and s.mode~='put') then return nil end
    rackLibrary(a)
    if not a.rackLibrary then return nil end
    local kind=slot.sourceKind or (carrying and s.cargoSourceKind or s.buildingKind)
    local recipe=slot.sourceRecipe or (carrying and s.cargoSourceRecipe or Stations.Key(kind,s.stationProfile))
    local slots=a.rackLibrary.slots[kind]
    local group=slots and slots[recipe] and slots[recipe][slot.group]
    local row=group and (group[tostring(slot.index)] or group[slot.index])
    if carrying and (not a.rackCarryFile or not row or not row.carryEnd)then return nil end
    return row
end
local function groomWindow(a,s)
    if ProductionMotion.GroomClip(a.definition,s)then return end
    if not s.groomSlot or s.mode~='work' then return nil end
    local bank=AnimalModels.Grooming(a.definition)
    if not bank then return nil end
    if not a.groomLibrary then
        local stream=assert(cache:GetFile(bank.manifest))
        a.groomLibrary=cjson.decode(stream:ReadString());stream:Close()
        assert(a.groomLibrary.baseSHA256==a.definition.sourceSHA256,'grooming bank differs from active actor')
        assert(a.groomLibrary.animationSHA256==(bank.animationSHA256 or bank.sha256),'grooming animation differs from bank')
        if bank.surfaceSHA256 then assert(a.groomLibrary.surfaceInputSHA256==bank.surfaceSHA256,'grooming surface differs from selected horse') end
        a.groomFile=bank.animation
    end
    local slots=assert(a.groomLibrary.slots[tostring(s.groomSlot)])
    return assert(slots[tostring(s.groomAge)])
end
-- Request the exact rig, animation layers and held props before selecting a
-- detailed person. A new work/carry state can keep its complete instanced pose
-- while these downloads finish; AnimationController never triggers a load rush.
local readyPerformers=setmetatable({}, {__mode='k'})
function M.ReadyPose(d,s,resources)
    if not d then return true end
    local inn=s.mode=='dine' or s.dineProgress~=nil or s.dineInterior or s.buildingKind=='htInn'
    d=M.InteractionDefinition(d,s)
    local performer=readyPerformers[d]
    if not performer then performer={definition=d,role=d.simulationRole or d.role,horse=M.Mounted(d)};readyPerformers[d]=performer end
    local loader=require('scheme1.ViewResources');local ready=true;local refs={}
    local function request(kind,path)
        if path then local r=loader.Request(resources,kind,path,-1);if r then refs[#refs+1]=r else ready=false end end
    end
    request('Model',inn and d.seatedModel and d.seatedModel.model or d.model)
    for _,path in ipairs(d.materials or{})do request('Material',path)end
    local segment=shelfPose(performer,s)
    local carrying=s.carry and(s.mode=='walk' or s.mode=='idle' or s.benchTransfer or s.unprofiledPut)and shelfPose(performer,s,true)
    local groom=groomWindow(performer,s)
    local name=segment and'rack_transfer'or carrying and'rack_carry'or groom and'groom_horse_bank'or choose(performer,s)
    local workName=name;local boundary=ProductionMotion.WorkBoundary(d,s,name)
    name=ProductionMotion.FieldPlayback(d,s)or ProductionMotion.WorkPlayback(d,s,name)or name
    local clip=d.clips[name]
    request('Animation',segment and performer.rackFile or carrying and performer.rackCarryFile or groom and performer.groomFile
        or clip and(clip.file or(d.animationRoot or d.model:match('^(.*/)'))..name..'.ani'))
    -- Warm only the few states that can follow this actual job. Optional
    -- downloads never block its current complete pose or preload the city bank.
    local function warm(kind,path)
        if path then local r=loader.Request(resources,kind,path,1);if r then refs[#refs+1]=r end end
    end
    local function warmProp(propName)
        local item=propName and A.PropDefinition(propName)
        if not item then return end
        warm('Model',item.model)
        for _,path in ipairs(item.materials or{item.material})do warm('Material',path)end
    end
    local function warmClip(key)
        local nextClip=d.blenderActions and d.blenderActions[key]
        if not nextClip then return end
        warm('Animation',nextClip.file)
        warm('Model',nextClip.frames and nextClip.frames[1]and nextClip.frames[1].model)
        warmProp(nextClip.prop)
    end
    if boundary then
        warmClip(workName)
        warmClip(boundary.enter or boundary.enterClip)
        warmClip(boundary.exit or boundary.leaveClip)
    end
    local fieldStages=d.productionBank and d.productionBank.fieldStageBindings
    for _,row in pairs(fieldStages and fieldStages[s.fieldScript]or{})do warmClip(row.clip)end
    local toolMotion=d.productionBank and d.productionBank.toolModelMotion
    if toolMotion and s.mode=='work'and (name==toolMotion.clip or toolMotion.boundaryClips and toolMotion.boundaryClips[name]) then
        local seen={}
        for _,key in ipairs(toolMotion.keys)do if not seen[key.model]then
            request('Model',key.model);seen[key.model]=true
        end end
    end
    local bank,_,carry=carrierSelection(d,s)
    if bank then
        local nextCarry=carry or(s.carry and'carry_generic'or'walk')
        warmClip(nextCarry);warmClip(nextCarry..'_idle')
        warmClip((s.carry or carry)and nextCarry..'_up'or'stairs_up')
        warmClip((s.carry or carry)and nextCarry..'_down'or'stairs_down')
        warmClip('walk')
        warmProp(bank.carries[nextCarry]and bank.carries[nextCarry].socketSpec.prop)
    elseif d.role=='utBuilder'then
        for _,key in ipairs({'carry_tool_mobile_construction','carry_tool_mobile_construction_idle','dig_foundation','house_hammer'})do warmClip(key)end
    end
    if s.mode=='dine'then
        for _,key in ipairs({'dine','dine_left','dine_drink','dine_drink_left'})do
            warmClip(d.diningLoops and d.diningLoops[key]or key)
            if d.diningTransitions and d.diningTransitions[key]then warmClip(d.diningTransitions[key])end
        end
        local course=(s.dineSeat or 1)%2==0 and'dine_course_even'or'dine_course_odd'
        warmClip(d.diningBridges and d.diningBridges[course]or course)
    end
    local set,id=motionSet(d)
    if set and not (clip and clip.fullBody) then
        local grip=gripPose(id,name)
        if grip then request('Animation',grip.file)
        elseif set.arms[name] then request('Animation',motionRoot..id..'-arms.ani') end
        if s.mode=='walk'and not performer.horse and not s.stairDirection then request('Animation',motionRoot..id..'-gait.ani')end
    end
    local stairs=not(clip and clip.blenderStairs)and s.mode=='walk'and s.stairDirection and d.clips['stairs_'..s.stairDirection]
    if stairs then request('Animation',stairs.file)end
    local function prop(propName)
        local item=propName and A.PropDefinition(propName)
        if not item then return end
        request('Model',item.model)
        for _,path in ipairs(item.materials or{item.material})do request('Material',path)end
    end
    if s.farmParkedSheaf then prop('grainSheaf') end
    if s.carry or s.nurseryCarry then
        local slot=s.mode=='put'and s.transferSlot or s.cargoVisual
        local visual=(Stations.Data().cargoVisuals or{})[s.carry]
        prop(slot and slot.prop or visual and visual.prop or s.nurseryCarry and'rootedSapling'or A.WareName(s.carry))
    end
    for i,tool in ipairs(s.tools or{})do
        if s.toolsHeld and s.toolsHeld[i] or s.mode=='takeTool'and i==s.activeTool then prop(tool.nativeProp or tool.prop)end
    end
    if s.mode=='dine'then prop(clip and clip.prop or'tableSpoon')end
    for _,equipment in ipairs(d.equipment or{})do prop(equipment.prop)end
    local rest=s.stationProfile and s.stationProfile.rest
    if rest and(s.mode=='rest'or s.mode=='restStart')then prop(rest.prop)end
    performer.warm=refs
    return ready
end
function M.ClearReadiness()readyPerformers=setmetatable({}, {__mode='k'})end

local function phaseTime(a,s,clip)
    local length=clip.duration
    local productionTime=ProductionMotion.StageTime(clip,s)
    if productionTime then return productionTime end
    if s.dineProgress~=nil then
        local u=math.max(0,math.min(1,s.dineProgress))
        if clip.seatTransition then return length*(s.dineRising and 1-u or u)end
        return length*((s.dineRising and .82 or 0)+.18*u)
    end
    if s.mode=='dine' then
        local age=s.dineClockAge or s.dineAge or math.max(0,s.time-(a.started or s.time))
        -- Already-seated Blender loops contain their full meal cycle.
        if clip.seatedLoop then
            if s.dineAwaiting then return 0 end
            local bridge=diningBridge(a.definition,s)
            local start=bridge and bridge.duration or 0
            if s.dineDuration and s.dineDuration>start then
                local duration=s.dineDuration-start
                local cycles=math.max(1,math.floor(duration/length+.5))
                local progress=math.max(0,math.min(1,(age-start)/duration))
                -- Finish at the low, seated pose before standing up.
                return (progress*cycles*length)%length
            end
            return math.max(0,age-start)%length
        end
        if clip.courseBridge then
            local elapsed=math.max(0,math.min(length,age))
            return s.dineWare=='wtWine' and elapsed or length-elapsed
        end
        if clip.fullBody and s.dineDuration and s.dineDuration>0 then
            local cycles=math.max(1,math.floor(s.dineDuration/length+.5))
            local bridge=diningBridge(a.definition,s)
            local start=bridge and bridge.duration or 0
            age=math.max(0,math.min(age,s.dineDuration)-start)/math.max(.001,s.dineDuration-start)*cycles*length
        end
        return length*(.5-.32*math.cos(2*math.pi*age/length))
    end
    if a.clip=='plant_sapling'and s.plantProgress then return math.max(0,math.min(1,s.plantProgress))*length end
    if s.workClock then
        local clock=s.workClock;local elapsed=clock.elapsed%clock.duration
        local contact=clip.contact or (clip.events or {}).contact or length*.5
        if elapsed<=clock.contact then return elapsed/clock.contact*contact end
        return contact+(elapsed-clock.contact)/(clock.duration-clock.contact)*(length-contact)
    end
    if s.mode=='takeTool' or s.mode=='returnTool' or s.mode=='nurseryTake' or s.mode=='nurseryReturn' then
        local fraction=math.min(1,(s.timer or 0)/12)
        local event=s.mode=='takeTool' or s.mode=='nurseryTake'
        local contact=(clip.events or {})[event and 'attach' or 'detach'] or
            (a.role=='utCarpenter' and (event and 1.04 or .96)) or length*.5
        return fraction<.5 and contact*(fraction*2) or contact+(length-contact)*(fraction*2-1)
    end
    if a.clip and a.clip:match('^rack_put_') then
        local t=math.min(1,math.max(0,(s.timer or 0)/12))
        return (s.mode=='take' and 1-t or t)*length
    end
    if s.mode=='take'or s.mode=='nurseryPick'or s.mode=='put'or s.mode=='placeMaterial'then
        if clip.transferTicks then
            local fraction=math.max(0,math.min(1,(s.timer or 0)/clip.transferTicks))
            if s.mode~='take'and s.mode~='nurseryPick'then fraction=1-fraction end
            return fraction*length
        end
        return math.min(length, (s.timer or 0)*length/6)
    end
    if a.clip=='rest_cot_enter' or a.clip=='rest_cot_exit' then
        return math.max(0,math.min(1,s.restProgress or (s.timer or 0)/8))*length
    end
    if a.clip=='rest_cot_doze' then return ((s.timer or 0)*.1)%length end
    local seated=s.stationProfile and s.stationProfile.rest and s.stationProfile.rest.seatTopY
    if seated and (s.mode=='rest' or s.mode=='restStart' or s.mode=='rise') then
        if s.mode=='rise' then return length*(.82+.18*math.min(1,s.restProgress or (s.timer or 0)/6)) end
        if s.mode=='restStart' then return length*.18*math.min(1,s.restProgress or (s.timer or 0)/6) end
        local age=(s.timer or 0)*.1
        local enter=length*.185
        if age<enter and not s.restProgress then return age end
        -- The ends of the authored clip contain the sit-down and stand-up.
        -- During a held seat, ease through its seated interval in both directions.
        return length*(.5-.315*math.cos(2*math.pi*(age-enter)/length))
    end
    if (s.mode=='rest' or s.mode=='nurseryCare' or s.mode=='machineOn' or s.mode=='machineOff') and s.timer then
        return (s.timer*.1)%length
    end
    if s.mode=='walk' and s.distance then
        local set=motionSet(a.definition)
        return (s.walkPhase or ((s.distance/(set and set.stride or .94))%1))*length
    end
    if a.clip=='fell_tree' and s.mode=='work' then
        return (s.workElapsed or s.motionElapsed or s.time)%length
    end
    if s.motionElapsed then return s.motionElapsed%length end
    if s.mode=='work' and s.workElapsed then return s.workElapsed%length end
    if s.mode=='idle'and(held(s)or s.carry or s.nurseryCarry)then return clip.idleTime or 0 end
    return math.max(0,s.time-(a.started or s.time))%length
end
-- A cold distant mesh owns the utensils at its displayed phase, rather than
-- borrowing the sockets of a different or not-yet-loaded pose.
function M.DiningUtensil(d,s,displayedFrame,clipTime)
    if s.mode~='dine' then return end
    d=M.InteractionDefinition(d,s)
    local a={definition=d,role=d.simulationRole or d.role,horse=M.Mounted(d),started=s.time}
    local name=choose(a,s);local clip=d.clips[name]
    if not clip or clip.courseBridge and not clip.bridgeUtensils then return end
    if s.dineAwaiting and not clip.seatTransition then return end
    a.clip=name
    local phase=(clipTime or phaseTime(a,s,clip))/clip.duration
    local entry=d.blenderActions and d.blenderActions[name]
    if displayedFrame and entry then
        for i,frame in ipairs(entry.frames)do
            if frame==displayedFrame or frame.model==displayedFrame.model then phase=entry.phases[i];break end
        end
    end
    if phase<(clip.attachPhase or 0)-1e-7 or phase>(clip.detachPhase or 1)+1e-7 then return end
    if clip.bridgeUtensils then
        for _,segment in ipairs(clip.bridgeUtensils)do
            if phase>=(segment.from or 0)-1e-7 and phase<=(segment.to or 1)+1e-7 then
                if not segment.diningUtensil then
                    local prop=assert(segment.prop)
                    segment.diningUtensil={seatKey=prop=='wineCup'and'cup'or'spoon',prop=prop,bone=assert(segment.socket),
                        grip=assert(segment.propGrip),scale=segment.propScale or{1,1,1}}
                end
                return segment.diningUtensil
            end
        end
        return
    end
    if not clip.diningUtensil then
        local prop=clip.prop or'tableSpoon';local config=Stations.Prop(prop)or{}
        clip.diningUtensil={seatKey=prop=='wineCup'and'cup'or'spoon',prop=prop,bone=clip.socket or'ToolSocketR',
            grip=clip.propGrip or config.grip or{0,0,0},scale=clip.propScale or{1,1,1}}
    end
    return clip.diningUtensil
end
-- Layers contain body joints only. The original clip owns digit shapes, tool
-- events and shelf contact times. A stair clip has priority over the flat gait.
local function limitBodyTracks(a,file,layer)
    local state=assert(a.model:GetAnimationState(file))
    local skeleton=a.model.skeleton
    for i=0,skeleton.numBones-1 do
        local bone=skeleton:GetBone(i)
        local name=bone.name
        local arm=name:match('Spine2$') or name:match('Head$') or name:match('Arm$') or name:match('Hand$') or name=='ToolSocketL' or name=='ToolSocketR' or name=='SawSocket'
        local leg=name:match('Leg$') or name:match('Foot$') or layer==2 and name:match('Hips$')
        if not (layer==3 and arm or layer<=2 and leg) then state:SetBoneWeight(name,0,false) end
    end
end
local overviewMotion
function M.LodPose(d,s,distance,readyGroups)
    local set,id=motionSet(d)
    if not set then return end
    if not overviewMotion then
        local stream=assert(cache:GetFile(motionRoot..'overview.json'))
        overviewMotion=cjson.decode(stream:ReadString());stream:Close()
    end
    local bank=overviewMotion[id]
    if not bank then return end
    local performer={definition=d,role=d.simulationRole or d.role,horse=M.Mounted(d)}
    local name=choose(performer,s)
    local workName,workTime=ProductionMotion.FieldPlayback(d,s)
    if not workName then workName,workTime=ProductionMotion.WorkPlayback(d,s,name)end
    name=workName or name
    local entry=(d.blenderActions and d.blenderActions[name])or(d.role=='utWoodcutter' and woodActions and woodActions[name]) or gripPose(id,name) or bank[name]
    if not entry then return end
    performer.clip=name
    local clip=d.clips[name]
    local phase
    if workTime~=nil then phase=workTime/clip.duration
    elseif s.mode=='walk' then phase=s.walkPhase or ((distance or s.distance or 0)/set.stride)%1
    elseif s.mode=='idle'then phase=(clip.idleTime or 0)/clip.duration
    else phase=phaseTime(performer,s,clip)/clip.duration end
    local closest,error=nil,math.huge
    for i,at in ipairs(entry.phases)do
        if not readyGroups or readyGroups[entry.frames[i].model]then
            local gap=math.abs(at-phase)
            if not clip.oneShot and not clip.courseBridge and not clip.seatTransition and s.mode~='restStart'and s.mode~='rise'and s.mode~='put'and s.mode~='take'and s.mode~='nurseryPick'then gap=math.min(gap,1-gap) end
            if gap<error then closest,error=i,gap end
        end
    end
    return closest and entry.frames[closest]or nil,entry.frames
end

local function stairPose(a,s)
    local base=a.definition.clips[a.clip]
    local direction=not(base and base.blenderStairs)and s.mode=='walk' and s.stairDirection
    local clip=direction and a.definition.clips['stairs_'..direction]
    local file=clip and clip.file or nil
    if file~=a.stairFile then
        if a.stairFile then a.controller:Stop(a.stairFile,base and base.fullBody and not file and 0 or .07) end
        a.stairFile=file
        if file then
            -- Only the six thigh, shin and foot tracks override layer zero.
            -- Cargo, tools and their hand sockets keep the underlying carry pose.
            assert(a.controller:PlayExclusive(file,1,true,.07))
            a.controller:SetSpeed(file,0);limitBodyTracks(a,file,1)
        end
    end
    if file then
        local cycle=s.walkPhase or (s.distance or s.time)/clip.strideM
        a.controller:SetTime(file,(cycle%1)*clip.duration)
    end
end
local function bodyPose(a,s)
    local set,id=motionSet(a.definition)
    if not set then return end
    local clip=a.definition.clips[a.clip]
    local baked=clip and clip.fullBody
    local grip=not baked and gripPose(id,a.clip)
    local offset=not baked and (grip and 0 or set.arms[a.clip])
    local arms=grip and grip.file or offset and motionRoot..id..'-arms.ani'
    if arms~=a.bodyArms then
        if a.bodyArms then a.controller:Stop(a.bodyArms,0) end
        a.bodyArms=arms
        if arms then
            assert(a.controller:PlayExclusive(arms,3,false,0))
            a.controller:SetSpeed(arms,0)
            if not grip then limitBodyTracks(a,arms,3) end
        end
    end
    if arms then a.controller:SetTime(arms,offset+a.clipTime) end
    local moving=not baked and s.mode=='walk' and not a.horse and not s.stairDirection
    local gait=moving and motionRoot..id..'-gait.ani' or nil
    if gait~=a.bodyGait then
        if a.bodyGait then a.controller:Stop(a.bodyGait,0) end
        a.bodyGait=gait
        if gait then
            assert(a.controller:PlayExclusive(gait,2,true,0))
            a.controller:SetSpeed(gait,0);limitBodyTracks(a,gait,2)
        end
    end
    if gait then a.controller:SetTime(gait,s.walkPhase or ((s.distance or 0)/set.stride)%1) end
end

local function quaternion(v)return Quaternion(v[4],v[1],v[2],v[3]) end
-- The exported log runs along local X. Preserve a rack's orientation up to
-- hand contact, then turn the log across the walker's chest during withdrawal.
local function carriedFraction(state)
    local progress=1
    if state.mode=='take' or state.mode=='put' then
        local t=math.max(0,math.min(1,(state.timer or 0)/12))
        if state.mode=='put' then t=1-t end
        progress=math.max(0,2*t-1)
        progress=progress*progress*(3-2*progress)
    end
    return progress
end
function M.CargoGrip(role,state,slotGrip,visual)
    if role~='utWoodcutter' or state.carry~='wtTrunk' or not slotGrip or not (visual and visual.grip) then return slotGrip end
    local t=carriedFraction(state)
    if t==1 then return visual.grip end
    local grip={}
    for i=1,3 do grip[i]=slotGrip[i]+t*(visual.grip[i]-slotGrip[i]) end
    return grip
end
function M.CargoRotation(state,rootRotation,socketRotation,rackCorrection,authored)
    if authored then return socketRotation end
    local rack=rackCorrection and socketRotation*rackCorrection or socketRotation
    if state.carry~='wtTrunk' then return rack end
    local progress=carriedFraction(state)
    if progress==1 then return rootRotation end
    return rack:Slerp(rootRotation,progress)
end
local function prop(a,key,name)
    if a.proxies[key] and a.proxies[key].name~=name then
        a.proxies[key].node:Remove();a.proxies[key]=nil
    end
    if not a.proxies[key] then
        local n=A.Prop(a.scene,name,a.node)
        if not n then return nil end
        a.proxies[key]={node=n,name=name}
    end
    return a.proxies[key].node
end
local function add(a,key,name,bone,grip,scale,item,localRotation,authored)
    if not name or not bone then return end
    local n=item and item.tool or prop(a,key,name)
    if not n then return end
    local socket=assert(a.model.skeleton:GetBone(bone),'missing '..bone..' on '..a.role)
    local config=a.definition.sockets[bone] or {}
    local raw=config.nativeCorrectionXYZW or {0,0,0,1}
    if type(scale)~='table' then scale={scale or 1,scale or 1,scale or 1} end
    a.attachments[#a.attachments+1]={prop=name,key=key,node=n,bone=socket,socket=bone,correction=quaternion(raw),grip=A.V(grip or {0,0,0}),
        scale=A.V(scale),item=item,localRotation=localRotation,authoredCargo=authored}
    A.SetCompositeEnabled(n,true)
end
function M.ReleaseDining(a)
    local setting=a.diningSetting
    local key=a.diningHeldKey or'spoon'
    if setting and setting[key..'User']==a then
        local node=a.diningHeldNode or setting[key];local park=setting[key..'Park']
        if node and node.parent and park then
            local revised=key=='spoon'and setting.setting and DiningRepairs.SpoonPosition(setting.setting)
            node.position=revised and A.V(revised)or setting.setting and setting.setting[key]and A.V(setting.setting[key])or park.position
            node.rotation=park.rotation;node.scale=park.scale
            local owner=setting[key=='cup'and'distantCupOwner'or'distantSpoonOwner']
            local visible=(key=='cup'and setting.detailVisible~=false)or(key=='spoon'and setting.occupied)
            A.SetCompositeEnabled(node,visible and not owner or false)
        end
        setting[key..'User']=nil
    end
    a.diningSetting=nil;a.diningHeldKey=nil;a.diningHeldNode=nil
end
function M.Release(a)
    ProductionMotion.ResetWorkpiece(a)
    ProductionMotion.ResetTools(a)
    require('scheme1.ProductionObjectMotion').Restore(a)
    FishingLine.Hide(a)
    M.ReleaseDining(a)
end
function M.Update(a,s)
    a.pose=s
    local visible=s.visible~=false
    if a.visible~=visible then A.SetCompositeEnabled(a.node,visible) end
    if not visible then
        FishingLine.Hide(a)
        if a.visible then
            for _,item in ipairs(a.attachments)do A.SetCompositeEnabled(item.node,false) end
            a.attachments={}
        end
        M.ReleaseDining(a);a.visible=false;return
    end
    if a.diningSetting and (s.mode~='dine' or s.diningItem~=a.diningSetting) then M.ReleaseDining(a) end
    a.visible=true
    a.node.position=A.V(s.position)
    a.node.rotation=Quaternion(s.nativeYaw or headings[s.direction] or 0,Vector3.UP)
    local inn=s.mode=='dine' or s.dineProgress~=nil or s.dineInterior or s.buildingKind=='htInn'
    if a.sawmill then
        -- The two exports use the same approved skin. SawSocket serves the original
        -- two-handed saw, while the extended rig provides palms and CargoSocket.
        local d=M.InteractionDefinition(M.Definition(a.role,'htSawmill'),s)
        if d and d~=a.definition then
            a.controller:StopAll(0);a.bodyGait=nil;a.bodyArms=nil;a.stairFile=nil;a.attachments={};a.clip=nil;a.file=nil;a.rackLibrary=nil
            a.model.model=assert(cache:GetResource('Model',d.model))
            for i,mat in ipairs(d.materials)do assert(a.model:SetMaterial(i-1,cache:GetResource('Material',mat)))end
            a.definition=d;a.visualPath=d.model
        end
    end
    if a.definition.seatedModel then
        -- Keep the fitted forester cloak throughout the inn visit, including
        -- the aisle walks on both sides of the dining animation.
        local visual=inn and a.definition.seatedModel.model or a.definition.model
        if a.visualPath~=visual then
            local resource=assert(cache:GetResource('Model',visual))
            if a.model.model~=resource and a.model.model.name~=resource.name then
                a.controller:StopAll(0);a.bodyGait=nil;a.bodyArms=nil;a.stairFile=nil;a.attachments={};a.clip=nil;a.file=nil
                a.model.model=resource
                for i,mat in ipairs(a.definition.materials)do assert(a.model:SetMaterial(i-1,cache:GetResource('Material',mat)))end
            end
            a.visualPath=visual
        end
    end
    local segment=shelfPose(a,s)
    local carrySegment=s.carry and(s.mode=='walk' or s.mode=='idle' or s.benchTransfer or s.unprofiledPut)and shelfPose(a,s,true)
    local groom=groomWindow(a,s)
    local name=segment and 'rack_transfer' or carrySegment and'rack_carry'or groom and 'groom_horse_bank' or choose(a,s);local d=a.definition
    local workName,workTime=ProductionMotion.FieldPlayback(d,s)
    a.workCompletedLoops=nil;a.workTotalLoops=nil
    if not workName then workName,workTime,a.workCompletedLoops,a.workTotalLoops=ProductionMotion.WorkPlayback(d,s,name) end
    name=workName or name
    local clip=segment and {duration=a.rackLibrary.duration} or carrySegment and{duration=a.rackCarryDuration}or groom and {duration=a.groomLibrary.duration} or d.clips[name]
    if name~=a.clip or s.mode~=a.mode then
        a.started=s.time;a.mode=s.mode
        if name~=a.clip then
            local file=segment and a.rackFile or carrySegment and a.rackCarryFile or groom and a.groomFile or clip.file or (d.animationRoot or d.model:match('^(.*/)'))..name..'.ani'
            local previous=a.clip and d.clips[a.clip]
            local diningChange=previous and(previous.seatTransition or clip.seatTransition or a.clip:match('^dine')and name:match('^dine'))
            local fade=previous and not previous.courseBridge and not clip.courseBridge and not diningBridge(d,s)
                and diningChange and .12 or 0
            assert(a.controller:PlayExclusive(file,0,true,fade),'failed to play '..file)
            a.controller:SetSpeed(file,0);a.file=file;a.clip=name
        end
    end
    local adjustment=clip.stanceAdjustmentLocalNative
    if adjustment and s.mode~='walk' then a.node.position=a.node.position+a.node.rotation*A.V(adjustment) end
    if segment then
        local u=math.min(1,(s.timer or 0)/12)
        if s.mode=='put' then u=1-u end
        local start,contact,finish=segment.start,segment.contact,segment['end']
        a.clipTime=u<.5 and start+(contact-start)*2*u or contact+(finish-contact)*(2*u-1)
    elseif carrySegment then
        local interval=carrySegment.carryEnd-carrySegment.carryStart
        local set=motionSet(d)
        local phase=s.mode=='walk' and(s.walkPhase or ((s.distance or 0)/(set and set.stride or .94))%1)or 0
        a.clipTime=carrySegment.carryStart+phase*interval
    elseif groom then
        local interval=groom['end']-groom.start
        a.clipTime=groom.start+(s.workElapsed or s.time)%interval
    else a.clipTime=workTime or phaseTime(a,s,clip) end
    a.controller:SetTime(a.file,math.min(a.clipTime,clip.duration-.00001))
    stairPose(a,s)
    bodyPose(a,s)
    local rest=(s.stationProfile or {}).rest
    if clip.supportHeight and rest and rest.seatHeightAboveFloor then
        local supported=1
        if name=='rest_cot_enter' then supported=a.clipTime/clip.duration
        elseif name=='rest_cot_exit' then supported=1-a.clipTime/clip.duration
        elseif name=='rest_bench' and s.mode~='rest' then
            supported=math.min(1,a.clipTime/(clip.duration*.18),(clip.duration-a.clipTime)/(clip.duration*.18))
        end
        a.node.position=a.node.position+Vector3(0,(rest.seatHeightAboveFloor-clip.supportHeight)*supported,0)
    end
    for _,p in pairs(a.proxies)do A.SetCompositeEnabled(p.node,false) end
    a.attachments={}
    local sockets=d.sockets
    if (s.mode=='rest' or s.mode=='restStart') and not held(s) then
        local restConfig=(s.stationProfile or {}).rest or {}
        local restProp=restConfig.prop
        if restProp and sockets.ToolSocketR then
            local spec=Stations.Prop(restProp) or {}
            add(a,'rest',restProp,'ToolSocketR',spec.grip,1)
        end
    end
    local utensil=M.DiningUtensil(d,s,nil,a.clipTime)
    if a.diningSetting and(not utensil or not s.diningItem or a.diningHeldKey~=utensil.seatKey or a.diningHeldNode~=s.diningItem[utensil.seatKey])then M.ReleaseDining(a)end
    if utensil and s.diningItem and sockets[utensil.bone]then
        local setting=s.diningItem
        local key=utensil.seatKey;local node=setting[key]
        if node then
            local park=key..'Park'
            if not setting[park]or setting[park].node~=node then
                setting[park]={node=node,position=node.position,rotation=node.rotation,scale=node.scale}
            end
            a.diningSetting=setting;a.diningHeldKey=key;a.diningHeldNode=node;setting[key..'User']=a
            add(a,'dining',utensil.prop,utensil.bone,utensil.grip,utensil.scale,{tool=node})
        end
    end
    if a.horse and a.horse.controller then MountMotion.Update(a.horse,s)
    elseif a.horse then
        local stride=s.mode=='walk' and math.sin((s.distance or s.time)*6.5)*23 or 0
        for i,leg in ipairs(a.horse.legs) do leg.rotation=Quaternion(((i==1 or i==4) and 1 or -1)*stride,Vector3.RIGHT) end
    end
    if s.military then
        for index,weapon in ipairs(d.equipment or {}) do
            local bone='ToolSocket'..(weapon.side=='L' and 'L' or 'R')
            if sockets[bone] and A.PropDefinition(weapon.prop) then
                add(a,'weapon'..index,weapon.prop,bone,weapon.grip,weapon.scale)
                if weapon.prop=='bow' and not a.bowString then
                    local n=a.proxies['weapon'..index].node
                    local mesh=assert(n:GetComponent('StaticModel',true))
                    local spec=A.PropDefinition('bow').equipmentBody
                    mesh.model=assert(cache:GetResource('Model',spec and spec.model or 'tripo-cast-v1/equipment/bow-body.mdl'))
                    for j,mat in ipairs(spec and spec.materials or Stations.Prop('bow').materials)do mesh:SetMaterial(j-1,assert(cache:GetResource('Material',mat)))end
                    local material=A.Material({.34,.27,.17,1})
                    a.bowString={anchor=a.model.skeleton:GetBone('ToolSocketR'),ends=spec and spec.stringEnds or {{-.576,.011,0},{.576,.011,0}}}
                    for j=1,2 do a.bowString[j]=A.Box(a.node,'BowString'..j,{0,0,0},{.005,.005,1},material,false) end
                end
            end
        end
    end
    local field=s.mode=='work' and fieldAction(s)
    local bareHands=field=='sow' or field=='plantVine' or (field=='cultivate' and a.role~='utBuilder')
    for i,station in ipairs(s.tools or {})do
        local item=s.buildingView and s.buildingView.tools and s.buildingView.tools[i]
        local propName=station.nativeProp or station.prop
        local parked,controlled
        if s.mode=='work' and d.productionBank then
            parked,controlled=require('scheme1.ProductionObjectMotion').Parked(d.productionBank,a.clip,a.clipTime/clip.duration,propName)
        end
        if not parked and not controlled then parked=s.mode=='work'and clip.parkTools and clip.parkTools[propName]end
        if parked and item then
            item.tool.position=A.V(parked.origin)
            item.tool.rotation=Quaternion(table.unpack(parked.rotation or{0,0,0}))
            A.SetCompositeEnabled(item.tool,true)
        end
        if s.toolsHeld and s.toolsHeld[i] and bareHands and item then A.SetCompositeEnabled(item.tool,false) end
        if s.toolsHeld and s.toolsHeld[i] and not bareHands and not parked then
            local kind=station.nativeProp or station.prop
            local def=A.PropDefinition(kind) or {}
            local side=station.hand or station.side or 'R'
            local bone=sockets.SawSocket and kind=='tripoSaw' and 'SawSocket' or ('ToolSocket'..(side=='L' and 'L' or 'R'))
            local slung=a.role=='utWoodcutter' and s.carry=='wtTrunk' and kind=='axe'
            if sockets[bone] and (not s.carry or slung) then
                add(a,'tool'..i,kind,bone,bone=='SawSocket' and {0,0,0} or station.primaryGrip or def.grip,station.nativeScale or station.scale,
                    item)
            end
        end
    end
    if s.nurseryCan and sockets.ToolSocketR then
        local nursery=s.stationProfile and s.stationProfile.nursery
        local can=nursery and nursery.tools and nursery.tools[1] or {}
        local original=s.buildingView and s.buildingView.nursery and s.buildingView.nursery.wateringCan
        add(a,'can',can.prop or 'wateringCan','ToolSocketR',can.primaryGrip,can.scale,original and {tool=original})
    end
    if s.farmParkedSheaf then
        local sheaf=prop(a,'cargo','grainSheaf')
        A.SetCompositeEnabled(sheaf,true)
        sheaf.worldPosition=A.V(s.farmParkedSheaf);sheaf.worldRotation=Quaternion();sheaf.worldScale=Vector3(1,1,1)
    end
    if (sockets.CargoSocket or sockets.SawSocket) and (s.carry or s.nurseryCarry) then
        local cargoName=s.nurseryCarry and 'rootedSapling' or A.WareName(s.carry)
        local visual=(Stations.Data().cargoVisuals or {})[s.carry]
        local source=(s.mode=='put'or s.mode=='placeMaterial')and s.transferSlot or s.cargoVisual
        if source and source.prop then cargoName=source.prop elseif visual then cargoName=visual.prop end
        local def=A.PropDefinition(cargoName) or {}
        local grip=visual and visual.grip
        if not grip and visual and visual.palmsInScaledMesh then
            local palms=visual.palmsInScaledMesh;grip={}
            for i=1,3 do grip[i]=(palms.L[i]+palms.R[i])*.5/visual.scale[i] end
        end
        local scale=source and source.scale or visual and visual.scale or def.stockScale or 1
        local orientation
        if source and source.handL and source.handR and source.origin then
            local q=Quaternion(table.unpack(source.rotation or {0,0,0}))
            local delta=q:Inverse()*((A.V(source.handL)+A.V(source.handR))*.5-A.V(source.origin))
            local size=type(scale)=='table' and scale or {scale,scale,scale}
            grip={delta.x/size[1],delta.y/size[2],delta.z/size[3]}
            orientation=Quaternion(source.yawDeg or 0,Vector3.UP):Inverse()*q
        end
        grip=M.CargoGrip(a.role,s,grip,visual)
        local authored=M.CargoSpec(d,s)
        if authored then cargoName,grip,scale,orientation=authored.prop,authored.grip,authored.scale,nil end
        if clip.cargoSocketOrigin=='mesh' and d.productionBank and d.productionBank.clips[a.clip]then
            grip={0,0,0};orientation=nil;authored={authored=true}
        end
        add(a,'cargo',cargoName,sockets.CargoSocket and 'CargoSocket' or 'SawSocket',grip,scale,nil,orientation,authored and authored.authored)
    end
end
function M.Attach(a,waterY)
    if not a.visible then FishingLine.Hide(a);return end
    for _,item in ipairs(a.attachments) do
        -- Room updates follow current simulation ownership. A retained pose
        -- can still own an earlier tool while the next clip is loading.
        if item.key:match('^tool%d+$')then A.SetCompositeEnabled(item.node,true)end
        local frame=item.bone:GetFinalWorldTransform()
        local rotation=frame:Rotation()*item.correction
        if item.key=='cargo' then
            rotation=M.CargoRotation(a.pose,a.node.worldRotation,rotation,item.localRotation,item.authoredCargo)
        elseif item.localRotation then rotation=rotation*item.localRotation end
        item.node.worldRotation=rotation
        item.node.worldPosition=frame:Translation()-rotation*(Vector3(item.grip.x*item.scale.x,item.grip.y*item.scale.y,item.grip.z*item.scale.z))
        item.node.worldScale=item.scale
        if item.prop=='bow' and a.bowString then
            local points={item.node:LocalToWorld(A.V(a.bowString.ends[1])),item.node:LocalToWorld(A.V(a.bowString.ends[2]))}
            local drawn=a.mode=='train' or a.mode=='attack'
            local knot=drawn and a.bowString.anchor:GetFinalWorldTransform():Translation() or (points[1]+points[2])*.5
            for j,tip in ipairs(points)do
                local cord=a.bowString[j];local direction=tip-knot
                cord.worldPosition=(tip+knot)*.5
                if direction.length>.0001 then cord.worldRotation=Quaternion(Vector3.FORWARD,direction.normalized) end
                cord.worldScale=Vector3(.005,.005,direction.length)
            end
        end
    end
    FishingLine.Update(a,waterY)
end
return M
