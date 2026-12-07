from pathlib import Path
P=Path(__file__).resolve().parent
src=(P.parent/'author.py').read_text().split('def stage(')[0].replace('TASK=Path(__file__).resolve().parent','TASK=P.parent').replace("HOUSE=sys.argv[sys.argv.index('--')+1]","HOUSE='htStables'")
exec(compile(src,'stable occupational rig','exec'))
from scipy.spatial import ConvexHull
from mathutils.bvhtree import BVHTree
from xml.etree import ElementTree as ET
name='groom_horse_pen1_age4'
_,tr=animation(OUT/(name+'.ani')); ref=sample(r,tr,0);wref=r.world(ref)
grips={s:wref[ix[s+'Hand'],:3,:3].T@(wref[ix['ToolSocket'+s[0]],:3,3]-wref[ix[s+'Hand'],:3,3]) for s in SIDES}
OUT=ASSETS/'production-motion-v3/candidates/htStables';OUT.mkdir(exist_ok=True,parents=True)
feet=np.array([.48,.085,-1.705]);yaw=-146.;turn=R.from_euler('y',yaw,degrees=True);horseTurn=R.from_euler('y',-90,degrees=True);horseAt=np.array([-.1456,.085,-2.21])
hpath=next((ASSETS/'tripo-animals-v1/horse').glob('*/Prefab.xml'))
for part in ET.parse(hpath).getroot().findall('node'):
 attrs={a.get('name'):a.get('value') for a in part.findall('attribute')};comp=part.find('component');mdl=comp.find("attribute[@name='Model']").get('value').split(';')[-1];mat=comp.find("attribute[@name='Material']").get('value').split(';')[-1];ob=mesh('Horse '+attrs['Name'],mdl,[mat]);pose=np.eye(4);pose[:3,:3]=(turn.inv()*horseTurn).as_matrix();pose[:3,3]=turn.inv().apply(horseAt-feet+horseTurn.apply(np.fromstring(attrs['Position'],sep=' ')));ob.matrix_world=Matrix(C@pose@C.T)
 if attrs['Name']=='Body':
  model=Model(ASSETS/mdl);read=Reader(ASSETS/mdl);read.i=model.start+model.n*model.stride;read.take('I');num,width=read.take('2I');indices=np.frombuffer(read.buf,'<u'+str(width),num,read.i).reshape(-1,3);tree=BVHTree.FromPolygons(model.xyz.tolist(),indices.tolist(),all_triangles=True)
def ray(y,z):
 hit=tree.ray_cast(Vector((1,y,z)),Vector((-1,0,0)))[0]
 if hit is None:raise ValueError((y,z))
 return np.array(hit)
def actorPoint(p):return turn.inv().apply(horseAt-feet+horseTurn.apply(p))
def align(q,a,b):
 old=unit(q.apply(a));new=unit(b);cross=np.cross(old,new)
 return R.from_rotvec(unit(cross)*np.arctan2(np.linalg.norm(cross),np.clip(old@new,-1,1)))*q if np.linalg.norm(cross)>1e-9 else q
def limb(local,s,upper,lower,end,goal,pole,offset):
 w=r.world(local);a=ix[s+upper];e=ix[s+lower];h=ix[s+end];start=w[a,:3,3];u=local[e,:3,3];v=local[h,:3,3]+local[h,:3,:3]@offset;delta=goal-start;d=np.linalg.norm(delta);raydir=unit(delta);aa=np.linalg.norm(u);bb=np.linalg.norm(v);d=np.clip(d,abs(aa-bb)+.001,aa+bb-.001);center=(aa*aa+d*d-bb*bb)/(2*d);mid=start+raydir*center+unit(pole-raydir*(raydir@pole))*np.sqrt(max(0,aa*aa-center*center))
 uq=align(R.from_matrix(wref[a,:3,:3]),u,mid-start);fq=align(R.from_matrix(wref[e,:3,:3]),v,start+raydir*d-mid)
 local[a,:3,:3]=w[r.parents[a],:3,:3].T@uq.as_matrix();local[e,:3,:3]=(uq.inv()*fq).as_matrix()
 return mid
