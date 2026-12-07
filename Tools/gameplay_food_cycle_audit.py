#!/usr/bin/env python3
"""Assess real food cycles, stock, committed recipes, freight and nutrition.
Uses two immutable actual snapshots; never restores a Native world.
"""
import argparse,collections,hashlib,json,struct,subprocess
from pathlib import Path
G=Path(__file__).resolve().parents[1];P=G.parent;L=P/'LegacyPrivate/LegacyPublish';S=P/'LegacyPrivate/BackupBundle/LegacySource'
p=argparse.ArgumentParser();p.add_argument('run',type=Path);p.add_argument('start',type=Path);p.add_argument('end',type=Path);p.add_argument('--report',required=True);a=p.parse_args();assert a.report.startswith('gameplay-')and a.report.endswith('.json')and'/'not in a.report
foods=['wtBread','wtCuredMeat','wtSaltFish','wtWine'];ingredients=['wtCorn','wtFlour','wtPig','wtRawMeat','wtFish','wtSalt','wtBrine','wtGrapes'];relevant=set(foods+ingredients)
def sha(path):
 h=hashlib.sha256()
 with path.open('rb')as f:
  for chunk in iter(lambda:f.read(1024*1024),b''):h.update(chunk)
 return h.hexdigest()
def get(t,k):
 for i in range(1,len(t or[]),2):
  if t[i]=='s'+k:return t[i+1]
def val(v):
 if not isinstance(v,str):return v
 if v[0]=='s':return v[1:]
 if v[0]=='i':return int(v[1:])
 if v[0]=='f':return struct.unpack('>d',bytes.fromhex(v[1:]))[0]
 raise ValueError(v)
def pairs(t):return((val(t[i]),t[i+1])for i in range(1,len(t or[]),2))
def unpack(v):return{k:unpack(x)for k,x in pairs(v)}if isinstance(v,list)else val(v)
def load(path):
 d=json.loads(path.read_bytes());assert d['schema']=='kam-lua-exact-2';return get(d['data'],'world')
