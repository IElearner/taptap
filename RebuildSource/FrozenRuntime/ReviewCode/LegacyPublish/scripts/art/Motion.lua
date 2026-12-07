-- A bounded client-only walking path. Translation and feet use the same
-- sample; no simulation clocks, coordinates or task ABI are changed.
local D=require('data.Definitions')
local Navigation=require('sim.Navigation')
local Exploration=require('sim.Exploration')
local M={}
local walking={walk=true,uaWalk=true,uaWalkArm=true,uaWalkTool=true,uaWalkTool2=true,uaWalkBooty=true,uaWalkBooty2=true}
local function outside(u)
 local v=u.visualAnimation
 return u.alive~=false and not u.hidden and not u.inside and u.visible~=false and not u.inBuildingId
  and not(v and(v.visibility=='inside'or v.visibility=='hidden'))
end
local function copy(v)
 if not v then return nil end
 local out={};for k,value in pairs(v)do out[k]=value end;return out
end
local function interval(s,w,u)
 local p=s and s.units[u.id]
 if not s or s.world~=w or s.tick+1~=w.tick or not p or p.unit~=u or not p.outside or not outside(u)
  or p.type~=u.type or p.team~=u.team or p.doorway~=u.inDoorway or p.doorHouseId~=u.doorHouseId
  or p.x~=u.previousX or p.y~=u.previousY then return nil end
 local dx,dy=u.x-p.x,u.y-p.y
 if dx*dx+dy*dy>1 then return nil end
 return p,dx,dy
end
local function segmentPhase(u,dx,dy)
 if dx==0 and dy==0 then return 0 end
 local d=D.units[u.type]or{}
 local diagonal=math.abs(dx)>1e-6 and math.abs(dy)>1e-6
 local steps=diagonal and d.stepsPerTileDiag or d.stepsPerTile
 return math.max(math.abs(dx),math.abs(dy))*(steps or 10)
end
local function advance(p,u,dx,dy,path)
 -- Navigation clips the final segment, but its clock still adds a full tick.
 -- Measure the travelled segment instead, including the original diagonal pace.
 if dx==0 and dy==0 then return 0 end
 if not walking[u.action]and not walking[p.action]then return 0 end
 if path and path.parts and #path.parts>1 and path.parts[1].x0==p.x and path.parts[1].y0==p.y then
  local total=0;for _,part in ipairs(path.parts)do total=total+segmentPhase(u,part.x1-part.x0,part.y1-part.y0)end
  return total
 end
 return segmentPhase(u,dx,dy)
end
local function edge(a,b)
 if not a or not b or a.unit~=b.unit or not a.outside or not b.outside
  or a.type~=b.type or a.team~=b.team or a.doorway~=b.doorway or a.doorHouseId~=b.doorHouseId
  or b.previousX~=a.x or b.previousY~=a.y then return nil end
 local dx,dy=b.x-a.x,b.y-a.y
 if dx*dx+dy*dy>1 then return nil end
 return math.sqrt(dx*dx+dy*dy),dx,dy
end
local function heading(dx,dy)
 if math.abs(dx)>1e-6 and math.abs(dy)>1e-6 then return(dy>0 and'S'or'N')..(dx>0 and'E'or'W')end
 return math.abs(dx)>math.abs(dy)and(dx>0 and'E'or'W')or(dy>0 and'S'or'N')
end
local function pathPoint(p,q,path,fraction)
 local phase=p.phase or 0;local start=0
 for _,part in ipairs(path.parts)do
  local finish=part.untilTime
  local portion=finish>start and math.min(1,math.max(0,(fraction-start)/(finish-start)))or 1
  local dx,dy=part.x1-part.x0,part.y1-part.y0
  if fraction<=finish then
   return part.x0+dx*portion,part.y0+dy*portion,phase+segmentPhase(q,dx,dy)*portion,heading(dx,dy)
  end
  phase=phase+segmentPhase(q,dx,dy);start=finish
 end
 return q.x,q.y,phase,q.direction
