-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local graphics=assert(loadfile('Tools/graphics_recording.lua'))()
local session=require('scheme1.NativeSession').New{mode='peace',difficulty='normal',seed=17}
local Codec=require('platform.Codec');local Game=require('sim.Game')
local before=Codec.Encode({world=Game.Snapshot(session.authority),actors=session.actors,cargo=session.cargo},7)
local bytes=graphics.Terrain(session.view)
local file=assert(io.open('.local-fixtures/formal-terrain-seed17.mkg','wb'));file:write(bytes);file:close()
assert(#graphics.Terrain(session.view)==8,'Unchanged geometry should not be retransmitted')
assert(before==Codec.Encode({world=Game.Snapshot(session.authority),actors=session.actors,cargo=session.cargo},7),'Procedural geometry changed authority')
print('Original terrain/road equation oracle prepared:',#bytes,'bytes; authority unchanged')
