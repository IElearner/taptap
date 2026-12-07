#!/usr/bin/env python3
"""Compare flushed source/bundle journals at a common actual Native tick.
Streaming audit only: no world decode, restore, planner or authority operation.
"""
import argparse,hashlib,json,time
from pathlib import Path
G=Path(__file__).resolve().parents[1];p=argparse.ArgumentParser();p.add_argument('source',type=Path);p.add_argument('bundle',type=Path);p.add_argument('--report',required=True);a=p.parse_args();assert a.report.startswith('gameplay-')and a.report.endswith('.json')and'/'not in a.report
s=a.source.resolve();b=a.bundle.resolve()
def complete(path):
 with path.open('rb')as f:
  for line in f:
   if not line.endswith(b'\n'):break
   yield line,json.loads(line)
samples={}
for name,r in [('source',s),('bundle',b)]:samples[name]={row['tick']:(raw,row)for raw,row in complete(r/'progress.jsonl')}
through=min(max(samples['source']),max(samples['bundle']))-1000;assert through>=0
checks={};artifacts={};deathEvents=[0,0]
for name in ['progress.jsonl','commands.jsonl','events.jsonl']:
 hashes=[hashlib.sha256(),hashlib.sha256()];counts=[0,0];mismatch=[]
 def prefix(folder):
  for raw,row in complete(folder/name):
   tick=row.get('tick',0)
   if tick>through or name=='commands.jsonl'and tick>=through:break
   yield raw,row
 left,right=iter(prefix(s)),iter(prefix(b));sentinel=object()
 while True:
  x=next(left,sentinel);y=next(right,sentinel)
  if x is sentinel and y is sentinel:break
  for i,item in enumerate([x,y]):
   if item is not sentinel:
    hashes[i].update(item[0]);counts[i]+=1
    if name=='events.jsonl'and item[1].get('kind')in['death','hungerDeath']:deathEvents[i]+=1
  if x is sentinel or y is sentinel or x[0]!=y[0]:
   if len(mismatch)<3:mismatch.append({'line':max(counts),'source':None if x is sentinel else x[1],'bundle':None if y is sentinel else y[1]})
 artifacts[name]={'sourceRows':counts[0],'bundleRows':counts[1],'sourcePrefixSha256':hashes[0].hexdigest(),'bundlePrefixSha256':hashes[1].hexdigest(),'firstDifferences':mismatch,'byteExact':counts[0]==counts[1]and hashes[0].digest()==hashes[1].digest()};checks[name]=artifacts[name]['byteExact']
report={'schema':'formal300-live-follow-audit-1','capturedUnixSeconds':time.time(),'sourceRun':str(s),'bundleRun':str(b),'fromNativeNewTick0':True,'throughActualNativeTick':through,'sourceLatestSampleTick':max(samples['source']),'bundleLatestSampleTick':max(samples['bundle']),'sampledPopulation':samples['source'][through][1]['population'],'sampledHungerDeaths':samples['source'][through][1]['hungerDeaths'],'observedDeathOrHungerDeathEventCounts':{'source':deathEvents[0],'bundle':deathEvents[1]},'noFirstDeathFailureFilesPresent':not(s/'first-death.json').exists()and not(b/'first-death.json').exists(),'snapshotLoadedAsInput':False,'streamingJournalAuditOnly':True,'artifacts':artifacts,'prefixExact':all(checks.values()),'M6Complete':False,'limitation':'Exact common prefix of two still-running formal authorities. Does not claim a300-person food-balance window or completed save/UI/platform acceptance.'};(G/'Docs/validation'/a.report).write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n');print(report['throughActualNativeTick'],report['prefixExact'],{k:v['sourceRows']for k,v in artifacts.items()});raise SystemExit(0 if report['prefixExact']else 1)
