#!/usr/bin/env python3
"""Follow a running formal source journal on the actual migrated Lua bundle.
No player planner or snapshot restore is used by the follower authority.
"""
import argparse,hashlib,json,subprocess,time
from pathlib import Path
G=Path(__file__).resolve().parents[1];P=G.parent
p=argparse.ArgumentParser();p.add_argument('source',type=Path);p.add_argument('--checkpoint',required=True,type=Path);p.add_argument('--checkpoint-tick',type=int,default=1485920);p.add_argument('--limit',type=int,default=6000000);a=p.parse_args();source=a.source.resolve();checkpoint=a.checkpoint.resolve();assert source.is_dir()and checkpoint.is_file()
command=['python3',str(G/'Tools/gameplay_replay300.py'),'--replay-current',str(source),'--backend','bundle','--plan-name','v7-follow','--limit',str(a.limit),'--codec-max-payload-bytes','268435456','--prepare-only']
r=subprocess.run(command,cwd=G,capture_output=True,text=True);assert r.returncode==0,r.stderr;work=Path(r.stdout.strip().splitlines()[-1]);out=work/'bundle-run';driver=work/'replay.generated.lua';text=driver.read_text();start=text.index('local tape={};local replayIndex=1');end=text.index('\nlocal function observe(e)',start)
original=text[start:end];body=original[original.index(" assert(not tape[replayIndex]"):];body=body[:body.rfind('\nend')]
lit=lambda x:json.dumps(str(x),ensure_ascii=False)
follower='''local tape={};local replayIndex=1
local sourceDir=SOURCE
local sourceTape=assert(io.open(sourceDir..'/commands.jsonl','rb'))
local pending='';local knownFrontier=0;local sourceTerminalTick=nil;local verifiedHeld=false
local function extendTape()
 pending=pending..(sourceTape:read('*a')or'')
 while true do local last=pending:find('\\n',1,true);if not last then break end
  local line=pending:sub(1,last-1);pending=pending:sub(last+1)
  if #line>0 then local row=cjson.decode(line);assert(not tape[#tape]or tape[#tape].tick<=row.tick,'source command chronology changed');tape[#tape+1]=row end
 end
end
local function jsonFile(name)
 local f=io.open(sourceDir..'/'..name,'rb');if not f then return end;local raw=f:read('*a');f:close();local okay,value=pcall(cjson.decode,raw);if okay then return value end
end
local function frontier()
 local terminal=jsonFile('report.json')or jsonFile('failure.json')
 if terminal then sourceTerminalTick=terminal.tick or terminal.lastTick or terminal.finishedTick or terminal.finalTick end
 local p=jsonFile('progress.json')
 if sourceTerminalTick then knownFrontier=sourceTerminalTick+1
 elseif p and type(p.tick)=='number'then knownFrontier=math.max(0,p.tick-1000)end
 extendTape()
end
local function poll()
 if w.tick>=knownFrontier then
  frontier()
  while w.tick>=knownFrontier do os.execute('sleep 0.2');frontier()end
 end
 if sourceTerminalTick and w.tick>=sourceTerminalTick then
  assert(pending=='','source terminal command journal has an incomplete line')
  E.writeJson(dir..'/source-follow-terminal.json',{sourceTick=sourceTerminalTick,actualFollowerTick=w.tick,commandsApplied=replayIndex-1,sourceCommands=#tape,allCommandsApplied=replayIndex-1==#tape,fromNativeNewTick0=true,snapshotLoadedAsInput=false})
  return false
 end
 if w.tick==CHECKPOINT_TICK and not verifiedHeld then
  local actualBytes=Codec.Encode(E.snapshot(session),1);local expectedBytes=E.read(CHECKPOINT)
  local exact=actualBytes==expectedBytes;actualBytes=nil;expectedBytes=nil;collectgarbage('collect')
  E.writeJson(dir..'/prefix-verification.json',{tick=w.tick,exact=exact,fromNativeNewTick0=true,checkpointLoadedAsInput=false,bundleAuthority=true})
  assert(exact,'bundle New0 prefix differs from actual v6 held state');verifiedHeld=true
 end
BODY
 return true
end
'''.replace('SOURCE',lit(source)).replace('CHECKPOINT_TICK',str(a.checkpoint_tick)).replace('CHECKPOINT',lit(checkpoint)).replace('BODY',body)
text=text[:start]+follower+text[end:];assert text.count('\n poll()\n')==1;text=text.replace('\n poll()\n','\n if poll()==false then break end\n');driver.write_text(text)
sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest();report=G/'Docs/validation/gameplay-formal300-bundle-current-plan-replay-v7-follow.json';meta=json.loads(report.read_bytes());meta.update({'bundleSha256':sha(G/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'),'status':'running','sourceFollowDirectory':str(source),'sourceCommandJournalTailedAtOriginalTick':True,'followsAtLeast1000TicksBehindFlushedSourceFrontier':True,'sourceCheckpointExpectedOnly':str(checkpoint),'sourceCheckpointTick':a.checkpoint_tick,'snapshotLoadedAsInput':False,'playerPlannerInstalled':False,'warehouseMarkerAdapterInstalled':False,'codecCapacityRepair':{'originalDefaultBytes':67108864,'configuredBytes':268435456,'publicConfigurationOnly':True,'originalDefaultFailureRetained':True},'generatedDriverSha256':sha(driver),'startedAt':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime())});report.write_text(json.dumps(meta,indent=2,ensure_ascii=False)+'\n');print(work,flush=True)
began=time.monotonic()
with(out/'console.log').open('w')as log:r=subprocess.run([str(P/'Toolchain/bin/lua'),str(work/'entry.lua')],cwd=work/'reference-source',stdout=log,stderr=subprocess.STDOUT)
meta['exitCode']=r.returncode;meta['wallSeconds']=time.monotonic()-began
for name in ['report.json','failure.json','progress.json','initial-comparison.json','cpu.json','prefix-verification.json','source-follow-terminal.json']:
 if(out/name).exists():meta[name]=json.loads((out/name).read_bytes())
meta['status']='passed'if r.returncode==0 and meta.get('report.json',{}).get('passed')else'failed';meta['outputHashes']={str(f.relative_to(out)):sha(f)for f in out.rglob('*')if f.is_file()};meta['bundleUnchangedDuringRun']=meta['bundleSha256']==sha(G/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt');report.write_text(json.dumps(meta,indent=2,ensure_ascii=False)+'\n');print(meta['status'],meta.get('failure.json',{}),flush=True);raise SystemExit(0 if meta['status']=='passed'else 1)
