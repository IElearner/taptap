-- Presentation follows the original biological age, never an invented renderer clock.
local D=require('data.Definitions')
local C={}
local stages={'sown','sprout','tillering','stem','greenEar','ripening','ripe'}
function C.Progress(f)
 if(f.age or 0)>=255 or f.stage=='ripe'then return 1 end
 local full=f.kind=='wine'and(D.constants.WINE_AGE_FULL or 25)or(D.constants.CORN_AGE_FULL or 32)
 return math.max(0,math.min(1,((f.age or 0)-1)/math.max(1,full-1)))
end
function C.Stage(f)
 if f.state~='complete'then return 'bare',0 end
 if(f.age or 0)<=0 then return f.harvestedAt and'stubble'or'bare',0 end
 local t=C.Progress(f)
 return t>=1 and'ripe'or t>=.84 and'ripening'or t>=.61 and'greenEar'or t>=.40 and'stem'or t>=.22 and'tillering'or t>=.065 and'sprout'or'sown',t
end
local height={{0,.024},{.065,.075},{.22,.25},{.40,.46},{.61,.75},{.84,1.04},{1,1.2}}
function C.Height(t)
 t=math.max(0,math.min(1,t))
 for i=2,#height do local a,b=height[i-1],height[i];if t<=b[1]then return a[2]+(b[2]-a[2])*(t-a[1])/(b[1]-a[1])end end
 return height[#height][2]
end
local data
function C.Data()
 if not data then local file=assert(cache:GetFile('crop-care-v1/catalog.json'));data=cjson.decode(file:ReadString());file:Close()end
 return data
end
function C.Definitions()
 local near,far={},{}
 for name,row in pairs(C.Data().stages)do near['wheat_'..name]=row.near;far['wheat_'..name]=row.far end
 return near,far
end
return C