end
function M.Capture(view,w)
 local prior=view.actorMotion
 local history=view.actorMotionHistory
 if prior and prior.world==w and prior.tick+1==w.tick and(view.smoothMotion or(w.speed or 1)>=2)then
  history=history or{}
  history[prior.tick]=prior
  history[prior.tick-8]=nil
 else history=nil end
 local snapshot={world=w,tick=w.tick,units={}}
 for id,u in pairs(w.units or{})do
  -- Unexplored enemies cannot be drawn. Their simulation still runs normally;
  -- create presentation history only once they are discoverable. The first
  -- revealed sample uses its actual current position, then normal interpolation.
  if u.team~='enemy'or Exploration.IsVisible(w,u.x,u.y)then
  local p,dx,dy=interval(prior,w,u)
  local path=Navigation.TickPath(w,u)
  local phase=p and(p.phase+advance(p,u,dx,dy,path))or 0
  snapshot.units[id]={unit=u,x=u.x,y=u.y,previousX=u.previousX,previousY=u.previousY,
   direction=u.direction,outside=outside(u),type=u.type,team=u.team,
   doorway=u.inDoorway,doorHouseId=u.doorHouseId,action=u.action,visual=copy(u.visualAnimation),carryWare=u.carry and u.carry.ware,phase=phase,path=path}
  end
 end
 view.actorMotionHistory=history
 view.actorMotion=snapshot
end
function M.Reset(view)
 if not view then return end
 view.actorMotion=nil;view.actorMotionHistory=nil;view.renderTick=nil;view.smoothMotion=nil
 view.actorPresentationWorld=nil;view.actorPresentationWarmup=nil
end
-- Fast mode smooths clipped waypoints at the existing presentation time.
-- Only the client view is updated.
function M.Advance(view,w,dt,speed,active)
 if not view then return end
 if not active or not w or (speed or 1)<2 then
  view.renderTick=nil;view.smoothMotion=nil;view.actorPresentationWorld=nil
  view.actorPresentationWarmup=nil
  return
 end
 view.smoothMotion=true
 view.actorPresentationWorld=w
 view.renderTick=w.tick-1+math.min(1,math.max(0,view.renderAlpha or 0))
