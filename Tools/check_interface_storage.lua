-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local host=assert(loadfile('Tools/frontend_adapter.lua'))()
local Codec=require('platform.Codec')
local Profile=require('game.Profile')
local function snap()return Codec.Decode(host.Snapshot())end
-- Suspended writes return actual storage acknowledgement to the unchanged Profile.
local result,message
host.Run(function()host.Emit('before');result,message=Profile.Set('compact',true);host.Emit('after')end)
local s=snap();assert(s.writeRequest.name=='profile'and s.writeRequest.value.settings.compact)
assert(not result and #s.actions==1)
host.ResumeStorage(false,'无法写入存档。');s=snap();assert(result==false and message=='无法写入存档。'and #s.actions==2)
host.Run(function()result=Profile.Set('compact',false)end)
assert(snap().writeRequest.name=='profile');host.ResumeStorage(true);assert(not snap().writeRequest and result)
assert(require('game.Storage').Read('profile').settings.compact==false)
__mk_graphics=assert(loadfile('Tools/graphics_recording.lua'))()
assert(loadfile('Tools/interface_adapter.lua'))()(host)
local native=require('scheme1.NativeSession').New{mode='peace',difficulty='normal',seed=17}
local state={native=native,world=native.view,buildings={}}
for id,b in pairs(state.world.buildings)do state.buildings[id]={building=b,definition=require('scheme1.World').Definition(b)}end
host.StartTown(state,1280,960,1)
-- The original Interface.Save owns failed-save feedback and exit remains gated.
host.Run(function()host.TownSave('quick')end);s=snap();assert(s.writeRequest.name=='save-quick')
host.ResumeStorage(false,'无法写入存档。');s=snap();assert(s.extra.modal=='save-error')
host.BackTown();host.Run(function()host.TownSave('quick')end)
assert(snap().writeRequest.name=='save-quick');host.ResumeStorage(true);assert(snap().writeRequest.name=='slots');host.ResumeStorage(true);s=snap();assert(not s.writeRequest)
-- Profile quality changes apply on map re-entry, while objective visibility is live.
assert(state.options.quality=='high');Profile.Set('quality','low');host.RefreshTown();assert(state.options.quality=='high')
host.StartTown(state,1280,960,1);assert(state.options.quality=='high','Same-scene UI/load keeps the active profile')
state={native=native,world=native.view,buildings={}}
for id,b in pairs(state.world.buildings)do state.buildings[id]={building=b,definition=require('scheme1.World').Definition(b)}end
host.StartTown(state,1280,960,1);assert(state.options.quality=='low','A new map entry reads the changed Profile')
print('Original storage lifecycle PASS: acknowledged writes/failure, original save-error dialog, save+index sequencing, quality on re-entry')
local native=require('scheme1.NativeSession')
local Game=require('sim.Game')
local saved={domain='original-sim-3d-normal-v1',world=Game.Snapshot(state.native.authority),actors=state.native.actors,cargo=state.native.cargo}
local low=Codec.Encode(saved,1)
local good=host.ReadLegacy(low,'corrupt');assert(good.payload)
local restored=Codec.Decode(good.payload)
local expected=native.Attach(assert(Game.Restore(saved.world)));assert(Codec.Encode(Game.Snapshot(native.Attach(assert(Game.Restore(restored.world))).authority),1)==Codec.Encode(Game.Snapshot(expected.authority),1))
local absent=host.ReadLegacy(nil,nil);assert(absent.reason=='missing'and absent.message=='尚无原版经营3D进度')
local broken=host.ReadLegacy('corrupt',nil);assert(broken.reason=='invalid')
host.Start(1280,960,1)
local function find(node,id)
 if node.props.id==id then return node end
 for _,child in ipairs(node.children)do local value=find(child,id);if value then return value end end
end
local tree=snap();host.Event(assert(find(tree.root,'menu-load')).uid,'onClick');tree=snap()
host.Event(assert(find(tree.root,'load-legacy')).uid,'onClick');tree=snap();assert(tree.actions[1].kind=='legacyContinue')
print('Original legacy continue PASS: original visible load-legacy callback, NativeSave missing/corrupt/fallback generation handling, world matches original Restore exactly')
