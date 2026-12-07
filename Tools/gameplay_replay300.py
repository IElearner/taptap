#!/usr/bin/env python3
"""Verify authentic archive and replay its public commands on current frozen authority.
Only test scheduling and host file paths are adapted; native game rules stay unchanged.
"""
import argparse,hashlib,json,os,subprocess,tarfile,tempfile,time
from pathlib import Path,PurePosixPath
G=Path(__file__).resolve().parents[1];P=G.parent;L=P/'LegacyPrivate/LegacyPublish';S=P/'LegacyPrivate/BackupBundle/LegacySource'
p=argparse.ArgumentParser();p.add_argument('--replay-current',type=Path,help='Replay an immutable completed current-plan command journal with its actual current initial');p.add_argument('--plan-name',default='',help='Distinct current-plan attempt label');p.add_argument('--backend',choices=['source','bundle'],default='source');p.add_argument('--limit',type=int,default=364000);p.add_argument('--prepare-only',action='store_true');p.add_argument('--current-input-replay',action='store_true',help='Replay old legal tape on current formal New despite documented initial mismatch; never claim exact historical replay');p.add_argument('--current-plan',action='store_true',help='Use a separately recorded current-baseline public-command strategy');p.add_argument('--map-created-ids',action='store_true',help='Map public building references to actual planBuilding results; never change commands, coordinates or rules');a=p.parse_args()
assert not a.map_created_ids or a.current_input_replay
if a.current_plan:a.current_input_replay=True
assert not a.plan_name or all(c.isalnum()or c=='-'for c in a.plan_name)
original=S/'docs/recovery/peace300-zero-death-final';archive=original/'zero-death-v3-complete.tar.gz'
def sha(b):return hashlib.sha256(b).hexdigest()
def write(p,v):p.write_text(json.dumps(v,indent=2,ensure_ascii=False)+'\n')
index=json.loads((original/'archive-index.json').read_bytes());assert sha(archive.read_bytes())==index['archiveSha256']
work=Path(tempfile.mkdtemp(prefix='gameplay-replay300-',dir=G/'.local-fixtures'))
def extract_checked(t,target,expected=None):
 seen=set()
 for m in t:
  name=PurePosixPath(m.name);assert not name.is_absolute() and '..' not in name.parts and m.isfile(),m.name
  assert m.name not in seen;seen.add(m.name);payload=t.extractfile(m).read()
  if expected is not None:
   rel='/'.join(name.parts[1:]);e=expected[rel];assert len(payload)==e['bytes'] and sha(payload)==e['sha256'],m.name
  out=target.joinpath(*name.parts);out.parent.mkdir(parents=True,exist_ok=True);out.write_bytes(payload)
 if expected is not None:assert len(seen)==len(expected)
