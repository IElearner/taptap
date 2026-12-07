#!/usr/bin/env python3
"""Submit only public road orders for an ongoing current-plan run; retain reasons."""
import argparse,hashlib,json,subprocess,time
from pathlib import Path
G=Path(__file__).resolve().parents[1];P=G.parent
p=argparse.ArgumentParser();p.add_argument('run',type=Path);a=p.parse_args();run=a.run.resolve();serial=max(100,json.loads((run/'orders.json').read_text()).get('serial',100))if(run/'orders.json').exists()else 100;last=-1
with (run/'support-planning.jsonl').open('a')as log:
 while not (run/'report.json').exists():
  f=run/'current-native-state.json'
  if f.exists()and f.stat().st_mtime_ns!=last:
   inspectorSha=hashlib.sha256((G/'Tools/gameplay_inspect.lua').read_bytes()).hexdigest()
   last=f.stat().st_mtime_ns;serial+=1
   r=subprocess.run([str(P/'Toolchain/bin/lua'),str(G/'Tools/gameplay_inspect.lua'),str(P/'LegacyPrivate/LegacyPublish'),str(P/'LegacyPrivate/BackupBundle/LegacySource'),str(f),'connect',str(serial)],text=True,capture_output=True)
   if r.returncode:log.write(json.dumps({'error':r.stderr},ensure_ascii=False)+'\n');log.flush()
   else:
    data=json.loads(r.stdout)
    if not data['commands']:
     r=subprocess.run([str(P/'Toolchain/bin/lua'),str(G/'Tools/gameplay_inspect.lua'),str(P/'LegacyPrivate/LegacyPublish'),str(P/'LegacyPrivate/BackupBundle/LegacySource'),str(f),'mixed',str(serial)],text=True,capture_output=True)
     if r.returncode==0:data=json.loads(r.stdout)
    if not data['commands']:
     progress=[json.loads(x)for x in (run/'progress.jsonl').read_text().splitlines()]
     current=progress[-1];changed=current['tick']
     for item in reversed(progress):
      if item['population']!=current['population']:break
      changed=item['tick']
     if current['tick']-changed>=15000 and current.get('recentFood',{}).get('produced',0)>=current.get('recentFood',{}).get('consumed',0):
      r=subprocess.run([str(P/'Toolchain/bin/lua'),str(G/'Tools/gameplay_inspect.lua'),str(P/'LegacyPrivate/LegacyPublish'),str(P/'LegacyPrivate/BackupBundle/LegacySource'),str(f),'grow',str(serial)],text=True,capture_output=True)
      if r.returncode==0:data=json.loads(r.stdout)
    data['inspectorSha256']=inspectorSha
    log.write(json.dumps(data,ensure_ascii=False)+'\n');log.flush()
    if data['commands']:
     temp=run/'orders.support.pending';temp.write_text(json.dumps(data,ensure_ascii=False));temp.replace(run/'orders.json');print(data['diagnosticTick'],data['reason'],len(data['commands']),flush=True)
  time.sleep(3)
