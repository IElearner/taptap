"""Native occupation rigs, independently staged grain and vine contacts."""
from pathlib import Path
import json,sys,ast,copy,math
ST=Path(__file__).resolve().parent;FOOD=ST.parent
source=(FOOD/'author.py').read_text().split('manifest={};reports=')[0].replace('FOOD=Path(__file__).resolve().parent','FOOD=ST.parent')
exec(compile(source,str(FOOD/'author.py'),'exec'),globals())
from types import SimpleNamespace
from scipy.spatial.transform import Rotation as RR
from xml.etree import ElementTree as ET
sys.path.insert(0,str(ASSETS.parent/'scripts/pipeline'));from building_exterior_lod import Mesh as Static
mill=HOUSE=='htMill';root=ST/HOUSE;root.mkdir(exist_ok=True);out=ASSETS/'production-motion-v3/candidates'/HOUSE/'v2';out.mkdir(parents=True,exist_ok=True)
rec=project['recipes'][0];cr=rec['castRecipe'];site=cr if mill else cr['field'];feet=np.array(site['feet']);yaw=RR.from_euler('y',site['yawDeg'],degrees=True);old=site['clip'];name='scoop_grain_v2' if mill else 'snip_grapes_v2'
duration=1.6 if mill else 1.4;count=round(duration*30)+1;times=np.linspace(0,duration,count)
knots=np.array([0,.18,.4,.5,.66,.80,1]);oldclip=json.load(open(ASSETS/'production-motion-v3'/HOUSE/'manifest.json'))['clips'][old];du,tr=animation(ASSETS/oldclip['file']);ref=sample(r,tr,du*.5);rw=r.world(ref)
grips={s:surface_grip(ref,rw,s,'ToolSocket'+s[0]) for s in SIDES}
tools={t['side']:t for t in site['tools']};tips=np.array(tools['R']['tip']);contact=np.array([.002485,.905,.40618]) if mill else np.array(site['contact'])
def align(a,b):return RR.align_vectors([unit(b)],[unit(a)])[0]
def track(vals):
 from scipy.interpolate import CubicHermiteSpline
 rates=PchipInterpolator(knots,vals,axis=0).derivative()(knots);rates[[0,-1]]=0
 return CubicHermiteSpline(knots,vals,rates,axis=0)
if mill:
 # Lowered sack lip, submerged scoop edge, lift, cross to the mill-bed side and roll to discharge.
 right=track([[.16,.04,.115],[.065,.036,.038],[.005,.009,-.018],[0,0,0],[-.050,.054,.080],[-.100,.080,.122],[.16,.04,.115]])
 angle=track([[-4,-52,5],[1,-61,4],[10,-62,0],[10,-64,-2],[-6,-65,0],[-10,-55,-54],[-4,-52,5]])
 left=track([[-.23,.76,.27],[-.18,.80,.28],[-.18,.84,.35],[-.17,.85,.36],[-.19,.84,.34],[-.19,.82,.26],[-.23,.76,.27]])
else:
 right=track([[.145,.094,.018],[.076,.098,.022],[.009,.025,.002],[0,0,0],[-.022,.050,-.012],[.068,.13,-.018],[.145,.094,.018]])
 angle=track([[26,-21,-5],[35,-23,-9],[55,-48,-5],[58,-45,0],[52,-40,3],[27,-15,0],[26,-21,-5]])
 left=track([[-.25,.63,.26],[-.21,.60,.26],[-.035,.535,.31],[.003,.521,.32],[-.020,.531,.31],[-.18,.61,.27],[-.25,.63,.26]])
pulse=track([0,.22,.88,1,.73,.25,0]);body=bpy.data.actions.new(name+' | biomechanical work cycle');body.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=body
for pb in rig.pose.bones:
 for c in pb.constraints:c.mute=True
