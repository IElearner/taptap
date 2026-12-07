-- SPDX-License-Identifier: AGPL-3.0-only
-- Independent frozen-source comparison after the real renderer exits.
local directory=assert(arg[1],'Pass the player capture output directory')
local legacy='../LegacyPrivate/LegacyPublish'
package.path=legacy..'/scripts/?.lua;'..package.path
cjson=dofile('../LegacyPrivate/BackupBundle/LegacySource/tests/campaign-v1/json.lua')
cache={Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return false end;f:close();return true end,
 GetFile=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return end;return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}end}
local function read(path)local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local result=cjson.decode(read(directory..'/result.json'));assert(result.renderCapturePassed and result.ordinarySkinRefresh)
dofile('Tools/gameplay_combat_camp_compatibility.lua').Install(legacy..'/scripts/sim/Combat.lua')
local Codec=require('platform.Codec');local Native=require('scheme1.NativeSession');local Game=require('sim.Game')
-- The only intentional source repairs are separately reproduced and audited.
-- Apply the same explicit storage marker; no actor fields are ignored.
dofile('Tools/storage_compatibility.lua').InstallWarehouseDoorMarker()
Codec.maxPayloadBytes=256*1024*1024
local opening=Native.New{mode='peace',difficulty='normal',seed=17};Native.Close(opening)
local s
if result.qaSnapshotProvided then
 local d=Codec.Decode(read(directory..'/qa-input-snapshot.exact2.json'));local w,why=Game.Restore(d.world);assert(w,why);s=Native.Attach(w,d.actors,d.cargo)
else s=assert(require('game.Persistence').ReadPeace300Review())end
s.authority.speed=2
for _=1,result.finalTick-result.initialTick do assert(Native.Step(s))end
local expected={world=Game.Snapshot(s.authority),actors=s.actors,cargo=s.cargo}
local actual=Codec.Decode(read(directory..'/final-snapshot.exact2.json'))
local same=Codec.Exact(expected,actual);result.sourceStateExact=not not same;result.externalSourceComparisonPending=false;result.passed=not not same;result.auditedStorageCompatibilityActive=true;result.auditedAnnexedPlayerCombatCompatibilityActive=true
local f=assert(io.open(directory..'/result.json','wb'));f:write(cjson.encode(result));f:close()
assert(same,'Rendered player state differs from the independent frozen source')
print('PLAYER_VISUAL_SOURCE_STATE_PASS '..(result.finalTick-result.initialTick)..' original ticks')
