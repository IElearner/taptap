-- Drive builder poses from the site's work clock. Vineyard timber appears
-- after the construction simulation has consumed the delivered material.
local Rules=require('data.ConstructionRules')
local Skinned=require('scheme1.SkinnedActors')
local M={}
local yaw={N=180,NE=135,E=90,SE=45,S=0,SW=-45,W=-90,NW=-135}
local hammer={prop='hammer',side='R',primaryGrip={0,0,0},scale=1}
local timber={prop='tripoPlank',side='L',primaryGrip={0,-.0225,0},scale={.48,2.88,1.48}}
local lay={file='tripo-cast-v1/service/construction/road_lay.ani',mode='work',duration=3.3,contact=2.2}
local shovel={prop='shovel',side='R',primaryGrip={0,0,0},scale={1,1,1.04565}}
local function floor(w,t)
    if t.kind~='road' then return 0 end
    local r=w.roads[t.key]
    if not r or r.state=='complete' then return nil end
    -- In the original road view the surveyed site is meadow, then the
    -- excavated bed is .009 m above origin with .016 m total thickness.
    local phase=r.buildPhase or 0
    if phase>=2 then return .017 end
    return 0
end
function M.Apply(p,u,w,alpha)
    alpha=math.max(0,math.min(1,alpha or 0))
    -- Fixed primary grip and cross-section. The original .706 m grip-to-blade
    -- distance targeted soil 3 cm above level; the surveyed road starts at the ground.
    if p.tools and p.tools[1] and p.tools[1].prop=='shovel' then p.tools={shovel}end
    local v,t=u.visualAnimation,u.task
    if not v or v.owner~='construction' or not t or u.hungerTask or not p.visible then return end
    local phase=v.phase
    if phase~='prepareDig' and phase~='fieldDig' and phase~='fieldLay' and phase~='fieldSupplyWait' then return end
    local height=floor(w,t)
    if height then p.position[2]=height end
    p.nativeYaw=yaw[v.direction or u.direction]
    if phase=='fieldSupplyWait' then return end
    if t.kind=='road' and (phase=='fieldDig' or phase=='fieldLay') then
        local site=w.roads[t.key]
        if not site or site.state=='complete' then return end
        local ticks=t.work or site.workTicks or 0
        if phase=='fieldLay' and ticks<Rules.roadDigTicks then return end
        -- Digging and paving use the same shovel. Keep its cycle on the one
        -- real work counter through the native sprite action change at tick 33.
        p.stationProfile={clip='dig_foundation'}
        p.tools={shovel};p.toolsHeld={true}
        p.workClock={elapsed=(ticks+alpha)*.1,duration=1.1,contact=.6}
    elseif phase=='fieldLay' then
        local site=w.fields[t.key]
        if not site or not t.materialConsumed then return end
        local progress=math.max(0,(t.work or site.workTicks or Rules.wineDigTicks)-Rules.wineDigTicks)+alpha
        local clips=Skinned.Definition('utBuilder').clips
        if not clips.road_lay then clips.road_lay=lay end
        p.stationProfile={clip='road_lay'}
        p.tools={hammer,timber};p.toolsHeld={true,true}
        p.workClock={elapsed=progress*.1,duration=Rules.wineLayTicks*.1,contact=Rules.wineLayTicks*.1*lay.contact/lay.duration}
    else
        local ticks=v.durationTicks
        if not ticks or ticks<2 then return end
        p.workClock={elapsed=((v.elapsedTicks or 0)+alpha)*.1,contact=math.floor(ticks*.5)*.1,duration=ticks*.1}
    end
    p.mode='work';p.buildingView=nil;p.activeTool=1
end
return M
