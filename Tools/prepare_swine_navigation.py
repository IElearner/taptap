#!/usr/bin/env python3
"""Baseline conservative graph producer. Current cooperative adoption uses prepare_swine_cooperative.py; writes review fixtures only."""
import sys,math,json,heapq,hashlib
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'Tools'))
from delivery_swine_geometry import ASSETS,mdl,components,attrs
import xml.etree.ElementTree as ET
OUT=ROOT/'.local-fixtures/swine-navigation'
OUT.mkdir(parents=True,exist_ok=True)
STEP=.1; X0=-2.8;Z0=-3.4;NX=39;NZ=52;NY=16;MARGIN=.018
# All root-local parts retain exact authored offsets. The boxes contain the
# full continuous walking pitch range, all ages 0..3, and bob 0..014m.
def extremes(a,b,lo,hi):
 values=[a*math.cos(t)+b*math.sin(t) for t in (lo,hi)]
 t=math.atan2(b,a)
 for k in range(-2,3):
  q=t+k*math.pi
  if lo<=q<=hi:values.append(a*math.cos(q)+b*math.sin(q))
 return min(values),max(values)
active=json.loads((ASSETS/'tripo-animals-v1/active.json').read_text())['pens']['pig']
farSHA=hashlib.sha256((ASSETS/active['lodModel']).read_bytes()).hexdigest()
if farSHA!=active['farModelSHA256']:raise ValueError('Active swine far model differs from authored hash')
parts=[];hashes={path:hashlib.sha256((ASSETS/path).read_bytes()).hexdigest()for path in ['tripo-animals-v1/active.json',active['prefab'],'scheme1-v5/buildings/htSwine/Prefab.xml','interiors-v1/buildings/htSwine/Prefab.xml']}
hashes[active['lodModel']]=farSHA
for node in ET.parse(ASSETS/active['prefab']).getroot().findall('node'):
 a=attrs(node);name=a['Name'];path=attrs(node.find('component'))['Model'].split(';')[1];m=mdl(ASSETS/path);hashes[path]=m['sha256'];at=list(map(float,a['Position'].split()));points=[p for _,tri in m['triangles']for p in tri]
 amplitude=24 if name.startswith('Leg') else 4 if name=='Head' else 0
 lo,hi=map(math.radians,(-amplitude,amplitude));mins=[math.inf]*3;maxs=[-math.inf]*3
 for x,y,z in points:
  yr=extremes(y,-z,lo,hi);zr=extremes(z,y,lo,hi)
  for scale in (.93,1.185):
   ranges=[(x+at[0],x+at[0]),(yr[0]+at[1],yr[1]+at[1]),(zr[0]+at[2],zr[1]+at[2])]
   for j,(v,w)in enumerate(ranges):mins[j]=min(mins[j],v*scale);maxs[j]=max(maxs[j],w*scale)
 mins[1]+=.05;maxs[1]+=.064
 parts.append(dict(name=name,box=mins+maxs))
# Exact connected source component AABBs are conservative: no triangle of that
# component can extend outside them. This deliberately over-blocks empty corners.
structureNode=next(n for n in ET.parse(ASSETS/'scheme1-v5/buildings/htSwine/Prefab.xml').getroot().findall('node')if attrs(n).get('Name')=='Structure')
structurePath=attrs(structureNode.find('component'))['Model'].split(';')[1];structureOffset=list(map(float,attrs(structureNode)['Position'].split()))
structure=mdl(ASSETS/structurePath);hashes[structurePath]=structure['sha256']
cs=components(structure,structureOffset);obstacles=[]
for i,c in enumerate(cs):
 b=c['bounds']
 if b[0]<1.3 and b[3]>-3.1 and b[2]<2.1 and b[5]>-4.2 and b[1]<1.05 and b[4]>.06:obstacles.append(dict(component=i,box=b))
# Single merged body/legs OBB and head OBB, both over all ages/motion extrema.
body=[p['box']for p in parts if p['name']!='Head'];boxes=[[min(b[j]for b in body)for j in range(3)]+[max(b[j]for b in body)for j in range(3,6)],next(p['box']for p in parts if p['name']=='Head')]
obstacles=[o for o in obstacles if any(not(b[4]<o['box'][1] or b[1]>o['box'][4])for b in boxes)]
def safe(x,z,yaw,margin=MARGIN):
 # Explicit outside-L topology restriction, not a root clamp. Full body still
 # tests actual source obstacles below. Court includes left aisle union south.
 if x>-.995 and z<-1.535:return False
 c=math.cos(yaw);s=math.sin(yaw)
 for b in boxes:
  cx=(b[0]+b[3])*.5;cz=(b[2]+b[5])*.5;hx=(b[3]-b[0])*.5;hz=(b[5]-b[2])*.5
  px=x+c*cx+s*cz;pz=z-s*cx+c*cz;ex=abs(c)*hx+abs(s)*hz;ez=abs(s)*hx+abs(c)*hz
  # Physical outer court envelope; stricter than source fence gaps.
  if px-ex< -2.85+margin or px+ex>1.06-margin or pz-ez< -3.50+margin or pz+ez>1.75-margin:return False
  for o in obstacles:
   q=o['box']
   if b[4]<q[1] or b[1]>q[4]:continue
   dx=(q[0]+q[3])*.5-px;dz=(q[2]+q[5])*.5-pz;ox=(q[3]-q[0])*.5+margin;oz=(q[5]-q[2])*.5+margin
   if abs(dx)>=ex+ox or abs(dz)>=ez+oz:continue
   if abs(dx*c-dz*s)>=hx+abs(c)*ox+abs(s)*oz:continue
   if abs(dx*s+dz*c)>=hz+abs(s)*ox+abs(c)*oz:continue
   return False
 return True
