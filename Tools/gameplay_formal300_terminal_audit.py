#!/usr/bin/env python3
"""Audit complete actual exact-codec state even when the retained save oracle fails.
No Native world is restored. A gameplay proof never overrides a storage failure.
"""
import argparse,collections,hashlib,json,struct
from pathlib import Path
G=Path(__file__).resolve().parents[1];p=argparse.ArgumentParser();p.add_argument('run',type=Path);p.add_argument('--state',default='last-native-state.json');p.add_argument('--anchor',type=Path);p.add_argument('--report',required=True);a=p.parse_args();assert a.report.startswith('gameplay-')and a.report.endswith('.json')and'/'not in a.report;run=a.run.resolve()
def sha(p):
 h=hashlib.sha256()
 with p.open('rb')as f:
  while True:
   b=f.read(1024*1024)
   if not b:break
   h.update(b)
 return h.hexdigest()
def get(t,k):
 for i in range(1,len(t or[]),2):
  if t[i]=='s'+k:return t[i+1]
def val(x):
 if not isinstance(x,str):return x
 if x.startswith('s'):return x[1:]
 if x.startswith('i'):return int(x[1:])
 if x.startswith('f'):return struct.unpack('>d',bytes.fromhex(x[1:]))[0]
 raise ValueError(x)
def pairs(t):return((val(t[i]),t[i+1])for i in range(1,len(t or[]),2))
def unpack(x):
 if isinstance(x,list):return{k:unpack(v)for k,v in pairs(x)}
 return val(x)
def seq(t):return[unpack(v)for _,v in pairs(t)]
def load(path):
 d=json.loads(path.read_bytes());assert d['schema']=='kam-lua-exact-2';return get(d['data'],'world')
foods=['wtBread','wtCuredMeat','wtSaltFish','wtWine'];imports=set(foods+['wtSausage','wtCorn','wtFlour','wtPig','wtRawMeat','wtFish','wtSalt','wtBrine','wtGrapes']);animals={'utWolf','utFish','utWatersnake','utSeastar','utCrab','utWaterflower','utWaterleaf','utDuck'}
def people(w):return{uid:unpack(u)for uid,u in pairs(get(w,'units'))if val(get(u,'team'))in[None,'player']and val(get(u,'type'))not in animals}
def stock(w):
 result=collections.Counter()
 for _,b in pairs(get(w,'buildings')):
  if val(get(b,'team'))in[None,'player']and val(get(b,'state'))=='complete':
   for ware,n in pairs(get(b,'inventory')):
    if ware in foods:result[ware]+=val(n)
 for name in['units','groundCargo']:
  for _,u in pairs(get(w,name)):
   if val(get(u,'team'))in[None,'player']and(name!='units'or get(u,'alive')is True):
    c=get(u,'carry');ware=val(get(c,'ware'))
    if ware in foods:result[ware]+=val(get(c,'quantity'))
 return result
initial=load(run/'initial.json');final=load(run/a.state);tick=val(get(final,'tick'));progress={}
with(run/'progress.jsonl').open()as f:
 for line in f:
  if line.endswith('\n'):
   row=json.loads(line);progress[row['tick']]=row
last=progress[max(k for k in progress if k<=tick)];start=last.get('stableFrom');assert start is not None,'no actual stable formation window';startRow=progress[start];humans=people(final);cohort={uid for uid,u in humans.items()if u['alive']};military={uid for uid in cohort if humans[uid]['type']=='utMilitia'};civilian=cohort-military;lastSeek={};visits=collections.defaultdict(set);produced=collections.Counter();consumed=collections.Counter();delivered=collections.Counter();restored=collections.Counter();stableBirths=[];stableDeaths=[];wholeImports=[];allRestoration=0;foodCommands=[];stableEquip=[]
for _,tag in pairs(get(final,'events')):
 e=unpack(tag);kind=e['kind'];t=e['tick'];ware=e.get('ware');n=e.get('quantity',1);uid=e.get('targetUnitId',e.get('unitId'))
 if kind=='seekFood':lastSeek[e['unitId']]='inn:'+str(t)
 if(kind=='resourceBought'or kind=='produce'and e.get('reason')=='money house resource purchase')and ware in imports:wholeImports.append(e)
 if t<=start:continue
 if kind in['death','hungerDeath','killed']:stableDeaths.append(e)
 if kind=='birth':stableBirths.append(e)
 if kind=='equip':stableEquip.append(e)
 if ware in foods:
  if kind=='produce'and e.get('reason')!='money house resource purchase':produced[ware]+=n
  if kind=='foodConsumed':consumed[ware]+=n
  if kind=='delivery'or kind=='foodConsumed'and e.get('deliveryId'):delivered[ware]+=n
 if kind=='conditionRestored'and n>0 and uid in cohort:
  key='served:'+str(e['deliveryId'])if e.get('deliveryId')else lastSeek.get(uid)
  assert key is not None,'nutrition without an actual inn seek or military delivery'
  visits[uid].add(key);restored['military'if uid in military else'civilian']+=n
for line in(run/'commands.jsonl').open():
 if not line.endswith('\n'):continue
 e=json.loads(line);c=e['command']
 if e['accepted']and c['kind']=='buyResource'and c['ware']in imports:foodCommands.append(e)
