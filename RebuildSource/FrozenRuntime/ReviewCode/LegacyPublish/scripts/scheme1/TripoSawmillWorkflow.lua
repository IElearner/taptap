-- The review ledger and the profession use the same recipe and stock operations.
local Assets = require('scheme1.Assets')
local Library = require('scheme1.Library')
local Navigation = require('scheme1.Navigation')
local Catalog = require('reborn.Catalog')
local Book = require('reborn.StockBook')
local F = {}
local root = 'tripo-sawmill-v1/'
local definition = Library.buildings.htSawmill
local anchors = definition.anchors
local recipe = assert(Catalog.Recipe({type='htSawmill'}))
local clipSeconds = {idle=2, walk=1, take=2, carry=1, work=1, ['return']=2, rest=3}

local function visual(parent, kind, animated)
    local node = parent:CreateChild(kind, LOCAL)
    local component = node:CreateComponent(animated and 'AnimatedModel' or 'StaticModel')
    component.model = assert(cache:GetResource('Model', root..kind..'/'..kind..'.mdl'))
    component.material = assert(cache:GetResource('Material', root..kind..'/material.xml'))
    if F.debugMaterial then
        local m=Material:new()
        m:SetTechnique(0,assert(cache:GetResource('Technique','Techniques/Diff.xml')))
        m:SetTexture(TU_DIFFUSE,assert(cache:GetResource('Texture2D',root..kind..'/0-diffuse.jpg')))
        m:SetShaderParameter('MatDiffColor',Variant(Color(1,1,1,1)))
        component.material=m
    end
    component.castShadows = true
    return node, component
end