radius=max(math.hypot(x,z)for b in boxes for x in (b[0],b[3])for z in (b[2],b[5]))
def sweep(a,b):
 x,z,h=a;xx,zz,hh=b;dh=(hh-h+math.pi)%(2*math.pi)-math.pi
 # Point displacement between adjacent tests <= .004m; conservative margin
 # .018 leaves >= .014m even between samples (rotation is Lipschitz radius*r).
 n=max(1,math.ceil((math.hypot(xx-x,zz-z)+radius*abs(dh))/.004))
 return all(safe(x+(xx-x)*i/n,z+(zz-z)*i/n,h+dh*i/n)for i in range(n+1))
def ident(ix,iz,iy):return (iz*NX+ix)*NY+iy+1
def decode(k):
 k-=1;iy=k%NY;k//=NY;ix=k%NX;iz=k//NX;return X0+ix*STEP,Z0+iz*STEP,iy*2*math.pi/NY
valid={}
for iz in range(NZ):
 for ix in range(NX):
  for iy in range(NY):
   a=decode(ident(ix,iz,iy))
   if safe(*a):valid[ident(ix,iz,iy)]=[]
print('valid nodes',len(valid),flush=True)
# Undirected swept edges; driving allows reverse without a body turn.
for k,edges in valid.items():
 a=decode(k);v=k-1;iy=v%NY;v//=NY;ix=v%NX;iz=v//NX
 targets=[ident(ix,iz,(iy+1)%NY)]
 if iy%2==0:
  dx=round(math.sin(iy*2*math.pi/NY));dz=round(math.cos(iy*2*math.pi/NY))
  if 0<=ix+dx<NX and 0<=iz+dz<NZ:targets.append(ident(ix+dx,iz+dz,iy))
 for n in targets:
  if n in valid and sweep(a,decode(n)):edges.append(n);valid[n].append(k)
# Retain only source main connected configuration component, seeded at prestand.
seed=min(valid,key=lambda k:(decode(k)[0]+1.1)**2+(decode(k)[1]+.8)**2+.1*((decode(k)[2]+math.pi/2+math.pi)%(2*math.pi)-math.pi)**2)
seen={seed};stack=[seed]
while stack:
 for n in valid[stack.pop()]:
  if n not in seen:seen.add(n);stack.append(n)
valid={k:valid[k]for k in sorted(seen)}
print('main nodes',len(valid),'edges',sum(map(len,valid.values()))//2,'seed',decode(seed),flush=True)
# Production runtime reads graph table once. No Python/module dependency at runtime.
with (OUT/'swine_navigation_data.lua').open('w')as f:
 f.write('-- Generated from frozen original MDL. Presentation-only, adult conservative.\nreturn {step=.1,nx=%d,ny=16,x0=-2.8,z0=-3.4,seed=%d,nodes={\n'%(NX,seed))
 for k,v in valid.items():f.write('[%d]={%s},\n'%(k,','.join(map(str,v))))
 f.write('}}\n')
meta={'schema':'swine-static-se2-nav-prototype-1','nodes':len(valid),'edges':sum(map(len,valid.values()))//2,'step':STEP,'yawBins':NY,'minimumContinuousStaticProxyClearanceM':MARGIN-.004,'proxyBoxes':boxes,'proxyContains':'All original body/head/legs vertex positions over age0..3; walking leg continuous pitch +/-24, head +/-4, root bob0..014; upright root only.','obstacles':obstacles,'sourceSHA256':hashes,'prestandSeed':decode(seed),'doesNotValidate':['inter-pig collisions','worker collisions','feeding/rearing pitch: external feeding hook owns this','native GPU view'], 'mainArea':'left aisle union south court; isolated L interior excluded; original initial pig2 explicitly remapped at initialization only'}
meta['dataSHA256']=hashlib.sha256((OUT/'swine_navigation_data.lua').read_bytes()).hexdigest()
(OUT/'navigation-manifest.json').write_text(json.dumps(meta,indent=2)+'\n')
# Reusable CPU test helpers, no generated output outside staging.
if __name__=='__main__':print('wrote',OUT,flush=True)