end
function M.Position(view,w,u)
 local alpha=view.renderAlpha
 if type(alpha)~='number'or alpha~=alpha or w.paused then return nil end
 alpha=math.min(1,math.max(0,alpha))
 local renderTick=view.renderTick
 -- Task contact, cargo changes and door entry use the latest captured segment.
 -- Renderers also give real inn seats precedence over this walking override.
 if not walking[u.action] or not outside(u)then renderTick=nil end
 if type(renderTick)=='number'and renderTick==renderTick then
  renderTick=math.min(w.tick,renderTick)
  if renderTick>=w.tick-1 then alpha=renderTick-(w.tick-1) end
 end
 if renderTick and renderTick<w.tick and(renderTick<w.tick-1 or view.smoothMotion)then
  local start=math.floor(renderTick)
  local history=view.actorMotionHistory
  local current=view.actorMotion
  local s=current and start==current.tick and current or(history and history[start])
  local nextSnapshot=current and start+1==current.tick and current or(history and history[start+1])
  if start+1==w.tick then
   local live={unit=u,x=u.x,y=u.y,previousX=u.previousX,previousY=u.previousY,
    direction=u.direction,outside=outside(u),type=u.type,team=u.team,
    doorway=u.inDoorway,doorHouseId=u.doorHouseId,action=u.action,
    visual=copy(u.visualAnimation),carryWare=u.carry and u.carry.ware,path=Navigation.TickPath(w,u)}
   nextSnapshot={units={[u.id]=live}}
  end
  local p=s and s.units[u.id]
  local q=nextSnapshot and nextSnapshot.units[u.id]
  local carry=u.carry and u.carry.ware
  if q and(not walking[q.action]or q.doorway~=u.inDoorway or q.doorHouseId~=u.doorHouseId or q.carryWare~=carry
   or q.type~=u.type or q.team~=u.team)then renderTick=nil end
  if renderTick and s and s.world==w and q and p and p.unit==u and q.unit==u then
   local dx,dy=q.x-p.x,q.y-p.y
   local length=edge(p,q)
   if length then
    local fraction=renderTick-start
    local moving=(dx~=0 or dy~=0)and(walking[p.action]or walking[q.action])
    local visual=copy(moving and(walking[q.action]and q.visual or p.visual)or q.visual)
     or{version=1,action=moving and'uaWalk'or q.action,frameCount=8,visibility='world'}
    local phase=p.phase+(moving and advance(p,q,dx,dy,q.path)*fraction or 0)
    local x,y=p.x+dx*fraction,p.y+dy*fraction
    local smoothedDirection
    if moving and q.path and #q.path.parts>1 and q.path.parts[1].x0==p.x and q.path.parts[1].y0==p.y then
     x,y,phase,smoothedDirection=pathPoint(p,q,q.path,fraction)
    elseif moving and view.smoothMotion and length>0 then
     local before=history and history[start-1]
     local a=before and before.units[u.id]
     local after=history and history[start+2]
     if current and current.tick==start+2 then after=current end
     local b=after and after.units[u.id]
     if start+2==w.tick then b={unit=u,x=u.x,y=u.y,previousX=u.previousX,previousY=u.previousY,
      outside=outside(u),type=u.type,team=u.team,doorway=u.inDoorway,doorHouseId=u.doorHouseId,
      action=u.action}end
     local previousLength,previousDx,previousDy=edge(a,p)
     local nextLength,nextDx,nextDy=edge(q,b)
     if not(a and walking[a.action]and walking[p.action]and walking[q.action])then previousLength=nil end
     if not(b and walking[p.action]and walking[q.action]and walking[b.action])then nextLength=nil end
     local left=previousLength or 0
     local right=nextLength or 0
     -- Average adjacent arc lengths at interior waypoints. The 1/4 weights
     -- keep the time-to-distance map monotone even for a tiny clipped step.
     local from=left+(previousLength and(length-left)/4 or 0)
     local to=left+length+(nextLength and(right-length)/4 or 0)
     local distance=from+(to-from)*fraction
     if previousLength and distance<left then
      local f=distance/left;x=a.x+previousDx*f;y=a.y+previousDy*f
      phase=a.phase+advance(a,p,previousDx,previousDy)*f;smoothedDirection=heading(previousDx,previousDy)
     elseif nextLength and distance>left+length then
      local f=(distance-left-length)/right;x=q.x+nextDx*f;y=q.y+nextDy*f
      phase=q.phase+advance(q,b,nextDx,nextDy)*f;smoothedDirection=heading(nextDx,nextDy)
     else
      local f=(distance-left)/length;x=p.x+dx*f;y=p.y+dy*f
      phase=p.phase+advance(p,q,dx,dy)*f;smoothedDirection=heading(dx,dy)
     end
    end
    if moving and fraction<1 then
     visual.elapsedTicks=phase;visual.frameIndex0=phase%math.max(1,visual.frameCount or 8)
     visual.paused=false;visual.stillFrame=false;visual.loop=true
     visual.renderCarry=true;visual.carryWare=walking[q.action]and q.carryWare or p.carryWare
    end
    local direction=q.direction
    if moving then direction=smoothedDirection or heading(dx,dy)end
    return{x=x,y=y,direction=direction,animation=visual,stridePhase=phase}
   end
  end
  -- A teleport, entrance or missing history has no continuous path to sample.
  if renderTick then return nil end
 end
 local p,dx,dy=interval(view.actorMotion,w,u)
 if not p or(dx==0 and dy==0)then return nil end
 if alpha==1 and not walking[u.action]then return nil end
 local current=u.visualAnimation
 if not walking[u.action]and not walking[p.action]then return nil end
 -- Hold the travelling pose until its rendered arrival, then switch to the
 -- contact/work pose at the exact endpoint. Seats and door transitions bypass us.
 local visual=walking[u.action]and current or p.visual
 if visual and not walking[visual.action]then return nil end
 visual=copy(visual)or{version=1,action='uaWalk',frameCount=8,visibility='world'}
 local path=Navigation.TickPath(w,u)
 local phase=p.phase+advance(p,u,dx,dy,path)*alpha
 local direction
 if math.abs(dx)>1e-6 and math.abs(dy)>1e-6 then direction=(dy>0 and'S'or'N')..(dx>0 and'E'or'W')
 else direction=math.abs(dx)>math.abs(dy)and(dx>0 and'E'or'W')or(dy>0 and'S'or'N')end
 local count=math.max(1,visual.frameCount or 8)
 visual.renderCarry=true
 if walking[u.action]then visual.carryWare=u.carry and u.carry.ware else visual.carryWare=p.carryWare end
 visual.elapsedTicks=phase;visual.frameIndex0=phase%count
 visual.paused=false;visual.stillFrame=false;visual.loop=true
 local x,y=p.x+dx*alpha,p.y+dy*alpha
 if path and #path.parts>1 and path.parts[1].x0==p.x and path.parts[1].y0==p.y then
  x,y,phase,direction=pathPoint(p,u,path,alpha)
  visual.elapsedTicks=phase;visual.frameIndex0=phase%count
 end
 return{x=x,y=y,
  direction=direction,animation=visual,stridePhase=phase}
end
return M
