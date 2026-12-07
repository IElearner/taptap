-- SPDX-License-Identifier: AGPL-3.0-only
-- Source port draft: KM_Projectiles.AimTargetUnit/AddItem/UpdateState, c24539fd.
-- Not wired into Combat. See devtools/extract-definitions/COMBAT_AUDIT.md.
local D=require('data.Definitions')
local P={}
local K=D.constants.projectiles
local function len(x,y)return math.sqrt(x*x+y*y)end
local function clamp(x,a,b)return math.max(a,math.min(b,x))end
local function round(x)local f=math.floor(x);local r=x-f;if r<.5 then return f elseif r>.5 then return f+1 else return f%2==0 and f or f+1 end end
---@type table<string,number[][]>
local OFF={
 N={{.5,.2},{.5,.2},{-.25,-.2}}, NE={{1,0},{.5,.6},{-.25,-.2}},
 E={{.7,.3},{.5,.35},{-.25,-.2}}, SE={{.7,.5},{.5,.4},{-.25,-.2}},
 S={{.4,.3},{.4,.2},{-.25,-.2}}, SW={{.4,.4},{.4,.4},{-.25,-.2}},
 W={{.4,.2},{.4,.3},{-.25,-.2}}, NW={{.3,.1},{.5,.3},{-.25,-.2}}}
---@type table<string,integer>
local SLOT={arrow=1,bolt=2,slingRock=3}
-- KaMRandomS2 is quantized at 1/10000, with inclusive +/- endpoints.
local function symmetric(api,w,r)return api.randomInt(w,round(r*20000)+1)/10000-r end
-- api.random(w) -> [0,1), api.randomInt(w,n) -> [0,n), same saved game RNG.
-- api.movementVector(w,target) -> vx,vy in tiles/tick; no visual-derived velocity.
-- api.unitAtRounded(w,x,y) and api.unitAtPoint(w,x,y) use live occupancy.
-- api.allied(w,ownerId,unit) / api.enemy(w,ownerId,unit).
-- api.flatY(w,x,y) -> terrain-adjusted source screen Y (flat map: y).
function P.Shoot(w,owner,target,api)
 local c=(D.units[owner.type]or{}).combat
 if not c or not c.projectileType then return nil,'unsupported-projectile-owner'end
 local kind=c.projectileType;local k=K[kind]
 local dx,dy=target.x-owner.x,target.y-owner.y
 local distance=len(dx,dy)
 if distance<c.rangeMin or distance>c.rangeMax then return nil,'out-of-shoot-range'end
 local vx,vy=api.movementVector(w,target)
 local speed=k.speed+symmetric(api,w,k.speedJitter)
 local a=vx*vx+vy*vy-speed*speed;local b=2*(dx*vx+dy*vy);local cc=dx*dx+dy*dy
 local disc=b*b-4*a*cc
 if disc<0 or a==0 then return nil,'no-intercept'end
 local r1,r2=(-b+math.sqrt(disc))/(2*a),(-b-math.sqrt(disc))/(2*a)
 local t
 if r1>0 and r2>0 then t=math.min(r1,r2)elseif r1<0 and r2<0 then t=0 else t=math.max(r1,r2)end
 if t==0 then return nil,'no-intercept'end
 local jitter=k.jitter+len(vx,vy)*k.predictJitter
 dx=dx+vx*t+symmetric(api,w,jitter);dy=dy+vy*t+symmetric(api,w,jitter)
 local predicted=len(dx,dy)
 if predicted==0 then return nil,'zero-predicted-distance'end
 local inRange=clamp(predicted,c.rangeMin,c.rangeMax)
 local tx,ty=owner.x+dx/predicted*inRange,owner.y+dy/predicted*inRange
 local arc=(inRange-c.rangeMin)/(c.rangeMax-c.rangeMin)*(k.arc+symmetric(api,w,k.arcJitter))
 local ally=api.unitAtRounded(w,round(tx),round(ty))
 if ally and api.allied(w,owner.id,ally)then tx,ty=target.x,target.y end
 -- New World uses 1..width/height, unlike source target clamp 0..MapX-.01.
 tx,ty=clamp(tx,1,w.width-.01),clamp(ty,1,w.height-.01)
 local offset=OFF[owner.direction or'S'][SLOT[kind]]
 local sx,sy=owner.x+offset[1],api.flatY(w,owner.x,owner.y)+offset[2]
 w.projectiles=w.projectiles or{};w.nextProjectileId=(w.nextProjectileId or 0)+1
 local item={id=w.nextProjectileId,kind=kind,ownerId=owner.id,shotX=owner.x,shotY=owner.y,
  targetX=tx,targetY=ty,aimX=target.x,aimY=target.y,speed=speed,arc=arc,position=0,
  length=len(tx+.5-sx,api.flatY(w,tx,ty)+.5-sy),maxRange=c.rangeMax,launchedTick=w.tick}
 w.projectiles[#w.projectiles+1]=item
 return item,round(item.length/speed)
end
-- api.hitUnit(w,u,ownerId,projectile) owns hp/death/business cleanup.
-- api.houseAtRounded/api.hitHouse optional; if absent building impact is explicitly unsupported.
function P.Update(w,api)
 local kept={}
 for _,p in ipairs(w.projectiles or{})do
  p.position=p.position+p.speed
  if p.position>=p.length then
   local u=api.unitAtPoint(w,p.targetX,p.targetY)
   local proximity=not u or (1-math.min(len(u.x-p.targetX,u.y-p.targetY),1)>api.random(w))
   if proximity then
    local ud=u and D.units[u.type];local valid=u and u.alive and u.visible~=false and ud and ud.kind~='animal'
    valid=valid and len(p.shotX-u.x,p.shotY-u.y)<=p.maxRange
    if valid then
     local ownerType=({arrow='utBowman',bolt='utCrossbowman',slingRock='utRogue'})[p.kind]
     local defence=ud.defence+(ud.combat and ud.combat.projectileDefenceBonus and ud.combat.projectileDefenceBonus[p.kind]or 0)
     local chance=round(D.units[ownerType].attack/math.max(defence,1))
     if (D.constants.friendlyFire or api.enemy(w,p.ownerId,u))and chance>=api.randomInt(w,101)then api.hitUnit(w,u,p.ownerId,p)end
    elseif api.houseAtRounded and api.hitHouse then
     local h=api.houseAtRounded(w,round(p.targetX),round(p.targetY))
     if h and(D.constants.friendlyFire or api.enemy(w,p.ownerId,h))then api.hitHouse(w,h,p.ownerId,p)end
    end
   end
  else kept[#kept+1]=p end
 end
 w.projectiles=kept
end
return P
