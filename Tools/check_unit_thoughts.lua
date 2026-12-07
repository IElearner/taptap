-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local host=assert(loadfile('Tools/frontend_adapter.lua'))()
local P=assert(loadfile('Tools/presentation_adapter.lua'))()
__mk_graphics=assert(loadfile('Tools/graphics_recording.lua'))()
assert(loadfile('Tools/interface_adapter.lua'))()(host)
local N=require('scheme1.NativeSession');local T=require('game.UnitThoughts');local Codec=require('platform.Codec');local Game=require('sim.Game')
local native=N.New{mode='peace',difficulty='normal',seed=17};local target
for tick=0,5000 do
 for id,u in pairs(native.authority.units)do if T.Kind(native.authority,u)=='bread'then target=id;break end end
 if target then break end;N.Step(native)
end
assert(target,'Real simulation must reach an actual hungry unit; never inject condition')
P.Attach(native);local state=P.State();host.StartTown(state,1280,960,1);host.Snapshot()
local frame=Codec.Decode(P.Frame(0,false));local poses,points={},{}
for id,row in pairs(frame.units)do poses[id]={position=row.position,mode=row.mode,visible=row.visible};points[id]={x=.4,y=.4}end
local at=poses[target].position
local camera={focusX=at[1],focusY=at[2],focusZ=at[3],yaw=30,pitch=32,span=20}
local before=Codec.Encode(Game.Snapshot(native.authority),1)
host.TownThoughts(poses,points,camera)
assert(#state.hud.visibleThoughts>0)
local actual=Codec.Encode(state.hud.visibleThoughts,1)
state.camera={WorldToScreenPoint=function()return{x=.4,y=.4}end}
T.Update(state,poses)
assert(actual==Codec.Encode(state.hud.visibleThoughts,1),'Must retain original priority/overlap/cap/positions')
assert(before==Codec.Encode(Game.Snapshot(native.authority),1))
-- Source modal handling hides the actual bubbles rather than leaving stale markers.
state.hud.modal='test-dialog';host.TownThoughts(poses,points,camera);assert(#state.hud.visibleThoughts==0)
for _,item in ipairs(state.hud.thoughtPool)do assert(not item.visible)end
print('Original thought marker PASS: actual hunger from normal simulation, original Kind/priority/overlap/cap/bubble tree, modal hides stale markers; authority unchanged')
