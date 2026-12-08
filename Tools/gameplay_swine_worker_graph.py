"""Filter only original fixed breeder workspace; keep seed and original pig dimensions."""
import gameplay_swine_worker_patch_hull as W
import gameplay_swine_static_convex as S
import math,json,re,time,hashlib
C=W.C;np=C.np;G=C.G;OUT=W.OUT;raw=(G/'.local-fixtures/swine-convex-staging/local-refined-data.lua').read_text();nodes={int(k):set(map(int,vs.split(',')))for k,vs in re.findall(r'^\[(\d+)\]=\{([^}]+)\}',raw,re.M)};seed=16509
static={}
# Actual original six parts; standing/turning original gait is exactly0.
parts=[('Body',(0,0,0)),('Head',(0,.48,.329)),('LegFrontL',(-.162,.375,.252)),('LegFrontR',(.162,.375,.252)),('LegHindL',(-.162,.375,-.298)),('LegHindR',(.162,.375,-.298))]
for name,at in parts:
 m=S.mdl(S.ASSETS/f'tripo-animals-v1/pig/90612849f4c9d3/Meshes/{name}.mdl');q=np.unique(np.array([p for _,t in m['triangles']for p in t]),axis=0)+np.array(at);q=np.concatenate([q*(.93+.085*age)+np.array([0,.05,0])for age in range(4)]);static[name]=q[C.ConvexHull(q).vertices]
rot={}
def stand(p):
 x,z,h=p
 if h not in rot:
  c,s=math.cos(h),math.sin(h);arr=[]
  for n,v in static.items():q=v.copy();q[:,0]=c*v[:,0]+s*v[:,2];q[:,2]=-s*v[:,0]+c*v[:,2];arr.append((n,q,q.min(0),q.max(0)))
  rot[h]=arr
 off=np.array([x,0,z]);return[(n,(q,0,lo+off,hi+off,off))for n,q,lo,hi in rot[h]]
def pose(k):v=k-1;h=v%16;v//=16;return(-2.8+(v%39)*.1,-3.4+(v//39)*.1,h*math.tau/16)
workLo=np.min([b[2]for n,b in W.shapes],axis=0);workHi=np.max([b[3]for n,b in W.shapes],axis=0)
def hits(shapes):
 out=[]
 for n,a in shapes:
  if np.any(a[3]<workLo)or np.any(workHi<a[2]):continue
  for w,b in W.shapes:
   if C.gjk(a,b):out.append((n,w))
 return out
def sweep(a,b):
 rmax=max(float(np.hypot(q[:,0],q[:,2]).max())+S.extras[n]for n,q in S.points.items())
 if max(a[0],b[0])+rmax<workLo[0]or min(a[0],b[0])-rmax>workHi[0]or max(a[1],b[1])+rmax<workLo[2]or min(a[1],b[1])-rmax>workHi[2]:return True
 dh=(b[2]-a[2]+math.pi)%math.tau-math.pi;turn=math.hypot(a[0]-b[0],a[1]-b[1])<1e-9;fn=stand if turn else S.shapes;radius=max(float(np.hypot(q[:,0],q[:,2]).max())for q in static.values())if turn else C.radius;tol=.000005 if turn else .002;endpoint=fn(a)+fn(b);bbLo=np.min([v[2]for _,v in endpoint],axis=0)-radius*(1-math.cos(abs(dh)/2));bbHi=np.max([v[3]for _,v in endpoint],axis=0)+radius*(1-math.cos(abs(dh)/2))
 if np.any(bbHi<workLo)or np.any(workHi<bbLo):return True
 limit=2*math.acos(1-tol/radius);count=max(1,math.ceil(abs(dh)/limit))
 for j in range(count):
  p=[]
  for t in[j/count,(j+1)/count]:p.append((a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t,a[2]+dh*t))
  arc=radius*(1-math.cos(abs(dh)/(count*2)));ss=[]
  for(n,aa),(_,bb)in zip(fn(p[0]),fn(p[1])):
   q=np.concatenate([aa[0]+aa[4],bb[0]+bb[4]]);r=aa[1]+arc;ss.append((n,(q,r,q.min(0)-r,q.max(0)+r,np.zeros(3))))
  if hits(ss):return False
 return True
