-- Animation clocks are simulation state. The renderer never advances them.
local D=require('data.Definitions')
local V={CorpseLifetimeTicks=100}
function V.IsVisible(w,u)
 return u.alive~=false or not u.deathTick or w.tick-u.deathTick<V.CorpseLifetimeTicks
end
local function count(u,action)
 local c=((D.units[u.type]or{}).animationCounts or{})[action]
 return math.max(1,type(c)=='table'and(c[u.direction or'S']or 1)or(type(c)=='number'and c or 1))
end
function V.Update(w)
 for _,u in pairs(w.units)do
  if not u.alive then
   u.deathTick=u.deathTick or w.tick
   local n=count(u,'uaDie');local elapsed=math.max(0,w.tick-u.deathTick)
   u.state='dead';u.action='die'
   u.visualAnimation={version=1,owner='lifecycle',phase='death',action='uaDie',direction=u.direction or'S',
    elapsedTicks=elapsed,durationTicks=n,frameCount=n,frameIndex0=math.min(n-1,elapsed),loop=false,
    paused=elapsed>=n-1,visibility=V.IsVisible(w,u)and'world'or'hidden',sourceRef='src/units/tasks/KM_UnitTaskDie.pas'}
  elseif(D.units[u.type]or{}).isSoldier and not u.hungerTask then
   local attack=u.state=='fighting'and u.action=='attack'
   local action=attack and'uaWork'or'uaWalkTool'
   local n=count(u,attack and'uaWork'or'uaWalk')
   local elapsed=attack and(u.fightPhase or 0)or(u.walkAnimationTicks or 0)
   u.visualAnimation={version=1,owner='combat',phase=attack and'attack'or(u.action=='walk'and'walk'or'idle'),
    action=action,direction=u.direction or'S',elapsedTicks=elapsed,frameCount=n,frameIndex0=elapsed%n,
    loop=true,paused=not attack and u.action~='walk',visibility='world',
    sourceRef='src/units/actions/KM_UnitActionFight.pas'}
   if not attack and u.action~='walk'then u.visualAnimation.frameIndex0=0 end
  end
 end
end
return V
