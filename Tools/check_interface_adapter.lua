-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
__mk_graphics=assert(loadfile('Tools/graphics_recording.lua'))()
local host=assert(loadfile('Tools/frontend_adapter.lua'))()
assert(loadfile('Tools/interface_adapter.lua'))()(host)
local session=require('scheme1.NativeSession').New{mode='peace',difficulty='normal',seed=17}
local source={native=session,world=session.view,options={releaseGame=true},buildings={}}
for id,b in pairs(session.view.buildings)do source.buildings[id]={building=b,definition=require('scheme1.World').Definition(b)}end
local Codec=require('platform.Codec')
host.StartTown(source,1280,960,1)
local function tree()return Codec.Decode(host.Snapshot())end
local function find(node,id)
 if node.props.id==id then return node end
 for _,child in ipairs(node.children)do local match=find(child,id);if match then return match end end
end
local function click(current,id)local node=assert(find(current.root,id),id);host.Event(node.uid,'onClick');host.RefreshTown()end
local current=tree();assert(find(current.root,'resource-bar'));assert(find(current.root,'tab-build'))
click(current,'game-pause');current=tree();assert(current.extra.paused)
click(current,'game-pause');current=tree();assert(not current.extra.paused)
click(current,'game-speed');current=tree();assert(current.extra.displaySpeed==2 and session.authority.speed==4)
click(current,'tab-build');current=tree();assert(find(current.root,'build-stone'))
click(current,'tab-recruit');current=tree();assert(find(current.root,'management-panel'))
click(current,'game-menu');current=tree();assert(current.extra.paused and find(current.root,'pause-save'))
click(current,'resume-game');current=tree();assert(not current.extra.paused)
click(current,'game-menu');current=tree();click(current,'pause-save');current=tree();click(current,'slot-1');current=tree()
assert(current.writes['save-1'].world.tick==0 and current.writes.slots.slots.latest=='1')
local ok,errors=require('scheme1.NativeSession').Check(session);assert(ok,table.concat(errors,'; '))
print('Original in-town interface host PASS: stock/build/recruit/menu/pause/speed/save; source authority valid')
