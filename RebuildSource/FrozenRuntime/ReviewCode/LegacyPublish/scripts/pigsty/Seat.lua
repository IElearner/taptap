-- Inspired by Pixtuoid's Seat model: one definition supplies view, approach,
-- settle/rise arc, body placement and depth. No upstream implementation copied.
local A=require('pigsty.Assets')
local Seat={}
function Seat.Definition()return A.seat end
function Seat.IsArc(a)
 return a.seated or({seatTurn=true,seatBack=true,seatLower=true,seatRise=true,seatLeave=true})[a.phase]or false
end
function Seat.Progress(a)
 local d=A.seat
 if a.phase=='seatLower'then return math.min(1,a.timer/d.lowerTicks)
 elseif a.phase=='seatRise'then return math.max(0,1-a.timer/d.riseTicks)
 elseif a.seated then return 1 end
 return 0
end
function Seat.Frame(a)return math.floor(Seat.Progress(a)*8+.5)end
function Seat.BodyDrop(a)return math.floor(Seat.Progress(a)*A.seat.bodyDrop+.5)end
function Seat.SortRow(a)return Seat.IsArc(a)and A.seat.sortRow or a.y end
function Seat.Facing(a)return Seat.IsArc(a)and A.seat.facing or a.direction end
return Seat
