#!/usr/bin/env python3
"""Finalize follower artifacts independently of its host observer bookkeeping.
Never touches a simulation process, its input commands, or authority state.
"""
import argparse,hashlib,json,os,time
from pathlib import Path
G=Path(__file__).resolve().parents[1];p=argparse.ArgumentParser();p.add_argument('report',type=Path);p.add_argument('--native-pid',type=int,required=True);p.add_argument('--owner-pid',type=int,required=True);a=p.parse_args()
def alive(pid):
 try:os.kill(pid,0);return True
 except ProcessLookupError:return False
m=json.loads(a.report.read_bytes());out=Path(m['runDirectory'])
while alive(a.native_pid):time.sleep(5)
while alive(a.owner_pid):time.sleep(2)
m=json.loads(a.report.read_bytes());sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
for name in ['report.json','failure.json','progress.json','initial-comparison.json','cpu.json','prefix-verification.json','source-follow-terminal.json']:
 if(out/name).exists():m[name]=json.loads((out/name).read_bytes())
m['nativeProcessCompleted']=True;m['nativeCpuClockFileWritten']=(out/'cpu.json').exists();m['nativeFailureFilePresent']=(out/'failure.json').exists();m['status']='passed'if m.get('report.json',{}).get('passed')and m.get('prefix-verification.json',{}).get('exact')else'failed';m['outputHashes']={str(f.relative_to(out)):sha(f)for f in out.rglob('*')if f.is_file()};m['bundleUnchangedDuringRun']=m['bundleSha256']==sha(G/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt');m['independentFinalizationNote']='The first host observer omitted its startup bundle hash in its in-memory metadata. This read-only observer uses the separately recorded actual bundle hash and modification-time-before-start proof; actual Native.New, command replay, world checks, snapshots, outcomes and failure evidence are unchanged.';a.report.write_text(json.dumps(m,indent=2,ensure_ascii=False)+'\n');print(m['status'],m.get('failure.json',{}),flush=True)
