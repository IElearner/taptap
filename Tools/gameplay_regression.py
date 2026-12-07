#!/usr/bin/env python3
"""Read-only original gameplay vs generated bundle regression. No Unity process."""
import argparse, hashlib, json, platform, subprocess, time
from pathlib import Path
GAME=Path(__file__).resolve().parents[1]
LEGACY=GAME.parent/'LegacyPrivate/LegacyPublish'
SOURCE=GAME.parent/'LegacyPrivate/BackupBundle/LegacySource'
LUA=GAME.parent/'Toolchain/bin/lua'
p=argparse.ArgumentParser();p.add_argument('--cases',nargs='*');p.add_argument('--report',default='gameplay-regression.json');p.add_argument('--timeout',type=int,default=240);a=p.parse_args()
cases=a.cases or [m+'-'+d for m in ['peace','conquest','invasion','tutorial'] for d in ['novice','normal','elite','master']]+['mechanics','review300','nativegenerations']
root=GAME/'.local-fixtures/gameplay-regression';root.mkdir(parents=True,exist_ok=True)
report={'schema':'gameplay-regression-1','machine':platform.platform(),'lua':subprocess.check_output([str(LUA),'-v'],text=True).strip(),'command':'python3 Tools/gameplay_regression.py'+(' --cases '+' '.join(a.cases) if a.cases else ''),'bundleSha256':hashlib.sha256((GAME/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt').read_bytes()).hexdigest(),'sourceFreezeSha256':hashlib.sha256((GAME/'Docs/runtime-freeze.json').read_bytes()).hexdigest(),'cases':[],'limitations':['Pure Lua CLI: C# bridge and Unity UI require their own Editor tests.','Focused historical mechanics fixtures inject setup stock/units and do not prove formal victory.','30-tick official mode probes are not full playthroughs.','300 demonstration is not zero-death challenge; 100 ticks is not long-term population acceptance.']}
for case in cases:
 row={'case':case,'runs':[]};digests=[]
 for backend in ['source','bundle']:
  out=root/case/backend;out.mkdir(parents=True,exist_ok=True)
  for stale in out.glob('*.json'): stale.unlink()
  start=time.monotonic()
  cmd=[str(LUA),str(GAME/'Tools/gameplay_probe.lua'),str(LEGACY),str(SOURCE),backend,case,str(out)]
  try:
   r=subprocess.run(cmd,cwd=GAME,text=True,errors="replace",capture_output=True,timeout=a.timeout);code=r.returncode;log=r.stdout+r.stderr
  except subprocess.TimeoutExpired as e:code=-1;log=str(e)
  (out/'run.log').write_text(log)
  run={'backend':backend,'exitCode':code,'wallSeconds':round(time.monotonic()-start,3),'log':str((out/'run.log').relative_to(GAME))}
  result=out/'result.json'
  if result.exists():run['result']=json.loads(result.read_text(errors='replace'))
  # Result JSON has unordered keys and is descriptive; compare canonical exact-codec checkpoints only.
  digest={f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in out.glob('*.json') if f.name!='result.json'}
  run['checkpoints']=digest;digests.append(digest);row['runs'].append(run)
 row['passed']=all(r['exitCode']==0 for r in row['runs']) and digests[0]==digests[1]
 row['sourceBundleExactCheckpointsEqual']=bool(digests[0]) and digests[0]==digests[1]
 if case=='mechanics':
  row['sourceBundleMechanicsOutcomesEqual']=all('result' in r for r in row['runs']) and row['runs'][0]['result']['passed']==row['runs'][1]['result']['passed'] and [f['name'] for f in row['runs'][0]['result']['failures']]==[f['name'] for f in row['runs'][1]['result']['failures']]
 print(case, 'PASS' if row['passed'] else 'FAIL',flush=True);report['cases'].append(row)
report['passed']=all(c['passed'] for c in report['cases']);report['generatedAt']=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime())
report['bundleSha256After']=hashlib.sha256((GAME/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt').read_bytes()).hexdigest()
report['bundleUnchangedDuringRun']=report['bundleSha256']==report['bundleSha256After']
path=GAME/'Docs/validation'/a.report;path.write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n');print(path)
raise SystemExit(0 if report['passed'] else 1)
