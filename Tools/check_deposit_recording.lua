-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local function read(path)local f=assert(io.open(path,'rb'));local text=f:read('a');f:close();return text end
local function write(path,text)local f=assert(io.open(path,'wb'));f:write(text);f:close()end
local adapter=assert(loadfile('Tools/deposit_recording.lua'))()
adapter.Configure(cjson.decode(read('.local-fixtures/deposit-recording-data.json')))
local Native=require('scheme1.NativeSession');local Game=require('sim.Game');local Codec=require('platform.Codec')
local session=Native.New{mode='peace',difficulty='normal',seed=17}
local before=Codec.Encode({world=Game.Snapshot(session.authority),actors=session.actors,cargo=session.cargo},7)
local frame=Codec.Decode(adapter.Frame(session.view));local geometry=adapter.Geometry()
assert(before==Codec.Encode({world=Game.Snapshot(session.authority),actors=session.actors,cargo=session.cargo},7),'Presentation changed authority')
local models=0;for _ in pairs(frame.models)do models=models+1 end
local deposits=0;for _ in pairs(frame.audit.deposits)do deposits=deposits+1 end
write('.local-fixtures/formal-deposits-seed17.exact2.json',Codec.Encode(frame,1));write('.local-fixtures/formal-deposits-seed17.mkg',geometry)
print('Formal environment:',models,'static models,',deposits,'visible geological resources,',#geometry,'geometry bytes; authority unchanged')
assert(adapter.Frame(session.view));assert(#adapter.Geometry()==8,'Unchanged draw stream must be empty')
__mk_files['saves/peace-population-300.json']=read('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json')
local review,why=require('game.Persistence').ReadPeace300Review();assert(review,why)
local reviewBefore=Codec.Encode({world=Game.Snapshot(review.authority),actors=review.actors,cargo=review.cargo},7)
local reviewFrame=Codec.Decode(adapter.Frame(review.view));local reviewGeometry=adapter.Geometry()
assert(reviewBefore==Codec.Encode({world=Game.Snapshot(review.authority),actors=review.actors,cargo=review.cargo},7),'Review presentation changed authority')
local n,d=0,0;for _ in pairs(reviewFrame.models)do n=n+1 end;for _ in pairs(reviewFrame.audit.deposits)do d=d+1 end
write('.local-fixtures/review-deposits.exact2.json',Codec.Encode(reviewFrame,1));write('.local-fixtures/review-deposits.mkg',reviewGeometry)
print('Original review:',n,'models,',d,'deposit views,',#reviewGeometry,'geometry bytes; authority unchanged')
assert(adapter.Frame(review.view));assert(#adapter.Geometry()==8,'Unchanged review geometry must not be retransmitted')
adapter.Reset();assert(adapter.Frame(review.view));local rebuilt=adapter.Geometry()
assert(#rebuilt>8,'Replacing renderer for same world must republish full geometry')
assert(reviewBefore==Codec.Encode({world=Game.Snapshot(review.authority),actors=review.actors,cargo=review.cargo},7),'Publication reset changed authority')
assert(adapter.Frame(review.view));assert(#adapter.Geometry()==8,'Rebuilt renderer must resume delta publication')
-- Isolated presentation fixture: bridge state is created by the original bridge
-- function. It is not used as a formal gameplay resource/progression proof.
local fixture={nativeFlow=true,width=32,height=32,seed=17,resources={},buildings={},fields={},roads={},bridges={},terrain={},
 spatial={buildings={},blocked={},roads={}},roadRevision=0}
for y=1,32 do for x=1,32 do fixture.terrain[x..','..y]='grass'end end
for x=12,14 do fixture.terrain[x..',10']='water'end
local bridge,reason=require('reborn.Bridges').AddCrossing(fixture,'EW',10,13);assert(bridge,reason);assert(require('reborn.Bridges').Check(fixture))
fixture.roads['5,5']={x=5,y=5,state='building',buildPhase=2,inventory={wtStone=1,wtTimber=1}}
fixture.roadRevision=fixture.roadRevision+1
local fixtureBefore=Codec.Encode(fixture,7)
local workFrame=Codec.Decode(adapter.Frame(fixture));local workGeometry=adapter.Geometry()
assert(fixtureBefore==Codec.Encode(fixture,7),'Road/bridge recording changed presentation fixture')
local workModels,bridgeCells=0,0;for _ in pairs(workFrame.models)do workModels=workModels+1 end
for _,r in pairs(workFrame.audit.roads)do if r.bridge then bridgeCells=bridgeCells+1 end end
assert(bridgeCells==5,'Original bridge should include five deck parcels');assert(workModels==2,'Delivered original stone/plank should remain visible')
assert(workFrame.audit.roads['5,5'].phase==2)
write('.local-fixtures/bridge-roadwork.exact2.json',Codec.Encode(workFrame,1));write('.local-fixtures/bridge-roadwork.mkg',workGeometry)
assert(adapter.Frame(fixture));assert(#adapter.Geometry()==8)
write('Docs/validation/deposit-recording.json',cjson.encode{schema='merchant-knights-deposit-recording-1',formalVisibleDeposits=deposits,reviewVisibleDeposits=d,
 reviewStaticModels=n,reviewGeometryBytes=#reviewGeometry,originalBridgeCells=bridgeCells,roadworkDeliveredModels=workModels,
 roadworkPhase=2,bridgeRoadworkGeometryBytes=#workGeometry,unchangedFramesHaveEmptyGeometry=true,sameWorldRendererRebuildPublishesFullGeometry=true,authorityUnchanged=true,
 fixtureUsesOriginalBridgeCreator=true,fixtureIsGameplayAcceptance=false,unityVerified=false})
print('Original bridge/roadwork:',bridgeCells,'bridge cells,',workModels,'delivered models,',#workGeometry,'geometry bytes; fixture unchanged')
