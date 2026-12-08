#!/usr/bin/env python3
"""Conservative source-mesh path proposal around stable main portal; authorized presentation improvement; never overwrites adopted Tools data."""
import sys,math,json,heapq,hashlib,xml.etree.ElementTree as E,collections,argparse
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation as R
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT/'Tools'));sys.path.insert(0,str(ROOT/'ArtSource/Maintained/DerivedEditable/maintenance-tools/original'))
from delivery_swine_geometry import ASSETS,mdl,attrs,rotate_y,bounds
from native_rig import Model,animation,sample
from stables_contact_bundle import validate
binding=validate(ROOT,verify_modules=False)
parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--output',type=Path,default=ROOT/'.local-fixtures/stables-contact');args=parser.parse_args()
OUT=args.output.resolve()
if OUT.is_relative_to((ROOT/'Tools').resolve()) or OUT.is_relative_to((ROOT/'UnityProject/Assets').resolve()):raise ValueError('Producer only writes a separate review output directory')
OUT.mkdir(parents=True,exist_ok=True)
active=json.loads((ASSETS/'tripo-animals-v1/active.json').read_text());d=active['led']['horse'];rig=Model(ASSETS/d['model']);duration,tracks=animation(ASSETS/d['gait']);hom=np.c_[rig.xyz,np.ones(len(rig.xyz))]
mins=np.array([math.inf]*3);maxs=-mins;maxMotion=0;old=None
for k in range(513):
 w=rig.world(sample(rig,tracks,duration*k/512));skin=np.einsum('nij,njk->nik',w,rig.invbind);pts=(np.einsum('nvij,nj->nvi',skin[rig.joints],hom)[:,:,:3]*rig.weights[:,:,None]).sum(1);assert np.isfinite(pts).all()
 mins=np.minimum(mins,pts.min(0));maxs=np.maximum(maxs,pts.max(0))
 if old is not None:maxMotion=max(maxMotion,float(np.linalg.norm(pts-old,axis=1).max()))
 old=pts
# Additional bound deliberately generous vs observed substep movement, but not
# represented as a formal UANI derivative proof. Actual vertices tested below.
margin=.025;box=np.r_[mins,maxs];box[:3]-=.012;box[3:]+=.012
m={'prefab':binding['stablePrefab']};triangles=[];obstacles=[]
for node in E.parse(ASSETS/m['prefab']).getroot().findall('node'):
 a=attrs(node);comp=node.find("component[@type='StaticModel']")
 if comp is None:continue
 path=attrs(comp)['Model'].split(';')[1];model=mdl(ASSETS/path);offset=list(map(float,a.get('Position','0 0 0').split()));angle=-86 if a['Name']=='Door'else 86 if a['Name']=='DoorRight'else 0
 for mat,t in model['triangles']:
  t=[tuple(rotate_y(v,angle)[i]+offset[i]for i in range(3))for v in t];b=bounds(t)
  # Flat flooring/Twine bedding contact is classified separately. Static hard
  # furniture above .2m and within entire adult horse height is blocking.
  if b[4]<.20 or b[1]>box[4]+.085 or b[3]<-5.3 or b[0]>-.8 or b[5]<-1 or b[2]>8.0:continue
  triangles.append((a['Name'],mat,t));obstacles.append(b)
print('proxy',box.tolist(),'motion/sample',maxMotion,'triangles',len(triangles),flush=True)
STEP=.1;NX=37;NZ=80;NY=16;X0=-4.9;Z0=-.3;grid=collections.defaultdict(set);cell=.5
for i,b in enumerate(obstacles):
 for x in range(math.floor(b[0]/cell),math.floor(b[3]/cell)+1):
  for z in range(math.floor(b[2]/cell),math.floor(b[5]/cell)+1):grid[x,z].add(i)
cx,cz=(box[0]+box[3])*.5,(box[2]+box[5])*.5;hx,hz=(box[3]-box[0])*.5,(box[5]-box[2])*.5

def safe(x,z,yaw):
 c,s=math.cos(yaw),math.sin(yaw);px=x+c*cx+s*cz;pz=z-s*cx+c*cz;ex=abs(c)*hx+abs(s)*hz;ez=abs(s)*hx+abs(c)*hz
 if px-ex<-5.25 or px+ex>-.9 or pz-ez<-.7 or pz+ez>8.0:return False
 candidates=set()
 for i in range(math.floor((px-ex-margin)/cell),math.floor((px+ex+margin)/cell)+1):
  for j in range(math.floor((pz-ez-margin)/cell),math.floor((pz+ez+margin)/cell)+1):candidates.update(grid.get((i,j),()))
 for k in candidates:
  b=obstacles[k];dx=(b[0]+b[3])*.5-px;dz=(b[2]+b[5])*.5-pz;ox=(b[3]-b[0])*.5+margin;oz=(b[5]-b[2])*.5+margin
  if abs(dx)>=ex+ox or abs(dz)>=ez+oz:continue
  if abs(dx*c-dz*s)>=hx+abs(c)*ox+abs(s)*oz:continue
  if abs(dx*s+dz*c)>=hz+abs(s)*ox+abs(c)*oz:continue
  return False
 return True
