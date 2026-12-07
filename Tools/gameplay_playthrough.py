#!/usr/bin/env python3
"""Run the retained original public-command policy against today's untouched authority.
A host-only path adapter keeps all output in a new local directory. No historical
checkpoint, grants, private actor mutation, or native rule substitution is used.
"""
import argparse,hashlib,json,shutil,subprocess,tempfile,time
from pathlib import Path
G=Path(__file__).resolve().parents[1];P=G.parent;L=P/'LegacyPrivate/LegacyPublish';S=P/'LegacyPrivate/BackupBundle/LegacySource'
p=argparse.ArgumentParser();p.add_argument('--mode',choices=['tutorial','conquest','invasion','peace'],default='tutorial');p.add_argument('--difficulty',default='novice');p.add_argument('--limit',type=int,default=50000);p.add_argument('--current-plan',action='store_true');p.add_argument('--plan-name',default='');p.add_argument('--backend',choices=['source','bundle','both'],default='both');p.add_argument('--fast-battle',action='store_true');p.add_argument('--replay-run',type=Path);a=p.parse_args();assert not a.plan_name or a.current_plan and all(c.isalnum()or c=='-'for c in a.plan_name)
work=Path(tempfile.mkdtemp(prefix='gameplay-playthrough-',dir=G/'.local-fixtures'))
sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
def luaLiteral(v):
 if isinstance(v,bool):return 'true'if v else'false'
 if isinstance(v,int):return str(v)
 if isinstance(v,str):return json.dumps(v,ensure_ascii=False)
 return '{'+','.join('['+luaLiteral(k)+']='+luaLiteral(x)for k,x in v.items())+'}'
policy=S/'tests/kam-systems-v2/Playthrough.lua';driver=S/'tests/mode-difficulty-v1/Run.lua';bundle=G/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'
metadata={'schema':'current-formal-playthrough-1','mode':a.mode,'difficulty':a.difficulty,'seed':17,'fromNativeNewTick0':True,'historicalCheckpointUsedAsInput':False,'rulesChanged':False,'stockPeopleOrConditionInjected':False,'limit':a.limit,'workDirectory':str(work),'driverSha256':sha(driver),'playerPolicySha256':sha(policy),'currentSourceHashes':{str(f.relative_to(L)):sha(f)for f in(L/'scripts').rglob('*.lua')},'bundleSha256':sha(bundle),'runs':[]}
if a.replay_run:
 a.replay_run=a.replay_run.resolve();referenceReport=json.loads((a.replay_run/'report.json').read_bytes());assert referenceReport['runCompleted']and referenceReport['result']=='victory'and referenceReport['mode']==a.mode and referenceReport['difficulty']==a.difficulty
 metadata['immutablePublicCommandReplay']={'referenceRun':str(a.replay_run),'referenceInitialSha256':sha(a.replay_run/'initial.json'),'referenceCommandsSha256':sha(a.replay_run/'commands.jsonl'),'referenceFinalSha256':sha(a.replay_run/'final.json'),'finishedTick':referenceReport['finishedTick'],'snapshotLoadedAsInput':False}
report=G/'Docs/validation'/('gameplay-formal-'+a.mode+'-'+a.difficulty+('-current-plan'+('-'+a.plan_name if a.plan_name else'')if a.current_plan else'')+'.json')
if a.replay_run:report=report.with_name(report.stem+'-'+a.backend+'-replay.json')
if a.current_plan:
 text=policy.read_text();old="not Flow.CanPlanTileSpace(clone,'planRoad',r.x,r.y)";assert text.count(old)==1
 text=text.replace(old,"(not Flow.CanPlanTileSpace(clone,'planRoad',r.x,r.y)or not Cmd.CanPlanTile(clone,{kind='planRoad',roadType='stone',x=r.x,y=r.y}))")
 if a.plan_name in ['v4','v5']:
  old="w.squads[u.squadId]";assert old in text;text=text.replace(old,"(w.squads or {})[u.squadId]")
 if a.plan_name=='v2':
  old="then plan(kind);return end";assert old in text;text=text.replace(old,"then if plan(kind)then return end end")
 adapted=work/'current-player-policy.lua';adapted.write_text(text)
 metadata['currentPlayerPolicySha256']=sha(adapted);metadata['planName']=a.plan_name
 metadata['playerStrategyChanges']=['Before submitting a building/road batch, validate every proposed road with the unchanged original Commands.CanPlanTile on the actual planned-building clone. Historical policy checked visual space only and submitted a shoreline road rejected by the current authority. No rejected command is converted into success.']
