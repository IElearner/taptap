-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local host=assert(loadfile('Tools/frontend_adapter.lua'))()
local P=assert(loadfile('Tools/presentation_adapter.lua'))()
__mk_graphics=assert(loadfile('Tools/graphics_recording.lua'))()
assert(loadfile('Tools/interface_adapter.lua'))()(host)
local N=require('scheme1.NativeSession');local T=require('game.UnitThoughts');local Codec=require('platform.Codec');local Game=require('sim.Game')
local file=assert(io.open('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json','rb'));__mk_files['saves/peace-population-300.json']=file:read('*a');file:close()
local native=assert(require('game.Persistence').ReadPeace300Review())
P.Attach(native);local state=P.State();host.StartTown(state,1280,960,1);host.Snapshot()
local frame=Codec.Decode(P.Frame(0,false));local poses,points={},{};local target
for id,row in pairs(frame.units)do
 poses[id]={position=row.position,mode=row.mode,visible=row.visible};points[id]={x=.4,y=.4}
 if row.visible~=false and row.mode~='dine'and T.Kind(native.authority,native.authority.units[id])=='bread'then target=id end
end
assert(target,'Adopted real checkpoint must contain an actual visible hungry unit')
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
print('Original thought marker PASS: actual hunger from adopted save, original Kind/priority/overlap/cap/bubble tree, modal hides stale markers; authority unchanged')
