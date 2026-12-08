"""Containing original fixed breeder work-window skin; read-only source, CPU only."""
import gameplay_swine_convex as C
from pathlib import Path
import sys,json,math,hashlib,time
sys.path.insert(0,str(C.G/'ArtSource/Maintained/DerivedEditable/maintenance-tools/original'))
from native_rig import Model,animation,sample
from native_editable_binary import model as binary
from scipy.spatial.transform import Rotation as R
np=C.np;G=C.G;A=C.ASSETS;OUT=G/'.local-fixtures/swine-worker-staging';OUT.mkdir(exist_ok=True)
model='tripo-cast-v1/utAnimalBreeder/utAnimalBreeder.mdl';bankpath='production-motion-v3/candidates/husbandry-meat-v2/htSwine/root-review-manifest.json';bank=json.load(open(A/bankpath));mark=bank['stationRepairs']['wtPig'];assert mark['feet']==[-1.73,.05,-1.43]and mark['yawDeg']==-90
clips=[bank['clips'][name]['file']for name in ['enter_feed_trough','feed_trough','leave_feed_trough']];metadata=['production-motion-v3/index.json',bankpath,'tripo-cast-v1/actors.json','occupation-characters-v1/actors.json'];sources={p:hashlib.sha256((A/p).read_bytes()).hexdigest()for p in [model]+clips+metadata};codeHash=hashlib.sha256(Path(__file__).read_bytes()).hexdigest();cache=OUT/'worker-hulls.json'
if cache.exists():
 result=json.load(open(cache));assert result['sourceSha256']==sources and result['producerSha256']==codeHash,'source/canonical producer changed; discard this staging cache explicitly'