if a.plan_name=='v2':metadata['playerStrategyChanges'].append('If an industry has no presently legal site, continue the player build priority list and try the next unlocked industry instead of abandoning all other construction each tick. No build rejection is suppressed or converted into success.')
if a.current_plan and a.plan_name in ['v3','v4','v5']:
 economy=S/'tests/mode-difficulty-v1/Economy.lua';text=economy.read_text();old="  requireIndustry('htWeaponWorkshop')";assert text.count(old)==1
 text=text.replace(old,old+"\n  requireIndustry('htBarracks')")
 adaptedEconomy=work/'current-economy-policy.lua';adaptedEconomy.write_text(text)
 metadata['originalEconomyPolicySha256']=sha(economy);metadata['currentEconomyPolicySha256']=sha(adaptedEconomy)
 metadata['playerStrategyChanges'].append('Explicitly plan the original htBarracks using public placement commands after the normal weapon industry. The retained historical policy omitted barracks because its old opening supplied one; the current formal New does not. No building, equipment, money or recruit is injected.')
if a.plan_name in ['v4','v5']:metadata['playerStrategyChanges'].append('Treat missing squad table as an empty player selection list before the first public moveTroops command. The current original authority lazily creates squads; this only repairs historical player-script enumeration and does not create or alter any squad directly.')
if a.plan_name=='v5':
 text=adapted.read_text();old="if w.buildings[camp.fortId].state~='destroyed' then return true end";assert text.count(old)==1;text=text.replace(old,"if camp.owner=='player'then return false end;"+old)
 old="if (not preferredCamp or enemy.id==preferredCamp) and (b.state~='destroyed' or #living>0) then";assert text.count(old)==1;text=text.replace(old,"if enemy.owner~='player'and (not preferredCamp or enemy.id==preferredCamp) and (b.state~='destroyed' or #living>0) then");adapted.write_text(text);metadata['currentPlayerPolicySha256']=sha(adapted)
 conquest=S/'tests/mode-difficulty-v1/Conquest.lua';text=conquest.read_text();old="  for _,camp in ipairs(w.exploration.camps) do\n   local economy=camp.base\n   if not economy or (economy.goldIncome or 0)==0 or (economy.trained or 0)==0 then return false end\n  end\n";assert text.count(old)==1;text=text.replace(old,'')
 adaptedConquest=work/'current-conquest-policy.lua';adaptedConquest.write_text(text);metadata['originalConquestPolicySha256']=sha(conquest);metadata['currentConquestPolicySha256']=sha(adaptedConquest)
 metadata['playerStrategyChanges'].extend(['Do not wait for every enemy camp to recruit a replacement before choosing to attack: current annexation camps already have their full original guard limits, so the historical player-only wait condition creates a deadlock. Own real bread production, twelve-person formation and ready-army checks remain.', 'Select only camps whose actual owner is not player. Current original annexation transfers intact forts, so the historical destroy-every-fort player targeting condition otherwise loops on already surrendered friendly buildings. The original surrender and victory rules remain unchanged.'])