with tarfile.open(archive) as t:extract_checked(t,work,index['files'])
case=work/index['case'];manifest=json.loads((case/'manifest.json').read_bytes());launch=case/'launch-sources.tar.gz'
assert sha(launch.read_bytes())==manifest['archiveSha256']
reference=work/'reference-source';reference.mkdir()
with tarfile.open(launch) as t:extract_checked(t,reference)
for name,h in manifest['sources'].items():assert sha((reference/name).read_bytes())==h,name
current={str(f.relative_to(L)):sha(f.read_bytes()) for f in (L/'scripts').rglob('*.lua')}
diff={n:{'historical':manifest['sources'].get(n),'current':h}for n,h in current.items()if manifest['sources'].get(n)!=h}
# Independent source identity and command chronology; no old checkpoint becomes game input.
tapePath=(a.replay_current/'commands.jsonl').resolve()if a.replay_current else case/'commands.jsonl'
initialPath=(a.replay_current/'initial.json').resolve()if a.replay_current else case/'initial.json'
commands=[json.loads(line)for line in tapePath.read_bytes().splitlines()]
assert all(commands[i]['tick']<=commands[i+1]['tick']for i in range(len(commands)-1))
out=work/(a.backend+'-run');out.mkdir();(out/'save').mkdir()
meta={'schema':'formal-300-replay-1','status':'prepared','archiveSha256':index['archiveSha256'],'archiveMembersVerified':len(index['files']),'historicalSourcesVerified':len(manifest['sources']),'backend':a.backend,'currentSourceHashes':current,'currentVsHistoricalSourceChanges':diff,'referenceInitialSha256':sha(initialPath.read_bytes()),'commandsSha256':sha(tapePath.read_bytes()),'commands':len(commands),'limit':a.limit,'workDirectory':str(work),'runDirectory':str(out),'inputReplayOnDifferentCurrentInitial':a.current_input_replay,'publicBuildingIdentityMapping':a.map_created_ids,'currentPlan':a.current_plan,'currentPlanReplay':str(a.replay_current)if a.replay_current else None,'planName':a.plan_name,'rulesChanged':False,'resourcesOrPeopleInjected':False,'historicalCheckpointUsedAsInput':False,'replayRestoresAtTicks':[]if a.current_plan or a.replay_current else[281420,315520]}
# Retain exact archived controller/auditors; replace live order polling with immutable command tape replay.
driver=(case/'Run.generated.lua').read_text()
old="dofile(CHECK_WORK..'/Host.lua')"
bootstrap="""cjson=dofile(settings.reference..'/tests/campaign-v1/json.lua')
package.path=settings.legacy..'/scripts/?.lua;'..package.path
cache={Exists=function(_,name)local f=io.open(settings.legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
GetFile=function(_,name)local f=io.open(settings.legacy..'/assets/'..name,'rb');if not f then return nil end;return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}end}
if settings.backend=='bundle'then dofile(settings.bundle)end
"""
assert driver.count(old)==1;driver=driver.replace(old,bootstrap)
start=driver.index('local function poll()');end=driver.index('\nlocal function observe(e)',start)
poll="""local tape={};local replayIndex=1
for line in assert(io.lines(settings.commands))do tape[#tape+1]=cjson.decode(line)end
local restoredAt={};local buildingMap={[1]=1,[2]=2,[3]=3,[4]=4}
local function poll()
 if not settings.currentReplay and(w.tick==281420 or w.tick==315520)and not restoredAt[w.tick]then
  local before=E.snapshot(session)
  Native.Close(session)
  session=Native.Attach(assert(require('sim.Game').Restore(before.world)),before.actors,before.cargo)
  w=session.authority;restoredAt[w.tick]=true
 end
 assert(not tape[replayIndex]or tape[replayIndex].tick>=w.tick,'skipped command tick')
 while tape[replayIndex]and tape[replayIndex].tick==w.tick do
  local row=tape[replayIndex];local submitted=Codec.Clone(row.command)
  if settings.mapCreatedIds and submitted.buildingId then submitted.buildingId=assert(buildingMap[submitted.buildingId],'unmapped building reference')end
  local okay,result=Native.SourceCommand(session,submitted)
  E.line(commands,{tick=w.tick,source=row.source,command=submitted,originalCommand=settings.mapCreatedIds and row.command or nil,accepted=okay==true,result=result})
  if settings.mapCreatedIds and okay and row.command.kind=='planBuilding'then
   assert(type(row.result)=='number'and type(result)=='number');buildingMap[row.result]=result
  end
  assert(okay==row.accepted,'command acceptance divergence at tape line '..replayIndex..' tick '..w.tick)
  assert(settings.mapCreatedIds and okay and row.command.kind=='planBuilding'or Codec.Exact(row.result,result),'command result divergence at tape line '..replayIndex..' tick '..w.tick)
  if okay and Town.IsFoodImport(row.command)then reset('food import ordered')end
  replayIndex=replayIndex+1
 end
end
"""
originalPoll=driver[start:end]
driver=driver[:start]+(originalPoll if a.current_plan else poll)+driver[end:]
old=""" if w.tick%20==0 then poll()end
 if not pauseController and w.tick%350==0 then
  for _,c in ipairs(Town.Orders(w,controller,foodWindow,stage~=nil))do public(c,'controller')end
 end"""