vectors={'N':(0,-1),'NE':(1,-1),'E':(1,0),'SE':(1,1),'S':(0,1),'SW':(-1,1),'W':(-1,0),'NW':(-1,-1)};forms=[];formationIds=[];bad=[]
for gid,tag in pairs(get(final,'squads')):
 g=unpack(tag);ids=[g['unitIds'][i]for i in sorted(g.get('unitIds',{}))]
 if len(ids)!=12 or g.get('width')!=4 or g.get('state')!='ready':continue
 vx,vy=vectors[g['facing']];okay=set(ids)<=military
 for i,uid in enumerate(ids):
  r,c=divmod(i,4);side=[0,1,-1,2][c];x=g['x']-vy*side-vx*r;y=g['y']+vx*side-vy*r;u=humans[uid];slot=g['slots'][uid]
  okay=okay and u.get('squadId')==gid and slot['x']==x and slot['y']==y and abs(u['x']-x)<=.18 and abs(u['y']-y)<=.18
 if okay:forms.append(gid);formationIds+=ids
 else:bad.append(gid)
endStock=stock(final);stockLedger={ware:startRow['stock'].get(ware,0)+produced[ware]-consumed[ware]==endStock[ware]for ware in foods};constantSamples=all(r['population']==300 and r['civilians']==240 and r['military']==60 and r['formations']==5 and r.get('stableFrom')==start for t,r in progress.items()if start<=t<=tick)
nutrition=None
if a.anchor:
 anchorPath=a.anchor.resolve();anchor=load(anchorPath);anchorTick=val(get(anchor,'tick'));anchorHumans=people(anchor);anchorCohort={uid for uid,u in anchorHumans.items()if u['alive']};gain=0;intervening=[];prefix=get(anchor,'events');allEvents=get(final,'events');sameEventPrefix=len(prefix)<=len(allEvents)and prefix==allEvents[:len(prefix)]
 for _,tag in pairs(allEvents):
  e=unpack(tag)
  if e['tick']<=anchorTick:continue
  if e['kind']=='conditionRestored'and e.get('unitId')in cohort:gain+=e['quantity']
  if e['kind']in['birth','death','hungerDeath','equip']:intervening.append(e)
 before=sum(u['condition']for uid,u in anchorHumans.items()if uid in anchorCohort);after=sum(humans[uid]['condition']for uid in cohort);spent=val(get(get(final,'stats'),'conditionConsumed'))-val(get(get(anchor,'stats'),'conditionConsumed'));nutrition={'anchor':str(anchorPath),'anchorSha256':sha(anchorPath),'fromTick':anchorTick,'toTick':tick,'actualPriorSnapshotEventHistoryIsExactPrefix':sameEventPrefix,'same300LivingPeople':anchorCohort==cohort and len(cohort)==300,'birthDeathOrEquipmentResets':intervening,'initialTotalCondition':before,'actualRestoredCondition':gain,'actualRecordedConditionConsumption':spent,'actualFinalTotalCondition':after,'expectedFinalTotalCondition':before+gain-spent,'conserved':sameEventPrefix and anchorCohort==cohort and len(cohort)==300 and not intervening and before+gain-spent==after}
checks={'formalPeaceNormalNew0':val(get(initial,'tick'))==0 and val(get(get(initial,'campaign'),'mode'))=='peace'and val(get(get(initial,'campaign'),'difficulty'))=='normal'and len(people(initial))==9,'actual300With240CiviliansAnd60Militia':len(cohort)==300 and len(civilian)==240 and len(military)==60,'allHistoricalHumanDeathsZero':all(u['alive']for u in humans.values()),'samePopulationAnd5FormationsAcrossRecordedStableSamples':constantSamples,'stableAtLeast40000ActualTicks':tick-start>=40000,'everyActualPersonHasTwoDistinctRealMeals':all(len(visits[uid])>=2 for uid in cohort),'fiveActualNative12Person4By3Formations':len(forms)==5 and len(formationIds)==60 and set(formationIds)==military and not bad,'stableNoBirthDeathEquipmentReset':not stableBirths and not stableDeaths and not stableEquip,'all4FoodsActuallyProducedDeliveredConsumed':all(produced[w]>0 and delivered[w]>0 and consumed[w]>0 for w in foods),'actualProductionCoversConsumption':sum(produced.values())>=sum(consumed.values()),'actualEndingStockAtLeastStartingStock':sum(endStock.values())>=sum(startRow['stock'].values()),'all4FoodStockLedgersConserved':all(stockLedger.values()),'noFoodOrIngredientImportOrdersOrPurchasesThroughoutWholeChallenge':not foodCommands and not wholeImports}
if nutrition is not None:checks['actualConditionNutritionConservedFromImmutableWitness']=nutrition['conserved']
report={'schema':'formal300-independent-terminal-audit-1','runDirectory':str(run),'actualState':a.state,'actualStateSha256':sha(run/a.state),'fromNativeNewTick0':True,'snapshotLoadedAsInput':False,'independentReadOnlyAudit':True,'actualTick':tick,'stableFromTick':start,'actualStableTicks':tick-start,'actualLivingPeople':len(cohort),'historicalHumans':len(humans),'peopleWithTwoDistinctMeals':sum(len(visits[uid])>=2 for uid in cohort),'produced':dict(produced),'delivered':dict(delivered),'consumed':dict(consumed),'initialPhysicalFoodStock':startRow['stock'],'actualFinalPhysicalFoodStock':dict(endStock),'foodStockLedger':stockLedger,'actualNutritionRestoredByRole':dict(restored),'nutritionConservationWitness':nutrition,'checks':checks,'gameplayPassedIndependently':all(checks.values()),'M6Complete':False,'limitation':'Storage and migrated-bundle completion are separate requirements. This audit does not replace or relabel an original NativeSave failure or a missing original terminal report.'};(G/'Docs/validation'/a.report).write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n');print(report['actualTick'],report['gameplayPassedIndependently'],{k:v for k,v in checks.items()if not v})