# Actual right glove vertices in its authored hand coordinate frame.
handmask=(r.weights*np.array(['RightHand' in n for n in r.names])[r.joints]).sum(1)>.65
glove=(skin(wref)[handmask]-wref[ix['RightHand'],:3,3])@wref[ix['RightHand'],:3,:3]
act=bpy.data.actions.new('Groom the near flank - stroke, release, return');act.use_fake_user=True;rig.animation_data.action=act
ph=[0,.08,.24,.48,.56,.68,.88,1];spline=lambda a:PchipInterpolator(ph,a)
travel=spline([0,.025,.44,.97,1,.76,.14,0]);clear=spline([0,0,0,0,.009,.044,.026,0]);load=spline([0,.13,.73,1,.83,.42,.03,0])
duration=1.0;times=np.linspace(0,1,49);records=[]
for tm in times:
 f=1+tm*48;scene.frame_set(round(f));d=float(travel(tm));air=float(clear(tm));weight=float(load(tm));y=1.13-.19*d;z=-.14-.18*d;p=ray(y,z)
 # Smooth the contact normal over the actual brush footprint.
 tangentZ=unit(ray(y,z+.035)-ray(y,z-.035));tangentY=unit(ray(y+.035,z)-ray(y-.035,z));normal=unit(np.cross(tangentY,tangentZ))
 if normal[0]<0:normal=-normal
 normal=unit(np.array([1.,.13-.25*d,.09-.07*d]))
 long=unit(np.array([0,-.19,-.18]));short=unit(np.cross(normal,long));long=unit(np.cross(short,normal));q=turn.inv()*horseTurn*R.from_matrix(np.column_stack([short,normal,long]))*R.from_rotvec([air*2,0,0])
 # Fit the real underside of the brush to the high points of the coat over its footprint.
 if tm==0:
  bm=Model(ASSETS/PROPS['brush']['model']);bristles=bm.xyz[bm.xyz[:,1]<-.060][::2]
 qr=horseTurn.inv()*turn*q;offsets=qr.apply(bristles-np.array(PROPS['brush']['tip']))
 high=max(hit.x-off[0] for off in offsets if (hit:=tree.ray_cast(Vector((1,p[1]+off[1],p[2]+off[2])),Vector((-1,0,0)))[0]) is not None);p[0]=high
 if tm==0:upperSurface=p.copy()
 if tm<=.56:lowerSurface=p.copy()
 if tm>.56:
  # Airborne reset follows a relaxed arc, independent of local hair-surface bumps.
  p=(1-d)*upperSurface+d*lowerSurface
 origin=actorPoint(p)+(turn.inv()*horseTurn).apply(normal)*air-q.apply(PROPS['brush']['tip'])
 local=ref.copy();local[ix['Hips'],:3,3]+=np.array([-.015+.012*weight,-.012-.008*weight,-.075+.024*weight])
 for s,step in [('Right',.038),('Left',-.038)]:
  goal=wref[ix[s+'Foot'],:3,3]+np.array([-.035,0,step-.035]);limb(local,s,'UpLeg','Leg','Foot',goal,np.array([0,0,1]),np.zeros(3));w=r.world(local);j=ix[s+'Foot'];local[j,:3,:3]=w[r.parents[j],:3,:3].T@wref[j,:3,:3]
 set_world_rotation(local,'Spine',R.from_euler('xyz',[4+4*weight,3-6*weight,-2+2*weight],degrees=True));set_world_rotation(local,'Neck',R.from_euler('xyz',[3+weight,13-2*weight,0],degrees=True))
 set_world_rotation(local,'Head',R.from_euler('x',12,degrees=True))
 set_world_rotation(local,'RightShoulder',R.from_euler('y',-11*(1-d),degrees=True))
 for side,sg in [('Right',1),('Left',-1)]:
  h=ix[side+'Hand'];local[h,:3,:3]=r.base[h,:3,:3]@R.from_euler('xyz',[4+7*d,3-7*weight,-6+12*air/.044] if sg==1 else [-3-3*weight,-4,2],degrees=True).as_matrix()
  w=r.world(local);chest=R.from_matrix(w[ix['Spine2'],:3,:3]@wref[ix['Spine2'],:3,:3].T);pole=chest.apply([sg*(.49+.12*weight),-.88,.07+.18*d]);goal=origin if sg==1 else np.array([-.37+.012*weight,.56+.015*weight,.19+.026*weight])
  mid=limb(local,side,'Arm','ForeArm','Hand',goal,pole,grips[side])
  if side=='Right':
   # Roll the forearm about its working axis until glove volume lies on the back of the brush.
   # Use the projected glove center as a stable twist reference as the elbow opens.
   bones=r.world(local);e=ix['RightForeArm'];axis=unit(goal-mid);centroid=bones[h,:3,:3]@(glove.mean(0)-grips[side]);out=(turn.inv()*horseTurn).apply(normal)
   def project(v):return unit(v-axis*(v@axis))
   start,finish=project(centroid),project(out);angle=np.arctan2(np.cross(start,finish)@axis,start@finish)
   twist=R.from_rotvec(axis*angle);local[e,:3,:3]=bones[r.parents[e],:3,:3].T@twist.as_matrix()@bones[e,:3,:3]
  control(side+' elbow',transform(pos=vec(mid)),f)
 solved=set_fk(local,f)
 for side in SIDES:
  j=ix[side+'Hand'];so=solved[j,:3,3]+solved[j,:3,:3]@grips[side];rot=q if side=='Right' else R.from_matrix(solved[j,:3,:3]);socket_key('ToolSocket'+side[0],transform(rot*FIX.inv(),so),solved,f)
  if side=='Right':records.append(dict(t=tm,error=float(np.linalg.norm(so-origin)),forward=float(solved[j,2,3]-solved[ix['RightArm'],2,3]),height=float(solved[j,1,3]-solved[ix['RightArm'],1,3]),mark=actorPoint(p).tolist()))