metadata['fastBattlePublicTactics']=a.fast_battle
for backend in (['source','bundle']if a.backend=='both'else[a.backend]):
 out=work/backend;out.mkdir();settings={'mode':a.mode,'difficulty':a.difficulty,'seed':17,'caseDir':str(out),'limit':a.limit,'fastBattle':a.fast_battle}
 if a.replay_run:
  inputs=out/'replay-input';inputs.mkdir()
  for name in ['initial.json','commands.jsonl','final.json']:shutil.copyfile(a.replay_run/name,inputs/name)
  settings['replay']={'finishedTick':referenceReport['finishedTick']}
 # Intercept only host/test paths. All sim.* and scheme1.* modules remain frozen.
 lua=f'''local root={json.dumps(str(S),ensure_ascii=False)}
local legacy={json.dumps(str(L),ensure_ascii=False)}
local originalDofile,originalLoadfile=dofile,loadfile
cjson=originalDofile(root..'/tests/campaign-v1/json.lua')
package.path=legacy..'/scripts/?.lua;'..package.path
cache={{Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
GetFile=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return nil end;return{{ReadString=function()return f:read('*a')end,Close=function()f:close()end}}end}}
dofile=function(path)if path:match('/Host%.lua$')then return end;if path:sub(1,6)=='tests/'then path=root..'/'..path end;return originalDofile(path)end
loadfile=function(path,...)if path:sub(1,6)=='tests/'then path=root..'/'..path end;return originalLoadfile(path,...)end
'''
 if backend=='bundle':lua+='originalDofile('+json.dumps(str(bundle),ensure_ascii=False)+')\n'
 literal=luaLiteral(settings)
 if a.current_plan:lua+='local beforeLoadfile=loadfile;loadfile=function(path,...)if path=="tests/kam-systems-v2/Playthrough.lua"then return originalLoadfile('+json.dumps(str(adapted),ensure_ascii=False)+',...)end;return beforeLoadfile(path,...)end\n'
 if a.current_plan and a.plan_name in ['v3','v4','v5']:lua+='local beforeDofile=dofile;dofile=function(path)if path=="tests/mode-difficulty-v1/Economy.lua"then return originalDofile('+json.dumps(str(adaptedEconomy),ensure_ascii=False)+')end;return beforeDofile(path)end\n'
 if a.plan_name=='v5':lua+='local beforeConquestDofile=dofile;dofile=function(path)if path=="tests/mode-difficulty-v1/Conquest.lua"then return originalDofile('+json.dumps(str(adaptedConquest),ensure_ascii=False)+')end;return beforeConquestDofile(path)end\n'
 lua+='local began=os.clock();assert(loadfile("tests/mode-difficulty-v1/Run.lua"))('+literal+');local f=assert(io.open('+json.dumps(str(out/'cpu.json'),ensure_ascii=False)+',"wb"));f:write(string.format(\'{"cpuSeconds":%.9f}\',os.clock()-began));f:close()\n'
 lua+=r"""
local Codec=require('platform.Codec');local Game=require('sim.Game');local Native=require('scheme1.NativeSession');local Save=require('scheme1.NativeSave')
local input=assert(io.open(OUTPUT..'/final.json','rb'));local exact=Codec.Decode(input:read('*a'));input:close()
local active=Native.Attach(assert(Game.Restore(exact.world)),exact.actors,exact.cargo)
local slots={};FILE_READ='read';FILE_WRITE='write'
File=function(name,mode)return{IsOpen=function()return mode==FILE_WRITE or slots[name]~=nil end,ReadString=function()return slots[name]end,WriteString=function(_,bytes)slots[name]=bytes end,Flush=function()end,Close=function()end}end
assert(Save.Write(active));assert(Save.Write(active))
local before=Game.Snapshot(active.authority)
local reference=Native.Attach(assert(Game.Restore(before)),Codec.Clone(active.actors),Codec.Clone(active.cargo))
local loaded=assert(Save.Read())
local mode,result,tick=loaded.authority.campaign.mode,loaded.authority.campaign.result,loaded.authority.tick
local difficulty=loaded.authority.campaign.difficulty
for _=1,25 do assert(Native.Step(reference));assert(Native.Step(loaded))end
local valid,errors=Native.Check(loaded);assert(valid,table.concat(errors,';'))
local equal=Codec.Exact(Game.Snapshot(reference.authority),Game.Snapshot(loaded.authority))and Codec.Exact(reference.actors,loaded.actors)and Codec.Exact(reference.cargo,loaded.cargo)
local generations={};for name,bytes in pairs(slots)do local _,g=Codec.Decode(bytes);generations[#generations+1]={slot=name,generation=g,bytes=#bytes}end;table.sort(generations,function(a,b)return a.generation<b.generation end)
local evidence={passed=equal,nativeCheckPassed=valid,fromActualRunFinal=true,mode=mode,difficulty=difficulty,result=result,savedTick=tick,continuedTick=loaded.authority.tick,worldActorsCargoExactAfter25Ticks=equal,generations=generations}
local f=assert(io.open(OUTPUT..'/save-continuation.json','wb'));f:write(cjson.encode(evidence));f:close();assert(equal)
""".replace('OUTPUT',json.dumps(str(out),ensure_ascii=False))
 entry=work/(backend+'.lua');entry.write_text(lua);began=time.monotonic()
 print(backend,out,flush=True)
 with(out/'console.log').open('w')as log:r=subprocess.run([str(P/'Toolchain/bin/lua'),str(entry)],cwd=work,stdout=log,stderr=subprocess.STDOUT)
 row={'backend':backend,'exitCode':r.returncode,'wallSeconds':time.monotonic()-began,'driverAdapterSha256':sha(entry),'outputDirectory':str(out),'artifacts':{f.name:sha(f)for f in out.iterdir()if f.is_file()}}
 if(out/'report.json').exists():row['report']=json.loads((out/'report.json').read_bytes())
 if(out/'save-continuation.json').exists():row['saveContinuation']=json.loads((out/'save-continuation.json').read_bytes())
 if(out/'cpu.json').exists():row['cpuSeconds']=json.loads((out/'cpu.json').read_bytes())['cpuSeconds']
 row['passed']=r.returncode==0 and row.get('report',{}).get('runCompleted')is True and row['report']['result']=='victory'and row['report']['exactOpening']and row['report']['saveLoaded']is False and row.get('saveContinuation',{}).get('passed')is True and row['saveContinuation'].get('mode')==a.mode and row['saveContinuation'].get('difficulty')==a.difficulty
 metadata['runs'].append(row);report.write_text(json.dumps(metadata,indent=2,ensure_ascii=False)+'\n')
