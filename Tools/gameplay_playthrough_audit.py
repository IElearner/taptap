#!/usr/bin/env python3
"""Independent compact audit of actual CLI public-command playthrough artifacts."""
import collections,hashlib,json
from pathlib import Path
G=Path(__file__).resolve().parents[1];V=G/'Docs/validation';rows=[]
for p in sorted(V.glob('gameplay-formal-*.json')):
 if p.name.startswith('gameplay-formal300'):continue
 meta=json.loads(p.read_bytes())
 if meta.get('schema')!='current-formal-playthrough-1':continue
 row={'evidence':p.name,'mode':meta['mode'],'difficulty':meta['difficulty'],'currentPlayerPlan':'currentPlayerPolicySha256'in meta,'passed':meta.get('passed',False),'runs':[]}
 for run in meta['runs']:
  out=Path(run['outputDirectory']);events=[json.loads(x)for x in(out/'events.jsonl').read_text().splitlines()];commands=[json.loads(x)for x in(out/'commands.jsonl').read_text().splitlines()];sample=json.loads((out/'samples.jsonl').read_text().splitlines()[-1]);kinds=collections.Counter(e['kind']for e in events)
  produced=collections.Counter();consumed=collections.Counter()
  for e in events:
   if e['kind']=='produce':produced[e['ware']]+=e.get('quantity',1)
   if e['kind']=='foodConsumed':consumed[e['ware']]+=e.get('quantity',1)
  detail={'backend':run['backend'],'fromTick':run['report']['fromTick'],'lastTick':sample['tick'],'result':sample.get('result','unfinished'),'population':sample['population'],'deaths':sample['deaths'],'acceptedCommands':sum(c['accepted']for c in commands),'rejectedCommands':sum(not c['accepted']for c in commands),'nativeCheckPassed':run.get('saveContinuation',{}).get('nativeCheckPassed',False),'completedObjectives':[x['id']for x in sample['objectives']if x.get('done')],'objectiveCount':len(sample['objectives']),'eventCounts':dict(kinds),'actualProduced':dict(produced),'actualFoodConsumed':dict(consumed),'nativeMetrics':sample['metrics'],'saveContinuation':run.get('saveContinuation'),'commandsSha256':hashlib.sha256((out/'commands.jsonl').read_bytes()).hexdigest(),'eventsSha256':hashlib.sha256((out/'events.jsonl').read_bytes()).hexdigest()}
  detail['productionJournalMatchesNativeMetrics']=dict(produced)==sample['metrics']['produced'];detail['actualMealsMatchNativeMetrics']=sum(consumed.values())==sample['metrics']['meals']
  detail['passed']=run.get('passed',False)and detail['productionJournalMatchesNativeMetrics']and detail['actualMealsMatchNativeMetrics']and sample.get('result','unfinished')=='victory'
  row['runs'].append(detail)
 row['independentPassed']=row['passed']and len(row['runs'])==2 and all(r['passed']for r in row['runs']);rows.append(row)
(V/'gameplay-formal-playthrough-audit.json').write_text(json.dumps({'schema':'formal-playthrough-audit-1','runs':rows,'note':'Historical policy failures remain separate evidence. Current-plan changes are player preview/placement choices only. Original Native.New, SourceCommand, Step, mission objectives, rules, numbers and save modules stay authoritative. This CLI evidence does not replace Unity UI or presentation acceptance.'},indent=2,ensure_ascii=False)+'\n')
print([(r['mode'],r['difficulty'],r['currentPlayerPlan'],r['independentPassed'])for r in rows])
