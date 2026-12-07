-- Four registered front-facing poses. Root translation belongs to the caller.
local W = {frameSeconds=.125, width=64, height=64, anchorX=32, anchorY=56, speed=16}
W.roster = require('art.FrontWalkV4Roster')
W.labels = {'左脚抬起','双脚落地','右脚抬起','双脚落地'}
function W.FrameForTime(time)
    return math.floor(math.max(0,time)/W.frameSeconds+1e-7)%4
end
function W.New()
    return {time=0,paused=false,walking=true,secondary=true,translation=false,rate=1,selected=1}
end
function W.Tick(state,dt)
    if state.paused or not state.walking then return end
    state.time=state.time+math.max(0,dt)*state.rate
end
function W.Action(state,action)
    if action=='pause' then state.paused=not state.paused
    elseif action=='step' then
        state.paused=true;state.walking=true
        state.time=(math.floor(state.time/W.frameSeconds+1e-7)+1)*W.frameSeconds
    elseif action=='walk' then state.walking=not state.walking;state.time=0
    elseif action=='secondary' then state.secondary=not state.secondary
    elseif action=='translation' then state.translation=not state.translation
    elseif action=='speed' then state.rate=state.rate==1 and .5 or 1
    elseif action=='next' then state.selected=state.selected%#W.roster+1
    elseif action=='previous' then state.selected=(state.selected-2)%#W.roster+1
    elseif action=='reset' then
        local selected=state.selected;for k,v in pairs(W.New())do state[k]=v end;state.selected=selected
    end
end
function W.Load(vg)
    local images={}
    for _,role in ipairs(W.roster)do
        local entry={}
        entry.full=nvgCreateImage(vg,role.atlas,32)
        entry.plain=nvgCreateImage(vg,role.plainAtlas,32)
        entry.idle=nvgCreateImage(vg,role.idle,32)
        assert(entry.full>0 and entry.plain>0 and entry.idle>0,'missing front walk assets: '..role.unitId)
        images[role.unitId]=entry
    end
    return images
end
-- phase -1 is the original standing mother image; never freeze an airborne foot.
function W.Draw(vg,entry,phase,secondary,x,groundY,scale)
    local left=math.floor(x)-W.anchorX*scale
    local top=math.floor(groundY)-W.anchorY*scale
    local image=phase<0 and entry.idle or secondary and entry.full or entry.plain
    local columns=phase<0 and 1 or 4
    local frame=math.max(0,phase)
    nvgBeginPath(vg);nvgRect(vg,left,top,W.width*scale,W.height*scale)
    nvgFillPaint(vg,nvgImagePattern(vg,left-frame*W.width*scale,top,columns*W.width*scale,W.height*scale,0,image,1))
    nvgFill(vg)
end
return W