metadata['sourceUnchangedDuringRuns']=metadata['currentSourceHashes']=={str(f.relative_to(L)):sha(f)for f in(L/'scripts').rglob('*.lua')}
metadata['bundleUnchangedDuringRuns']=metadata['bundleSha256']==sha(bundle)
metadata['sourceBundleArtifactsExact']={n:len(metadata['runs'])==2 and metadata['runs'][0]['artifacts'].get(n)==metadata['runs'][1]['artifacts'].get(n)and n in metadata['runs'][0]['artifacts']for n in ['initial.json','final.json','commands.jsonl','events.jsonl','formations.jsonl','formation-combat.jsonl','save-continuation.json']}
metadata['backendExecutionPassed']=all(x['passed']for x in metadata['runs'])
metadata['comparisonPending']=len(metadata['runs'])!=2
metadata['passed']=len(metadata['runs'])==2 and all(x['passed']for x in metadata['runs'])and all(metadata['sourceBundleArtifactsExact'].values())and metadata['sourceUnchangedDuringRuns']and metadata['bundleUnchangedDuringRuns']
report.write_text(json.dumps(metadata,indent=2,ensure_ascii=False)+'\n');print(report,metadata['passed']);raise SystemExit(0 if(metadata['passed']if a.backend=='both'else metadata['backendExecutionPassed']and metadata['sourceUnchangedDuringRuns']and metadata['bundleUnchangedDuringRuns'])else 1)