write_keys(act);scene.render.fps=48;scene.frame_end=49
for marker,f in [('Set brush',1),('Draw down the coat',12),('Release pressure',25),('Loose return',35)]:act.pose_markers.new(marker).frame=f
world=[]
for frame in range(1,50):scene.frame_set(frame);world.append(evaluated())
world=np.array(world);loc=np.stack([world[:,j] if j==p else np.linalg.inv(world[:,p])@world[:,j] for j,p in enumerate(r.parents)],axis=1)
file=OUT/(name+'.ani');write_animation(file,duration,times,{n:(3,loc[:,j]) for j,n in enumerate(r.names)});ids=list(range(0,49,6));frames=[overview.write(OUT/(name+'-%03d.mdl'%j),world[j]) for j in ids]
entry=dict(file=str(file.relative_to(ASSETS)),duration=1,contact=.24,fullBody=True,mode='work',frames=frames,phases=times[ids].tolist())
(P/'trajectory.json').write_text(json.dumps(records,indent=2));(OUT/'candidate.json').write_text(json.dumps(dict(clips={name:entry},feet=feet.tolist(),yawDeg=yaw,route=json.load(open(P/'route.json')),animalIndex=1,age=4,horsePart='Body'),indent=2))
ob=tool('brush');j=ix['ToolSocketR'];pivot=bpy.data.objects.new('Actual brush mounting socket',None);scene.collection.objects.link(pivot);con=pivot.constraints.new('COPY_TRANSFORMS');con.target=rig;con.subtarget=r.names[j];ob.parent=pivot;corr=np.eye(4);corr[:3,:3]=FIX.as_matrix();ob.matrix_basis=Matrix(np.linalg.inv(np.array(rig.data.bones[r.names[j]].matrix_local))@C@np.linalg.inv(r.invbind[j])@corr@C.T)
scene.frame_set(1);bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(P/'stable-side-brush.blend'),compress=True)
