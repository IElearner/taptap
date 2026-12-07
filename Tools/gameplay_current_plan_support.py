#!/usr/bin/env python3
"""Submit only logged player orders; all rules and actual ticks stay native."""
import argparse,hashlib,json,struct,subprocess,time
from pathlib import Path
G=Path(__file__).resolve().parents[1];P=G.parent
p=argparse.ArgumentParser();p.add_argument('run',type=Path);p.add_argument('--after',type=int,default=0);a=p.parse_args();run=a.run.resolve();last=-1

def lines(path):
 if not path.exists():return []
 return [json.loads(x)for x in path.read_bytes().split(b'\n')[:-1]if x]
def serial():
 current=json.loads((run/'orders.json').read_text())if(run/'orders.json').exists()else{}
 return max(100,current.get('serial',0),max((x['orders']['serial']for x in lines(run/'steering.jsonl')),default=0))+1
def write(data):
 temp=run/'orders.support.pending';temp.write_text(json.dumps(data,ensure_ascii=False));temp.replace(run/'orders.json')
def get(table,key):
 for i in range(1,len(table),2):
  if table[i]=='s'+key:return table[i+1]
def scalar(v):
 if not isinstance(v,str):return v
 if v.startswith('s'):return v[1:]
 if v.startswith('i'):return int(v[1:])
 if v.startswith('f'):return struct.unpack('>d',bytes.fromhex(v[1:]))[0]
 raise ValueError(v)
def pairs(t):return ((scalar(t[i]),t[i+1])for i in range(1,len(t or []),2))
def summary(path):
 raw=path.read_bytes();outer=json.loads(raw);assert outer['schema']=='kam-lua-exact-2';world=get(outer['data'],'world')
 armyTypes={'utMilitia','utAxeFighter','utSwordFighter','utBowman','utCrossbowman','utLanceCarrier','utPikeman','utScout','utKnight','utRebel','utRogue','utVagabond','utBarbarian','utWarrior'}
 animals={'utWolf','utFish','utWatersnake','utSeastar','utCrab','utWaterflower','utWaterleaf','utDuck'}
 info={'population':0,'civilians':0,'military':0,'recruits':0,'pending':0,'pendingCivilians':0,'pendingRecruits':0,'cash':0,'tick':scalar(get(world,'tick')),'schools':[],'snapshotSha256':hashlib.sha256(raw).hexdigest()}
 for _,u in pairs(get(world,'units')):
  role=scalar(get(u,'type'))
  if get(u,'alive')is True and scalar(get(u,'team'))in[None,'player']and role not in animals:
   info['population']+=1
   info['military'if role in armyTypes else'recruits'if role=='utRecruit'else'civilians']+=1
 for uid,b in pairs(get(world,'buildings')):
  if scalar(get(b,'team'))not in[None,'player']:continue
  if scalar(get(b,'state'))=='complete':
   inv=get(b,'inventory')or['t'];reserved=get(b,'reservedOut')or['t'];info['cash']+=max(0,(scalar(get(inv,'wtCopper'))or 0)-(scalar(get(reserved,'wtCopper'))or 0))
  if scalar(get(b,'type'))!='htSchool'or scalar(get(b,'state'))=='destroyed':continue
  roles=[];job=get(b,'schoolJob')
  if job:roles.append(scalar(get(job,'unitType')))
  for _,q in pairs(get(b,'queue')):roles.append(scalar(q)if isinstance(q,str)else scalar(get(q,'unitType')))
  info['pending']+=len(roles);info['pendingRecruits']+=roles.count('utRecruit');info['pendingCivilians']+=sum(role!='utRecruit'for role in roles)
  if scalar(get(b,'state'))=='complete'and get(b,'enabled')is not False:info['schools'].append({'id':uid,'slots':max(0,6-len(roles))})
 info['schools'].sort(key=lambda x:x['id']);return info

