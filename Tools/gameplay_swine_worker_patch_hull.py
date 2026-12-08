"""Bounded exact right-arm patch refinement, retain every original source triangle."""
import gameplay_swine_worker_hull as W
import json,math,hashlib,time
C=W.C;np=C.np;A=W.A;OUT=W.OUT;G=C.G
cache=OUT/'worker-patch-hulls.json';codeHash=hashlib.sha256(__import__('pathlib').Path(__file__).read_bytes()).hexdigest()
if cache.exists():
 result=json.load(open(cache));assert result['sourceSha256']==W.sources and result['producerSha256']==codeHash
else:
 start=time.monotonic();h=W.Model(A/W.model);b=W.binary(A/W.model);faces=[]
 for geo in b['geometries']:
  q=geo['lods'][0];faces.extend(np.array(b['indices'][q['ib']]['values'][q['start']:q['start']+q['count']]).reshape(-1,3))
 faces=np.array(faces);groups=['Head','Torso','LeftArm','RightArm','LeftLeg','RightLeg']
 def group(name):
  n=name.split(':')[-1]
  if'Left'in n:return 4 if any(q in n for q in ['Leg','Foot','Toe'])else 2
  if'Right'in n:return 5 if any(q in n for q in ['Leg','Foot','Toe'])else 3
  return 0 if'Head'in n else 1
 bg=np.array([group(n)for n in h.names]);scores=np.zeros((len(h.xyz),len(groups)))
 for j in range(4):
  for g in range(len(groups)):scores[:,g]+=h.weights[:,j]*(bg[h.joints[:,j]]==g)
 fg=np.argmax(scores[faces].sum(1),axis=1);armfaces=faces[fg==3];patches={}
 for f in armfaces:
  key=tuple(np.floor(h.xyz[f].mean(0)/.10).astype(int));patches.setdefault(key,set()).update(map(int,f))
 vertices=np.unique(armfaces);vmap={int(v):i for i,v in enumerate(vertices)};hom=np.c_[h.xyz[vertices],np.ones(len(vertices))]
 clip=W.clips[1];dur,tr=W.animation(A/clip);motion=W.result['motion'][1]
 times=np.unique(np.concatenate([np.linspace(0,dur,motion['uniformIntervals']+1)]+[keys[:,0].astype(float)for _,keys in tr.values()]));rows=len(times);mem=OUT/'right-arm-feed-key-samples.float64';cloud=np.memmap(mem,dtype='float64',mode='w+',shape=(rows,len(vertices),3))
 transRadius=np.zeros(len(h.names));tspeed=np.zeros(len(h.names));omega=np.zeros(len(h.names));omegaDot=np.zeros(len(h.names))
 for name,(mask,keys)in tr.items():
  j=h.ix[name.split(':')[-1].removeprefix('mixamorig')];dt=np.diff(keys[:,0]).astype(float);transRadius[j]=np.linalg.norm(keys[:,1:4],axis=1).max();tspeed[j]=np.max(np.linalg.norm(np.diff(keys[:,1:4],axis=0),axis=1)/dt)
  qs=keys[:,4:8].astype(float);lengths=np.linalg.norm(qs,axis=1);unit=qs/lengths[:,None];dots=np.einsum('ij,ij->i',unit[1:],unit[:-1]);sign=np.where(dots>=0,1,-1);theta=np.arccos(np.clip(np.abs(dots),0,1));ratio=np.maximum(lengths[1:],lengths[:-1])/np.minimum(lengths[1:],lengths[:-1]);omega[j]=np.max(4*ratio**2*np.tan(theta/2)/dt)
  dq=qs[1:]*sign[:,None]-qs[:-1];minnorm=np.minimum(lengths[1:],lengths[:-1])*np.cos(theta/2);omegaDot[j]=np.max(16*np.einsum('ij,ij->i',dq,dq)/(minnorm**2*dt**2))
 boundA=[]
 for j in range(len(h.names)):
  relevant=np.any((h.joints==j)&(h.weights>0),axis=1)
  if not relevant.any():continue
  bind=np.einsum('nj,ij->ni',np.c_[h.xyz[relevant],np.ones(relevant.sum())],h.invbind[j],optimize=False)[:,:3];radius=float(np.linalg.norm(bind,axis=1).max());v=0;acc=0;k=j
  while True:
   acc+=(omegaDot[k]+omega[k]**2)*radius+2*omega[k]*v;v+=tspeed[k]+omega[k]*radius
   if h.parents[k]==k:break
   radius+=transRadius[k];k=h.parents[k]
  boundA.append(acc)
 acceleration=float(max(boundA)*max(1,float(h.weights.sum(1).max())));gap=float(np.diff(times).max());chordError=acceleration*gap**2/8;pad=chordError+.00002
 for cursor,t in enumerate(times):
  world=h.world(W.sample(h,tr,float(t)));matrix=np.einsum('nij,njk->nik',world,h.invbind);cloud[cursor]=(np.einsum('nvij,nj->nvi',matrix[h.joints[vertices]],hom)[:,:,:3]*h.weights[vertices,:,None]).sum(1)
 print('PATCH_FEED_KEY_SAMPLES',rows,'acceleration',acceleration,'maxChordError',chordError,'padding',pad,flush=True)
 cloud.flush();rot=W.R.from_euler('y',W.mark['yawDeg'],degrees=True).as_matrix();feet=np.array(W.mark['feet']);parts={n:v for n,v in W.result['parts'].items()if n!='RightArm'}
 for k,vids in sorted(patches.items()):
  ids=[vmap[v]for v in sorted(vids)];q=np.array(cloud[:,ids,:]).reshape(-1,3);qh=C.ConvexHull(q);p=np.einsum('nj,ij->ni',q[qh.vertices],rot)+feet;parts['RightArm:'+','.join(map(str,k))]={'vertices':p.tolist(),'sourceTriangleWholeVertices':len(vids),'motionSampleVertexCount':len(q),'convexHullVertices':len(p),'paddingM':pad}
 result={'schema':'source-swine-worker-right-arm-local-patch-hulls-1','sourceSha256':W.sources,'producerSha256':codeHash,'baseProducerSha256':W.codeHash,'refinement':'Only former RightArm hull split by 0.10m bind-space triangle-centroid cells. Each original triangle assigned whole to one patch, all3 vertices sampled/contained. RightArm contains complete feed_trough loop only (not optional enter/leave boundary poses); all other full-source group hulls additionally retain enter/leave conservatism. Every original feed-loop triangle/vertex retained.','sourceArmTriangles':len(armfaces),'patchCount':len(patches),'sourceSampleRows':rows,'sourceSampleVertexCount':len(vertices),'motion':W.result['motion'],'interSampleDisplacementPaddingM':chordError,'referenceNumericalAndClearancePaddingM':.00002,'maximumSkinAccelerationBoundMPerS2':acceleration,'allOriginalBoneKeyTimesIncluded':True,'maximumSampleIntervalSeconds':gap,'continuousContainmentMethod':'Every bone-key breakpoint plus dense uniform times. Within each interval original T linear, normalized Q second derivative bounded. Recursive articulated-point acceleration bound gives exact chord sagitta <=A*dt^2/8; convex hull includes each source vertex chord. Add20micrometre reference numeric/clearance pad. No actual source vertex/triangle omitted.','parts':parts,'sourceTriangleOrVertexIgnored':False,'seconds':time.monotonic()-start};cache.write_text(json.dumps(result,separators=(',',':'))+'\n')
shapes=[]
for n,row in result['parts'].items():
 q=np.array(row['vertices']);r=row['paddingM'];shapes.append((n,(q,r,np.min(q,axis=0)-r,np.max(q,axis=0)+r,np.zeros(3))))
if __name__=='__main__':
 report={k:v for k,v in result.items()if k!='parts'};(G/'Docs/validation/gameplay-swine-worker-patch-hull.json').write_text(json.dumps(report,indent=2)+'\n');print('WORKER_PATCHES',len(shapes),'seconds',result.get('seconds'),flush=True)
 import gameplay_swine_static_convex as S
 for p in[(-1.1,-.8,math.pi*1.5),(-1.6,-.8,0)]:print('LOCAL_WORKER_CONSTRAINT',p,[(n,w)for n,a in S.shapes(p)for w,b in shapes if C.gjk(a,b)],flush=True)
