#!/usr/bin/env python3
"""Run the retained current-profile conquest player and strict acceptance checks.
The missing two player helpers are recovered from the checksum-verified original
zero-death launch archive; all authority modules still use today's frozen source.
"""
import argparse,hashlib,json,subprocess,tempfile,time
from pathlib import Path
G=Path(__file__).resolve().parents[1];P=G.parent;L=P/'LegacyPrivate/LegacyPublish';S=P/'LegacyPrivate/BackupBundle/LegacySource'
p=argparse.ArgumentParser();p.add_argument('--backend',choices=['source','bundle'],default='source');p.add_argument('--difficulty',choices=['novice','normal','master'],default='normal');p.add_argument('--limit',type=int,default=6000000);p.add_argument('--plan-name',default='');p.add_argument('--master-defense',action='store_true');p.add_argument('--follow-source',type=Path);a=p.parse_args();assert not a.plan_name or all(c.isalnum()or c=='-'for c in a.plan_name)
assert not a.master_defense or a.difficulty=='master'
assert not a.follow_source or a.backend=='bundle'
if a.follow_source:a.follow_source=a.follow_source.resolve()
work=Path(tempfile.mkdtemp(prefix='gameplay-conquest-formal-',dir=G/'.local-fixtures'));out=work/(a.backend+'-run');out.mkdir();(out/'save').mkdir();sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();recovered=G/'.local-fixtures/gameplay-replay300-hzfocfnp/reference-source';case=G/'.local-fixtures/gameplay-replay300-hzfocfnp/formal-peace-seed17-population300-no-deaths-v3';manifest=json.loads((case/'manifest.json').read_bytes());helpers={}
for n in ['docs/recovery/PaidArmyOrders.lua','docs/recovery/ConquestQueueEquipment12.lua']:
 f=recovered/n;assert sha(f)==manifest['sources'][n];helpers[n]={'path':str(f),'sha256':sha(f),'checksumVerifiedAgainstOriginalLaunchManifest':True}