radius=max(math.hypot(x,z)for x in (box[0],box[3])for z in(box[2],box[5]))
def sweep(a,b):
 x,z,y=a;xx,zz,yy=b;dh=(yy-y+math.pi)%(2*math.pi)-math.pi;n=max(1,math.ceil((math.hypot(xx-x,zz-z)+radius*abs(dh))/.01))
 return all(safe(x+(xx-x)*i/n,z+(zz-z)*i/n,y+dh*i/n)for i in range(n+1))
def ident(x,z,h):return(z*NX+x)*NY+h+1
def decode(k):
 k-=1;h=k%NY;k//=NY;x=k%NX;z=k//NX;return X0+x*STEP,Z0+z*STEP,h*2*math.pi/NY
valid={}
for z in range(NZ):
 for x in range(NX):
  for h in range(NY):
   k=ident(x,z,h)
   if safe(*decode(k)):valid[k]=[]
print('valid',len(valid),flush=True)
for k,edges in valid.items():
 x,z,h0=decode(k);v=k-1;h=v%NY;v//=NY;ix=v%NX;iz=v//NX
 candidates=[ident(ix,iz,(h+1)%NY)]
 if h%2==0:
  dx=round(math.sin(h0));dz=round(math.cos(h0))
  if 0<=ix+dx<NX and 0<=iz+dz<NZ:candidates.append(ident(ix+dx,iz+dz,h))
 for n in candidates:
  if n in valid and sweep(decode(k),decode(n)):edges.append(n);valid[n].append(k)
def near(p):return min(valid,key=lambda k:(decode(k)[0]-p[0])**2+(decode(k)[1]-p[1])**2+.1*((decode(k)[2]-p[2]+math.pi)%(2*math.pi)-math.pi)**2)
def route(a,b):
 start,goal=near(a),near(b);queue=[(0,start)];g={start:0};prev={};closed=set()
 while queue:
  _,k=heapq.heappop(queue)
  if k in closed:continue
  if k==goal:
   r=[k]
   while k in prev:k=prev[k];r.append(k)
   return list(reversed(r))
  closed.add(k);aa=decode(k)
  for n in valid[k]:
   bb=decode(n);cost=math.hypot(bb[0]-aa[0],bb[1]-aa[1])+.4*abs((bb[2]-aa[2]+math.pi)%(2*math.pi)-math.pi);v=g[k]+cost
   if n not in g or v<g[n]:g[n]=v;prev[n]=k;cc=decode(goal);heapq.heappush(queue,(v+math.hypot(bb[0]-cc[0],bb[1]-cc[1]),n))
 raise Exception('No adult-safe path')
# Endpoints stay inside the actual open portal width; reverse additionally starts
# outside, so the source initial tail is not spawned inside the left facade.
requests={'out':((-3.0856,1.18,math.pi/2),(-4.2,5.9,-math.pi/2))}
paths={}
for name,(a,b)in requests.items():
 ids=route(a,b);paths[name]={'requested':[a,b],'states':ids,'poses':[decode(k)for k in ids]};print(name,len(ids),paths[name]['poses'][0],paths[name]['poses'][-1],flush=True)
with (OUT/'stables_lead_paths.lua').open('w')as f:
 f.write('return {\n')
 for name,p in paths.items():f.write('["'+name+'"]={'+','.join('{%.9g,%.9g,%.9g}'%tuple(a)for a in p['poses'])+'},\n')
 f.write('}\n')
r={'schema':'stables-leading-safe-route-proposal-1','model':d['model'],'gait':d['gait'],'gaitDuration':duration,'proxyBox':box.tolist(),'proxySampleStep':duration/512,'maxObservedVertexStepM':maxMotion,'extraProxyPaddingM':.012,'staticMarginM':margin,'doorAngles':{'Door':-86,'DoorRight':86},'paths':paths,'sourceHandlerPathUnmodified':True,'limitations':['Proxy gait union is densely sampled with padding, not a formal analytic continuous UANI bound.','Collision proxy excludes flat flooring and other geometry entirely below .2m; original foot/bedding contacts retained separately.','Routes apply only to this selected source stable geometry and fully-open doors; no neighboring-world clearance proved.','Runtime must wait for actual visual doors open before the crossing, hold while horse passes, and retain source model/scale.','Inbound initial tail mapping and outbound centerline changes are intentional display improvements, not source parity.','No actual live stable/cargo snapshot or GPU accepted.']}
(OUT/'route-proposal.json').write_text(json.dumps(r,indent=2)+'\n')

r['sourceBindingManifestSHA256']=hashlib.sha256((ROOT/'Tools/stables_contact_manifest.json').read_bytes()).hexdigest()
r['navigationDataSHA256']=hashlib.sha256((OUT/'stables_lead_paths.lua').read_bytes()).hexdigest()
r['outputMatchesAdoptedData']=r['navigationDataSHA256']==binding['moduleSHA256']['Tools/stables_lead_paths.lua']
(OUT/'route-proposal.json').write_text(json.dumps(r,indent=2)+'\n')
if not r['outputMatchesAdoptedData']:raise ValueError('Regenerated stable path differs; inspect review output, never silently promote')
print('STABLES_PATH_REPRODUCED',r['navigationDataSHA256'])
