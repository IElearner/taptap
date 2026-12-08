#!/usr/bin/env python3
"""Staging only: six collision-free rest configurations and swept routes for five original pigs."""
import json,math,re,heapq,hashlib,itertools,time
from pathlib import Path
G=Path(__file__).resolve().parents[1];meta=json.load(open(G/'Tools/swine_navigation_manifest.json'));raw=(G/'.local-fixtures/swine-worker-staging/worker-safe-data.lua').read_text();nodes={int(k):[int(v)for v in vs.split(',')if v]for k,vs in re.findall(r'^\[(\d+)\]=\{([^}]*)\}',raw,re.M)};seed=int(re.search(r'seed=(\d+)',raw)[1]);tau=math.tau
import gameplay_swine_convex as C
body=C.source['Body'];bodyPoints=[p for _,tri in body['triangles']for p in tri];margin=C.MARGIN;radius=C.radius;boxes=[]
def pose(k):
 v=k-1;h=v%16;v//=16;return(-2.8+(v%39)*.1,-3.4+(v//39)*.1,h*tau/16)
def delta(a,b):return(b-a+math.pi)%tau-math.pi
def obbs(p):return C.shapes(p)
def clash(a,b):return C.clash(a,b)
ids=sorted(nodes);poses={k:pose(k)for k in ids}
def nearest(p):return min(ids,key=lambda k:(pose(k)[0]-p[0])**2+(pose(k)[1]-p[1])**2+.15*delta(p[2],pose(k)[2])**2)
parking=[nearest(p)for p in[(-2.4,1.0,math.pi),(-1.6,1.0,math.pi),(-.9,1.0,math.pi),(-.1,1.0,math.pi),(.6,1.0,math.pi),(-1.9,.7,math.pi/2),(.6,.5,math.pi),(-2.3,.8,0),(-1.5,.1,math.pi/2),(-.4,0,math.pi/2),(.6,-.8,0),(.6,.1,math.pi),(-1,.7,0),(-.2,-.5,math.pi/2),(-1.6,.7,math.pi/2)]]+[seed];parks=[poses[k]for k in parking];parkObbs=[obbs(p)for p in parks];K=len(parking)
print('CANDIDATE_PARKS',list(zip(parking,parks)),flush=True);assert len(set(parking))==K
clashMasks=[]
for i in range(K):
 m=0
 for j in range(K):
  if clash(parkObbs[i],parkObbs[j]):m|=1<<j
 clashMasks.append(m)
def valid(mask):return all(not(clashMasks[i]&(mask^(1<<i)))for i in range(K)if mask&(1<<i))
print('PARKS',parking,parks,flush=True)
def mask(p,skip=0):
 a=obbs(p);m=0
 for j,b in enumerate(parkObbs):
  if skip&(1<<j):continue
  if clash(a,b):m|=1<<j
 return m
nm={k:mask(p)for k,p in poses.items()};em={}
def edgeMask(k,n):
 key=tuple(sorted((k,n)))
 if key in em:return em[key]
 a,b=poses[k],poses[n];d=delta(a[2],b[2]);count=max(1,math.ceil((math.hypot(b[0]-a[0],b[1]-a[1])+radius*abs(d))/.008));m=nm[k]|nm[n]
 for j in range(1,count):
  t=j/count;m|=mask((a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t,a[2]+d*t),m)
 em[key]=m;return m
def route(a,b,blocked):
 q=[(0,a)];g={a:0};prev={}
 while q:
  cost,k=heapq.heappop(q)
  if cost!=g[k]:continue
  if k==b:
   p=[k]
   while k in prev:k=prev[k];p.append(k)
   return p[::-1]
  for n in nodes[k]:
   if nm[n]&blocked or edgeMask(k,n)&blocked:continue
   x,z,h=poses[k];xx,zz,hh=poses[n];v=cost+math.hypot(xx-x,zz-z)+.4*abs(delta(h,hh))
   if v<g.get(n,math.inf):g[n]=v;prev[n]=k;heapq.heappush(q,(v,n))
