-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
__mk_graphics=assert(loadfile('Tools/graphics_recording.lua'))()
local host=assert(loadfile('Tools/frontend_adapter.lua'))()
assert(loadfile('Tools/interface_adapter.lua'))()(host)
local Native=require('scheme1.NativeSession')
local Normal=require('scheme1.NormalPlay')
local Codec=require('platform.Codec')
local session=Native.New{mode='peace',difficulty='normal',seed=17}
local s={native=session,world=session.view,buildings={}}
for id,b in pairs(s.world.buildings)do s.buildings[id]={building=b,definition=require('scheme1.World').Definition(b)}end
host.StartTown(s,1280,960,1)
local function action(k,v)host.TownAction(k,v)end
local function position(kind,value)
 for y=1,session.authority.height do for x=1,session.authority.width do
  if Native.Preview(session,{kind=kind,value=value},x,y)then return x,y end
 end end
 error('No valid '..kind..' cell')
end
-- Preview is pure UI; invalid placements must keep the original rejection.
action('placeBuilding','htWoodcutters');assert(s.placement.kind=='build'and not s.hud.drawer)
local x,y=position('build','htWoodcutters');host.TownPointer('preview',x,y);assert(s.placement.valid and s.placement.entrance)
assert(host.TownGeometry():sub(1,4)=='MKG2')
local count=session.authority.nextId
host.TownPointer('select',-200,-200);assert(s.placement and session.authority.nextId==count and s.message)
host.TownPointer('select',x,y);assert(not s.placement and session.authority.nextId>count)
assert(host.TownGeometry():sub(1,4)=='MKG2')
-- Road drag only stages UI cells. Confirmation alone creates authoritative work.
action('placeRoad','stone');x,y=position('road','stone')
count=session.authority.nextId
host.TownPointer('startStroke',x,y);host.TownPointer('endStroke');assert(s.roadStroke and #s.roadStroke.cells==1 and session.authority.nextId==count)
action('undoRoadPlan');assert(not s.roadStroke and s.placement)
host.TownPointer('startStroke',x,y);host.TownPointer('cancelStroke')
assert(s.placement and not s.roadStroke and session.authority.nextId==count)
host.TownPointer('startStroke',x,y);action('cancelRoadPlan');assert(not s.placement and not s.roadStroke and session.authority.nextId==count)
action('placeRoad','stone');host.TownPointer('startStroke',x,y);host.TownPointer('endStroke');action('confirmRoadPlan');assert(not s.placement and not s.roadStroke)
-- Fields use the same original staged stroke workflow.
action('placeField','corn');x,y=position('field','corn');host.TownPointer('startStroke',x,y);host.TownPointer('endStroke');assert(s.roadStroke);action('confirmRoadPlan');assert(not s.placement)
-- Empty and stale military selections do not invent an army or send an order.
action('selectArmy',{999999});action('armyCommand','attackMove');assert(not s.placement and s.message=='请先选择一支队伍。')
action('placeArmy');assert(not s.placement and s.message)
local ok,errors=Native.Check(session);assert(ok,table.concat(errors,'; '))
print('Original interaction PASS: building valid/invalid + preview geometry; staged road undo/cancel/confirm; field confirm; stale army selection; authority integrity')
-- Existing adopted review soldiers exercise the real command IDs and formation paths.
local file=assert(io.open('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json','rb'))
__mk_files['saves/peace-population-300.json']=file:read('*a');file:close()
session=assert(require('game.Persistence').ReadPeace300Review())
s={native=session,world=session.view,buildings={}}
for id,b in pairs(s.world.buildings)do s.buildings[id]={building=b,definition=require('scheme1.World').Definition(b)}end
host.StartTown(s,1280,960,1)
local roster=require('scheme1.ArmyOrders').Roster(session.authority);assert(#roster==60)
host.TownPointer('select',0,0,'unit',roster[1]);assert(#s.selectedTroops>0 and s.selectedUnitId==roster[1])
action('armyCommand','hold');assert(not s.placement and s.message=='已下达命令。')
action('armyCommand','stop');assert(not s.placement and s.message=='已下达命令。')
for _,order in ipairs({'moveTroops','attackMove'})do
 action('armyCommand',order);assert(s.placement.kind=='armyPoint'and s.placement.value.order==order)
 local x,y=position('armyPoint',{order=order,unitIds=s.selectedTroops})
 host.TownPointer('select',x,y);assert(not s.placement and s.message=='军令已下达。')
end
action('placeArmy');assert(s.placement.kind=='moveTroops');host.TownPointer('rightClick',0,0);assert(not s.placement)
local ok,errors=Native.Check(session);assert(ok,table.concat(errors,'; '))
print('Original army interaction PASS: review squad selection, hold/stop, move/attackMove destination, right-click cancellation; authority integrity')
local function find(node,id)
 if node.props.id==id then return node end
 for _,child in ipairs(node.children)do local value=find(child,id);if value then return value end end
end
host.TownPage('inspect')
local map=assert(find(Codec.Decode(host.Snapshot()).root,'world-minimap'))
host.Layout({{uid=map.uid,x=0,y=0,ax=10,ay=20,w=200,h=100}})
local minimap=host.TownMinimap();assert(#minimap.rows>0 and minimap.rect.x==10)
host.Event(map.uid,'onClick',{x=110,y=70})
local actions=Codec.Decode(host.Snapshot()).actions
local found=false;for _,a in ipairs(actions)do if a.kind=='mapFocus'then found=true;assert(a.value.x>1 and a.value.y>1)end end
assert(found)
print('Original minimap PASS: adopted Render terrain/fog/unit/building/camera rectangles and original click-to-map coordinates')
