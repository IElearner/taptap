local Pens = {}
-- The selected pig court has a trough along its west rail. Keep the waiting
-- animals in separate strips, leaving the west aisle clear for the feeding pig.
local strips = {-2.58, -1.83, -.98, -.13, .68}
local startX = {-1.76, .05, -.75, .47, -1.66}
local startZ = {-2.56, -2.64, -.66, .69, .73}

function Pens.CommitCorn(b, amount)
 if amount and amount > 0 then b.penCorn = (b.penCorn or 0) + amount end
end

local function move(p, x, z)
 local dx, dz = x-p.x, z-p.z
 local distance = math.sqrt(dx*dx + dz*dz)
 if distance < .0001 then return true end
 local step = math.min(distance, .075)
 p.x, p.z = p.x+dx*step/distance, p.z+dz*step/distance
 p.yaw = math.deg((math.atan2 or math.atan)(dx,dz))
 p.stride = (p.stride or 0) + step*10
 return distance <= step
end

local function roam(p, i)
 if p.pause > 0 then p.pause=p.pause-1; p.mode='idle'; return end
 p.mode='roam'
 local targetX = p.east and (.54-.09*(i%3)) or (-1.12+.11*(i%3))
 if move(p,targetX,strips[i]) then p.east=not p.east; p.pause=12+i*4 end
end

function Pens.Tick(b)
 b.beasts=b.beasts or {}
 b.previousTroughFeed=b.troughFeed or 0
 if (b.penCorn or 0)>0 and (b.troughFeed or 0)<1 then
  local pour=math.min(.08,b.penCorn,1-(b.troughFeed or 0))
  b.troughFeed=(b.troughFeed or 0)+pour
  b.penCorn=b.penCorn-pour
  if b.penCorn<.000001 then b.penCorn=0 end
 end
 local feeder=b.feedingPig
 if feeder then
  local pig=b.beasts[feeder]
  if not pig or pig.empty or pig.removed or pig.alive==false then feeder=nil;b.feedingPig=nil end
 end
 for i=1,5 do
  local beast=b.beasts[i] or {age=0}
  b.beasts[i]=beast
  if not beast.removed and not beast.empty and beast.alive~=false then
   local p=beast.pen or {x=startX[i],z=startZ[i],yaw=0,pause=i*3,east=i%2==1}
   beast.pen=p
   p.previousX,p.previousZ,p.previousYaw=p.x,p.z,p.yaw
   p.previousStride,p.previousMode=p.stride or 0,p.mode
   if not feeder and (b.troughFeed or 0)>.001 and i==(b.nextFeeder or 1) then
    feeder=i;b.feedingPig=i
   end
   if feeder==i then
    local z=-1.55+.28*((i-1)%5)
    p.mode='approach'
    if move(p,-1.60,z) then
     p.yaw=-90;p.mode='eat'
     b.troughFeed=math.max(0,b.troughFeed-.035)
     if b.troughFeed<.000001 then
      b.troughFeed=0;b.feedingPig=nil;b.nextFeeder=i%5+1
     end
    end
   else roam(p,i) end
  end
 end
 if not b.feedingPig and (b.troughFeed or 0)>0 then
  local nextPig=b.beasts[b.nextFeeder or 1]
  if nextPig.empty or nextPig.removed or nextPig.alive==false then b.nextFeeder=(b.nextFeeder or 1)%5+1 end
 end
end
return Pens