legs=(FOOD/'bakery-knead-v2/knead.py').read_text().split(' # Pin ankles')[1].split(' return local')[0];legs='\n'.join(line[1:] for line in legs.splitlines()[1:]);rr=[];worlds=[];paths={s:[] for s in SIDES};marks=[]
for f,t in enumerate(times,1):
 u=t/duration;p=float(pulse(u));scene.frame_set(f);local=r.base.copy();local[ix['Hips'],:3,3]+=[(-.025 if mill else .018)*p,-(.025+.013*p if mill else .020+.045*p),(.002+.020*p if mill else .008+.023*p)]
 for k in ('Spine','Spine1','Spine2'):set_world_rotation(local,k,RR.from_euler('yx',[(2 if mill else -2)*p,2+(2 if mill else 3)*p],degrees=True))
 set_world_rotation(local,'Neck',RR.from_euler('x',-5*p,degrees=True))
 for s,sign in [('Right',1),('Left',-1)]:
  set_world_rotation(local,s+'Shoulder',RR.from_euler('yz',[-sign*(3+7*p),sign*3*p],degrees=True))
  for j,bn in enumerate(r.names):
   if s+'Hand' in bn and any(k in bn for k in ('Index','Thumb','Middle','Pinky','Ring')):local[j]=ref[j]
  w=r.world(local);a,b,h=[ix[s+k] for k in ('Arm','ForeArm','Hand')];should=w[a,:3,3]
  if s=='Right':
   pitch,heading,roll=angle(u);toolq=euler([pitch,heading,roll]);mark=contact+right(u)-toolq.apply(tips)
  else:toolq=RR.from_euler('y',90 if not mill else 0,degrees=True);mark=left(u)
  # The forearm and the skinned grasp form one link. Solving to its end keeps
  # the source grasp attached with physiological wrist bend through the full arc.
  bend=RR.from_euler('xz',[(6 if mill else -5)+5*p,sign*(3+2*p)],degrees=True)
  handlocal=RR.from_matrix(r.base[h,:3,:3])*bend
  offset=bind[h,:3,3]-bind[b,:3,3]+RR.from_matrix(bind[b,:3,:3]).apply(handlocal.apply(grips[s]))
  v=unit(mark-should);d=np.linalg.norm(mark-should);la=np.linalg.norm(bind[b,:3,3]-bind[a,:3,3]);lb=np.linalg.norm(offset);dist=min(d,la+lb-.0005)
  along=(la*la-lb*lb+dist*dist)/(2*dist);radius=math.sqrt(max(0,la**2-along**2))
  preferred=np.array([sign*(.80+.10*p),-.65,.20]);side=unit(preferred-v*(preferred@v)); perp=unit(np.cross(v,side))
  # A sided pole hugs neither the ribs nor the back. Choose the anatomically
  # closest location on the elbow circle with a small forward margin.
  cand=should+along*v+radius*(np.cos(np.linspace(-2.9,2.9,241))[:,None]*side+np.sin(np.linspace(-2.9,2.9,241))[:,None]*perp)
  cost=(np.linalg.norm(cand-(should+[sign*.15,-.15,.035]),axis=1)**2+60*np.minimum(0,cand[:,2]-should[2]-.023)**2)
  el=cand[cost.argmin()];aq=align(bind[b,:3,3]-bind[a,:3,3],el-should)*RR.from_matrix(bind[a,:3,:3])
  def basis(primary,secondary):
   v1=unit(primary);v2=unit(secondary-v1*(v1@secondary));return np.column_stack([v1,v2,np.cross(v1,v2)])
  # Transport palm roll with the elbow plane. A fixed world shortest-arc axis can flip close to 180 degrees.
  guide=np.array([sign,0.,0.]);swing=RR.from_matrix(basis(mark-el,guide)@basis(offset,guide).T)
  bq=swing*RR.from_matrix(bind[b,:3,:3]);q=bq*handlocal
  for j,rot in [(a,aq),(b,bq),(h,q)]:
   w=r.world(local);local[j,:3,:3]=w[r.parents[j],:3,:3].T@rot.as_matrix()
  w=r.world(local);palm=w[h,:3,3]+q.apply(grips[s]);j=ix['ToolSocket'+s[0]];corr=RR.from_quat(D['sockets']['ToolSocket'+s[0]]['nativeCorrectionXYZW']);local[j]=np.linalg.inv(w[r.parents[j]])@frame(toolq*corr.inv(),palm)
  paths[s].append((palm,toolq));rr.append(dict(frame=f,side=s,wrist=w[h,:3,3].tolist(),elbow=w[b,:3,3].tolist(),shoulder=should.tolist(),palm=palm.tolist(),reach=d/(la+lb),targetError=float(np.linalg.norm(palm-mark))))
  if s=='Right':marks.append(palm+toolq.apply(tips))
 exec(legs);set_fk(local,f);worlds.append(evaluated())
