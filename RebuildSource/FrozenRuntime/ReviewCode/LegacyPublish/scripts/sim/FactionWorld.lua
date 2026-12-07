-- Player economy views share the actual world, but enumerate only owned actors
-- and assets. Geometry still uses the full world through _navigationWorld.
-- Views are derived and are never included in a save snapshot.
local F={};local views=setmetatable({},{__mode='k'})
local function ours(o)return type(o)~='table'or(o.team or'player')=='player'end
function F.Player(w)
 if rawget(w,'_navigationWorld')then return w end
 local view=views[w];if view then return view end
 view={_navigationWorld=w}
 for _,name in ipairs({'units','buildings','resources','fields','roads','groundCargo'})do
  view[name]=setmetatable({}, {
   __index=function(_,k)return(w[name]or{})[k]end,
   __newindex=function(_,k,v)w[name]=w[name]or{};w[name][k]=v end,
   __pairs=function()
    local source=w[name]or{}
    local function nextOwn(_,key)
     local k,v=next(source,key)
     while k~=nil and not ours(v)do k,v=next(source,k)end
     return k,v
    end
    return nextOwn,nil,nil
   end,
  })
 end
 setmetatable(view,{__index=w,__newindex=function(_,k,v)w[k]=v end})
 views[w]=view;return view
end
-- Enemy construction shares the actual builder state machine, but may only
-- schedule its own houses, roads, fields and actors. The full collision world
-- remains visible through _navigationWorld; this scope never enters a save.
local settlements=setmetatable({},{__mode='k'})
function F.Settlement(w,c)
 if c.owner=='player'then return require('sim.Settlements').For(w,c.id)end
 local all=settlements[w];if not all then all={};settlements[w]=all end
 if all[c.id]then return all[c.id]end
 local view={_navigationWorld=w,_settlementCampId=c.id}
 for _,name in ipairs({'units','buildings','resources','fields','roads','groundCargo'})do
  view[name]=setmetatable({}, {
   __index=function(_,k)return(w[name]or{})[k]end,
   __newindex=function(_,k,v)w[name]=w[name]or{};w[name][k]=v end,
   __pairs=function()
    local source=w[name]or{}
    local function nextOwn(_,key)
     local k,v=next(source,key)
     while k~=nil and(type(v)~='table'or v.team~='enemy'or v.campId~=c.id)do k,v=next(source,k)end
     return k,v
    end
    return nextOwn,nil,nil
   end,
  })
 end
 setmetatable(view,{__index=w,__newindex=function(_,k,v)w[k]=v end})
 all[c.id]=view;return view
end
-- AI farms know their own nearby working ground without borrowing or revealing
-- the player's fog-of-war. This grants planning knowledge, never passability.
function F.KnowsFarmPlot(w,buildingId,x,y,kind)
 local campId=rawget(w,'_settlementCampId')
 if not campId then return false end
 local b=w.buildings[buildingId]
 if not b or b.team~='enemy'or b.campId~=campId or b.state~='complete'then return false end
 kind=kind=='wheat'and'corn'or kind
 if not(kind=='corn'and b.type=='htFarm'or kind=='wine'and b.type=='htVineyard')then return false end
 return x>=b.x-2 and x<=b.x+6 and y>=b.y+3 and y<=b.y+10
end
return F
