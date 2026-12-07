#!/usr/bin/env python3
"""Read actual conquest state; diagnose retained player-policy gates only."""
import argparse,collections,hashlib,json,struct
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('snapshot',type=Path);a=p.parse_args();raw=a.snapshot.read_bytes();data=json.loads(raw);assert data['schema']=='kam-lua-exact-2'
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
w=get(data['data'],'world');camp=get(w,'campaign');camps=[]
for _,c in pairs(get(get(w,'exploration'),'camps')):
 base=get(c,'base');camps.append({k:val(get(c,k))for k in['id','faction','conquered','fortId','owner','x','y']}|{'base':{k:val(get(base,k))for k in['goldIncome','trained','tuitionPaid','populationRemaining','recruitId','recruitLimit']},'development':{k:val(get(get(base,'development'),k))for k in['index']}})
roles=collections.Counter();army=[];buildings=[]
for uid,u in pairs(get(w,'units')):
 if get(u,'alive')is True and val(get(u,'team'))in[None,'player']:
  role=val(get(u,'type'));roles[role]+=1
  if get(u,'hp') is not None:army.append({k:val(get(u,k))for k in['id','type','condition','state','x','y','squadId']})
for uid,b in pairs(get(w,'buildings')):
 if val(get(b,'team'))in[None,'player']and val(get(b,'state'))!='destroyed':buildings.append({k:val(get(b,k))for k in['id','type','state','workerId','enabled','x','y']})
print(json.dumps({'actualSnapshot':str(a.snapshot.resolve()),'actualSnapshotSha256':hashlib.sha256(raw).hexdigest(),'tick':val(get(w,'tick')),'mode':val(get(camp,'mode')),'difficulty':val(get(camp,'difficulty')),'rulesMissionProfileVersion':val(get(get(camp,'rules'),'missionProfileVersion')),'camps':camps,'livingPlayerRoles':dict(roles),'playerArmy':army,'playerBuildings':buildings,'scope':'read-only explanation of current player-policy conditions; no authority restored or modified'},ensure_ascii=False))