originalDriver=S/'tests/conquest-normal-v5/Run.lua';driver=originalDriver.read_text();old=" if type(orders.pauseArmy)=='boolean' then";assert driver.count(old)==1;driver=driver.replace(old," if orders.experimentLimit~=nil then assert(type(orders.experimentLimit)=='number'and orders.experimentLimit%1==0 and orders.experimentLimit>=w.tick and orders.experimentLimit<=10000000);orders.previousExperimentLimit=settings.limit;orders.authorityChangedByHorizonControl=false;settings.limit=orders.experimentLimit end\n"+old)
openingChecks=S/'tests/conquest-normal-v5/Checks.lua';adaptedChecks=None
if a.difficulty!='normal':
 checks=openingChecks.read_text();old="local roster={12,18,35,55,80}";assert checks.count(old)==1;checks=checks.replace(old,"local rules=require('data.GameModes').Rules('conquest',CHECK_FORMAL_DIFFICULTY);local roster=rules.campGuards;local expectedEnemyCount=0;for _,n in ipairs(roster)do expectedEnemyCount=expectedEnemyCount+n end;local expectedPlayerSoldiers=0;for _,n in pairs(rules.opening.army)do expectedPlayerSoldiers=expectedPlayerSoldiers+n end")
 old="campaign.difficulty=='normal'";assert checks.count(old)==1;checks=checks.replace(old,"campaign.difficulty==CHECK_FORMAL_DIFFICULTY");old="campaign.initialEnemyCount==200";assert checks.count(old)==1;checks=checks.replace(old,"campaign.initialEnemyCount==expectedEnemyCount")
 old="friendly==0";assert checks.count(old)==1;checks=checks.replace(old,"friendly==expectedPlayerSoldiers")
 old=""" expect(s,s.alert and e.tick>=s.alert.attackAfterTick,
        'strategic attack launched before the second capture and warning period')
 expect(s,#s.captureOrder>=2 and not s.captures[e.campId] and c,'invalid attack faction')""";assert checks.count(old)==1
 checks=checks.replace(old,""" if rules.enemyPolicy=='reactive'then
  expect(s,s.alert and e.tick>=s.alert.attackAfterTick,'reactive raid launched before warning')
  expect(s,#s.captureOrder>=2 and not s.captures[e.campId] and c,'invalid reactive raid faction')
 elseif rules.enemyPolicy=='offensive'then
  expect(s,e.tick>=rules.conquestAttack.delay,'offensive raid launched before original scheduled preparation')
  expect(s,not s.captures[e.campId] and c,'invalid offensive raid faction')
 else expect(s,false,'defensive difficulty unexpectedly launched a strategic raid')end""")
 old="  expect(s,not s.alert and #s.captureOrder==2";assert checks.count(old)==1;checks=checks.replace(old,"  expect(s,rules.enemyPolicy=='reactive','non-reactive difficulty unexpectedly emitted a conquest alert')\n"+old)
 old="""  requireEvidence(s.alert and w.campaign.alertTick==s.alert.tick and w.campaign.attackAfterTick==s.alert.attackAfterTick,
                 'single alert not preserved in authority')
  local raidingContact=false
  for _,raid in pairs(s.raids) do raidingContact=raidingContact or (raid.leftCamp and raid.contactTick) end
  requireEvidence(raidingContact,'no post-alert army both traveled and fought')""";assert checks.count(old)==1
 checks=checks.replace(old,"""  local raidingContact=false
  for _,raid in pairs(s.raids)do raidingContact=raidingContact or(raid.leftCamp and raid.contactTick)end
  if rules.enemyPolicy=='defensive'then
   requireEvidence(not s.alert and not w.campaign.alertTick and next(s.raids)==nil,'defensive difficulty did not preserve its original no-alert/no-strategic-raids policy')
  elseif rules.enemyPolicy=='offensive'then
   requireEvidence(not s.alert and not w.campaign.alertTick,'offensive difficulty incorrectly used a reactive second-capture warning')
   requireEvidence(raidingContact,'original scheduled offensive army did not both travel and fight')
  else
   requireEvidence(s.alert and w.campaign.alertTick==s.alert.tick and w.campaign.attackAfterTick==s.alert.attackAfterTick,'reactive warning not preserved')
   requireEvidence(raidingContact,'reactive army did not travel and fight')
  end""")
 old="if i>2 then requireEvidence(s.raidCamps[id]";assert checks.count(old)==1;checks=checks.replace(old,"if rules.enemyPolicy=='reactive'and i>2 then requireEvidence(s.raidCamps[id]")
 adaptedChecks=work/'checks-mode-parameterized.lua';adaptedChecks.write_text(checks)
 old="difficulty='normal'";assert driver.count(old)==1;driver=driver.replace(old,"difficulty=settings.difficulty");old="initialSoldiers=0";assert driver.count(old)==1;driver=driver.replace(old,"initialSoldiers=CHECK_FORMAL_INITIAL_SOLDIERS")
adaptedPlayer=None;adaptedTactics=None
if a.master_defense:
 originalPlayer=S/'tests/conquest-normal-v5/Player.lua';text=originalPlayer.read_text()
 old=" local needs={{'utSerf',carriers},{'utFarmer',a.houses.htFarm or 0},\n  {'utBaker',(a.houses.htMill or 0)+(a.houses.htBakery or 0)}}";assert text.count(old)==1
 text=text.replace(old," local needs={{'utFarmer',a.houses.htFarm or 0},{'utBaker',(a.houses.htMill or 0)+(a.houses.htBakery or 0)},{'utSerf',carriers}}")
 old='function Player.Army(w,state)';assert text.count(old)==1;text=text.replace(old,'function Player.OriginalNormalArmy(w,state)')
 originalTactics=S/'tests/mode-difficulty-v1/Conquest.lua';tactics=originalTactics.read_text();old='local lx,ly=math.floor(leader.x+.5),math.floor(leader.y+.5)';assert tactics.count(old)==1;tactics=tactics.replace(old,'local lx,ly=35,24')
 old='if defence then return defence(staging) end';assert tactics.count(old)==2;left,sep,right=tactics.rpartition(old);tactics=left+'if defence then return defence(nil) end'+right
 adaptedTactics=work/'master-defense-conquest.lua';adaptedTactics.write_text(tactics)
 old='return Player';assert text.count(old)==1
 extra="""local masterApi,masterArmy;local masterOrders;local placements,contacts={},{}
 function Player.Army(w,state)
  masterOrders={}
  local function record(c)masterOrders[#masterOrders+1]=c;return true end
  if not masterApi then
   masterApi=assert(loadfile('tests/kam-systems-v2/Playthrough.lua'))({session={authority=w},mode='conquest',difficulty='master',record=record})
   local defence=dofile('tests/mode-difficulty-v1/FastBattle.lua')(w,masterApi,record)
   masterArmy=dofile('tests/mode-difficulty-v1/Conquest.lua')(w,masterApi,record,placements,contacts,defence)
  end
  if state.formationProof then placements[table.concat(state.formationProof.ids,',')]=state.formationProof end
  if state.formationContact then contacts[table.concat(state.formationProof.ids,',')]=true end
  masterArmy();return masterOrders
 end
 return Player"""
 text=text.replace(old,extra);adaptedPlayer=work/'master-defense-player.lua';adaptedPlayer.write_text(text)
 old='if not victoryTick and not manualArmy and w.tick%50==0 then';assert driver.count(old)==1;driver=driver.replace(old,'if not victoryTick and not manualArmy and w.tick%5==0 then')
 old=" journal()\n sample()\n while";assert driver.count(old)==1;driver=driver.replace(old," journal()\n sample()\n public({kind='sellResource',buildingId=4,ware='wtAxe',count=8},'master-defense-startup-player-order')\n public({kind='buyResource',buildingId=4,ware='wtBread',count=8},'master-defense-startup-player-order')\n while")