paths={};start=time.monotonic();valid4=[]
for comb in itertools.combinations(range(K),4):
 blocked=sum(1<<j for j in comb)
 if valid(blocked):valid4.append(blocked)
for blocked in valid4:
 free=[i for i in range(K)if not(nm[parking[i]]&blocked)]
 for i,j in itertools.combinations(free,2):
  p=route(parking[i],parking[j],blocked)
  if p:paths.setdefault(blocked,{})[str(i+1)+','+str(j+1)]=p;paths[blocked][str(j+1)+','+str(i+1)]=p[::-1]
print('PATHS',sum(map(len,paths.values())),round(time.monotonic()-start,2),flush=True)
# Policy over occupancy-mask + owner-slot; other animal identities are irrelevant.
# Reverse BFS from all safe station-goal layouts proves a finite path to feed.
valid5=[sum(1<<j for j in c)for c in itertools.combinations(range(K),5)if valid(sum(1<<j for j in c))]
policy={};queue=[];depth={};station=K
feedSafe=[];feedMinX,feedMaxX=math.inf,-math.inf;feedMinZ,feedMaxZ=math.inf,-math.inf
# Full original Body and Head in all source contact root/head pitch ranges.
# Root-pitch1D nearest-sample displacement is bounded by .02m extra margin.
def extrema(a,b,lo,hi):
 vals=[a*math.cos(t)+b*math.sin(t)for t in[lo,hi]];q=math.atan2(b,a)
 for k in range(-2,3):
  t=q+k*math.pi
  if lo<=t<=hi:vals.append(a*math.cos(t)+b*math.sin(t))
 return min(vals),max(vals)
headPoints=list(set(p for _,tri in C.source['Head']['triangles']for p in tri))
for age,(rx,pitch,philo,phihi)in enumerate([(-1.91240669540029,-42,0,10.5),(-1.8137348950312942,-34,-3.5,10),(-1.7145432407822623,-26,-17,0),(-1.5688178876992078,-18,-35,0)]):
 size=.93+.085*age;ll,hh=math.radians(pitch),0
 for x,y,z in bodyPoints:
  low,high=extrema(-z,-y,ll,hh);feedMinX=min(feedMinX,rx+size*low);feedMaxX=max(feedMaxX,-1.1+size*high);feedMinZ=min(feedMinZ,-.8+size*x);feedMaxZ=max(feedMaxZ,-.8+size*x)
 n=math.ceil(abs(pitch)/.25)
 for x,y,z in headPoints:
  feedMinZ=min(feedMinZ,-.8+size*x);feedMaxZ=max(feedMaxZ,-.8+size*x)
  for step in range(n+1):
   theta=ll+(hh-ll)*step/n;low,high=extrema(-z,-y,theta+math.radians(philo),theta+math.radians(phihi));offset=-(.48*math.sin(theta)+.329*math.cos(theta));feedMinX=min(feedMinX,rx+size*(low+offset));feedMaxX=max(feedMaxX,-1.1+size*(high+offset))
feedBounds=[feedMinX-.02,feedMinZ-.02,feedMaxX+.02,feedMaxZ+.02+.25]
for shapes in parkObbs:
 good=True
 for _,_,lo,hi,_ in shapes:
  if not(hi[0]<feedBounds[0]or lo[0]>feedBounds[2]or hi[2]<feedBounds[1]or lo[2]>feedBounds[3]):good=False
 feedSafe.append(good)
