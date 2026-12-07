-- SPDX-License-Identifier: AGPL-3.0-only
-- Frozen source and generated authority bundle run in separate Lua 5.4 processes.
-- Formal probes never inject units, supplies, completion flags or difficulty changes.
local legacy,source,backend,case,out=assert(arg[1]),assert(arg[2]),assert(arg[3]),assert(arg[4]),assert(arg[5])
package.path=legacy..'/scripts/?.lua;'..source..'/tests/kam-systems-v2/?.lua;'..package.path
cjson=dofile(source..'/tests/campaign-v1/json.lua')
cache={Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
 GetFile=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return nil end;return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}end}
if backend=='bundle'then dofile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt')end
local Codec=require('platform.Codec');local Native=require('scheme1.NativeSession');local Game=require('sim.Game')
local function write(path,bytes)local f=assert(io.open(path,'wb'));f:write(bytes);f:close()end
local function snapshot(s)return{world=Game.Snapshot(s.authority),actors=Codec.Clone(s.actors),cargo=Codec.Clone(s.cargo)}end
local function check(s)local ok,why=Native.Check(s);assert(ok,table.concat(why,';'))end
local function save(s,label)check(s);write(out..'/'..label..'.json',Codec.Encode(snapshot(s),7))end
if case=='mechanics'then
 local suites={'Economy','Terrain','Enemy','Traffic','NativePlay'};local failures={};local passed=0
 for _,name in ipairs(suites)do
  local loaded,cases=xpcall(function()return dofile(source..'/tests/kam-systems-v2/'..name..'.lua')end,debug.traceback)
  if not loaded then failures[#failures+1]={name=name,error=cases}
  else for _,test in ipairs(cases)do
   local ok,why=xpcall(test[2],debug.traceback)
   print((ok and'PASS 'or'FAIL ')..name..'.'..test[1]);io.stdout:flush()
   if ok then passed=passed+1 else failures[#failures+1]={name=name..'.'..test[1],error=why}end
  end end
 end
 write(out..'/result.json',cjson.encode({passed=passed,failures=failures,scope='original focused mechanics fixtures; injected initial fixture state, not formal victory proof'}))
 assert(#failures==0,'mechanics failures: '..#failures);return
end
if case=='nativegenerations'then
 -- Substitute file handles only: original generation selection, codec and validation stay unchanged.
 local files={};FILE_READ='read';FILE_WRITE='write'
 File=function(name,mode)
  local exists=files[name]~=nil
  return{IsOpen=function()return mode==FILE_WRITE or exists end,ReadString=function()return files[name]end,
   WriteString=function(_,bytes)files[name]=bytes end,Flush=function()end,Close=function()end}
 end
 local Save=require('scheme1.NativeSave');local results={}
 for _,scenario in ipairs({'peace-normal','conquest-novice','conquest-normal','conquest-master','tutorial-novice'})do
  files={};local mode,difficulty=scenario:match('^(%a+)%-(%a+)$');local s=Native.New({mode=mode,difficulty=difficulty,seed=17})
  assert(Save.Write(s));for _=1,25 do assert(Native.Step(s))end;assert(Save.Write(s));Native.Close(s)
  local restored=assert(Save.Read());assert(restored.authority.tick==25);Native.Close(restored)
  files[Save.prefix..'2.json']='truncated newer generation'
  restored=assert(Save.Read());assert(restored.authority.tick==0);save(restored,scenario..'-fallback')
  assert(Save.Write(restored));Native.Close(restored)
  restored=assert(Save.Read());assert(restored.authority.tick==0);Native.Close(restored)
  files[Save.prefix..'1.json']='broken one';files[Save.prefix..'2.json']='broken two'
  local unavailable,_,reason=Save.Read();assert(not unavailable and reason=='invalid')
  s=Native.New({mode=mode,difficulty=difficulty,seed=17});assert(not Save.Write(s));Native.Close(s)
  assert(files[Save.prefix..'1.json']=='broken one'and files[Save.prefix..'2.json']=='broken two')
  results[#results+1]={scenario=scenario,latestTick=25,fallbackTick=0,damagedGenerationRepaired=true,bothInvalidRetained=true}
 end
 write(out..'/result.json',cjson.encode({cases=results,scope='original NativeSave alternating generations and corruption recovery; in-memory file handles only'}));return
end
if case=='review300' then
 -- The original bundled reader enforces checkpoint/mode/240 civilians + 60 military.
 if backend=='bundle'then local f=assert(io.open(legacy..'/assets/saves/peace-population-300.json','rb'));__mk_files['saves/peace-population-300.json']=f:read('*a');f:close()end
 local s,why=require('game.Persistence').ReadPeace300Review();assert(s,why);assert(s.bundledReview)
 local metrics=Codec.Clone(s.authority.campaign.metrics);local start=s.authority.tick
 save(s,'review300-start')
 assert(not require('game.Persistence').Write(s,'quick'),'review must not overwrite personal slots')
 for _=1,100 do assert(Native.Step(s))end
 save(s,'review300-end');local alive,buildings=0,0
 for _,u in pairs(s.authority.units)do if u.alive and(u.team or'player')=='player'then alive=alive+1 end end
 for _,b in pairs(s.authority.buildings)do if(b.team or'player')=='player'and b.state~='destroyed'then buildings=buildings+1 end end
 local after=s.authority.campaign.metrics
 write(out..'/result.json',cjson.encode({startTick=start,endTick=s.authority.tick,population=alive,buildings=buildings,civilianLosses=after.civilianLosses,militaryLosses=after.militaryLosses,newDeaths=(after.civilianLosses-metrics.civilianLosses)+(after.militaryLosses-metrics.militaryLosses),zeroDeathHonorGranted=false,scope='100 source ticks of historical demonstration save; not formal 300 zero-death challenge or stability acceptance'}))
 Native.Close(s);return
end
local mode,difficulty=case:match('^([%a]+)%-([%a]+)$');assert(mode)
local s=Native.New({mode=mode,difficulty=difficulty,seed=17});check(s)
local resolvedDifficulty=mode=='peace'and'normal'or mode=='tutorial'and'novice'or difficulty
assert(s.authority.campaign.mode==mode and s.authority.difficulty==resolvedDifficulty)
save(s,'tick0')
-- Exercise the actual NativeSession.Command adapter without changing opening stock.
local school,bank,store
for _,b in pairs(s.authority.buildings)do if(b.team or'player')=='player'then if b.type=='htSchool'then school=b elseif b.type=='htMoneyHouse'then bank=b elseif b.type=='htStore'then store=b end end end
local before=Codec.Clone(store.inventory)
assert(Native.Command(s,'recruit',{buildingId=school.id,unitType='utCarpenter'}))
assert(Native.Command(s,'sell',{buildingId=bank.id,ware='wtStone',count=1}))
assert(Codec.Exact(before,store.inventory),'commands must reserve/deliver, never debit store instantly')
assert(not Native.SourceCommand(s,{kind='madeUpCommand'}));assert(not Native.SourceCommand(s,{kind='planBuilding',houseType='htMarket',x=1,y=1}))
assert(not Native.Command(s,'recruit',{unitType='missing-unit'}))
for _=1,25 do assert(Native.Step(s))end
save(s,'tick25')
-- Both original exact-1 and exact-2 formats must preserve full NativeSession continuation.
local data=snapshot(s);local expected
for generation=1,2 do
 local encoded=generation==1 and Codec.EncodeLegacy(data,7)or Codec.Encode(data,7)
 local decoded=Codec.Decode(encoded);assert(Codec.Exact(data,decoded),'codec type/key/number loss')
 Native.Close(s);s=Native.Attach(assert(Game.Restore(decoded.world)),decoded.actors,decoded.cargo)
 for _=1,5 do assert(Native.Step(s))end
 local actual=snapshot(s)
 if expected then assert(Codec.Exact(expected,actual),'exact1/exact2 continuation diverged')else expected=actual end
 save(s,'continued-exact'..generation)
end
write(out..'/result.json',cjson.encode({mode=mode,requestedDifficulty=difficulty,resolvedDifficulty=resolvedDifficulty,seed=17,ticks=30,codecFormats={'exact1','exact2'},scope='formal opening + legal queued recruitment/sale + negative commands + exact-format continuation; no victory claim'}))
Native.Close(s)