assert driver.count(old)==1;driver=driver.replace(old,old if a.current_plan else' poll()')
old="E.save(session,dir..'/initial.json')";assert driver.count(old)==1
driver=driver.replace(old,old+"\nlocal initialExact=Codec.Exact(E.snapshot(session),Codec.Decode(E.read(settings.referenceInitial)));E.writeJson(dir..'/initial-comparison.json',{exact=initialExact});assert(settings.currentInputReplay or initialExact,'current Native.New differs from historical formal initial state')")
# Sample/save on failure, retain current exact state and traceback for reproducibility.
start=driver.index('local sample=progressSample()')
driver=driver[:start]+"local replayOkay,replayError=xpcall(function()\n"+driver[start:]+"\nend,debug.traceback)\nif not replayOkay then\n E.save(session,dir..'/failure-native-state.json');E.writeJson(dir..'/failure.json',{tick=w.tick,error=replayError,commandsApplied=replayIndex and replayIndex-1 or nil,nativeCheck=Native.Check(session)});error(replayError)\nend\n"
if a.current_plan:
 strategy=G/'Tools/gameplay_current_plan.lua'
 driver=driver.replace("local Town=dofile(settings.strategyEntry)","local Town=dofile(settings.strategyEntry);Town=dofile(settings.currentPlanEntry)(Town,settings)")
 driver=driver.replace(" if w.tick%5000==0 then", " if w.tick%10000==0 then E.save(session,dir..'/current-native-state.json')end\n if w.tick%5000==0 then")
 meta['currentPlanSha256']=sha(strategy.read_bytes())
 frozenStrategy=work/'current-plan.lua';frozenStrategy.write_bytes(strategy.read_bytes())
entry=work/'replay.generated.lua';entry.write_text(driver);meta['generatedDriverSha256']=sha(entry.read_bytes())
settings={'projectDir':str(reference),'caseDir':str(out),'seed':17,'limit':a.limit,'strategyEntry':str(case/'Town.generated.lua'),'reference':str(reference),'legacy':str(L),'backend':a.backend,'bundle':str(G/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'),'commands':str(tapePath),'referenceInitial':str(initialPath),'currentInputReplay':a.current_input_replay,'mapCreatedIds':a.map_created_ids,'currentPlanEntry':str(work/'current-plan.lua'),'planName':a.plan_name,'currentReplay':bool(a.replay_current)}
# JSON strings are valid Lua quoted strings for these paths; no shell expansion is used.
def literal(x):
 if isinstance(x,str):return json.dumps(x,ensure_ascii=False)
 if isinstance(x,bool):return 'true'if x else'false'
 if isinstance(x,int):return str(x)
 return '{'+','.join('['+literal(k)+']='+literal(v)for k,v in x.items())+'}'
runner=work/'entry.lua'
runner.write_text("local started=os.clock();local ok,result=xpcall(function() return assert(loadfile("+literal(str(entry))+"))("+literal(settings)+")end,debug.traceback);local f=assert(io.open("+literal(str(out/'cpu.json'))+",\"wb\"));f:write(string.format("+literal('{"cpuSeconds":%.9f}')+",os.clock()-started));f:close();if not ok then error(result)end\n")
report=G/'Docs/validation'/('gameplay-formal300-'+a.backend+('-current-plan-replay'+('-'+a.plan_name if a.plan_name else'')if a.replay_current else'-current-plan'+('-'+a.plan_name if a.plan_name else'')if a.current_plan else'-mapped-input'if a.map_created_ids else'-current-input'if a.current_input_replay else'')+'.json');write(report,meta);print(work,flush=True)
if a.prepare_only:raise SystemExit()
start=time.monotonic();meta['status']='running';meta['startedAt']=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime());write(report,meta)
with (out/'console.log').open('w')as log:
 result=subprocess.run([str(P/'Toolchain/bin/lua'),str(runner)],cwd=reference,stdout=log,stderr=subprocess.STDOUT)
meta['exitCode']=result.returncode;meta['wallSeconds']=round(time.monotonic()-start,3)
for name in ['report.json','failure.json','progress.json','initial-comparison.json','cpu.json']:
 f=out/name
 if f.exists():meta[name]=json.loads(f.read_text(errors='replace'))
meta['consoleTail']=(out/'console.log').read_text(errors='replace')[-5000:]
meta['status']='passed'if result.returncode==0 and meta.get('report.json',{}).get('passed')else'failed'
meta['outputHashes']={str(f.relative_to(out)):sha(f.read_bytes())for f in out.rglob('*')if f.is_file()}
write(report,meta);print(meta['status'],meta.get('failure.json',{}),flush=True)
raise SystemExit(result.returncode if result.returncode else (0 if meta['status']=='passed'else 1))