allowed=set(valid5);closure=[]
for iteration in range(len(valid5)+1):
 policy={};queue=[];depth={}
 for mask5 in sorted(allowed):
  if mask5&(1<<(station-1))and all(i==station-1 or feedSafe[i]for i in range(K)if mask5&(1<<i)):
   key=(mask5,station);policy[key]=False;depth[key]=0;queue.append(key)
 for mask5,owner in queue:
  for src in range(1,K+1):
   if not(mask5&(1<<(src-1))):continue
   blocked=mask5^(1<<(src-1))
   for dst in range(1,K+1):
    if mask5&(1<<(dst-1))or str(src)+','+str(dst)not in paths.get(blocked,{}):continue
    newmask=blocked|(1<<(dst-1))
    if newmask not in allowed:continue
    newowner=dst if owner==src else owner;key=(newmask,newowner)
    if key not in policy:policy[key]={'from':dst,'to':src};depth[key]=depth[(mask5,owner)]+1;queue.append(key)
 winning=[m for m in sorted(allowed)if all((m,i+1)in policy for i in range(K)if m&(1<<i))];closure.append({'iteration':iteration,'allowedOccupancies':len(allowed),'allOwnerWinningOccupancies':len(winning)})
 if len(winning)==len(allowed):break
 allowed=set(winning)
assert winning,'No all-owner closed reservation strategy'
fail=[{'mask':m,'owner':i+1}for m in valid5 for i in range(K)if m&(1<<i)and(m,i+1)not in policy]
print('POLICY_CLOSED',len(policy),'VALID5',len(valid5),'EXCLUDED',len(fail),'ALL-OWNER-WINNING',len(winning),'MAXMOVES',max(depth.values()),'closure',closure,flush=True)
out=G/'.local-fixtures/swine-worker-contact-cooperative-staging';out.mkdir(exist_ok=True)
def lua(v):
 if v is True:return'true'
 if v is False:return'false'
 if isinstance(v,list):return'{'+','.join(map(lua,v))+'}'
 if isinstance(v,dict):return'{'+','.join('['+lua(k)+']='+lua(x)for k,x in v.items())+'}'
 if isinstance(v,str):return json.dumps(v)
 return repr(v)
data={'parking':parking,'paths':paths,'station':station,'policy':{str(m)+':'+str(o):v for(m,o),v in policy.items()},'winningMasks':winning,'margin':margin,'sampleDisplacement':.008,'feedingSafeSlots':feedSafe}
(out/'cooperative-data.lua').write_text('return '+lua(data)+'\n')
report={'schema':'swine-cooperative-original-convex-route-staging-3','stagingOnly':True,'parkingGraphIds':parking,'parkingPoses':parks,'containingOriginalBodyAndHeadMotionHulls':{n:{k:v for k,v in p.items()if k!='vertices'}for n,p in C.saved['parts'].items()},'mutualBoundary':'All original Body/Head vertices across ages0..3, whole walking Head pitch interval and root bob contained. Legs not claimed mutually disjoint; local six-part static refinement separately preserves all non-support wood clearance.','proxyPaddingPerAgentM':margin,'maximumBetweenSampleDisplacementM':.008,'mutualContinuousClearanceLowerBoundM':2*margin-.008,'generatedStaticGraphUnchanged':False,'localStaticRefinement':'Docs/validation/gameplay-swine-local-refinement.json','workerWorkspaceFilter':'Docs/validation/gameplay-swine-worker-graph.json','stationSouthOffsetM':.25,'sourceContactWrapper':'Tools/gameplay_swine_worker_contact_factory.lua','reachableRoutes':sum(map(len,paths.values())),'occupancyMasksTested':len(valid5),'ownerGoalsTested':len(valid5)*5,'reachableOwnerGoals':len(policy),'failedExamples':fail[:20],'allOwnerWinningMasks':winning,'closedAllOwnerPolicyFixedPoint':closure,'runtimeCanOnlyReachClosedWinningOccupancyMasks':True,'maximumMacroMoves':max(depth.values()),'feedingBodySweepBoundsXZ':feedBounds,'formalToolsOrAssetsModified':False,'GPUUsed':False};(out/'plan-report.json').write_text(json.dumps(report,indent=2)+'\n')
