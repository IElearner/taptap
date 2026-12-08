"""True containing Body/Head motion hulls and conservative3D GJK; CPU staging only."""
from pathlib import Path
import sys,json,hashlib,math
G=Path(__file__).resolve().parents[1];sys.path.insert(0,str(G/'.local-fixtures/swine-convex-python'))
import numpy as np
from scipy.spatial import ConvexHull
from delivery_swine_geometry import ASSETS,mdl
OUT=G/'.local-fixtures/swine-convex-staging';OUT.mkdir(exist_ok=True)
MARGIN=.012
cache=OUT/'shape-hulls.json'
source={n:mdl(ASSETS/f'tripo-animals-v1/pig/90612849f4c9d3/Meshes/{n}.mdl')for n in['Body','Head']};hashes={n:v['sha256']for n,v in source.items()}
if cache.exists():
 saved=json.load(open(cache));assert saved['sourceSha256']==hashes
else:
 saved={'schema':'source-swine-exact-body-head-motion-hulls-1','sourceSha256':hashes,'parts':{}}
 for name,m in source.items():
  pts=np.unique(np.array([p for _,t in m['triangles']for p in t]),axis=0);cloud=[]
  angles=np.arange(-4,4.0001,1.0)if name=='Head'else[0]
  for deg in angles:
   a=math.radians(deg);p=pts.copy();p[:,1]=pts[:,1]*math.cos(a)-pts[:,2]*math.sin(a);p[:,2]=pts[:,1]*math.sin(a)+pts[:,2]*math.cos(a)
   if name=='Head':p+=np.array([0,.48,.329])
   for age in range(4):
    for bob in[.05,.064]:q=p*(.93+.085*age);q[:,1]+=bob;cloud.append(q)
  points=np.concatenate(cloud);h=ConvexHull(points);vertices=points[h.vertices]
  error=2*float(np.linalg.norm(pts,axis=1).max())*1.185*math.sin(math.radians(1.0)/4)if name=='Head'else 0
  maximum=-math.inf
  for start in range(0,len(points),1024):maximum=max(maximum,float(np.einsum('ij,kj->ik',points[start:start+1024],h.equations[:,:3],optimize=False).__add__(h.equations[:,3]).max()))
  assert maximum<1e-7
  saved['parts'][name]={'vertices':vertices.tolist(),'sourceUniqueVertexCount':len(pts),'motionSamplePoints':len(points),'convexHullVertices':len(vertices),'sourceAllVertexMaximumFaceViolationM':maximum,'headPitchIntervalDegrees':[-4,4]if name=='Head'else[0,0],'headPitchSampleStepDegrees':1.0 if name=='Head' else 0,'continuousNearestHeadSampleDisplacementBoundM':error,'ageSamples':[0,1,2,3],'rootBobIntervalM':[.05,.064]}
 cache.write_text(json.dumps(saved,separators=(',',':'))+'\n')
POINTS={n:np.array(v['vertices'])for n,v in saved['parts'].items()};EXTRA={n:MARGIN+v['continuousNearestHeadSampleDisplacementBoundM']for n,v in saved['parts'].items()};radius=max(float(np.hypot(p[:,0],p[:,2]).max())+EXTRA[n]for n,p in POINTS.items())
rotations={}
def shapes(pose):
 x,z,yaw=pose;key=round(yaw,12)
 if key not in rotations:
  c,s=math.cos(yaw),math.sin(yaw);arr=[]
  for n,v in POINTS.items():
   q=v.copy();q[:,0]=c*v[:,0]+s*v[:,2];q[:,2]=-s*v[:,0]+c*v[:,2];r=EXTRA[n];arr.append((q,r,np.min(q,axis=0)-r,np.max(q,axis=0)+r))
  rotations[key]=arr
 off=np.array([x,0,z]);return[(q,r,lo+off,hi+off,off)for q,r,lo,hi in rotations[key]]
def dot(a,b):return float(np.dot(a,b))
def support(shape,d):
 q,r,lo,hi,off=shape;n=float(np.linalg.norm(d));return q[int(np.argmax(np.einsum('ij,j->i',q,d,optimize=False)))]+off+(d*(r/n)if n>1e-20 else 0)
def line(s):
 a,b=s[-1],s[-2];ab=b-a;ao=-a
 if dot(ab,ao)>0:return[b,a],np.cross(np.cross(ab,ao),ab)
 return[a],ao
def triangle(s):
 a,b,c=s[-1],s[-2],s[-3];ab,ac,ao=b-a,c-a,-a;abc=np.cross(ab,ac)
 if dot(np.cross(abc,ac),ao)>0:
  if dot(ac,ao)>0:return[c,a],np.cross(np.cross(ac,ao),ac)
  return line([b,a])
 if dot(np.cross(ab,abc),ao)>0:return line([b,a])
 return([c,b,a],abc)if dot(abc,ao)>0 else([b,c,a],-abc)
def gjk(a,b):
 if np.any(a[3]<b[2])or np.any(b[3]<a[2]):return False
 d=(b[2]+b[3]-a[2]-a[3])*.5
 if np.dot(d,d)<1e-18:d=np.array([1.,.137,.311])
 def sup(d):return support(a,d)-support(b,-d)
 s=[sup(d)];d=-s[0]
 for _ in range(40):
  if dot(d,d)<1e-20:return True
  p=sup(d)
  if dot(p,d)<-1e-10:return False
  s.append(p)
  if len(s)==2:s,d=line(s)
  elif len(s)==3:s,d=triangle(s)
  else:
   aa,bb,cc,dd=s[-1],s[-2],s[-3],s[-4];ao=-aa;outside=False
   for u,v,op in[(bb,cc,dd),(cc,dd,bb),(dd,bb,cc)]:
    n=np.cross(u-aa,v-aa)
    if dot(n,op-aa)>0:n=-n
    if dot(n,ao)>1e-12:s,d=triangle([v,u,aa]);outside=True;break
   if not outside:return True
 return True # uncertainty blocks, never silently accepts a possible overlap

# Optional local CPU producer acceleration; no Unity/engine/GPU interaction.
import ctypes
python_gjk=gjk
nativeFile=OUT/'libswine_gjk.dylib'
if nativeFile.exists():
 native=ctypes.CDLL(str(nativeFile));fn=native.swine_gjk;ptr=ctypes.POINTER(ctypes.c_double);fn.argtypes=[ptr,ctypes.c_int,ctypes.c_double,ctypes.c_double,ctypes.c_double,ptr,ctypes.c_int,ctypes.c_double,ctypes.c_double,ctypes.c_double];fn.restype=ctypes.c_int
 def gjk(a,b):
  if np.any(a[3]<b[2])or np.any(b[3]<a[2]):return False
  return bool(fn(a[0].ctypes.data_as(ptr),len(a[0]),a[4][0],a[4][2],a[1],b[0].ctypes.data_as(ptr),len(b[0]),b[4][0],b[4][2],b[1]))
def clash(a,b):return any(gjk(x,y)for x in a for y in b)
if __name__=='__main__':
 assert clash(shapes((0,0,0)),shapes((.007,0,0)))
 assert not clash(shapes((0,0,0)),shapes((4,0,0)))
 assert not clash(shapes((0,0,0)),shapes((0,4,0)))
 print(json.dumps({n:{k:v for k,v in p.items()if k!='vertices'}for n,p in saved['parts'].items()},indent=2));print('GJK_BASIC_PASS')
