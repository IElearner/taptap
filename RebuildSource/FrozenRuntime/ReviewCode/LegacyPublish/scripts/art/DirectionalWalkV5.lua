-- Anatomy-based phase stays unchanged when heading changes.
local Core=require('art.FrontWalkV4')
local W={width=64,height=64,anchorX=32,anchorY=56,speed=16,frameSeconds=.125}
W.roster=require('art.DirectionalWalkV5Roster')
W.labels={'人物左脚抬起','双脚落地','人物右脚抬起','双脚落地'}
W.FrameForTime=Core.FrameForTime
W.Tick=Core.Tick
function W.New()
    local s=Core.New();s.direction='left';return s
end
function W.Action(state,action)
    if action=='direction' then
        local nextDirection={left='right',right='front',front='left'}
        state.direction=nextDirection[state.direction]
    elseif action=='left'or action=='right'or action=='front'then state.direction=action
    else Core.Action(state,action)end
end
function W.DirectionRow(direction)return direction=='right'and 1 or 0 end
function W.Load(vg)
    local images={}
    for _,r in ipairs(W.roster)do
        local entry={full=nvgCreateImage(vg,r.atlas,32),plain=nvgCreateImage(vg,r.plainAtlas,32),idle=nvgCreateImage(vg,r.idle,32),
            frontFull=nvgCreateImage(vg,'art/walk-front-v4/'..r.unitId..'.png',32),
            frontPlain=nvgCreateImage(vg,'art/walk-front-v4/'..r.unitId..'-plain.png',32),
            frontIdle=nvgCreateImage(vg,'art/characters-front-v3/'..r.unitId..'.png',32)}
        for _,image in pairs(entry)do assert(image>0,'missing directional walk resource '..r.unitId)end
        images[r.unitId]=entry
    end
    return images
end
-- Independent generated left/right rows; no mirror or negative scale.
function W.Draw(vg,entry,phase,secondary,x,groundY,scale,direction)
    direction=direction or'left'
    local left=math.floor(x)-32*scale;local top=math.floor(groundY)-56*scale
    local image,columns,rows,column,row
    if direction=='front'then
        image=phase<0 and entry.frontIdle or secondary and entry.frontFull or entry.frontPlain
        columns=phase<0 and 1 or 4;rows=1;row=0
        local map={2,1,0,3};column=phase<0 and 0 or map[phase+1]
    elseif phase<0 then
        image=entry.idle;columns=2;rows=1;column=W.DirectionRow(direction);row=0
    else
        image=secondary and entry.full or entry.plain;columns=4;rows=2;column=phase;row=W.DirectionRow(direction)
    end
    nvgBeginPath(vg);nvgRect(vg,left,top,64*scale,64*scale)
    nvgFillPaint(vg,nvgImagePattern(vg,left-column*64*scale,top-row*64*scale,columns*64*scale,rows*64*scale,0,image,1))
    nvgFill(vg)
end
return W
