#!/usr/bin/env python3
"""Summarize fresh 300 replay failures without replacing them with historical success."""
import collections,hashlib,json,struct
from pathlib import Path
G=Path(__file__).resolve().parents[1];V=G/'Docs/validation'
def read(p):return json.loads(p.read_bytes())
def native(v):
 if isinstance(v,list):return {native(v[i]):native(v[i+1])for i in range(1,len(v),2)}
 if isinstance(v,str):
  if v.startswith('s'):return v[1:]
  if v.startswith('i'):return int(v[1:])
  if v.startswith('f'):return struct.unpack('>d',bytes.fromhex(v[1:]))[0]
 return v
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
source=read(V/'gameplay-formal300-source-mapped-input.json');bundle=read(V/'gameplay-formal300-bundle-mapped-input.json')
src=Path(source['runDirectory']);bun=Path(bundle['runDirectory']);world=native(read(src/'failure-native-state.json')['data'])['world']
rows=[json.loads(x)for x in(src/'commands.jsonl').read_text().splitlines()]
case=Path(source['workDirectory'])/'formal-peace-seed17-population300-no-deaths-v3'
tape=[json.loads(x)for x in(case/'commands.jsonl').read_text().splitlines()]
metrics=world['campaign']['metrics'];stock=collections.Counter();roles=collections.Counter()
for b in world['buildings'].values():
 if b.get('team','player')=='player'and b['state']!='destroyed':stock.update(b.get('inventory',{}))
for u in world['units'].values():
 if u.get('alive')and u.get('team','player')=='player':roles[u['type']]+=1
result={'schema':'formal300-current-replay-audit-1','passed':False,'targetTick':364000,'historicalStableFrom':318000,'actualFromTick':0,'actualEndTick':world['tick'],
 'freshFormalNativeNew':True,'historicalArchiveMembersVerified':source['archiveMembersVerified'],'historicalFrozenSourcesVerified':source['historicalSourcesVerified'],
 'currentVsHistoricalChangedModules':len(source['currentVsHistoricalSourceChanges']),'initialStateMatchesHistorical':False,
 'failure':{'line':len(rows),'historical':tape[len(rows)-1],'current':rows[-1]},
 'population':sum(roles.values()),'roles':dict(roles),'civilianDeaths':metrics['civilianLosses'],'militaryDeaths':metrics['militaryLosses'],
 'nativeCheckPassed':source['failure.json']['nativeCheck'],'buildingInventoriesAtFailure':dict(sorted(stock.items())),
 'physicalStockScope':'Sum of non-destroyed friendly building inventories only; excludes carried and ground stock. Native.Check separately validates all reservations.',
 'sourceBundleExact':{n:digest(src/n)==digest(bun/n)for n in ['initial.json','commands.jsonl','events.jsonl','progress.jsonl','failure-native-state.json']},
 'timing':{'sourceCpuSeconds':source['cpu.json']['cpuSeconds'],'sourceWallSeconds':source['wallSeconds'],'bundleCpuSeconds':bundle['cpu.json']['cpuSeconds'],'bundleWallSeconds':bundle['wallSeconds'],'nominalPlayerSecondsAtCurrentDisplay1x':world['tick']*.1,'nominalPlayerSecondsAtCurrentDisplay2x':world['tick']*.05,'nominalSecondsAtLegacyMultiplier1':world['tick']*.2},
 'conclusion':'Archived zero-death strategy cannot be replayed unchanged on current formal world: the mine location is no longer legal. Both frozen source and migrated bundle agree exactly. This does not pass M6 or identify a Unity-only regression.',
 'remaining':['Current-baseline legal strategy reaching first 300','Current-baseline stable 318000-364000 segment or equivalent at least 40000 ticks with all 300 residents receiving at least two real meals','Zero deaths and no food/ingredient imports during the stable segment','Native ledger, exact save readback, nutrition and stock conservation through full completed run'],
 'prohibitedWorkaroundsUsed':False,'rulesModified':False,'resourcesOrPeopleInjected':False,'referenceCheckpointLoadedAsGameInput':False}
(V/'gameplay-formal300-current-audit.json').write_text(json.dumps(result,indent=2,ensure_ascii=False)+'\n')
print(json.dumps({k:result[k]for k in ['actualEndTick','population','civilianDeaths','militaryDeaths','sourceBundleExact','failure']},ensure_ascii=False,indent=2))