start=time.monotonic();blocked={k for k in nodes if hits(stand(pose(k)))};assert 16417 in blocked;assert seed not in blocked,'actual source static seed is blocked';survive=set(nodes)-blocked;removedEdges=[];tested=0
for k in sorted(survive):
 for n in sorted(nodes[k]):
  if n not in survive or n<k:continue
  a,b=pose(k),pose(n)
  # Full walker envelope already excludes this remote edge from worker AABBs.
  # Broad bound all six parts, including rotate radius. Keep simple full tests;
  # 6437 finite source graph nodes and ~14k edges are bounded.
  tested+=1
  if tested%2000==0:print('WORKER_EDGES',tested,'sec',round(time.monotonic()-start,1),flush=True)
  if not sweep(a,b):removedEdges.append((k,n))
print('WORKER_GRAPH_FILTER',len(blocked),'nodes',len(removedEdges),'edges','sec',time.monotonic()-start,flush=True)
for k,n in removedEdges:nodes[k].discard(n);nodes[n].discard(k)
for k in list(nodes):
 if k in blocked:del nodes[k]
 else:nodes[k]-=blocked
seen={seed};q=[seed]
for k in q:
 for n in sorted(nodes[k]):
  if n not in seen:seen.add(n);q.append(n)
nodes={k:sorted(v&seen)for k,v in nodes.items()if k in seen};assert 16417 not in nodes
out=OUT/'worker-safe-data.lua';out.write_text('return {step=.1,nx=39,ny=16,x0=-2.8,z0=-3.4,seed='+str(seed)+',nodes={\n'+''.join('['+str(k)+']={'+','.join(map(str,v))+'},\n'for k,v in sorted(nodes.items()))+'}}\n')
report={'schema':'swine-worker-fixed-feed-workspace-local-graph-1','sourceGraph':'.local-fixtures/swine-convex-staging/local-refined-data.lua','sourceHumanBindings':W.result['sourceSha256'],'sourceHumanHullReport':'Docs/validation/gameplay-swine-worker-patch-hull.json','inputNodes':6437,'workerBlockedStandingNodes':len(blocked),'workerBlockedSweptEdges':len(removedEdges),'edgeTests':tested,'seedConnectedNodes':len(nodes),'failingWaitSlot16417Removed':16417 not in nodes,'seedPreserved':seed in nodes,'seedNeighbors':nodes[seed],'pigModelScaleWorkerPoseOrSourceRulesChanged':False,'fullBodyHeadMutualProtectionUnchanged':True,'workerWindow':'complete source feed_trough loop; other five body groups also conservatively include original enter/exit; entering/leaving right arm boundary source-contact anomaly independently recorded','workerGeometry':'all original human triangles assigned whole to containing motion hulls with continuous T/Q bounds; no source arm/feet omitted','pureTurnGeometry':'runtime actual standing gait0 at pure-turn segments. Actual six original pig parts with every size0..3 (linear age intervals contained). source source foot/root height unchanged. Nontranslated turn sagitta <=5micrometres, same worker hull proof; full gait envelope retained on translated segments.','runtimeRequirement':'Factory must settle translation before beginning pure turn so one render frame never carries moving stride into worker-adjacent standing-turn arc.','sourceWood14mmAndPigMutualMarginsUnchanged':True,'dataSha256':hashlib.sha256(out.read_bytes()).hexdigest(),'seconds':time.monotonic()-start,'stagingOnly':True,'GPUUsed':False};(G/'Docs/validation/gameplay-swine-worker-graph.json').write_text(json.dumps(report,indent=2)+'\n');print('WORKER_GRAPH_RESULT',json.dumps(report),flush=True)
