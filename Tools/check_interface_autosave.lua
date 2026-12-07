-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
__mk_graphics=assert(loadfile('Tools/graphics_recording.lua'))()
local host=assert(loadfile('Tools/frontend_adapter.lua'))()
assert(loadfile('Tools/interface_adapter.lua'))()(host)
local Native=require('scheme1.NativeSession')
local Codec=require('platform.Codec')
local s=Native.New{mode='peace',difficulty='normal',seed=17}
local state={native=s,world=s.view,buildings={}}
for id,b in pairs(state.world.buildings)do state.buildings[id]={building=b,definition=require('scheme1.World').Definition(b)}end
host.StartTown(state,1280,960,1);host.Snapshot()
for _=1,2999 do Native.Step(s)end
host.RefreshTown();assert(not Codec.Decode(host.Snapshot()).writes['save-auto'])
Native.Step(s)
state.world.paused=true;host.RefreshTown();assert(not Codec.Decode(host.Snapshot()).writes['save-auto'])
state.world.paused=false;host.RefreshTown();local result=Codec.Decode(host.Snapshot())
assert(result.writes['save-auto'].world.tick==3000 and result.writes.slots.slots.latest=='auto')
host.RefreshTown();assert(not Codec.Decode(host.Snapshot()).writes['save-auto'])
require('game.Profile').Set('autosave',false);host.Snapshot()
for _=1,3000 do Native.Step(s)end
host.RefreshTown();assert(not Codec.Decode(host.Snapshot()).writes['save-auto'])
require('game.Profile').Set('autosave',true);host.Snapshot()
state.options.peace300Review=true;host.RefreshTown();assert(not Codec.Decode(host.Snapshot()).writes['save-auto'])
state.options.peace300Review=false;host.RefreshTown();assert(Codec.Decode(host.Snapshot()).writes['save-auto'].world.tick==6000)
local ok,errors=Native.Check(s);assert(ok,table.concat(errors,'; '))
print('Original autosave PASS: actual 6000 authority steps; 3000-tick interval, paused/disabled/review guard, no duplicate writes; authority integrity')
