-- SPDX-License-Identifier: AGPL-3.0-only
-- Keep the original route and bid ranking. Only delay proven road paths until
-- a mobile-receiver bid reaches the same shortlist that uses accurate costs.
local M = {}

local function replaceOnce(source, original, replacement)
    local first, last = source:find(original, 1, true)
    assert(first and not source:find(original, last + 1, true), 'Unexpected frozen road matcher contract')
    return source:sub(1, first - 1) .. replacement .. source:sub(last + 1)
end

function M.Adapt(navigation, matcher)
    -- The original component flood proves the outward direction of each tree
    -- edge. Keep its parent so we can certify the reverse direction once.
    navigation = replaceOnce(navigation,
        'local p=queue[head];head=head+1\n  for _,d',
        'local parentIndex=head;local p=queue[head];head=head+1\n  for _,d')
    navigation = replaceOnce(navigation,
        'queue[#queue+1]={x=px,y=py}',
        'queue[#queue+1]={x=px,y=py,parentIndex=parentIndex}')

    local anchor = '-- Reusable pathfinding workspaces, like KaM'
    navigation = replaceOnce(navigation, anchor, [[
function N.CertifiedRoadPair(w,from,to)
 local sx,sy=math.tointeger(from.x),math.tointeger(from.y)
 local tx,ty=math.tointeger(to.x),math.tointeger(to.y)
 if not(sx and sy and tx and ty)then return false end
 w=rawget(w,'_navigationWorld')or w
 local canPass=queryPassable(w)
 if not canPass(sx,sy,true)or not canPass(tx,ty,true)then return false end
 local component=roadComponent(w,sx,sy)
 if not component or component~=roadComponent(w,tx,ty)then return false end
 local cache=roadNetworks[w]
 local certified=cache.certified
 if not certified then certified={};cache.certified=certified end
 if certified[component]~=nil then return certified[component]end
 local cells=cache.cells[component]
 for i=2,#cells do
  local p=cells[i];local parent=cells[p.parentIndex]
  if not Terrain.DryStep(w,p.x,p.y,parent.x,parent.y)then
   certified[component]=false
   return false
  end
 end
 certified[component]=true
 return true
end
]] .. anchor)

    matcher = replaceOnce(matcher, [[
     if road then connected=N.RoadConnected(w,from,endpoint)
     else path=N.ApproachRoute(w,from,endpoint)end]], [[
     if road then connected=N.RoadConnected(w,from,endpoint)
     elseif N.CertifiedRoadPair(w,from,endpoint)then connected=true
     else path=N.ApproachRoute(w,from,endpoint)end]])
    matcher = replaceOnce(matcher, [[
  c.path=N.FindShared(w,c.from,c.to,true);c.pathDeferred=nil]], [[
  if c.roadOnly then c.path=N.FindShared(w,c.from,c.to,true)
  else c.path=N.ApproachRoute(w,c.from,c.to)end
  c.pathDeferred=nil]])
    return navigation, matcher
end

function M.InstallSource(navigation, matcher)
    assert(not package.loaded['sim.Navigation'] and not package.loaded['sim.logistics.Matcher'],
        'Install road deferral before loading the simulation')
    local adaptedNavigation, adaptedMatcher = M.Adapt(navigation, matcher)
    package.preload['sim.Navigation'] = assert(load(adaptedNavigation, '@frozen/sim/Navigation.lua:road-deferral'))
    package.preload['sim.logistics.Matcher'] = assert(load(adaptedMatcher, '@frozen/sim/logistics/Matcher.lua:road-deferral'))
end

return M
