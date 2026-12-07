-- SPDX-License-Identifier: AGPL-3.0-only
-- Small real New0/public-order reproduction. Never reads a formal challenge save.
local legacy,source,output=assert(arg[1]),assert(arg[2]),assert(arg[3]);package.path=legacy..'/scripts/?.lua;'..package.path
cjson=dofile(source..'/tests/campaign-v1/json.lua')
cache={Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
GetFile=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return nil end;return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}end}
local Native=require('scheme1.NativeSession');local Save=require('scheme1.NativeSave');local Codec=require('platform.Codec');local W=require('scheme1.World')
local s=Native.New({mode='peace',difficulty='normal',seed=17});assert(s.authority.tick==0)
assert(Native.SourceCommand(s,{kind='queueUnit',buildingId=2,unitType='utSerf'}))
local id,actor,door,thresholdPoints
local function former(p)return p and math.abs(p[1]+5.6)<.001 and math.abs(p[3]-4.2)<.001 end
for _=1,20000 do
 assert(Native.Step(s))
 for uid,a in pairs(s.actors)do
  local b=s.authority.buildings[a.house]
  if b and b.type=='htStore'and a.path and a.index and a.traversal then
   local old=former(a.point)and 1 or 0;for _,step in ipairs(a.queue or{})do if former(step.at)then old=old+1 end end
   if old==0 then id,actor,door,thresholdPoints=uid,Codec.Clone(a),W.Definition(s.view.buildings[b.id]).anchors.door,old;break end
  end
 end
 if id then break end
end
assert(id,'no actual moving warehouse actor observed');assert(actor.warehouseDoorVersion==nil,'fresh original row unexpectedly stamps warehouse version')
local slots={};FILE_READ='rb';FILE_WRITE='wb';File=function(name,mode)return{IsOpen=function()return mode==FILE_WRITE or slots[name]~=nil end,ReadString=function()return slots[name]end,WriteString=function(_,bytes)slots[name]=bytes end,Flush=function()end,Close=function()end}end
assert(Save.Write(s));assert(Save.Write(s));local loaded=assert(Save.Read());local after=assert(loaded.actors[id]);local generations={}
for name,bytes in pairs(slots)do local v,g=Codec.Decode(bytes);generations[#generations+1]={slot=name,generation=g,bytes=#bytes,actorSavedByteExact=Codec.Exact(v.actors[id],actor)}end
table.sort(generations,function(a,b)return a.generation<b.generation end)
local direct={authority=s.authority,view=s.view,actors={[id]=Codec.Clone(actor)},cargo=Codec.Clone(s.cargo)}
require('scheme1.NativeInterior').RestoreSlots(direct,s.authority.units[id]);local isolated=direct.actors[id]
local valid,errors=Native.Check(loaded)
local report={schema='warehouse-door-restore-minimal-repro-1',fromNativeNewTick0=true,mode='peace',difficulty='normal',seed=17,tick=s.authority.tick,onlyPlayerOrder={kind='queueUnit',buildingId=2,unitType='utSerf'},actorId=id,actorHouseType='htStore',actualCurrentDoor=door,legacyThreshold={-5.6,.09,4.2},legacyThresholdPointsInActualActor=thresholdPoints,freshActorHasWarehouseDoorVersion=actor.warehouseDoorVersion~=nil,actualBeforeActor=actor,actualAfterNativeSaveReadActor=after,isolatedAfterRestoreSlotsActor=isolated,generations=generations,sameVersionSaveReadClearedPath=actor.path~=nil and after.path==nil,sameVersionSaveReadClearedIndex=actor.index~=nil and after.index==nil,sameVersionSaveReadClearedTraversal=actor.traversal~=nil and after.traversal==nil,readStampedWarehouseDoorVersion=after.warehouseDoorVersion,isolatedRestoreSlotsClearedPath=isolated.path==nil,isolatedRestoreSlotsMatchesReadActor=Codec.Exact(isolated,after),actorPointPreserved=Codec.Exact(actor.point,after.point),nativeCheckPassed=valid,nativeCheckErrors=errors,originalCodecMaxPayloadBytes=Codec.maxPayloadBytes,sourceChanged=false,formalChallengeInputUsed=false}
report.originalBugReproduced=thresholdPoints==0 and not report.freshActorHasWarehouseDoorVersion and report.sameVersionSaveReadClearedPath and report.sameVersionSaveReadClearedIndex and report.sameVersionSaveReadClearedTraversal and report.readStampedWarehouseDoorVersion==1 and report.isolatedRestoreSlotsClearedPath and report.actorPointPreserved and valid and generations[1].actorSavedByteExact and generations[2].actorSavedByteExact
local f=assert(io.open(output,'wb'));f:write(cjson.encode(report));f:close();print(report.tick,report.actorId,report.originalBugReproduced);assert(report.originalBugReproduced)
