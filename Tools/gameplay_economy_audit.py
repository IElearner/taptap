#!/usr/bin/env python3
"""Audit actual peaceful snapshot inventories and copper journals without a VM.
Reads exact-codec arrays, preserving numeric types/bits. Never restores or alters
an authority, and never treats a historical fixture as a formal start.
"""
import argparse,collections,hashlib,json,struct
from pathlib import Path
G=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('run',type=Path);p.add_argument('--state',default='current-native-state.json');p.add_argument('--report',required=True);a=p.parse_args();run=a.run.resolve();assert a.report.startswith('gameplay-')and a.report.endswith('.json')and'/'not in a.report

def get(table,key):
 tag='s'+key
 for i in range(1,len(table),2):
  if table[i]==tag:return table[i+1]
 return None

def scalar(v):
 if not isinstance(v,str):return v
 if v.startswith('s'):return v[1:]
 if v.startswith('i'):return int(v[1:])
 if v.startswith('f'):return struct.unpack('>d',bytes.fromhex(v[1:]))[0]
 raise ValueError(v)

def pairs(t):return ((scalar(t[i]),t[i+1])for i in range(1,len(t or []),2))
inputHashes={}
def load(path):
 raw=path.read_bytes();inputHashes[str(path)]=hashlib.sha256(raw).hexdigest();data=json.loads(raw);assert data['schema']=='kam-lua-exact-2';return get(data['data'],'world')
def total(w):
 inventory=collections.Counter();reservedIn=collections.Counter();reservedOut=collections.Counter();carry=collections.Counter();violations=[]
 for uid,b in pairs(get(w,'buildings')):
  if scalar(get(b,'team'))in[None,'player']and scalar(get(b,'state'))!='destroyed':
   inv={ware:scalar(n)for ware,n in pairs(get(b,'inventory'))}
   inventory.update(inv)
   for label,counter in [('reservedIn',reservedIn),('reservedOut',reservedOut)]:
    for ware,value in pairs(get(b,label)):
     n=scalar(value);counter[ware]+=n
     if n<0 or int(n)!=n or label=='reservedOut'and n>inv.get(ware,0):violations.append({'buildingId':uid,'field':label,'ware':ware,'quantity':n,'inventory':inv.get(ware,0)})
   for ware,n in inv.items():
    if n<0 or int(n)!=n:violations.append({'buildingId':uid,'field':'inventory','ware':ware,'quantity':n})
 for _,u in pairs(get(w,'units')):
  if get(u,'alive')is True and scalar(get(u,'team'))in[None,'player']:
   c=get(u,'carry')
   if c:carry[scalar(get(c,'ware'))]+=scalar(get(c,'quantity'))
 for _,u in pairs(get(w,'groundCargo')):
  if scalar(get(u,'team'))in[None,'player']:
   c=get(u,'carry')
   if c:carry[scalar(get(c,'ware'))]+=scalar(get(c,'quantity'))
 return {'buildingInventory':dict(inventory),'unitAndGroundCargo':dict(carry),'reservedIn':dict(reservedIn),'reservedOut':dict(reservedOut),'violations':violations},inventory+carry
startPath=run/'initial.json';endPath=run/a.state;initial=load(startPath);final=load(endPath);assert scalar(get(get(final,'campaign'),'mode'))=='peace'
start,initialStock=total(initial);end,finalStock=total(final);flows=collections.Counter();trades=collections.Counter();schoolFees=refunds=0
for _,event in pairs(get(final,'events')):
 if scalar(get(event,'tick'))<=0:continue
 kind=scalar(get(event,'kind'));ware=scalar(get(event,'ware'));amount=get(event,'quantity');n=1 if amount is None else scalar(amount)
 if ware=='wtCopper'and kind in['produce','consume','refund']:
  flows[kind]+=n
  reason=scalar(get(event,'reason'))
  if kind=='consume'and reason=='school recruitment':schoolFees+=n
  if kind=='refund':refunds+=n
 if kind in['resourceBought','resourceSold']:trades[kind+':'+str(ware)]+=n
expected=initialStock['wtCopper']+flows['produce']+flows['refund']-flows['consume']
output={'schema':'formal-peace-economy-audit-1','runDirectory':str(run),'state':a.state,'fromTick':scalar(get(initial,'tick')),'toTick':scalar(get(final,'tick')),'initialSnapshotSha256':inputHashes[str(startPath)],'actualSnapshotSha256':inputHashes[str(endPath)],'initial':start,'final':end,'copperJournal':dict(flows),'initialPhysicalCopper':initialStock['wtCopper'],'actualFinalPhysicalCopper':finalStock['wtCopper'],'expectedFinalPhysicalCopper':expected,'copperConserved':expected==finalStock['wtCopper'],'actualSchoolFees':schoolFees,'actualRefunds':refunds,'realTradeQuantities':dict(trades),'passed':expected==finalStock['wtCopper']and not end['violations'],'note':'Reserved wares remain within physical building stock. Courier/ground cargo counts once. Copper production, spending and refunds come from the original saved event journal. This is read-only derived evidence, not a simulation input or gameplay success assertion.'}
(G/'Docs/validation'/a.report).write_text(json.dumps(output,indent=2,ensure_ascii=False)+'\n');print({k:output[k]for k in ['toTick','initialPhysicalCopper','actualFinalPhysicalCopper','expectedFinalPhysicalCopper','copperConserved','actualSchoolFees','passed']})