if a.follow_source:
 old="local exported,final";assert driver.count(old)==1
 follow="""local followSource=FOLLOW_SOURCE
 local followFile=assert(io.open(followSource..'/commands.jsonl','rb'));local followPending='';local followTape={};local followIndex=1;local followFrontier=0;local followEnd=nil
 assert(Codec.Exact(E.snapshot(session),Codec.Decode(E.read(followSource..'/initial.json'))),'bundle formal initial differs from source')
 local function sourceJson(name)
  local f=io.open(followSource..'/'..name,'rb');if not f then return end;local raw=f:read('*a');f:close();local ok,v=pcall(cjson.decode,raw);if ok then return v end
 end
 local function advanceFollowFrontier()
  followPending=followPending..(followFile:read('*a')or'')
  while true do local n=followPending:find('\\n',1,true);if not n then break end;local line=followPending:sub(1,n-1);followPending=followPending:sub(n+1);if #line>0 then followTape[#followTape+1]=cjson.decode(line)end end
  local done=sourceJson('cpu.json');local progress=sourceJson('progress.json');local result=done and sourceJson('report.json')
  if result then followEnd=result.lastTick;followFrontier=followEnd+1
  elseif progress and #followTape>0 then followFrontier=math.min(math.max(0,progress.tick-1000),followTape[#followTape].tick)end
 end
 local function followCommands()
  if w.tick>=followFrontier then advanceFollowFrontier();while w.tick>=followFrontier do os.execute('sleep 0.2');advanceFollowFrontier()end end
  if followEnd and w.tick>=followEnd then
   assert(followPending==''and followIndex-1==#followTape,'incomplete source journal replay')
   local exact=Codec.Encode(E.snapshot(session),1)==E.read(followSource..'/final.json')
   E.writeJson(dir..'/source-replay-final.json',{tick=w.tick,wholeWorldActorsCargoByteExact=exact,commandsApplied=followIndex-1,sourceCommands=#followTape,fromNativeNewTick0=true,snapshotLoadedAsInput=false});assert(exact,'bundle terminal state differs from source');return false
  end
  local row=followTape[followIndex];assert(not row or row.tick>=w.tick,'follower skipped an input tick')
  while row and row.tick==w.tick do
   public(row.command,row.source)
   -- public() records the real authority acceptance; check it independently
   -- against the source result with no rejection substitution.
   local f=io.open(dir..'/commands.jsonl','rb');streams.commands:flush();if f then f:close()end
   followIndex=followIndex+1;row=followTape[followIndex]
  end
  return true
 end
 """.replace('FOLLOW_SOURCE',json.dumps(str(a.follow_source),ensure_ascii=False))
 driver=driver.replace(old,follow+'\n'+old)
 old="  if victoryTick and w.tick>=victoryTick+settings.postVictoryTicks then break end";assert driver.count(old)==1;driver=driver.replace(old,"  if not followCommands()then break end")
 # Preserve exact public() output while exposing its actual acceptance/result.
 old=" if source=='manual' then streams.commands:flush() end\nend";assert driver.count(old)==1;driver=driver.replace(old," if source=='manual' then streams.commands:flush() end\n return ok,result\nend")
 old="   public(row.command,row.source)";assert driver.count(old)==1;driver=driver.replace(old,"   local accepted,result=public(row.command,row.source);assert((accepted==true)==row.accepted and Codec.Exact(result,row.result),'public command result differs at source row '..followIndex)")