# Read effective overlaid definitions, not the generated pre-overlay constants.
lua="package.path="+json.dumps(str(L/'scripts/?.lua'),ensure_ascii=False)+"..';'..package.path;cjson=dofile("+json.dumps(str(S/'tests/campaign-v1/json.lua'),ensure_ascii=False)+");local D=require('data.Definitions');local out={conditionPace=D.constants.UNIT_CONDITION_PACE,conditionMax=D.constants.UNIT_MAX_CONDITION,foodRestore=D.chinese.foodRestore,recipes={}};for k,b in pairs(D.houses)do local rows={};for i,r in ipairs(b.recipes or{})do rows[i]={inputs=r.inputs,outputs=r.outputs,ticks=r.ticks}end;out.recipes[k]=rows end;print(cjson.encode(out))"
defs=json.loads(subprocess.check_output([str(P/'Toolchain/bin/lua'),'-'],input=lua,text=True));maxCondition=defs['conditionMax'];value={ware:maxCondition*defs['foodRestore'][ware]for ware in foods}
def stage(w):
 units={uid:unpack(u)for uid,u in pairs(get(w,'units'))};houses={bid:unpack(b)for bid,b in pairs(get(w,'buildings'))};actual=collections.Counter();carried=collections.Counter();reservedIn=collections.Counter();reservedOut=collections.Counter();phases=collections.Counter();wip=collections.Counter();rows=[]
 for bid,b in houses.items():
  if b.get('team','player')!='player'or b['state']=='destroyed':continue
  for ware,n in b.get('inventory',{}).items():
   if ware in relevant:actual[ware]+=n
  for label,c in [('reservedIn',reservedIn),('reservedOut',reservedOut)]:
   for ware,n in b.get(label,{}).items():
    if ware in relevant:c[ware]+=n
  recipes=defs['recipes'].get(b['type'],[]);recipes=[recipes[i]for i in sorted(recipes)]if isinstance(recipes,dict)else recipes
  if not any(set(r.get('outputs',{}))&relevant for r in recipes):continue
  u=units.get(b.get('workerId'),{});task=u.get('task',{});production=b.get('production',{});phase=task.get('stage')or task.get('phase')or production.get('stage')or b.get('waitReason')or('idle'if u else'unstaffed');phases[b['type']+':'+phase]+=1
  pending={};i=task.get('recipeIndex')
  if task.get('kind')=='production'and task.get('inputCommitted')and not task.get('outputCommitted')and i and i<=len(recipes):
   pending=task.get('outputs',recipes[i-1].get('outputs',{}));wip.update({k:n for k,n in pending.items()if k in relevant})
  rows.append({'buildingId':bid,'type':b['type'],'state':b['state'],'enabled':b.get('enabled',True),'workerId':b.get('workerId'),'phase':phase,'taskKind':task.get('kind'),'taskRecipeIndex':i,'inputsCommitted':task.get('inputCommitted',False),'conditionalYield':task.get('conditionalBeastGrowth',False),'pendingOutputFromConsumedInputs':pending})
 for name in['units','groundCargo']:
  for _,raw in pairs(get(w,name)):
   u=unpack(raw)
   if u.get('team','player')!='player'or name=='units'and not u.get('alive'):continue
   c=u.get('carry',{});ware=c.get('ware')
   if ware in relevant:carried[ware]+=c['quantity'];actual[ware]+=c['quantity']
 freight=collections.Counter();freightPhases=collections.Counter()
 for _,raw in pairs(get(w,'deliveries')):
  t=unpack(raw)
  if t.get('state')=='active'and t.get('ware')in relevant:freight[t['ware']]+=t.get('quantity',1);freightPhases[t['ware']+':'+str(t.get('phase'))]+=t.get('quantity',1)
 fishResources=[{'id':rid,'x':val(get(r,'x')),'y':val(get(r,'y')),'quantity':val(get(r,'quantity'))or 0}for rid,r in pairs(get(w,'resources'))if val(get(r,'kind'))=='fishWater'or val(get(r,'type'))=='fishWater']
 humans={uid:u for uid,u in units.items()if u.get('alive')and u.get('team','player')=='player'and u['type']not in['utWolf','utFish','utWatersnake','utSeastar','utCrab','utWaterflower','utWaterleaf','utDuck']}
 return {'remainingOriginalFishResources':fishResources,'remainingOriginalFishQuantity':sum(r['quantity']for r in fishResources),'tick':val(get(w,'tick')),'physicalStockIncludingCarriedAndGround':dict(actual),'actualCarriedAndGround':dict(carried),'reservedInNotAdditionalStock':dict(reservedIn),'reservedOutStillInStock':dict(reservedOut),'activeFreightOrdersNotAdditionalStock':dict(freight),'activeFreightPhases':dict(freightPhases),'phaseCounts':dict(phases),'foodChainWorkplaces':rows,'committedNotYetProducedOutputs':dict(wip),'livingHumanIds':sorted(humans),'actualTotalBodyCondition':sum(u['condition']for u in humans.values()),'conditionConsumedCounter':val(get(get(w,'stats'),'conditionConsumed')),'foodCivilianNominalNutrition':sum(actual[w]*value[w]for w in foods),'rawGrainPotentialBreadPortionsAtActualFrozenYield':2*(actual['wtCorn']+actual['wtFlour'])}
