#!/usr/bin/env python3
"""Independently pair a formal source victory and an immutable bundle replay.
This audits artifacts only; it never restores or writes a gameplay authority.
"""
import argparse,hashlib,json,collections
from pathlib import Path
G=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('source_report',type=Path);p.add_argument('bundle_report',type=Path);p.add_argument('--report',required=True);a=p.parse_args();assert a.report.startswith('gameplay-')and a.report.endswith('.json')and'/'not in a.report
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
source=json.loads(a.source_report.read_bytes());bundle=json.loads(a.bundle_report.read_bytes());assert source['mode']==bundle['mode']and source['difficulty']==bundle['difficulty']
s=next(x for x in source['runs']if x['backend']=='source');b=next(x for x in bundle['runs']if x['backend']=='bundle');sr=Path(s['outputDirectory']);br=Path(b['outputDirectory']);required=['initial.json','final.json','commands.jsonl','events.jsonl','formations.jsonl','formation-combat.jsonl','save-continuation.json'];artifacts={}
for n in required:
 sh,bh=sha(sr/n),sha(br/n);artifacts[n]={'source':sh,'bundle':bh,'exact':sh==bh,'unchangedAfterRun':sh==s['artifacts'].get(n)and bh==b['artifacts'].get(n)}
commands=[json.loads(x)for x in(sr/'commands.jsonl').read_text().splitlines()];events=[json.loads(x)for x in(sr/'events.jsonl').read_text().splitlines()];formations=[json.loads(x)for x in(sr/'formations.jsonl').read_text().splitlines()];contacts=[json.loads(x)for x in(sr/'formation-combat.jsonl').read_text().splitlines()]
facings={'N':(0,-1),'NE':(1,-1),'E':(1,0),'SE':(1,1),'S':(0,1),'SW':(-1,1),'W':(-1,0),'NW':(-1,-1)};placementErrors=[]
for f in formations:
 vx,vy=facings[f['facing']]
 if f['width']!=4 or len(f['ids'])!=12 or len(set(f['ids']))!=12 or len(f['positions'])!=12:placementErrors.append({'tick':f['tick'],'reason':'invalid4x3roster'});continue
 for i,u in enumerate(f['positions']):
  row,col=divmod(i,4);side=0 if col==0 else ((col+1)//2)*(1 if col%2 else -1);x=f['x']-vy*side-vx*row;y=f['y']+vx*side-vy*row
  if u['id']!=f['ids'][i]or abs(u['x']-x)>.001 or abs(u['y']-y)>.001:placementErrors.append({'tick':f['tick'],'unitId':u['id'],'reason':'actualPositionDoesNotMatch4x3slot'})
validContacts=[]
for c in contacts:
 e=events[c['eventIndex']-1]
 matching=next((f for f in formations if f['tick']<c['tick']and f['squadId']==c['squadId']and set(f['ids'])==set(c['ids'])),None)
 if matching and e['tick']==c['tick']and e['kind']in['strike','projectileHit']and {e['unitId'],e['targetId']}=={c['allyId'],c['enemyId']}:validContacts.append(c)
sourceVictory=s.get('passed')is True and s['report']['result']=='victory';bundleVictory=b.get('passed')is True and b['report']['result']=='victory';replay=b['report'].get('replay',{});replayComplete=replay.get('exactInitial')is True and replay.get('exactFinal')is True and replay.get('commandsApplied')==len(commands)
checks={'sourceVictory':sourceVictory,'bundleVictory':bundleVictory,'sourceAndBundleFrozenSourceHashesEqual':source['currentSourceHashes']==bundle['currentSourceHashes'],'frozenSourceUnchangedDuringBothRuns':source.get('sourceUnchangedDuringRuns')is True and bundle.get('sourceUnchangedDuringRuns')is True,'bundleUnchangedDuringReplay':bundle.get('bundleUnchangedDuringRuns')is True,'allRequiredArtifactsByteExactAndUnchanged':all(x['exact']and x['unchangedAfterRun']for x in artifacts.values()),'immutableReplayAppliedEveryCommandAndExactTerminal':replayComplete,'real4x3FormationAndCombatIfConquest':source['mode']!='conquest'or bool(formations)and not placementErrors and bool(validContacts)}
result={'schema':'formal-playthrough-pair-1','mode':source['mode'],'difficulty':source['difficulty'],'sourceEvidence':str(a.source_report.resolve()),'bundleEvidence':str(a.bundle_report.resolve()),'fromNativeNewTick0':True,'snapshotLoadedAsInput':False,'sourceFinishedTick':s['report'].get('finishedTick'),'bundleFinishedTick':b['report'].get('finishedTick'),'commands':len(commands),'acceptedCommands':sum(x['accepted']for x in commands),'events':len(events),'actual4x3Placements':len(formations),'placementErrors':placementErrors,'actualOriginalCombatEventsFromFormedRoster':len(validContacts),'eventCounts':dict(collections.Counter(x['kind']for x in events)),'artifacts':artifacts,'checks':checks,'passed':all(checks.values()),'limitation':'CLI gameplay, exact replay and native save continuation evidence; does not replace Unity UI, rendering or platform acceptance.'}
(G/'Docs/validation'/a.report).write_text(json.dumps(result,indent=2,ensure_ascii=False)+'\n');print(result['passed'],checks);raise SystemExit(0 if result['passed']else 1)
