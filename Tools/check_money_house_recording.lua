-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/presentation_adapter.lua'))();assert(loadfile('Tools/spatial_math.lua'))()
local function read(p)local f=assert(io.open(p,'rb'));local b=f:read('a');f:close();return b end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local Rooms=assert(loadfile('Tools/room_recording.lua'))();Rooms.Configure(SDK)
local M=assert(loadfile('Tools/money_house_recording.lua'))();M.Configure(SDK,cjson.decode(read('.local-fixtures/money-house-data.json')))
local N=require('scheme1.NativeSession');local Game=require('sim.Game');local G=require('reborn.Game');local Codec=require('platform.Codec');local W=require('scheme1.World')
__mk_files['saves/peace-population-300.json']=read('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json');local n=assert(require('game.Persistence').ReadPeace300Review())
local id=4;assert(n.authority.buildings[id].type=='htMoneyHouse');local state={native=n,world=n.view,time=n.authority.tick*G.stepSeconds,options={releaseGame=true},buildings={}}
for key,b in pairs(n.view.buildings)do state.buildings[key]={building=b,definition=W.Definition(b)}end
Rooms.BeforeActors(state);assert(next(M.Update(state,Rooms.Views()).houses)==nil,'Existing history must not fabricate new exchanges')
local count=#n.authority.events;local ok,why=N.Command(n,'buy',{buildingId=id,ware='wtFish',count=1});assert(ok,why)
local event
for step=1,180 do
 N.Step(n);for i=count+1,#n.authority.events do local e=n.authority.events[i];if e.kind=='resourceBought'and e.buildingId==id and e.ware=='wtFish'then event=e;break end end
 if event then break end
end
assert(event,'Legal funded purchase never reached original resourceBought event')
state.time=n.authority.tick*G.stepSeconds;Rooms.BeforeActors(state)
local function authority()return Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},1)end
local before=authority();local first=M.Update(state,Rooms.Views());assert(before==authority())
local view=assert(M.Views()[id]);assert(view.source.active and view.source.active.kind=='resourceBought')
local phases={};local start=view.source.started;local duration=view.source.duration
-- Dense isolated presentation evaluation on the actual event/inventory; no fake
-- stock, costs, events or rules are introduced. Gameplay time/contact still need capture.
for i=0,100 do
 state.time=start+duration*i/101;local frame=M.Update(state,Rooms.Views());local row=assert(frame.houses[tostring(id)]);phases[row.phase]=true
 if row.held then
  local post=M.AfterBones({[tostring(id)]={position={10,3,12},rotationXYZW={0,0,0,1}}});local tray=view.source.tray
  assert(math.abs(tray.worldPosition.x-10)<.00001 and math.abs(tray.worldPosition.y-3)<.00001)
  assert(post.houses[tostring(id)].held)
 end
end
for _,phase in ipairs({'exchange','toShelf','retrieve','carry','offer','handover'})do assert(phases[phase],'Original cashier phase missing '..phase)end
assert(before==authority(),'Cashier animation changed stock/ledger or people')
-- Original false-visible branch advances the queue without drawing it.
view.room.nearLoaded=false;Rooms.Views()[id].nearLoaded=false;state.time=start+duration+.01;M.Update(state,Rooms.Views());assert(not view.source.active)
assert(before==authority());local valid,errors=N.Check(n);assert(valid,table.concat(errors,'; '))
print('Original money-house recording PASS: real legal funded purchase/resourceBought; original cashier/route/physical tray phases and CargoSocket Attach, false-visible completion; authority exact during visual sampling; isolated presentation timeline, live contact capture pending')
