#!/usr/bin/env python3
"""Summarize independent current-plan attempts and audit a completed stable cohort."""
import collections,hashlib,json,struct
from pathlib import Path
G=Path(__file__).resolve().parents[1];V=G/'Docs/validation'
def read(p):return json.loads(p.read_bytes())
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def unpack(v):
 if isinstance(v,list):return {unpack(v[i]):unpack(v[i+1])for i in range(1,len(v),2)}
 if isinstance(v,str):
  if v[0]=='s':return v[1:]
  if v[0]=='i':return int(v[1:])
  if v[0]=='f':return struct.unpack('>d',bytes.fromhex(v[1:]))[0]
 return v
rows=[]
for p in sorted(V.glob('gameplay-formal300-source-current-plan*.json')):
 meta=read(p);run=Path(meta['runDirectory']);row={'evidence':p.name,'runDirectory':str(run),'status':meta['status'],'planName':meta.get('planName',''),'planSha256':meta.get('currentPlanSha256')}
 progress=run/'progress.json'
 if progress.exists():
  data=read(progress);row.update({k:data[k]for k in ['tick','population','civilians','military','hungerDeaths','formations','peopleWithTwoMeals','stock']})
 death=run/'first-death.json'
 if death.exists():
  data=read(death);row['firstDeath']={k:v for k,v in data.items()if k!='preceding'};row['firstDeath']['firstPreceding']=data['preceding'][0];row['firstDeath']['lastPreceding']=data['preceding'][-1]
 result=run/'report.json'
 if result.exists():
  report=read(result);row['passed']=report['passed'];row['humanDeaths']=report['humanDeaths'];row['nativeCheckPassed']=report['nativeCheckPassed']
  if report['passed']:
   stable=report['stable'];start=stable['tick'];end=report['tick'];cohort={x['id']for x in stable['members']}
   restoreMeals=collections.defaultdict(set);restoredNutrition=collections.Counter();lastSeek={};produced=collections.Counter();consumed=collections.Counter();imports=[];deaths=[];births=[]
   for line in(run/'events.jsonl').open():
    e=json.loads(line);tick=e['tick'];kind=e['kind'];uid=e.get('targetUnitId',e.get('unitId'))
    if kind=='seekFood':lastSeek[e['unitId']]='inn:'+str(tick)
    if tick<=start:continue
    if kind in ['death','hungerDeath','killed']:deaths.append(e)
    if kind=='birth':births.append(e)
    ware=e.get('ware');n=e.get('quantity',1)
    if kind=='resourceBought'and ware in {'wtBread','wtCuredMeat','wtSaltFish','wtWine','wtCorn','wtFlour','wtPig','wtRawMeat','wtFish','wtSalt','wtBrine','wtGrapes'}:imports.append(e)
    if ware in {'wtBread','wtCuredMeat','wtSaltFish','wtWine'}:
     if kind=='produce'and e.get('reason')!='money house resource purchase':produced[ware]+=n
     if kind=='foodConsumed':consumed[ware]+=n
    if kind=='conditionRestored'and n>0 and uid in cohort:
     key='served:'+str(e['deliveryId'])if e.get('deliveryId')else lastSeek.get(uid)
     assert key is not None,'meal visit without a real seekFood or military delivery'
     restoreMeals[uid].add(key);restoredNutrition['military'if next(x['military']for x in stable['members']if x['id']==uid)else'civilian']+=n
   final=unpack(read(run/'last-native-state.json')['data']);world=final['world'];units=world['units'];living={uid for uid,u in units.items()if u.get('alive')and u.get('team','player')=='player'}
   audit={'stableStart':start,'endTick':end,'stableTicks':end-start,'sameCohort':cohort==living,'cohortSize':len(cohort),'peopleWithTwoIndependentMealVisits':sum(len(restoreMeals[u])>=2 for u in cohort),'stableDeaths':deaths,'stableBirths':births,'foodOrIngredientImports':imports,'produced':dict(produced),'consumed':dict(consumed),'actualFinalSha256':sha(run/'last-native-state.json')}
   audit['foodStockConservation']={ware:stable['stock'].get(ware,0)+produced[ware]-consumed[ware]==report['final']['stock'].get(ware,0)for ware in ['wtBread','wtCuredMeat','wtSaltFish','wtWine']}
   audit['actualConditionRestored']=dict(restoredNutrition)
   audit['nutritionMatchesNativeJournal']=dict(restoredNutrition)==stable['actualRestored']
   audit['passed']=all(audit['foodStockConservation'].values())and audit['nutritionMatchesNativeJournal']and end-start>=40000 and len(cohort)==300 and cohort==living and all(len(restoreMeals[u])>=2 for u in cohort)and not deaths and not births and not imports and produced==collections.Counter(stable['produced'])and consumed==collections.Counter(stable['consumed'])
   row['independentStableAudit']=audit
 rows.append(row)
output={'schema':'current-plan-attempts-1','passed':any(r.get('independentStableAudit',{}).get('passed')for r in rows),'rulesChanged':False,'stockPeopleConditionOrTimeInjected':False,'attempts':rows,'note':'Every failed attempt remains a separate formal Native.New0 run. Public player policy changes and manual public orders are recorded; no historical checkpoint is used as game input.'}
(V/'gameplay-current-plan-attempts.json').write_text(json.dumps(output,indent=2,ensure_ascii=False)+'\n')
print(json.dumps([{k:r.get(k)for k in ['planName','status','tick','population','humanDeaths','passed']}for r in rows],ensure_ascii=False))
