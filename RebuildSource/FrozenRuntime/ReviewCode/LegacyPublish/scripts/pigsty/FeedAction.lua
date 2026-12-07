-- Simulation, pose and particles share these boundaries; no looping arm shake.
local A=require('pigsty.Assets')
local F={}
function F.Stage(timer)
 local d=A.actions.feed
 if timer<d.reachTick then return'ready'
 elseif timer<d.fullTick then return'pour'
 else return'return'end
end
function F.Pose(timer)return'feed-'..F.Stage(timer)end
function F.IsPouring(timer)return F.Stage(timer)=='pour'end
function F.Fill(timer)
 local d=A.actions.feed
 local progress=math.max(0,math.min(1,(timer-d.reachTick)/(d.fullTick-d.reachTick)))
 return math.floor(progress*d.levels)
end
function F.FullTick()return A.actions.feed.fullTick end
function F.EndTick()return A.actions.feed.endTick end
return F