currentDriver=work/'run.generated.lua';currentDriver.write_text(driver);bundle=G/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt';frozenBundle=work/'authority.bundle.lua';frozenBundle.write_bytes(bundle.read_bytes())
settings={'difficulty':a.difficulty,'caseDir':str(out),'projectDir':str(S),'seed':17,'limit':a.limit,'sampleInterval':1000,'smoke':False,'manualArmy':bool(a.follow_source),'manualEconomy':bool(a.follow_source),'postVictoryTicks':10000,'minimumPopulation':80}
def literal(v):
 if isinstance(v,bool):return 'true'if v else'false'
 if isinstance(v,int):return str(v)
 if isinstance(v,str):return json.dumps(v,ensure_ascii=False)
 return '{'+','.join('['+literal(k)+']='+literal(x)for k,x in v.items())+'}'
bootstrap=f'''local root={literal(str(S))};local legacy={literal(str(L))};local recovered={literal(str(recovered))}
local originalDofile,originalLoadfile=dofile,loadfile
cjson=originalDofile(root..'/tests/campaign-v1/json.lua');package.path=legacy..'/scripts/?.lua;'..package.path
cache={{Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
GetFile=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return nil end;return{{ReadString=function()return f:read('*a')end,Close=function()f:close()end}}end}}
dofile=function(path)if path:match('/Host%.lua$')then return end;if path:sub(1,6)=='tests/'then path=root..'/'..path elseif path:sub(1,14)=='docs/recovery/'then path=recovered..'/'..path end;return originalDofile(path)end
loadfile=function(path,...)if path:sub(1,6)=='tests/'then path=root..'/'..path end;return originalLoadfile(path,...)end
'''
if adaptedChecks:bootstrap+='local priorDofile=dofile;dofile=function(path)if path=="tests/conquest-normal-v5/Checks.lua"then return originalDofile('+literal(str(adaptedChecks))+')end;return priorDofile(path)end\n'
if adaptedPlayer:bootstrap+='local priorPlayerDofile=dofile;dofile=function(path)if path=="tests/conquest-normal-v5/Player.lua"then return originalDofile('+literal(str(adaptedPlayer))+')elseif path=="tests/mode-difficulty-v1/Conquest.lua"then return originalDofile('+literal(str(adaptedTactics))+')end;return priorPlayerDofile(path)end\n'
if a.backend=='bundle':bootstrap+='originalDofile('+literal(str(frozenBundle))+')\n'
bootstrap+='CHECK_FORMAL_DIFFICULTY='+literal(a.difficulty)+';CHECK_FORMAL_INITIAL_SOLDIERS=0;for _,n in pairs(require("data.GameModes").Rules("conquest",CHECK_FORMAL_DIFFICULTY).opening.army)do CHECK_FORMAL_INITIAL_SOLDIERS=CHECK_FORMAL_INITIAL_SOLDIERS+n end\n'
bootstrap+="require('platform.Codec').maxPayloadBytes=268435456\n"
bootstrap+='local began=os.clock();local okay,why=xpcall(function()assert(originalLoadfile('+literal(str(currentDriver))+'))('+literal(settings)+')end,debug.traceback);local f=assert(io.open('+literal(str(out/'cpu.json'))+',"wb"));f:write(string.format(\'{"cpuSeconds":%.9f}\',os.clock()-began));f:close();if not okay then error(why)end\n'
entry=work/'entry.lua';entry.write_text(bootstrap);sourceHashes={str(f.relative_to(L)):sha(f)for f in(L/'scripts').rglob('*.lua')};policies={str(f.relative_to(S)):sha(f)for f in [originalDriver,S/'tests/conquest-normal-v5/Player.lua',S/'tests/conquest-normal-v5/Checks.lua',S/'tests/conquest-normal-v5/Roads.lua',S/'tests/mode-difficulty-v1/PublicEconomy.lua']};meta={'schema':'formal-current-conquest-profile5-1','status':'running','backend':a.backend,'mode':'conquest','difficulty':a.difficulty,'fromNativeNewTick0':True,'historicalCheckpointLoadedAsInput':False,'rulesChanged':False,'resourcesPeopleOrVictoryInjected':False,'workDirectory':str(work),'runDirectory':str(out),'playerPolicy':'original current-profile economy with explicitly recorded master-only player tactics'if a.master_defense else'original tests/conquest-normal-v5/Player.lua without edits','masterDefensePlayerChanges':[]if not a.master_defense else['Prioritize actual vacant farmer/baker professions before expanding carriers, through original paid queueUnit commands.', 'Use original FastBattle public defence and original Conquest formation controller; preview the first12 near35,24 and release player assembling hold after the actual proof so all groups defend together. Five-tick player reactions do not change the one-tick NativeStep clock.', 'At New0 publicly sell8 owned spare axes at original resale rates and buy8 bread at original double purchase rates. Every ware/copper movement remains original physical trade, never a resource grant.'],'adaptedPlayerSha256':sha(adaptedPlayer)if adaptedPlayer else None,'adaptedDefenseTacticsSha256':sha(adaptedTactics)if adaptedTactics else None,'acceptanceChecks':'Original Normal checks unchanged; other requested difficulties preserve every common criterion and validate their own frozen opening and defensive/offensive policy rather than Normal-only reactive policy.','authoritySourceHashes':sourceHashes,'unchangedPlayerAndCheckHashes':policies,'recoveredPlayerHelpers':helpers,'generatedDriverSha256':sha(currentDriver),'entrySha256':sha(entry),'bundleSha256':sha(frozenBundle),'bundleFrozenCopy':str(frozenBundle),'codecCapacityRepair':{'publicMaxPayloadBytes':268435456,'originalDefaultBytes':67108864,'frozenSourceChanged':False},'difficultyCheckParameterization':a.difficulty!='normal','difficultyFixtureChanges':[]if a.difficulty=='normal'else['Opening expected requested difficulty, exact enemy roster and original opening.army count from unchanged GameModes.Rules; master legitimately begins with20 soldiers.', 'Keep all common victory, paid recruitment, physical4x3/combat, conservation, local production/delivery, actualroad merge/cross delivery and80-person postwar checks.', 'Apply the actual frozen enemyPolicy: novice defensive requires no strategicraid/no reactivealert; master offensive requires original scheduled raids after its own preparation and realtravel/combat. No Normal-only second-capture reactive requirement is imposed on these distinct modes.'],'adaptedOpeningChecksSha256':sha(adaptedChecks)if adaptedChecks else None,'warehouseMarkerAdapterInstalled':False,'followsImmutableSourceCommandsAtOriginalTick':str(a.follow_source)if a.follow_source else None,'followerNoPlayerPlannerOrSnapshotRestore':bool(a.follow_source),'experimentLimit':a.limit,'wallBeganUnixSeconds':time.time()};report=G/'Docs/validation'/('gameplay-formal-conquest-'+a.difficulty+'-modern-'+a.backend+('-'+a.plan_name if a.plan_name else'')+'.json');report.write_text(json.dumps(meta,ensure_ascii=False,indent=2)+'\n');print(work,flush=True);began=time.monotonic()
with(out/'console.log').open('w')as log:r=subprocess.run([str(P/'Toolchain/bin/lua'),str(entry)],cwd=work,stdout=log,stderr=subprocess.STDOUT)
meta['exitCode']=r.returncode;meta['wallSeconds']=time.monotonic()-began
for name in ['report.json','progress.json','cpu.json','source-replay-final.json']:
 if(out/name).exists():meta[name]=json.loads((out/name).read_bytes())
meta['sourceUnchangedDuringRun']=sourceHashes=={str(f.relative_to(L)):sha(f)for f in(L/'scripts').rglob('*.lua')};meta['status']='passed'if r.returncode==0 and meta.get('report.json',{}).get('passed')and meta['sourceUnchangedDuringRun']else'failed';meta['outputHashes']={str(f.relative_to(out)):sha(f)for f in out.rglob('*')if f.is_file()};report.write_text(json.dumps(meta,indent=2,ensure_ascii=False)+'\n');print(meta['status'],meta.get('report.json',{}).get('issues'),flush=True);raise SystemExit(0 if meta['status']=='passed'else 1)
