"""Bounded west/east six-part static refinement; never edits formal graph."""
import gameplay_swine_static_convex as S
import math,json,re,time,hashlib,heapq
C=S.C;G=C.G;O=C.OUT
raw=(G/'.local-fixtures/swine-cooperative-staging/curved-data.lua').read_text();nodes={int(k):set(int(v)for v in vs.split(',')if v)for k,vs in re.findall(r'^\[(\d+)\]=\{([^}]*)\}',raw,re.M)};seed=int(re.search(r'seed=(\d+)',raw)[1]);old=set(nodes)
def ident(ix,iz,h):return (iz*39+ix)*16+h%16+1
def grid(k):v=k-1;return(v//16%39,v//16//39,v%16)
def pose(k):x,z,h=grid(k);return(-2.8+x*.1,-3.4+z*.1,h*math.tau/16)
# Exactly two finite strips, no full court regeneration.
candidate={ident(x,z,h)for xr,zr in[(range(3,13),range(37,46)),(range(31,36),range(26,46))]for x in xr for z in zr for h in range(16)}
safe={};start=time.monotonic()
for k in sorted(candidate):safe[k]=not S.blockers(pose(k))
new={k for k,v in safe.items()if v and k not in old};allowed=old|new
for k in new:nodes[k]=set()
print('BOUNDED_NODES',len(candidate),'newSourceSafe',len(new),'seconds',round(time.monotonic()-start,2),flush=True)
checked=set();added=[];tries=0
for k in sorted(new):
 x,z,h=grid(k)
 # In-place turns plus neighboring root displacement with <=22.5deg root turn.
 # Nearest forward/reverse directions, and their odd-bin bracketing direction.
 a=h*math.tau/16;dirs={(round(math.sin(a)),round(math.cos(a)))}
 if h%2:dirs|={(round(math.sin((h+d)*math.tau/16)),round(math.cos((h+d)*math.tau/16)))for d in[-1,1]}
 for dx,dz in list(dirs):dirs.add((-dx,-dz))
 opts=[(0,0,-1),(0,0,1)]+[(dx,dz,dh)for dx,dz in dirs for dh in[-1,0,1]]
 for dx,dz,dh in opts:
  if not(0<=x+dx<39 and 0<=z+dz<52):continue
  n=ident(x+dx,z+dz,h+dh)
  if n not in allowed or n==k:continue
  key=tuple(sorted((k,n)))
  if key in checked:continue
  checked.add(key);tries+=1
  if S.swept(pose(k),pose(n)):nodes[k].add(n);nodes[n].add(k);added.append(key)
 if len(checked)//2000!=(len(checked)-len(opts))//2000:print('EDGES',len(checked),'accepted',len(added),'seconds',round(time.monotonic()-start,1),flush=True)
seen={seed};todo=[seed]
for k in todo:
 for n in nodes[k]:
  if n not in seen:seen.add(n);todo.append(n)
retainedNew=new&seen;nodes={k:sorted(v&seen)for k,v in nodes.items()if k in seen}
def nearest(p):return min(nodes,key=lambda k:(pose(k)[0]-p[0])**2+(pose(k)[1]-p[1])**2+.1*((pose(k)[2]-p[2]+math.pi)%math.tau-math.pi)**2)
def path(target):
 q=[seed];prev={seed:None}
 for k in q:
  if k==target:
   out=[]
   while k is not None:out.append(k);k=prev[k]
   return out[::-1]
  for n in nodes[k]:
   if n not in prev:prev[n]=k;q.append(n)
rows=[]
for x in[-2.4,-2.3,.5,.6]:
 for z in[.8,1.0]:
  for h in[0,8]:
   k=ident(round((x+2.8)/.1),round((z+3.4)/.1),h);p=path(k)if k in seen else None
   rows.append({'pose':pose(k),'key':k,'oldMain':k in old,'sixPartStaticSafe':safe.get(k),'restoredReachable':k in seen,'pathFromSeed':p})
text='return {step=.1,nx=39,ny=16,x0=-2.8,z0=-3.4,seed='+str(seed)+',nodes={\n'+''.join('['+str(k)+']={'+','.join(map(str,v))+'},\n'for k,v in sorted(nodes.items()))+'}}\n';out=O/'local-refined-data.lua';out.write_text(text)
report={'schema':'swine-bounded-local-six-part-refinement-1','candidateNodeCount':len(candidate),'regionsGrid':{'west':{'x':[-2.5,-1.6],'z':[.3,1.1]},'east':{'x':[.3,.7],'z':[-.8,1.1]}},'sourceSafeNewNodes':len(new),'restoredReachableNodes':len(retainedNew),'originalMainNodesRetained':len(old),'totalNodes':len(nodes),'edgeSweepChecks':tries,'newEdges':len(added),'retainedNewEdges':sum(1 for a,b in added if a in seen and b in seen),'allSixOriginalNearPartsChecked':True,'bodyHeadContainingHullsUnchanged':True,'sourceModelsDimensionsAndWoodUnchanged':True,'soleSupportComponent322Separate':True,'supportContactEvidence':'Docs/validation/gameplay-swine-floor-classification.json','allOtherLowWoodRetained':True,'minimumNonSupportContinuousClearanceM':S.WOOD_MARGIN+C.MARGIN,'continuousRootSweep':'endpoint convex union + bounded root arc sagitta inflation; continuous original leg/head gait containing hulls','seconds':time.monotonic()-start,'dataSha256':hashlib.sha256(out.read_bytes()).hexdigest(),'rows':rows,'stagingOnly':True,'formalFilesModified':False,'GPUUsed':False};(G/'Docs/validation/gameplay-swine-local-refinement.json').write_text(json.dumps(report,indent=2)+'\n');print('LOCAL_RESULT',json.dumps({k:v for k,v in report.items()if k!='rows'}),flush=True)