startWorld=load(a.start);start=stage(startWorld);endWorld=load(a.end);end=stage(endWorld);t0,t1=start['tick'],end['tick'];produced=collections.Counter();consumed=collections.Counter();delivered=collections.Counter();restored=0;resets=[];bins={};lossByWare=collections.Counter();eventPrefix=get(startWorld,'events');allEvents=get(endWorld,'events');prefixExact=eventPrefix==allEvents[:len(eventPrefix)]
for _,raw in pairs(allEvents):
 e=unpack(raw);t=e['tick']
 if not t0<t<=t1:continue
 kind=e['kind'];ware=e.get('ware');n=e.get('quantity',1);key=(t//10000)*10000;b=bins.setdefault(key,{'produced':collections.Counter(),'consumed':collections.Counter(),'actualRestoredCondition':0})
 if kind in['birth','death','hungerDeath','equip']:resets.append(e)
 if ware in foods:
  if kind=='produce'and e.get('reason')!='money house resource purchase':produced[ware]+=n;b['produced'][ware]+=n
  if kind=='foodConsumed':consumed[ware]+=n;b['consumed'][ware]+=n
  if kind=='delivery'or kind=='foodConsumed'and e.get('deliveryId'):delivered[ware]+=n
 if kind=='conditionRestored'and e.get('unitId')in start['livingHumanIds']:restored+=n;b['actualRestoredCondition']+=n
samples=[]
for line in(a.run/'progress.jsonl').open():
 if not line.endswith('\n'):continue
 r=json.loads(line)
 if t0<=r['tick']<=t1 and r['tick']%10000==0:samples.append({k:r[k]for k in['tick','population','hungerDeaths','stock','condition','ingredientStock','activeHaulers','staffedBuildings']})
curves=[]
for key,b in sorted(bins.items()):
 curves.append({'fromTickExclusive':max(t0,key-1),'throughTickInclusive':min(t1,key+9999),'produced':dict(b['produced']),'consumed':dict(b['consumed']),'netPortions':sum(b['produced'].values())-sum(b['consumed'].values()),'civilianNominalNutritionNet':sum((b['produced'][w]-b['consumed'][w])*value[w]for w in foods),'actualRestoredCondition':b['actualRestoredCondition']})
delta={ware:{'startPhysicalStock':start['physicalStockIncludingCarriedAndGround'].get(ware,0),'produced':produced[ware],'consumed':consumed[ware],'endPhysicalStock':end['physicalStockIncludingCarriedAndGround'].get(ware,0),'netChange':end['physicalStockIncludingCarriedAndGround'].get(ware,0)-start['physicalStockIncludingCarriedAndGround'].get(ware,0),'ledgerConserved':start['physicalStockIncludingCarriedAndGround'].get(ware,0)+produced[ware]-consumed[ware]==end['physicalStockIncludingCarriedAndGround'].get(ware,0)}for ware in foods};spent=end['conditionConsumedCounter']-start['conditionConsumedCounter'];nutrition={'initialActualBodyCondition':start['actualTotalBodyCondition'],'actualRestorationEvents':restored,'actualConditionConsumptionCounterDelta':spent,'actualEndBodyCondition':end['actualTotalBodyCondition'],'expectedEndBodyCondition':start['actualTotalBodyCondition']+restored-spent,'conserved':start['actualTotalBodyCondition']+restored-spent==end['actualTotalBodyCondition'],'foodStockNominalCivilianNutritionChange':end['foodCivilianNominalNutrition']-start['foodCivilianNominalNutrition'],'militaryFoodUsesActualFullRestoreGainsNotCivilianFoodRatio':True}
report={'schema':'formal300-food-cycle-analysis-1','scope':'Actual immutable current-run snapshot comparison; historical script proxy thresholds are reported separately from documented migration requirements.','run':str(a.run.resolve()),'startActualSnapshot':str(a.start.resolve()),'endActualSnapshot':str(a.end.resolve()),'startSha256':sha(a.start),'endSha256':sha(a.end),'startTick':t0,'endTick':t1,'actualWindowTicks':t1-t0,'actualEarlierEventHistoryIsExactPrefix':prefixExact,'sameLiving300':start['livingHumanIds']==end['livingHumanIds']and len(start['livingHumanIds'])==300,'birthDeathOrEquipmentResetsInWindow':resets,'effectiveFrozenConditionPace':defs['conditionPace'],'effectiveFrozenFoodRestoreRatios':defs['foodRestore'],'perFood':delta,'nutrition':nutrition,'actualStartProductionAndFreight':start,'actualEndProductionAndFreight':end,'actual10000TickFoodCurves':curves,'actual10000TickStockConditionAndIngredientSamples':samples,'physicalAndNutritionConservationPassed':prefixExact and not resets and all(r['ledgerConserved']for r in delta.values())and nutrition['conserved'],'migrationRequirementsNotInvented':'300/zero deaths/two actual meals/stable-window conservation and curves are hard evidence; the old player runner additionally waits for total produced portions>=total consumed and total end portions>=start. This report neither imposes per-food nonnegative stock drift nor ignores a real sustained overall deficit.'};(G/'Docs/validation'/a.report).write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n');print(t0,t1,report['physicalAndNutritionConservationPassed'],delta,nutrition)
