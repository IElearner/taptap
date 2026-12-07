-- Original finite frontier scenario: deterministic geography, persistent discovery.
local E={}
local definitions=require('data.Definitions')
local caches=setmetatable({},{__mode='k'})
local function key(x,y)return math.floor(x+.5)..','..math.floor(y+.5)end
function E.IsExplored(w,x,y)return not w.exploration or w.exploration.explored[key(x,y)]==true end
-- The normal KaM game starts with DynamicFOW=false. Permanent discovery is
-- also the gameplay visibility mask in that mode (KM_GameParams, KM_FogOfWar).
function E.IsVisible(w,x,y)return E.IsExplored(w,x,y)end
local function cacheFor(w)
 local e=w.exploration
 local c=caches[w]
 if not c or c.exploration~=e or c.explored~=e.explored or c.width~=w.width or c.height~=w.height then
  c={exploration=e,explored=e.explored,width=w.width,height=w.height,radii={},houses=setmetatable({},{__mode='k'})}
  caches[w]=c
 end
 return c
end
function E.Reveal(w,x,y,radius)
 local e=w.exploration;if not e then return end
 local c=cacheFor(w)
 local cx,cy=math.floor(x+.5),math.floor(y+.5)
 local id=cy*(w.width+1)+cx
 if (c.radii[id] or -1)>=radius then return end
 c.radii[id]=radius
 local changed=0
 for yy=math.max(1,cy-radius),math.min(w.height,cy+radius)do
  local span=math.floor(math.sqrt(radius*radius-(yy-cy)^2))
  for xx=math.max(1,cx-span),math.min(w.width,cx+span)do
   local k=xx..','..yy
   if not e.explored[k]then e.explored[k]=true;changed=changed+1 end
  end
 end
 if changed>0 then
  e.revision=(e.revision or 0)+changed;e.visibilityRevision=(e.visibilityRevision or 0)+changed
 end
end
local function friendly(o)return (o.team or 'player')=='player' end
function E.ObserveUnit(w,u)
 if w.exploration and u.alive and friendly(u)then
  local def=definitions.units[u.type]
  if def then E.Reveal(w,u.x,u.y,def.sight)end
 end
end
function E.Initialize(w,legacy)
 w.exploration={version=1,explored={},visible={},camps={},revision=0}
 -- Worlds predating exploration originally provided an entirely open map.
 if legacy then
  for y=1,w.height do for x=1,w.width do w.exploration.explored[key(x,y)]=true end end
 end
 E.Update(w,true)
end
function E.Update(w,force)
 local e=w.exploration;if not e then return end
 local c=cacheFor(w)
 -- Moving sources reveal immediately on a tile transition. Check births,
 -- promotions and non-walking position changes on a simulation cadence.
 local poll=force or c.nextId~=w.nextId or not c.tick or c.tick==w.tick or w.tick-c.tick>=10
 if poll then
  for _,u in pairs(w.units)do E.ObserveUnit(w,u)end
  c.tick=w.tick;c.nextId=w.nextId
 end
 if poll or c.navigationRevision~=w.navigationRevision then
  for _,b in pairs(w.buildings)do
   if friendly(b) and b.state=='complete' and c.houses[b]~=b.type then
    local radius=definitions.houses[b.type].sight
    for _,p in ipairs(require('sim.Navigation').SourceFootprint(b))do E.Reveal(w,p.x,p.y,radius)end
    c.houses[b]=b.type
   end
  end
  c.navigationRevision=w.navigationRevision
 end
 for _,camp in ipairs(e.camps or{})do
  if not camp.discovered and E.IsVisible(w,camp.x,camp.y)then camp.discovered=w.tick;w.messages[#w.messages+1]={tick=w.tick,text='发现远方敌军营地，接近时请集结军队。'}end
  if not camp.cleared then
   local living=0;for _,id in ipairs(camp.unitIds)do if w.units[id]and w.units[id].alive then living=living+1 end end
   if(camp.base and require('sim.EnemyBases').Defeated(w,camp))or(not camp.base and living==0)then camp.cleared=w.tick;w.stats.campsCleared=(w.stats.campsCleared or 0)+1;if camp.discovered then w.messages[#w.messages+1]={tick=w.tick,text='敌军营地已清剿，周边资源可继续开发。'}end end
  end
 end
end
function E.Restore(w)
 if not w.exploration and w.scenario then E.Initialize(w,true)elseif w.exploration and not w.exploration.visible then E.Update(w,true)end
end
return E
