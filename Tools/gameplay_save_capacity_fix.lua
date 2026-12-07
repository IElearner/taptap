-- SPDX-License-Identifier: AGPL-3.0-only
-- Independent regression of the authorized public 256MiB configuration repair.
-- No frozen source, game rule, state value or history entry is modified.
local legacy,source,inputPath,saveDir,output=assert(arg[1]),assert(arg[2]),assert(arg[3]),assert(arg[4]),assert(arg[5])
package.path=legacy..'/scripts/?.lua;'..package.path;cjson=dofile(source..'/tests/campaign-v1/json.lua')
cache={Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
GetFile=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return nil end;return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}end}
local Codec=require('platform.Codec');local Game=require('sim.Game');local Native=require('scheme1.NativeSession');local Save=require('scheme1.NativeSave')
local defaultLimit=Codec.maxPayloadBytes;assert(defaultLimit==64*1024*1024,'original source baseline configuration changed')
local f=assert(io.open(inputPath,'rb'));local raw=f:read('*a');f:close();local defaultOkay=pcall(Codec.Decode,raw);assert(not defaultOkay and #raw>defaultLimit)
-- This is the only configuration change. The default/frozen module file stays untouched.
Codec.maxPayloadBytes=256*1024*1024
local data,generation=Codec.Decode(raw);assert(Codec.Encode(data,generation)==raw,'original repaired codec did not roundtrip exact input bytes')
local function snapshot(s)return{world=Game.Snapshot(s.authority),actors=Codec.Clone(s.actors),cargo=Codec.Clone(s.cargo)}end
local function count(t)local n=0;for _ in pairs(t or{})do n=n+1 end;return n end
local function counts(s)return{events=count(s.authority.events),deliveries=count(s.authority.deliveries),units=count(s.authority.units),actors=count(s.actors),cargo=count(s.cargo),buildings=count(s.authority.buildings)}end
-- NativeSave consumes precisely these three actual snapshot components. No
-- initial Restore/Attach normalization is hidden before the save/read check.
local active={authority=data.world,actors=data.actors,cargo=data.cargo};local valid,errors=Native.Check(active);assert(valid,table.concat(errors,';'))
local beforeCounts=counts(active);local writes={};FILE_READ='rb';FILE_WRITE='wb'
File=function(name,mode)
 local handle=io.open(saveDir..'/'..name,mode)
 return{IsOpen=function()return handle~=nil end,ReadString=function()return handle:read('*a')end,WriteString=function(_,bytes)writes[name]=#bytes;return assert(handle:write(bytes))end,Flush=function()return assert(handle:flush())end,Close=function()if handle then return assert(handle:close())end end}
end
local first,firstWhy=Save.Write(active);assert(first,firstWhy)
local second,secondWhy=Save.Write(active);assert(second,secondWhy)
local loaded=assert(Save.Read());local actual,after=snapshot(active),snapshot(loaded)
local navigationBefore,navigationAfter=actual.world.navigationRevision,after.world.navigationRevision
local navigationDerivedOnly=navigationAfter==navigationBefore+1
-- Normalize only the known derived revision in the COMPARISON COPY.
after.world.navigationRevision=navigationBefore
local exactWorld=Codec.Exact(actual.world,after.world);local exactActors=Codec.Exact(actual.actors,after.actors);local exactCargo=Codec.Exact(actual.cargo,after.cargo)
local differences={}
local function diff(a,b,path)
 if #differences>=24 then return end
 if type(a)~=type(b)then differences[#differences+1]={path=path,beforeType=type(a),afterType=type(b)};return end
 if type(a)~='table'then if not Codec.Exact(a,b)then differences[#differences+1]={path=path,before=a,after=b}end;return end
 local keys={};for k in pairs(a)do keys[k]=true end;for k in pairs(b)do keys[k]=true end
 for k in pairs(keys)do diff(a[k],b[k],path..'.'..tostring(k));if #differences>=24 then return end end
end
if not exactWorld then diff(actual.world,after.world,'world')end
if not exactActors then diff(actual.actors,after.actors,'actors')end
if not exactCargo then diff(actual.cargo,after.cargo,'cargo')end
local slotProof={};for name,bytes in pairs(writes)do
 local handle=assert(io.open(saveDir..'/'..name,'rb'));local payload=handle:read('*a');handle:close();local saved,g=Codec.Decode(payload)
 slotProof[#slotProof+1]={slot=name,bytes=bytes,generation=g,domain=saved.domain,worldExact=Codec.Exact(saved.world,data.world),actorsExact=Codec.Exact(saved.actors,data.actors),cargoExact=Codec.Exact(saved.cargo,data.cargo)}
end;table.sort(slotProof,function(a,b)return a.generation<b.generation end)
local readCounts=counts(loaded)
local slotExact=true;for _,slot in ipairs(slotProof)do slotExact=slotExact and slot.worldExact and slot.actorsExact and slot.cargoExact end
local reference=Native.Attach(assert(Game.Restore(actual.world)),Codec.Clone(actual.actors),Codec.Clone(actual.cargo))
local ticks=250;local fromTick=loaded.authority.tick
for _=1,ticks do
 local beforeA,beforeB=reference.authority.tick,loaded.authority.tick
 assert(Native.Step(reference)and reference.authority.tick==beforeA+1)
 assert(Native.Step(loaded)and loaded.authority.tick==beforeB+1)
end
local continuedExact=Codec.Exact(snapshot(reference),snapshot(loaded));local loadedValid,loadedErrors=Native.Check(loaded)
local oversize=string.rep(' ',Codec.maxPayloadBytes+1);local boundaryOkay,boundaryWhy=pcall(Codec.Decode,oversize);oversize=nil;collectgarbage('collect')
local boundRejected=not boundaryOkay and tostring(boundaryWhy):find('invalid save size',1,true)~=nil
local report={scope='independent actual-snapshot storage regression; never used as formal authority input',tick=fromTick,default64MiBDecodeAccepted=defaultOkay,configuredMaxPayloadBytes=Codec.maxPayloadBytes,defaultMaxPayloadBytes=defaultLimit,inputBytes=#raw,originalCodecInputRoundtripByteExact=true,onlyPublicConfigurationChanged=true,frozenSourceChanged=false,rulesChanged=false,historyPruned=false,originalDefaultFailureRetained=true,firstNativeSave=first,secondNativeSave=second,slots=slotProof,beforeCounts=beforeCounts,afterReadCounts=readCounts,afterContinuationCounts=counts(loaded),nativeCheckBefore=valid,nativeCheckAfter=loadedValid,nativeCheckErrors=loadedErrors,navigationBefore=navigationBefore,navigationAfter=navigationAfter,navigationDerivedRevisionOnly=navigationDerivedOnly,worldExactExceptDerivedNavigation=exactWorld,actorsExact=exactActors,cargoExact=exactCargo,firstDifferences=differences,continuedTicks=ticks,continuedFromTick=fromTick,continuedToTick=loaded.authority.tick,continuationReference='independent original Game.Restore of the same actual state',continuedWorldActorsCargoExact=continuedExact,rejects256MiBPlusOne=boundRejected}
report.capacityRepairPassed=first and second and slotExact and #slotProof==2 and slotProof[1].generation==1 and slotProof[2].generation==2 and boundRejected
report.fullReadbackFidelityPassed=exactWorld and exactActors and exactCargo and navigationDerivedOnly
report.continuationAfterOriginalRestorePassed=continuedExact and loadedValid
report.passed=first and second and slotExact and #slotProof==2 and slotProof[1].generation==1 and slotProof[2].generation==2 and exactWorld and exactActors and exactCargo and navigationDerivedOnly and continuedExact and loadedValid and boundRejected
local out=assert(io.open(output,'wb'));out:write(cjson.encode(report));out:close();print(cjson.encode(report));assert(report.passed,'public capacity configuration regression failed')