else:
 h=Model(A/model);b=binary(A/model);faces=[]
 for geo in b['geometries']:
  q=geo['lods'][0];assert q['vb']==0;faces.extend(np.array(b['indices'][q['ib']]['values'][q['start']:q['start']+q['count']]).reshape(-1,3))
 faces=np.array(faces);hom=np.c_[h.xyz,np.ones(len(h.xyz))];groups=['Head','Torso','LeftArm','RightArm','LeftLeg','RightLeg']
 def group(name):
  n=name.split(':')[-1]
  if'Left'in n:return 4 if any(q in n for q in ['Leg','Foot','Toe'])else 2
  if'Right'in n:return 5 if any(q in n for q in ['Leg','Foot','Toe'])else 3
  return 0 if'Head'in n else 1
 bg=np.array([group(n)for n in h.names]);scores=np.zeros((len(h.xyz),len(groups)))
 for j in range(4):
  for g in range(len(groups)):scores[:,g]+=h.weights[:,j]*(bg[h.joints[:,j]]==g)
 fg=np.argmax(scores[faces].sum(1),axis=1);gv={groups[g]:np.unique(faces[fg==g])for g in range(len(groups))};assert sum(int(np.count_nonzero(fg==g))for g in range(len(groups)))==len(faces)
 # Every original triangle is assigned whole (all3 vertices) to exactly one
 # containing group hull; no weighted boundary triangle is omitted.
 cloud={n:[]for n in groups};motion=[];sampleError=.004;start=time.monotonic()
 for clip in clips:
  dur,tr=animation(A/clip);assert len(tr)==len(h.names)and all(mask==3 for mask,keys in tr.values()),'bound assumes full original rigid bone T+Q tracks'
  transRadius=np.zeros(len(h.names));tspeed=np.zeros(len(h.names));omega=np.zeros(len(h.names))
  for name,(mask,keys)in tr.items():
   j=h.ix[name.split(':')[-1].removeprefix('mixamorig')];dt=np.diff(keys[:,0]).astype(float);assert np.all(dt>0);transRadius[j]=np.linalg.norm(keys[:,1:4],axis=1).max();tspeed[j]=np.max(np.linalg.norm(np.diff(keys[:,1:4],axis=0),axis=1)/dt)
   qs=keys[:,4:8].astype(float);lengths=np.linalg.norm(qs,axis=1);unit=qs/lengths[:,None];dots=np.clip(np.abs(np.einsum('ij,ij->i',unit[1:],unit[:-1])),0,1);theta=np.arccos(dots);ratio=np.maximum(lengths[1:],lengths[:-1])/np.minimum(lengths[1:],lengths[:-1]);omega[j]=np.max(4*ratio**2*np.tan(theta/2)/dt)
  # A source vertex transformed by skin bone j: each ancestor's local T rate
  # plus its max angular rate times bound on all descendant translations +
  # invbind point radius. Unit rotations (all55 tracks mask3) preserve radii.
  boneV=[]
  for j in range(len(h.names)):
   relevant=np.any((h.joints==j)&(h.weights>0),axis=1)
   if not relevant.any():boneV.append(0);continue
   bind=np.einsum('nj,ij->ni',hom[relevant],h.invbind[j],optimize=False)[:,:3];radius=float(np.linalg.norm(bind,axis=1).max());v=0;k=j
   while True:
    v+=tspeed[k]+omega[k]*radius
    if h.parents[k]==k:break
    radius+=transRadius[k];k=h.parents[k]
   boneV.append(v)
  speed=float(max(boneV)*max(1,float(h.weights.sum(1).max())));steps=max(1,math.ceil(dur*speed/(2*sampleError)));times=np.linspace(0,dur,steps+1)
  for t in times:
   w=h.world(sample(h,tr,float(t)));matrix=np.einsum('nij,njk->nik',w,h.invbind);points=(np.einsum('nvij,nj->nvi',matrix[h.joints],hom)[:,:,:3]*h.weights[:,:,None]).sum(1)
   for n in groups:cloud[n].append(points[gv[n]])
  motion.append({'clip':clip,'durationSeconds':dur,'sourceKeysPerTrack':sorted(set(len(k)for _,k in tr.values())),'maxSkinnedVertexSpeedBoundMPerS':speed,'uniformIntervals':steps,'maxNearestSampleTimeSeconds':dur/(2*steps),'continuousNearestSkinSampleDisplacementBoundM':speed*dur/(2*steps),'allOriginal55BonesHaveTQNoAnimatedScale':True});print('WORKER_SKIN_WINDOW',motion[-1],flush=True)
 rot=R.from_euler('y',mark['yawDeg'],degrees=True).as_matrix();feet=np.array(mark['feet']);hulls={}
 for n in groups:
  q=np.concatenate(cloud[n]);hull=C.ConvexHull(q);v=np.einsum('nj,ij->ni',q[hull.vertices],rot)+feet;hulls[n]={'vertices':v.tolist(),'sourceOriginalTriangleCount':int(np.count_nonzero(fg==groups.index(n))),'sourceOriginalVerticesInGroup':len(gv[n]),'motionSampleVertexCount':len(q),'convexHullVertices':len(v),'paddingM':sampleError+.002}
 result={'schema':'source-fixed-swine-worker-work-window-containing-hulls-1','sourceSha256':sources,'producerSha256':codeHash,'sourceFixedFeet':mark['feet'],'sourceYawDegrees':mark['yawDeg'],'includesCompleteOriginalEnterFeedExitClips':True,'sourceModelVertices':len(h.xyz),'sourceModelTriangles':len(faces),'everyOriginalTriangleAssignedWhole':True,'motion':motion,'interSampleDisplacementPaddingM':sampleError,'clearancePaddingM':.002,'continuousProof':'Full source T+Q bone chains; max local linear speeds +4*tan(quaternionHalfAngle/2)/keydt*(rawEndpointNormRatio)^2 rotation speeds; source invbind point and descendant-translation radii bound each influenced vertex. Max skin-weight sum bounds mixture. Nearest uniform sample displacement <=4mm, added as Minkowski radius to each all-samples group convex hull.','parts':hulls,'seconds':time.monotonic()-start,'originalWorkerPoseActionOrSourceFilesModified':False,'GPUUsed':False};cache.write_text(json.dumps(result,separators=(',',':'))+'\n')
shapes=[]
for n,row in result['parts'].items():
 q=np.array(row['vertices']);r=row['paddingM'];shapes.append((n,(q,r,np.min(q,axis=0)-r,np.max(q,axis=0)+r,np.zeros(3))))
if __name__=='__main__':
 report={k:v for k,v in result.items()if k!='parts'};report['parts']={n:{k:v for k,v in p.items()if k!='vertices'}for n,p in result['parts'].items()};(G/'Docs/validation/gameplay-swine-worker-hull.json').write_text(json.dumps(report,indent=2)+'\n');print('WORKER_HULLS',[(n,len(s[0]),s[2].tolist(),s[3].tolist())for n,s in shapes],flush=True)
