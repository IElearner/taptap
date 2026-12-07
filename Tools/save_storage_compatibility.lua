-- SPDX-License-Identifier: AGPL-3.0-only
-- New0 player run + exact modern save/read + explicit synthetic legacy-layout fixture.
local legacy,source,adapterPath,output=assert(arg[1]),assert(arg[2]),assert(arg[3]),assert(arg[4]);package.path=legacy..'/scripts/?.lua;'..package.path
cjson=dofile(source..'/tests/campaign-v1/json.lua')
cache={Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
GetFile=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return nil end;return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}end}
local Native=require('scheme1.NativeSession');local Game=require('sim.Game');local Save=require('scheme1.NativeSave');local Codec=require('platform.Codec');local Interior=require('scheme1.NativeInterior');local W=require('scheme1.World')
local function snapshot(s)return{world=Game.Snapshot(s.authority),actors=Codec.Clone(s.actors),cargo=Codec.Clone(s.cargo)}end
local function new113()
 local s=Native.New({mode='peace',difficulty='normal',seed=17});assert(s.authority.tick==0)
 assert(Native.SourceCommand(s,{kind='queueUnit',buildingId=2,unitType='utSerf'}))
 for _=1,113 do assert(Native.Step(s))end
 return s
end
local baseline=new113();local original=snapshot(baseline);Native.Close(baseline)
local restore=Interior.RestoreSlots;local adapter=dofile(adapterPath);assert(adapter.InstallWarehouseDoorMarker());assert(not adapter.InstallWarehouseDoorMarker());assert(Interior.RestoreSlots==restore)
local modern=new113();local actual=snapshot(modern);local comparison=Codec.Clone(actual.actors);local added={}
for uid,a in pairs(comparison)do
 local old=original.actors[uid]
 if a.warehouseDoorVersion~=nil and(old and old.warehouseDoorVersion)==nil then added[#added+1]={actorId=uid,field='warehouseDoorVersion',after=a.warehouseDoorVersion};a.warehouseDoorVersion=nil end
end
local markerOnlyDifference=#added>0 and Codec.Exact(original.actors,comparison)and Codec.Exact(original.world,actual.world)and Codec.Exact(original.cargo,actual.cargo)
local id=added[1].actorId;assert(actual.actors[id].path and actual.actors[id].index and actual.actors[id].traversal)
local slots={};FILE_READ='rb';FILE_WRITE='wb';File=function(name,mode)return{IsOpen=function()return mode==FILE_WRITE or slots[name]~=nil end,ReadString=function()return slots[name]end,WriteString=function(_,bytes)slots[name]=bytes end,Flush=function()end,Close=function()end}end
assert(Save.Write(modern));assert(Save.Write(modern));local loaded=assert(Save.Read());local saved=snapshot(loaded);local navIncrement=saved.world.navigationRevision==actual.world.navigationRevision+1;saved.world.navigationRevision=actual.world.navigationRevision
local modernReadExact=Codec.Exact(actual,saved);local generations={}
for name,bytes in pairs(slots)do local d,g=Codec.Decode(bytes);generations[#generations+1]={slot=name,generation=g,bytes=#bytes,worldActorsCargoExact=Codec.Exact(d.world,actual.world)and Codec.Exact(d.actors,actual.actors)and Codec.Exact(d.cargo,actual.cargo)}end
table.sort(generations,function(a,b)return a.generation<b.generation end)
local restoreReference=Native.Attach(assert(Game.Restore(actual.world)),Codec.Clone(actual.actors),Codec.Clone(actual.cargo))
local door=W.Definition(modern.view.buildings[actual.actors[id].house]).anchors.door
-- This is a clearly labelled compatibility fixture, never a formal start or a
-- claim that a contemporary actor naturally contained historical coordinates.
local old=Codec.Clone(actual);old.actors[id].warehouseDoorVersion=nil;old.actors[id].point={-5.6,.09,4.2};old.actors[id].queue[1].at={-5.6,.09,4.2}
local direct={authority=modern.authority,view=modern.view,actors=Codec.Clone(old.actors),cargo=Codec.Clone(old.cargo)};restore(direct,modern.authority.units[id])
for slot=1,2 do slots[Save.prefix..slot..'.json']=Codec.Encode({domain='original-sim-3d-normal-v1',world=old.world,actors=old.actors,cargo=old.cargo},slot)end
local legacyLoaded=assert(Save.Read());local legacyActor=legacyLoaded.actors[id];local oldCompatibilityPreserved=legacyActor.warehouseDoorVersion==1 and legacyActor.path==nil and legacyActor.index==nil and legacyActor.traversal==nil and Codec.Exact(legacyActor.point,door)and Codec.Exact(legacyActor,direct.actors[id])
for _=1,250 do assert(Native.Step(modern));assert(Native.Step(loaded));assert(Native.Step(restoreReference))end
local continuationA,continuationB=snapshot(modern),snapshot(loaded);continuationB.world.navigationRevision=continuationA.world.navigationRevision
local differences={};local function diff(a,b,path)
 if #differences>=20 then return end
 if type(a)~=type(b)then differences[#differences+1]={path=path,beforeType=type(a),afterType=type(b)};return end
 if type(a)~='table'then if not Codec.Exact(a,b)then differences[#differences+1]={path=path,before=a,after=b}end;return end
 local keys={};for k in pairs(a)do keys[k]=true end;for k in pairs(b)do keys[k]=true end;for k in pairs(keys)do diff(a[k],b[k],path..'.'..tostring(k));if #differences>=20 then break end end
 end
 local originalRestoreContinuationExact=Codec.Exact(snapshot(restoreReference),snapshot(loaded));local continuationExact=Codec.Exact(continuationA,continuationB);if not continuationExact then diff(continuationA,continuationB,'state')end;local valid,errors=Native.Check(loaded)
local report={schema='storage-compatibility-marker-1',fromNativeNewTick0=true,formalChallengeInputUsed=false,frozenSourceChanged=false,gameplayRulesChanged=false,codecCapacityChanged=false,originalCodecMaxPayloadBytes=Codec.maxPayloadBytes,actualSnapshotTick=113,actorId=id,modernActorEntryPoints={'scheme1.NativeInterior.Ready','scheme1.NativeInterior.Hydrate'},restoreSlotsFunctionUnchanged=Interior.RestoreSlots==restore,onlyIntentionalOriginalOracleDifferences=added,allOtherOriginalWorldActorsCargoFieldsExact=markerOnlyDifference,modernGenerations=generations,modernSaveReadWorldActorsCargoExactExceptDerivedNavigationRevision=modernReadExact,modernSaveReadNavigationRevisionIncrementOnly=navIncrement,modernPathIndexTraversalPreserved=saved.actors[id].path~=nil and saved.actors[id].index~=nil and saved.actors[id].traversal~=nil,continuedOriginalRestoreReferenceWholeWorldActorsCargoExact=originalRestoreContinuationExact,uninterruptedComparisonLimitation='Original Game.Restore invalidates navigationRevision and regenerates revision-bearing _pathTarget/_sourceRouteToken values. All raw differences are retained here; no field is silently excluded.',continuationDifferences=differences,continuedActualTicks=250,continuedToTick=loaded.authority.tick,continuedWholeWorldActorsCargoExactExceptDerivedNavigationRevision=continuationExact,nativeCheckPassed=valid,nativeCheckErrors=errors,legacyFixture={syntheticLegacyLayout=true,sourceOfWorldAndActor='same actual tick113 run',onlyFixtureChanges={'remove warehouseDoorVersion','put actor.point and first queue.at at authentic old threshold[-5.6,.09,4.2]'},actualCurrentDoor=door,oldReadStillMigrates=oldCompatibilityPreserved,oldReadActor=legacyActor},oracleRegenerationRequired='Any golden/original oracle serializing newly created htStore actors now intentionally gains warehouseDoorVersion=1. Regenerate with this explicitly installed adapter on both sides; do not silently ignore it. Frozen unadapted baseline and bug reproducer remain unchanged.'}
report.passed=markerOnlyDifference and modernReadExact and navIncrement and originalRestoreContinuationExact and valid and oldCompatibilityPreserved and report.restoreSlotsFunctionUnchanged and report.modernPathIndexTraversalPreserved
for _,g in ipairs(generations)do report.passed=report.passed and g.worldActorsCargoExact end
local f=assert(io.open(output,'wb'));f:write(cjson.encode(report));f:close();print(report.passed,id,modernReadExact,oldCompatibilityPreserved,continuationExact);assert(report.passed)