def finish_queue(log,old):
 # Only stop the PLAYER scheduler while reading an execution-confirmed snapshot.
 # Native.Step, hunger, movement, deliveries, school work and all rules continue.
 number=serial();request={'serial':number,'commands':[],'snapshot':True,'pauseController':True,'reason':'current-plan: briefly stop new automatic player orders and capture the actual post-command state before filling the last population places; simulation ticks and hunger continue normally'}
 write(request);log.write(json.dumps(request,ensure_ascii=False)+'\n');log.flush();started=time.monotonic();fresh=None
 while time.monotonic()-started<45:
  row=next((x for x in reversed(lines(run/'steering.jsonl'))if x['orders']['serial']==number),None)
  if row:
   candidate=run/('inspect-'+str(row['tick'])+'.json')
   if candidate.exists():fresh=candidate;break
  if(run/'report.json').exists():return
  time.sleep(.2)
 commands=[];info=None
 if fresh:
  info=summary(fresh);futureArmy=info['military']+info['recruits']+info['pendingRecruits'];futureCivilians=info['civilians']+info['pendingCivilians']
  role='utRecruit'if futureArmy<60 else'utSerf';missing=(60-futureArmy)if role=='utRecruit'else(240-futureCivilians)
  remaining=min(6,max(0,missing),max(0,300-info['population']-info['pending']),int(info['cash']//10))
  for school in info['schools']:
   count=min(remaining,school['slots']);commands.extend({'kind':'queueUnit','buildingId':school['id'],'unitType':role}for _ in range(count));remaining-=count
   if remaining<=0:break
 resume={'serial':number+1,'commands':commands,'snapshot':True,'pauseController':False,'reason':'current-plan: resume normal player safety/production orders and submit only actual paid queue places computed from the execution-confirmed fresh snapshot; ordinary240 and military60 goals unchanged','freshState':info,'freshSnapshotReadOnly':True,'noAuthoritySnapshotLoadedAsInput':True,'supportSha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest()}
 if fresh is None:resume['planningError']='post-command snapshot not available; resumed controller without recruitment'
 write(resume);log.write(json.dumps(resume,ensure_ascii=False)+'\n');log.flush();print('final-population planning',info and info['tick'],len(commands),flush=True)

with(run/'support-planning.jsonl').open('a')as log:
 while not(run/'report.json').exists():
  f=run/'current-native-state.json'
  if not f.exists()or f.stat().st_mtime_ns==last:time.sleep(3);continue
  progress=lines(run/'progress.jsonl')
  current=progress[-1]
  if current['tick']<a.after:time.sleep(3);continue
  last=f.stat().st_mtime_ns;info=summary(f)
  if info['population']<300 and info['population']+info['pending']>=275:
   finish_queue(log,info);continue
  changed=current['tick']
  for item in reversed(progress):
   if item['population']!=current['population']:break
   changed=item['tick']
  actualFoodPortions=sum(current.get('stock',{}).values())
  productionCovers=current.get('recentFood',{}).get('produced',0)>=current.get('recentFood',{}).get('consumed',0)
  storedFoodCushion=actualFoodPortions>=current['population']*1.2
  grow=current['tick']-changed>=15000 and(productionCovers or storedFoodCushion)
  number=serial();inspector=G/'Tools/gameplay_inspect.lua'
  command=[str(P/'Toolchain/bin/lua'),str(inspector),str(P/'LegacyPrivate/LegacyPublish'),str(P/'LegacyPrivate/BackupBundle/LegacySource'),str(f),'auto',str(number),'grow'if grow else'hold']
  result=subprocess.run(command,text=True,errors='replace',capture_output=True)
  if result.returncode:
   log.write(json.dumps({'diagnosticTick':info['tick'],'error':result.stderr},ensure_ascii=False)+'\n');log.flush();time.sleep(3);continue
  data=json.loads(result.stdout);data['growthCushionDecision']={'stagnantTicks':current['tick']-changed,'actualStoredFoodPortions':actualFoodPortions,'productionCoversLatestWindow':productionCovers,'realStoredCushionCoversBatch':storedFoodCushion,'allOriginalStabilityRequirementsUnchanged':True};data['inspectorSha256']=hashlib.sha256(inspector.read_bytes()).hexdigest();data['supportSha256']=hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
  log.write(json.dumps(data,ensure_ascii=False)+'\n');log.flush()
  if data['commands']:write(data);print(data['diagnosticTick'],data['reason'],len(data['commands']),flush=True)
  time.sleep(3)
