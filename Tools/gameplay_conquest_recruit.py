#!/usr/bin/env python3
"""One-shot legal local recruiting plan from an execution-confirmed snapshot.
Emits player commands only; never restores or writes simulation state.
"""
import argparse,hashlib,json,struct
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('snapshot',type=Path);p.add_argument('run',type=Path);p.add_argument('--front',type=int,default=12);a=p.parse_args();raw=a.snapshot.read_bytes();data=json.loads(raw)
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
def seq(t):return[v for _,v in pairs(t)]
w=get(data['data'],'world');buildings={uid:b for uid,b in pairs(get(w,'buildings'))if val(get(b,'team'))in[None,'player']and val(get(b,'state'))=='complete'and get(b,'enabled')is not False};units={uid:u for uid,u in pairs(get(w,'units'))if get(u,'alive')is True and val(get(u,'team'))in[None,'player']};schools={uid:b for uid,b in buildings.items()if val(get(b,'type'))=='htSchool'};barracks={uid:b for uid,b in buildings.items()if val(get(b,'type'))=='htBarracks'};melee=sum(val(get(u,'type'))in['utMilitia','utAxeFighter','utSwordFighter','utBarbarian','utWarrior']for u in units.values());recruits=[u for u in units.values()if val(get(u,'type'))=='utRecruit'];pending=sum(sum(val(get(q,'unitType'))=='utRecruit'for q in seq(get(b,'queue')))+(val(get(get(b,'schoolJob'),'unitType'))=='utRecruit')for b in schools.values());commands=[];decisions=[];cash=sum(max(0,(val(get(get(b,'inventory'),'wtCopper'))or 0)-(val(get(get(b,'reservedOut'),'wtCopper'))or 0))for b in buildings.values());missing=max(0,a.front-melee-len(recruits)-pending)
# Complete the real recruits that already chose a different armory from the
# historical global-ID-first player's preferred captured barracks.
for bid,b in sorted(barracks.items()):
 assigned=[u for u in recruits if val(get(u,'barracksId'))==bid];queued=len(seq(get(b,'queue')));axes=max(0,(val(get(get(b,'inventory'),'wtAxe'))or 0)-(val(get(get(b,'reservedOut'),'wtAxe'))or 0));n=min(max(0,len(assigned)-queued),max(0,axes-queued))
 commands.extend({'kind':'queueUnit','buildingId':bid,'unitType':'utMilitia'}for _ in range(n))
# Train at the actual local school so original nearest-barracks assignment
# reaches the armory that owns the queued equipment. All fees/materials native.
for bid,b in sorted(barracks.items()):
 if missing<=0 or cash<10:break
 existing=len(seq(get(b,'queue')));axes=max(0,(val(get(get(b,'inventory'),'wtAxe'))or 0)-(val(get(get(b,'reservedOut'),'wtAxe'))or 0));capacity=axes-sum(1 for c in commands if c['buildingId']==bid)
 if capacity<=0:continue
 ordered=sorted(schools.items(),key=lambda z:(val(get(z[1],'x'))-val(get(b,'x')))**2+(val(get(z[1],'y'))-val(get(b,'y')))**2)
 for sid,school in ordered:
  sq=seq(get(school,'queue'));job=get(school,'schoolJob');used=len(sq)+(1 if job else 0)+sum(c['buildingId']==sid for c in commands);free=max(0,6-used)
  if not free:continue
  count=min(missing,capacity,free,cash//10)
  if not count:continue
  commands.extend({'kind':'queueUnit','buildingId':sid,'unitType':'utRecruit'}for _ in range(count))
  equip=max(0,count-existing);commands.extend({'kind':'queueUnit','buildingId':bid,'unitType':'utMilitia'}for _ in range(equip));decisions.append({'schoolId':sid,'actualBarracksId':bid,'actualAxes':axes,'existingEquipmentQueue':existing,'paidRecruitOrders':count,'additionalEquipmentOrders':equip});missing-=count;cash-=count*10;break
request={'snapshot':True,'pauseArmy':True,'commands':commands,'reason':'current-plan-v6-local-recruiting: after annexation, the historical policy chooses the lowest-ID captured barracks while native recruits still choose their physically nearest barracks. Equip actual assigned recruits where they really are and train replacements at the actual local schools near captured queued axes; temporarily hold only automatic player assault orders while re-forming the paid army. Original fees, recruitment identity, equipment, hunger, enemy and victory rules are unchanged.','planningSnapshot':str(a.snapshot.resolve()),'planningSnapshotSha256':hashlib.sha256(raw).hexdigest(),'planningTick':val(get(w,'tick')),'actualMelee':melee,'actualRecruits':len(recruits),'actualQueuedRecruits':pending,'targetMelee':a.front,'decisions':decisions,'unfilledMeleePlacesAfterOrders':missing,'noAuthorityRestoreOrInjection':True,'plannerSha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest()}
run=a.run.resolve();temp=run/'strategy.pending';temp.write_text(json.dumps(request,ensure_ascii=False));temp.replace(run/'strategy.json')
with(run/'external-player-plans.jsonl').open('a')as f:f.write(json.dumps(request,ensure_ascii=False)+'\n')
print(json.dumps({'tick':request['planningTick'],'commands':len(commands),'decisions':decisions,'remaining':missing},ensure_ascii=False))