worlds=np.stack(worlds);local=np.stack([[w[j] if j==pa else np.linalg.inv(w[pa])@w[j] for j,pa in enumerate(r.parents)] for w in worlds]);file=out/(name+'.ani');write_animation(file,duration,times,{bn:(3,local[:,j]) for j,bn in enumerate(r.names)})
ov=Overview(SimpleNamespace(r=r),D);ids=list(range(0,count,4));ids=sorted(set(ids+[count-1]));clip=dict(file=str(file.relative_to(ASSETS)),duration=duration,phases=[float(times[i]/duration) for i in ids],frames=[ov.write(out/(name+'-%03d.mdl'%i),worlds[i]) for i in ids],mode='work',fullBody=True)
m=dict(buildingKind=HOUSE,model=D['model'],sourceSHA256=D['sourceSHA256'],clips={name:clip},recipeBindings={old:name},effects=[]);(out/'manifest.json').write_text(json.dumps(m,indent=2))
(root/'pose.json').write_text(json.dumps(dict(hands=rr,toolTip=np.array(marks).tolist(),target=contact.tolist()),indent=2))
for s in SIDES:
 if s[0] not in tools:continue
 ob=tool(tools[s[0]]['prop']);ob.rotation_mode='QUATERNION'
 for f,(pt,rot) in enumerate(paths[s],1):
  ob.location=vec(pt);ob.rotation_quaternion=Matrix(C[:3,:3]@rot.as_matrix()@C[:3,:3].T).to_quaternion();ob.keyframe_insert('location',frame=f);ob.keyframe_insert('rotation_quaternion',frame=f)
def prop_at(prop,actorPos,scale=1):
 ob=tool(prop);ob.location=vec(actorPos);ob.scale=(scale[0],scale[2],scale[1]) if isinstance(scale,list) else (scale,)*3;return ob
if mill:
 prop_at('sack',[.002485,.72,.40618],[1,.60,1])
 # Installed stone and bed geometry positioned relative to the floor stance.
 for node in ET.parse(ASSETS/rec['prefab']).getroot().findall('node'):
  at={a.get('name'):a.get('value') for a in node.findall('attribute')}
  if at['Name'] not in ('Millstone','FlourOnMillBed'):continue
  co=node.find("component[@type='StaticModel']");model=co.find("attribute[@name='Model']").get('value').split(';')[1];materials=co.find("attribute[@name='Material']").get('value').split(';')[1:];ob=mesh(at['Name'],model,materials);ob.location=vec(yaw.inv().apply(np.fromstring(at['Position'],sep=' ')-feet));ob.rotation_euler.z=math.pi
else:
 ob=prop_at('vineCluster',contact-[0,.195*.55,0],.55);ob.name='Installed grape cluster at cutting mark'
bpy.ops.file.pack_all();scene.frame_start=1;scene.frame_end=count;scene.frame_set(1);bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(root/(HOUSE+'.blend')),compress=True)
