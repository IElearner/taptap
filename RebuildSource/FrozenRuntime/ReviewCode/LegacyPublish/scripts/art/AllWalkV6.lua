-- All four rows share anatomical phase. Heading never resets the clock.
local W={width=64,height=64,anchorX=32,anchorY=56,frameSeconds=.125,speed=require('reborn.Movement').PixelsPerSecond()}
W.roster=require('art.AllWalkV6Roster')
local Clarity=require('art.PeopleClarity')
W.rows={left=0,right=1,down=2,up=3}
W.labels={'左脚抬起','双脚落地','右脚抬起','双脚落地'}
function W.FrameForTime(time)return math.floor(math.max(0,time)/W.frameSeconds+1e-7)%4 end
function W.Load(vg,refined)
    local images={}
    for _,r in ipairs(W.roster)do
        local full,plain,idle=Clarity.Paths(r,refined)
        local e={full=nvgCreateImage(vg,full,NVG_IMAGE_NEAREST),plain=nvgCreateImage(vg,plain,NVG_IMAGE_NEAREST),idle=nvgCreateImage(vg,idle,NVG_IMAGE_NEAREST)}
        assert(e.full>0 and e.plain>0 and e.idle>0,'missing character '..r.unitId);images[r.unitId]=e
    end
    return images
end
function W.Release(vg,images)
    for _,e in pairs(images or{})do for _,key in ipairs({'full','plain','idle'})do nvgDeleteImage(vg,e[key])end end
end
function W.Placement(x,groundY,scale,pixelRatio)
    if pixelRatio and pixelRatio>0 then
        -- Snap the final top-left in physical pixels, after scale and anchor.
        -- World positions, body size, feet and the shared gait clock stay intact.
        return math.floor((x-W.anchorX*scale)*pixelRatio+.5)/pixelRatio,
            math.floor((groundY-W.anchorY*scale)*pixelRatio+.5)/pixelRatio
    end
    return math.floor(x)-W.anchorX*scale,math.floor(groundY)-W.anchorY*scale
end
function W.Draw(vg,entry,phase,secondary,x,groundY,scale,direction,pixelRatio)
    local left,top=W.Placement(x,groundY,scale,pixelRatio)
    local row=assert(W.rows[direction],'unknown direction')
    local image=phase<0 and entry.idle or secondary and entry.full or entry.plain
    local column=phase<0 and row or phase
    local atlasRows=phase<0 and 1 or 4;row=phase<0 and 0 or row
    nvgBeginPath(vg);nvgRect(vg,left,top,64*scale,64*scale)
    nvgFillPaint(vg,nvgImagePattern(vg,left-column*64*scale,top-row*64*scale,256*scale,atlasRows*64*scale,0,image,1));nvgFill(vg)
end
return W
