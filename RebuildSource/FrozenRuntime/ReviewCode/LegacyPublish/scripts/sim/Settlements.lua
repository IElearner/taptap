-- Political ownership and physical supply networks are independent.
-- Only derived views/indices live here; stocks and actors stay in the world.
local N=require('sim.Navigation')
local S={}
local networks=setmetatable({},{__mode='k'})
local frames=setmetatable({},{__mode='k'})
local views=setmetatable({},{__mode='k'})
local collections={'units','buildings','resources','fields','roads','groundCargo'}
local function root(w)return rawget(w,'_navigationWorld')or w end
local function own(o)return type(o)~='table'or(o.team or'player')=='player'end
local function rid(o)return type(o)=='table'and(o.settlementId or 0)or 0 end
local function supplyRegion(w,o)
 -- A professional hired before the towns split still belongs to the actual
 -- workplace, not to the school where they originally entered the world.
 -- Keep the saved origin identity; derive only the current simulation scope.
 local b=type(o)=='table'and o.workplaceId and w.buildings[o.workplaceId]
 if b and own(b)and b.state~='destroyed'then return rid(b)end
 return rid(o)
end
local function sorted(t)local a={}for k in pairs(t or{})do a[#a+1]=k end;table.sort(a);return a end
function S.Touch(w)
 w=root(w);w.ownershipRevision=(w.ownershipRevision or 0)+1;networks[w]=nil;frames[w]=nil
end
function S.Initialize(w,store)
 w.settlementVersion=1;w.settlements={[0]={id=0,anchorId=store.id,name='河谷本城'}}
 S.Touch(w)
end
local function network(w)
 w=root(w);local revision=N.RouteRevision(w)..':'..(w.ownershipRevision or 0)
 local old=networks[w];if old and old.revision==revision then return old end
 local ids=sorted(w.settlements);local parent={}
 for _,id in ipairs(ids)do parent[id]=id end
 local function find(id)while parent[id]~=id do parent[id]=parent[parent[id]];id=parent[id]end;return id end
 local function anchor(id)
  local s=w.settlements[id];local b=w.buildings[s.anchorId]
  if b and b.state=='complete'and own(b)then return b end
  local best
  for _,house in pairs(w.buildings)do
   if own(house)and rid(house)==id and house.state=='complete'and(not best or house.type=='htStore'and best.type~='htStore'or house.type==best.type and house.id<best.id)then best=house end
  end
  -- A conquered district survives the loss of its last building. Its old
  -- gate remains only a road junction; without a real connected road it
  -- cannot import materials or share a supply domain.
  return best or(b and b.state=='destroyed'and own(b)and b or nil)
 end
 for i,id in ipairs(ids)do
  local ab=anchor(id)
  if ab and(ab.state=='complete'or ab.state=='destroyed')and own(ab)then
   for j=1,i-1 do local other=ids[j];local bb=anchor(other)
    if bb and(bb.state=='complete'or bb.state=='destroyed')and own(bb)and N.RoadConnected(w,N.Entrance(w,ab),N.Entrance(w,bb))then
     local x,y=find(id),find(other);parent[math.max(x,y)]=math.min(x,y)
    end
   end
  end
 end
 local groups={};local count=0
 for _,id in ipairs(ids)do local group=find(id);parent[id]=group;groups[group]=groups[group]or{};groups[group][#groups[group]+1]=id;if group==0 then count=count+1 end end
 local state={revision=revision,parent=parent,groups=groups};networks[w]=state
 if old and count>(old.mainCount or 1)then
  w.events[#w.events+1]={tick=w.tick,kind='roadNetworksMerged',settlements=groups[0],mainConnectedCount=count}
  w.messages[#w.messages+1]={tick=w.tick,text='新领地的道路已接通，物资可以往来运输。'}
 end
 state.mainCount=count;return state
end
function S.Network(w,id)
 w=root(w);if not w.settlementVersion then return 0 end
 return network(w).parent[id or 0]or(id or 0)
end
function S.Same(w,a,b)
 w=root(w);return S.Network(w,supplyRegion(w,a))==S.Network(w,supplyRegion(w,b))
end
function S.RegionAt(w,x,y)
 w=root(w);if not w.settlementVersion then return nil end
 local best,dist,present=0,math.huge,{}
 for _,b in pairs(w.buildings)do if own(b)and b.state~='destroyed'then
  present[rid(b)]=true
  local d=(b.x-x)^2+(b.y-y)^2;if d<dist then best,dist=rid(b),d end
 end end
 -- Empty conquered districts retain their original rebuilding location.
 -- The first replacement still requires actual construction and materials.
 for id,s in pairs(w.settlements)do if not present[id]then
  local b=w.buildings[s.anchorId]
  if b and b.state=='destroyed'and own(b)then
   local d=(b.x-x)^2+(b.y-y)^2;if d<dist then best,dist=id,d end
  end
 end end
 return best
end
function S.Stamp(w,o)
 local world=root(w);if world.settlementVersion and(o.team or'player')=='player'and o.settlementId==nil then
  o.settlementId=S.RegionAt(world,o.x,o.y)or rawget(w,'_supplyRegion')or 0
 end
end
local function view(w,id,sets)
 local v={_navigationWorld=w,_supplyRegion=id,_members=sets}
 for _,name in ipairs(collections)do
  local members=sets[name]or{}
  v[name]=setmetatable({}, {
   __index=function(_,key)return(w[name]or{})[key]end,
   __pairs=function()return next,members,nil end,
   __newindex=function(_,key,value)
    if type(value)=='table'and own(value)then S.Stamp(v,value)end
    w[name]=w[name]or{};w[name][key]=value
    local region=name=='units'and supplyRegion(w,value)or rid(value)
    if value==nil or own(value)and S.Network(w,region)==id then members[key]=value end
    frames[w]=nil
   end,
  })
 end
 return setmetatable(v,{__index=w,__newindex=function(_,k,value)w[k]=value end})
end
function S.Domains(w)
 w=root(w);if not w.settlementVersion then return nil end
 local net=network(w);local cached=frames[w]
 if cached and cached.tick==w.tick and cached.net==net then return cached.list,cached.byId end
 local sets={}
 for id in pairs(net.groups)do sets[id]={}end
 -- One world census, not one full-world filter for each conquered region.
 for _,name in ipairs(collections)do
  for key,o in pairs(w[name]or{})do if own(o)then
   local region=name=='units'and supplyRegion(w,o)or rid(o)
   local id=net.parent[region]or 0;sets[id]=sets[id]or{};sets[id][name]=sets[id][name]or{};sets[id][name][key]=o
  end end
 end
 local list,byId={},{};local stable=views[w]or{};views[w]=stable
 for _,id in ipairs(sorted(sets))do
  local v=stable[id]
  if not v then
   for _,name in ipairs(collections)do sets[id][name]=sets[id][name]or{}end
   v=view(w,id,sets[id]);stable[id]=v
  else
   for _,name in ipairs(collections)do
    local members=v._members[name];for key in pairs(members)do members[key]=nil end
    for key,o in pairs(sets[id][name]or{})do members[key]=o end
   end
  end
  list[#list+1]=v;byId[id]=v
 end
 frames[w]={tick=w.tick,net=net,list=list,byId=byId};return list,byId
end
function S.For(w,o)
 w=root(w);if not w.settlementVersion then return require('sim.FactionWorld').Player(w)end
 local _,byId=S.Domains(w);local id=type(o)=='number'and o or supplyRegion(w,o)
 return byId[S.Network(w,id)]or byId[0]
end
function S.ForCommand(w,c)
 local o=c.buildingId and w.buildings[c.buildingId]or c.unitId and w.units[c.unitId]
 if o then return S.For(w,o)end
 return S.For(w,c.x and c.y and S.RegionAt(w,c.x,c.y)or 0)
end
function S.Check(w,check)
 if not w.settlementVersion then return end
 check(w.settlementVersion==1 and type(w.settlements)=='table'and w.settlements[0]~=nil,'领地记录无效')
 for id,s in pairs(w.settlements or{})do check(s.id==id and w.buildings[s.anchorId]~=nil,'领地锚点丢失')end
 for _,name in ipairs({'buildings','units'})do for _,o in pairs(w[name])do
  if own(o)then check(w.settlements[rid(o)]~=nil,'人员或房屋所属领地丢失')end
 end end
end
return S