local function travel(source, target, clip)
    local points = assert(Navigation.Route(Library.navigation.htSawmill, source, target))
    local segments, distance = {}, 0
    for i=2,#points do
        local a,b = Assets.V(points[i-1]), Assets.V(points[i])
        local length = (b-a).length
        if length > .001 then
            segments[#segments+1] = {a=a, b=b, start=distance, length=length}
            distance = distance+length
        end
    end
    return {clip=clip, duration=distance/.86, route=segments, length=distance}
end

local function standing(clip, point, yaw, duration)
    return {clip=clip, point=Assets.V(point), yaw=yaw, duration=duration}
end

local function showStock(f)
    for i,n in ipairs(f.logs) do n:SetEnabled(i<=Book.Available(f.book,'mill','wtTrunk')) end
    for i,n in ipairs(f.planks) do n:SetEnabled(i<=Book.Available(f.book,'mill','wtTimber')) end
    assert(Book.Check(f.book))
end

function F.Create(scene)
    local f={scene=scene, step=0, logs={}, planks={}, book=Book.New(), cycles=0}
    assert(Book.Open(f.book,'mill','building'))
    assert(Book.Introduce(f.book,'mill','wtTrunk',3,'review opening stock'))
    f.mill=Assets.Building(scene,definition,scene)
    local tool=Library.equipment.tools.saw
    local fixture=Library.equipment.fixtures[tool.rack]
    f.rack=Assets.Prefab(scene,fixture.prefab,scene,'Saw rack')
    f.rack.position=Assets.V(anchors.toolGrip)
    f.actor,f.model=visual(scene,'utCarpenter',true)
    f.controller=f.actor:CreateComponent('AnimationController')
    f.saw=visual(scene,'saw')
    f.saw.position=Assets.V(anchors.toolGrip)
    f.saw.rotation=Quaternion(180,Vector3.UP)
    f.workpiece=visual(scene,'log')
    -- The blade travels left/right along X. The log runs across that line.
    f.workpiece.position=Vector3(anchors.work[1],definition.workpiece.position[2],anchors.work[3]+.38)
    f.workpiece.rotation=Quaternion(90,Vector3.UP)
    f.workpiece:SetEnabled(false)
    for i=1,3 do
        local n=visual(scene,'log')
        n.position=Assets.V(definition.slots.input[i])
        n.rotation=Quaternion(90,Vector3.UP)
        f.logs[i]=n
    end
    for i=1,3*recipe.outputs.wtTimber do
        local n=visual(scene,'plank')
        n.position=Assets.V(definition.slots.output[i])
        n.rotation=Quaternion(90,Vector3.UP)
        f.planks[i]=n
    end
    showStock(f)
    f.stages={
        standing('idle',anchors.toolFeet,180,.75),
        standing('take',anchors.toolFeet,180,2),
        travel(anchors.toolFeet,anchors.work,'carry'),
        standing('work',anchors.work,0,4),
        travel(anchors.work,anchors.toolFeet,'carry'),
        standing('return',anchors.toolFeet,180,2),
        travel(anchors.toolFeet,anchors.rest,'walk'),
        standing('rest',anchors.rest,0,3),
        travel(anchors.rest,anchors.toolFeet,'walk'),
    }
    return f
end

function F.Cutaway(f,enabled)
    for _,name in ipairs(definition.roofNodes) do
        Assets.SetCompositeEnabled(f.mill:GetChild(name,true),not enabled)
    end
    for _,name in ipairs({'Door','DoorRight'}) do
        local node=f.mill:GetChild(name,true)
        if node then node.rotation=Quaternion(enabled and (name=='Door' and -86 or 86) or 0,Vector3.UP) end
    end
end

local function sample(f)
    local stage=f.stages[f.step]
    local clip=stage.clip
    if stage.route then
        local distance=stage.length*math.min(1,f.elapsed/stage.duration)
        for i,seg in ipairs(stage.route) do
            if distance<seg.start+seg.length or i==#stage.route then
                local dir=seg.b-seg.a
                f.actor.position=seg.a+dir*math.min(1,(distance-seg.start)/seg.length)
                f.actor.rotation=Quaternion(math.deg(math.atan(dir.x,dir.z)),Vector3.UP)
                break
            end
        end
    else
        f.actor.position=stage.point
        f.actor.rotation=Quaternion(stage.yaw,Vector3.UP)
    end
    local time=clip=='take' or clip=='return'
    time=time and math.min(f.elapsed,clipSeconds[clip]) or f.elapsed%clipSeconds[clip]
    if not F.debugBind then f.controller:SetTime(f.animation,time) end
    f.held=clip=='carry' or clip=='work' or (clip=='take' and f.elapsed>=1.04)
        or (clip=='return' and f.elapsed<.96)
end

local function enter(f,step)
    f.step,f.elapsed=step,0
    local stage=f.stages[step]
    f.animation=root..'utCarpenter/'..stage.clip..'.ani'
    if not F.debugBind then
        assert(f.controller:PlayExclusive(f.animation,0,true,0),'animation '..f.animation)
        f.controller:SetSpeed(f.animation,0)
    end
    if step==4 then
        assert(Book.Consume(f.book,'mill','wtTrunk',recipe.inputs.wtTrunk,'sawing'))
        f.workpiece:SetEnabled(true)
        showStock(f)
    elseif step==5 then
        assert(Book.Introduce(f.book,'mill','wtTimber',recipe.outputs.wtTimber,'sawmill recipe'))
        f.workpiece:SetEnabled(false)
        f.cycles=f.cycles+1
        showStock(f)
    end
    print('TRIPO_PHASE',step,stage.clip,Book.Available(f.book,'mill','wtTrunk'),Book.Available(f.book,'mill','wtTimber'))
    sample(f)
end

function F.Update(f,dt)
    if f.step==0 then enter(f,1) end
    while dt>0 do
        local left=f.stages[f.step].duration-f.elapsed
        if dt<left then f.elapsed=f.elapsed+dt;break end
        dt=dt-left
        if f.step==8 and Book.Available(f.book,'mill','wtTrunk')==0 then
            f.elapsed=(f.elapsed+dt)%clipSeconds.rest
            break
        end
        enter(f,f.step%#f.stages+1)
    end
    sample(f)
end

function F.Attach(f)
    if f.held then
        local socket=assert(f.model.skeleton:GetBone('SawSocket'),'missing saw socket')
        local frame=socket:GetFinalWorldTransform()
        -- The exported glTF joint has a measured -90 degree X basis.
        f.saw:SetWorldTransform(frame:Translation(),frame:Rotation()*Quaternion(90,Vector3.RIGHT))
    else
        f.saw.position=Assets.V(anchors.toolGrip)
        f.saw.rotation=Quaternion(180,Vector3.UP)
    end
end

function F.Stock(f)
    return Book.Available(f.book,'mill','wtTrunk'),Book.Available(f.book,'mill','wtTimber')
end

return F
