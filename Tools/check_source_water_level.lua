-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local G=assert(loadfile('Tools/graphics_recording.lua'))()
local N=require('scheme1.NativeSession');local Codec=require('platform.Codec');local Game=require('sim.Game')
local s=N.New{mode='peace',difficulty='normal',seed=17}
assert(not pcall(G.WaterY,s.view),'Water must come from initialized original terrain, not guessed fallback')
local before=Codec.Encode(Game.Snapshot(s.authority),1)
assert(G.Terrain(s.view):sub(1,4)=='MKG2')
local expected=s.view.mapStyle=='river-valley-relief-v1'and require('sim.Terrain').riverLevel or -.13
assert(G.WaterY(s.view)==expected)
assert(not pcall(G.WaterY,{}),'A prior world water level cannot leak into a restored world')
assert(before==Codec.Encode(Game.Snapshot(s.authority),1))
print('Original HeightView water-level PASS: actual terrain state, original map selection, cross-world guard, authority unchanged')
