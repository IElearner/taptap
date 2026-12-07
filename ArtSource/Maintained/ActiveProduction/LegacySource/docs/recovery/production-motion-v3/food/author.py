"""Editable food-production stages, calibrated from the installed actor and station data."""
from pathlib import Path
import sys,json,math,hashlib
import bpy
import numpy as np
from scipy.spatial.transform import Rotation as Rot
from scipy.interpolate import PchipInterpolator
from mathutils import Matrix
FOOD=Path(__file__).resolve().parent
REC=FOOD.parents[1]
HOUSE=sys.argv[sys.argv.index('--')+1]
project=json.loads((FOOD.parent/'effective-profiles.json').read_text().rstrip('\0'))['buildings'][HOUSE]
site_fixes=json.loads((FOOD/'clear-floor-sites.json').read_text()).get(HOUSE,{})
station_bindings={}
for recipe_row in project['recipes']:
 recipe=recipe_row['castRecipe'];site=site_fixes.get(recipe['clip'])
 if site:
  binding={key:site[key] for key in ('feet','yawDeg')}
  recipe.update(binding);station_bindings[next(iter(recipe['outputs']))]=binding
actor_data=project['actor']
ROLE=actor_data['role']
# Load the accepted native/editor coordinate conversion, exact weights and pole calibration.
factory=(REC/'woodcutter-blender-v1/author.py').read_text().split('def set_socket(')[0]
factory=factory.replace('HERE=Path(__file__).resolve().parent',"HERE=REC/'woodcutter-blender-v1'")
factory=factory.replace("D=json.loads((ASSETS/'tripo-cast-v1/actors.json').read_text())['roles']['utWoodcutter']", 'D=actor_data')
factory=factory.replace('Woodcutter',ROLE)
exec(compile(factory,'woodcutter_rig_factory','exec'),globals())
for ob in (axe,log):ob.hide_render=True;ob.hide_viewport=True
OUT=ASSETS/'production-motion-v3'/HOUSE
OUT.mkdir(parents=True,exist_ok=True)
for b in rig.pose.bones:b.rotation_mode='QUATERNION'
for side in SIDES:bone(side+'Hand').constraints[0].mute=True
idle_entry=D['clips']['idle'];_,it=animation(ASSETS/idle_entry['file']);idle_local=sample(r,it,0)
idle_world=r.world(idle_local)
shared=(REC/'early-game-workflows-v2/author_work.py').read_text()
exec(shared[shared.index('def euler('):shared.index('def ref_clip(')],globals())
exec(shared[shared.index('def skin('):shared.index('# Contact references')],globals())
manifest={};reports={};effects=[];actions=[];slot_bindings={};bench_bindings={}
# Tool-tip offsets in metres around the calibrated material contact, with approach,
# pressure, follow-through and return. Rotation is an additional local pitch.
paths={
'reap_wheat':[(.13,.17,-.07,-24),(.17,.09,.02,-12),(0,0,0,0),(-.19,-.015,-.04,12),(-.14,.07,-.10,20)],
'snip_grapes':[(.09,.12,-.12,-14),(.03,.03,-.02,-5),(0,0,0,0),(-.03,-.03,-.03,4),(-.16,-.09,-.13,18)],
'scoop_grain':[(.13,.07,-.09,-30),(.07,-.018,-.07,-12),(0,0,0,0),(-.07,.055,.09,-24),(-.08,.055,.11,42)],
'fold_dough':[(.09,.09,-.06,-28),(.10,.02,.035,-12),(0,0,0,0),(-.09,.018,-.04,18),(-.06,.075,-.06,28)],
'salt_fish':[(.065,.13,-.05,-28),(.045,.07,-.02,-17),(0,0,0,0),(-.065,.002,-.055,8),(-.09,.06,-.085,21)],
'cure_meat':[(.095,.17,-.07,-34),(.06,.10,-.035,-17),(0,0,0,0),(-.085,.004,.028,9),(-.10,.065,.05,26)],
'stir_grape_press':[(.10,.025,-.06,-9),(.085,-.015,.045,-5),(0,0,0,0),(-.095,-.012,.03,10),(-.075,.025,-.075,8)],
'sow_seed':[(.05,.81,.13,0),(.15,.93,.21,0),(.13,.76,.36,0),(.26,.75,.34,0),(.30,.81,.19,0)]}
paths['thresh_sheaf']=[(.10,.14,-.02,-23),(.09,.12,.03,-20),(0,0,0,0),(-.09,.015,.035,13),(-.10,.07,-.01,20)]
paths['sort_clusters']=[(.08,.09,-.025,-8),(.04,.04,.018,-4),(0,0,0,0),(-.06,.06,-.02,9),(-.12,.09,-.09,14)]
paths['plant_vine']=[(.13,.76,.22,0),(.14,.52,.34,0),(.10,.13,.36,0),(.16,.15,.34,0),(.19,.37,.30,0)]
paths['loosen_soil']=[(.21,.67,.25,0),(.19,.36,.34,0),(.14,.13,.38,0),(.08,.14,.30,0),(.10,.36,.23,0)]
def stage(name,kind,rec,station=None,reverse=False):
 field=rec['castRecipe'].get('field',{})
 profile=field if kind=='work' and field and name not in ('thresh_sheaf','sort_clusters') else rec['castRecipe']
 tools=profile.get('tools',rec['toolStations'])
 length=1.4 if kind in ('rack','machine','stock') else 2.0
 refname='carry_generic' if kind=='stock' and D['clips'].get('carry_generic',{}).get('file') else rec['castRecipe']['clip'];entry=D['clips'].get(refname,idle_entry)
 dur,tr=animation(ASSETS/entry['file']);rl=sample(r,tr,dur*.5);rw=r.world(rl)
 grips={s:surface_grip(rl,rw,s,'ToolSocket'+s[0]) for s in SIDES}
 track=PchipInterpolator([0,.26,.5,.68,.83,1],paths[name]+[paths[name][0]],axis=0) if name in paths else None
 action=bpy.data.actions.new(name+' | editable IK');action.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=action
 wrists=[];contacts=[];head=[];contacts_local=[];contacts_actual=[]
 for f in range(1,round(length*30)+2,3):
  u=(f-1)/(length*30);phase=1-u if reverse else u;scene.frame_set(f)
  local=idle_local.copy()
  for side in SIDES:
   j=ix[side+'Hand'];local[j]=r.base[j].copy();local[j,:3,:3]=local[j,:3,:3]@Rot.from_euler('xz',[7*math.sin(2*math.pi*u),4*math.sin(math.pi*u)**2],degrees=True).as_matrix()
  finger_pose=rl
  if kind in ('sow','soil'):
   finger_name=('scatter_seed' if kind=='sow' and 'scatter_seed' in D['clips'] else name)
   if D['clips'].get(finger_name,{}).get('file'):
    if f==1:finger_dur,finger_tracks=animation(ASSETS/D['clips'][finger_name]['file'])
    finger_pose=sample(r,finger_tracks,finger_dur*u)
  for j,bn in enumerate(r.names):
   if any(x in bn for x in ['Thumb','Index','Middle','Ring','Pinky']):local[j]=finger_pose[j]
  pulse=math.sin(math.pi*u)**2
  low=name in ('reap_wheat','snip_grapes');bend=(.17 if low else .045)*pulse
  local[ix['Hips'],:3,3]+=[.025*math.sin(2*math.pi*u),-bend,.025*pulse]
  if kind=='stock':
   tf=station['transfer'];low=max(0.,.93-tf['targetHeight'])
   local[ix['Hips'],:3,3]+=[0,-min(.40,low*.60)*pulse,.06*pulse]
   high=min(1.,max(0.,(tf['targetHeight']-.95)/.32))
   local[ix['Hips'],:3,3]+=[0,.025*high*pulse,.09*high*pulse]
   for k in ('Spine','Spine1','Spine2'):set_world_rotation(local,k,Rot.from_euler('x',(2+low*17-17*high)*pulse,degrees=True))
   set_world_rotation(local,'Neck',Rot.from_euler('x',(-14*high-8)*pulse,degrees=True))
   if high>.75:
    for side,sgn in [('Right',1),('Left',-1)]:set_world_rotation(local,side+'Shoulder',Rot.from_euler('z',sgn*68*high*pulse,degrees=True))
  if kind=='soil':
   local[ix['Hips'],:3,3]+=[0,-.43*pulse,.03*pulse]
   for k in ('Spine','Spine1','Spine2'):set_world_rotation(local,k,Rot.from_euler('x',15*pulse,degrees=True))
  for k in ['Spine','Spine1','Spine2']:set_world_rotation(local,k,Rot.from_euler('yx',[2*math.sin(2*math.pi*u),(7 if low else 3)*pulse],degrees=True))
  set_world_rotation(local,'Neck',Rot.from_euler('x',-6*pulse,degrees=True))
  w=set_fk(local,f);pts={};qs={};tips={}
  for s,sign in [('Right',1),('Left',-1)]:
   foot=bind[ix[s+'Foot']].copy();foot[:3,3]+=[sign*.05,0,-sign*.045]
   control(s+' ankle',editor(ix[s+'Foot'],foot),f);control(s+' knee',frame(Rot.identity(),C[:3,:3]@(w[ix[s+'UpLeg'],:3,3]+[sign*.11,-.25,.32])),f)
   t=next((a for a in tools if a['side']==s[0]),None)
   q=Rot.identity();p=np.array([sign*.22,.86,.18])
   if kind=='work' and t:
    q=Rot.from_euler('y',-profile['yawDeg'],degrees=True)*euler(t['workRotation'])
    tip=np.array(t['tip']);mark=to_actor(t['workTarget'],np.array(profile['feet']),profile['yawDeg'])
    if s=='Right':
     intended=mark-to_actor(t['workGrip'],np.array(profile['feet']),profile['yawDeg']);q=Rot.align_vectors([intended],[q.apply(tip)])[0]*q
     if name in ('reap_wheat','snip_grapes'):
      direction=np.array([.26,-.90,-.28]);q=Rot.align_vectors([direction],[q.apply(tip)])[0]*q
     if name in ('scoop_grain','salt_fish','cure_meat','stir_grape_press','thresh_sheaf','sort_clusters'):
      direction=np.array([-.90,-.05,.28]);q=Rot.align_vectors([direction],[q.apply(tip)])[0]*q
     delta=track(u);q=q*Rot.from_euler('x',delta[3],degrees=True);p=mark+delta[:3]-q.apply(tip);tips[s]=(tip,mark)
    else:
     p=to_actor(t['workGrip'],np.array(profile['feet']),profile['yawDeg'])+[0,.035*pulse,0]
     if name in ('snip_grapes','sort_clusters'):
      cut=to_actor(tools[0]['workTarget'],np.array(profile['feet']),profile['yawDeg'])
      # The handle is above the basket rim. Set the open basket below the cluster before snipping.
      receive=cut+np.array([-.045,-.06,-.04]);p=p*(1-pulse)+receive*pulse
   elif kind=='work':
    mark=to_actor(tools[0]['workTarget'],np.array(profile['feet']),profile['yawDeg'])
    p=mark+[-.14,.08+.055*(1-pulse),-.035] if name not in ('scoop_grain','stir_grape_press') else np.array([-.19,.99,.24])
    if name in ('salt_fish','cure_meat'):
     sprinkle=max(0.,math.sin(2*math.pi*(u-.38)));p=mark+[-.15+.08*sprinkle,.07+.12*sprinkle,.04]
   elif kind=='soil':
    p=track(u)[:3] if s=='Right' else np.array([-.16,.77-.57*pulse,.23+.12*pulse])
   elif kind=='sow':p=track(u)[:3] if s=='Right' else np.array([-.12,.83,.20])
   elif kind=='stock':
    tf=station['transfer'];target=to_actor(tf['hand'+s[0]],np.array(tf['feet']),tf['yawDeg'])
    other=to_actor(tf['hand'+('L' if s=='Right' else 'R')],np.array(tf['feet']),tf['yawDeg'])
    carry=np.array([0,.82,.32])+(target-other)*.5
    p=(np.array([sign*.22,.74,.15]) if u<.5 else carry)*(1-pulse)+target*pulse
    if tf['targetHeight']>1.0:
     p+=[sign*.06*math.sin(2*math.pi*u)**2,0,.08*math.sin(2*math.pi*u)**2]
   elif kind=='rack' and station['side']==s[0]:
    target=to_actor(station['grip'],np.array(station['feet']),station['yawDeg'])
    carry=np.array([sign*.25,.92,.25]); p=(p if phase<=.5 else carry)*(1-pulse)+target*pulse
    q=Rot.from_euler('y',-station['yawDeg'],degrees=True)*euler(station['rotation'])*euler(station.get('parkRotation',[0,0,0]))
   elif kind=='machine' and s=='Right':
    m=rec['machine'];target=to_actor(m['grip'],np.array(m['feet']),180);p=p*(1-pulse)+target*pulse+[0,(-.06 if reverse else .06)*math.sin(2*math.pi*u)*pulse,0]
   pts[s]=p;qs[s]=q
   shoulder=w[ix[s+'Arm'],:3,3];pole=shoulder+[sign*.40,-.20,.14]
   if kind=='stock' and tf['targetHeight']>1.0:pole=shoulder+[sign*.70,.07,.35]
   control(s+' elbow',frame(Rot.identity(),C[:3,:3]@pole),f)
   hand=ix[s+'Hand'];hq=Rot.from_matrix(idle_world[hand,:3,:3]);control(s+' wrist',editor(hand,frame(hq,p-hq.apply(grips[s]))))
  difficult=kind=='stock' and station['transfer']['targetHeight']>1.5
  for _ in range(48 if difficult else 10):
   solved=evaluated()
   for s in SIDES:
    hand=ix[s+'Hand'];hq=Rot.from_matrix(solved[hand,:3,:3]);old=native(hand,np.array(ctrl(s+' wrist').matrix));actual=solved[hand,:3,3]+hq.apply(grips[s]);adjust=pts[s]-actual;control(s+' wrist',editor(hand,frame(hq,old[:3,3]+(.3 if difficult else .75)*adjust)))
  solved=evaluated()
  for s in SIDES:
   hand=ix[s+'Hand'];p=solved[hand,:3,3]+solved[hand,:3,:3]@grips[s]
   control(s+' wrist',np.array(ctrl(s+' wrist').matrix_basis),f)
   socket_key('ToolSocket'+s[0],frame(qs[s]*FIX.inv(),p),solved,f)
   if abs(u-.5)<.001 and (kind=='stock' or s in tips or (s[0]==station['side'] if kind=='rack' else s=='Right' and kind in ('machine','sow','soil'))):
    point=p+qs[s].apply(tips[s][0]) if s in tips else p
    wanted=tips[s][1] if s in tips else pts[s]
    contacts.append(float(np.linalg.norm(point-wanted)));contacts_local.append(wanted.tolist());contacts_actual.append(point.tolist())
  if kind=='stock':
   corr=Rot.from_quat(D['sockets']['CargoSocket']['nativeCorrectionXYZW'])
   palms=[solved[ix[s+'Hand'],:3,3]+solved[ix[s+'Hand'],:3,:3]@grips[s] for s in SIDES]
   socket_key('CargoSocket',frame(corr.inv(),np.mean(palms,axis=0)),solved,f)
 for fc in action.fcurves:
  for kp in fc.keyframe_points:kp.interpolation='LINEAR'
 # Correct controller quaternion signs before sampling the interpolated pose.
 for b in rig.pose.bones:
  curves=[action.fcurves.find(b.path_from_id('rotation_quaternion'),index=i) for i in range(4)]
  if not all(curves):continue
  prev=None
  for keys in zip(*(c.keyframe_points for c in curves)):
   q=np.array([k.co.y for k in keys])
   if prev is not None and prev@q<0:
    q=-q
    for k,x in zip(keys,q):k.co.y=x
   prev=q
 times=np.linspace(0,length,round(length*30)+1);world=[];locals_=[]
 for i,t in enumerate(times):
  scene.frame_set(i+1);w=evaluated();world.append(w)
  locals_.append(np.stack([w[j] if j==pa else np.linalg.inv(w[pa])@w[j] for j,pa in enumerate(r.parents)]))
  for s in SIDES:
   h=w[ix[s+'Hand']];wrists.append(math.degrees((neutral_hand(s,w).inv()*Rot.from_matrix(h[:3,:3])).magnitude()))
   head.append(np.linalg.norm(h[:3,3]-w[ix['Head'],:3,3]))
 frames=np.stack(locals_);file=OUT/(name+'.ani');write_animation(file,length,times,{bn:(3,frames[:,j]) for j,bn in enumerate(r.names)})
 raw=bytearray(file.read_bytes());reader=Reader(file);reader.name();reader.take('f');dot=1.
 for _ in range(reader.take('I')):
  reader.name();mask,n=reader.take('BI');keys=np.ndarray((n,8),'<f4',raw,reader.i);reader.i+=n*32
  for i in range(1,n):
   if keys[i-1,4:]@keys[i,4:]<0:keys[i,4:]*=-1
   dot=min(dot,float(keys[i-1,4:]@keys[i,4:]))
 file.write_bytes(raw)
 class Actor:pass
 a=Actor();a.r=r;ov=Overview(a,D);ids=list(range(0,len(times),3))
 lod=[ov.write(OUT/(name+'-%03d.mdl'%i),world[i]) for i in ids]
 manifest[name]=dict(file=str(file.relative_to(ASSETS)),duration=length,phases=[float(times[i]/length) for i in ids],frames=lod,fullBody=True,mode='work' if kind in ('sow','soil','work') else 'transfer')
 if kind in ('rack','machine','stock'):manifest[name].update(oneShot=True,transferTicks=12,events={'attach':length*.5,'detach':length*.5})
 world=np.stack(world);err=[]
 for s in SIDES:
  for j,k in [('Arm','ForeArm'),('ForeArm','Hand'),('UpLeg','Leg'),('Leg','Foot')]:
   ia,ib=ix[s+j],ix[s+k];err.append(float(np.max(np.abs(np.linalg.norm(world[:,ia,:3,3]-world[:,ib,:3,3],axis=1)-np.linalg.norm(bind[ia,:3,3]-bind[ib,:3,3])))))
 reports[name]=dict(maxWristDegrees=max(wrists),minHeadToWristM=min(head),maxBoneLengthErrorM=max(err),minQuaternionDot=dot,contactErrorM=max(contacts,default=None))
 if kind=='work' and name in ('reap_wheat','scoop_grain','fold_dough','stir_grape_press') and contacts and max(contacts)<.025:
  effects.append(dict(clip=name,kind={'reap_wheat':'chaff','scoop_grain':'flour','fold_dough':'flour','stir_grape_press':'splash'}[name],phase=.5,anchor='workTarget',socket='ToolSocketR',tip=tools[0]['tip'],contactActor=contacts_actual[0],expectedActor=contacts_local[0]))
 reports[name]['contactActor']=contacts_actual;reports[name]['expectedActor']=contacts_local
 if contacts_local:
  marker=action.pose_markers.new('Material contact' if kind=='work' else 'Release' if kind=='sow' else 'Grip');marker.frame=1+round(length*15)
  ob=bpy.data.objects.new(name+' | contact',None);scene.collection.objects.link(ob);ob.empty_display_type='SPHERE';ob.empty_display_size=.025;ob.location=vec(contacts_local[0])
 actions.append(action)
 print('BAKED',name,reports[name],flush=True)
for rec in project['recipes']:
 stage(rec['castRecipe']['clip'],'work',rec)
 if 'field' in rec['castRecipe']:
  stage('sow_seed','sow',rec)
  if HOUSE=='htFarm':
   manifest['scatter_seed']=dict(manifest['sow_seed'])
   stage('loosen_soil','soil',rec)
   stage('thresh_sheaf','work',rec)
  else:
   stage('plant_vine','soil',rec)
   stage('sort_clusters','work',rec)
 for t in rec['toolStations']:
  for rev in (False,True):stage(t['returnClip' if rev else 'takeClip'],'rack',rec,t,rev)
 if 'machine' in rec:
  for rev in (False,True):stage(D['clipAliases'][('machine_off' if rev else 'machine_on')+'@'+HOUSE],'machine',rec,reverse=rev)
 # Shelves with equal actor-local hand marks share one action. Warehouse rows keep their own binding.
 c=rec['castRecipe'];ware=next(iter(c['outputs']));bindings={};seen={}
 for group,slots in c['slots'].items():
  for slot in slots:
   tf=slot.get('transfer')
   if not tf:continue
   marks=tuple(round(float(x),3) for side in SIDES for x in to_actor(tf['hand'+side[0]],np.array(tf['feet']),tf['yawDeg']))
   sig=(slot['ware'],marks)
   if sig not in seen:
    name=group+'_'+HOUSE+'_'+ware+'_'+str(slot['index'])
    stage(name,'stock',rec,slot);seen[sig]=name
   bindings[group+'_'+str(slot['index'])]=seen[sig]
 slot_bindings[ware]=bindings
 for group,mode,parts in [('input','placeMaterial','start'),('output','collectOutput','finished')]:
  for part in c['phaseStates'][parts]:
   product=part.get('sourceWare' if group=='input' else 'outputWare')
   slot=next((x for x in c['slots'][group] if x.get('ware')==product and x.get('transfer')),None)
   if not slot:continue
   order=part.get('ordinal',1)
   name=mode+'_'+HOUSE+'_'+ware+'_'+product+'_'+str(order)
   if name in manifest:continue
   origin=np.array(part.get('origin') or (c.get('workpiece') or {}).get('origin') or c['contact'])
   ft=np.array(c['feet']);ray=origin-ft;ray[1]=0.;dist=np.linalg.norm(ray)
   if dist>.43 or dist<.26:
    ray=ray/max(dist,1e-6) if dist>1e-6 else Rot.from_euler('y',c['yawDeg'],degrees=True).apply([0,0,1])
    ft=origin-ray*.31;ft[1]=c['feet'][1]
   angle=math.degrees(math.atan2(origin[0]-ft[0],origin[2]-ft[2]))
   site=site_fixes.get(name)
   if site:ft=np.array(site['feet']);angle=site['yawDeg']
   stock=slot['transfer']
   tf={'feet':ft.tolist(),'yawDeg':angle}
   piece={**(c.get('workpiece') or {}),**part} if part.get('original') else part
   prop=piece['prop'];rotation=piece.get('rotation',[0,0,0]);scale=piece.get('scale',1)
   meshpath=PROPS.get(prop,{}).get('model') or ('work-rest-v2/work/'+prop+'.mdl')
   native_points=Model(ASSETS/meshpath).xyz*np.array(scale)
   facing=Rot.from_euler('y',angle,degrees=True)
   pts=(facing.inv()*euler(rotation)).apply(native_points)
   lo,hi=np.min(pts,axis=0),np.max(pts,axis=0);size=np.maximum(.001,hi-lo)
   for side in SIDES:
    desired=lo+size*np.array([1 if side=='Right' else 0,.43,.5])
    near=np.argmin(np.linalg.norm((pts-desired)/size,axis=1))
    tf['hand'+side[0]]=(origin+facing.apply(pts[near])).tolist()
   midpoint=(np.array(tf['handL'])+tf['handR'])*.5
   depth=to_actor(midpoint,ft,angle)[2]
   if not site:ft=ft+Rot.from_euler('y',angle,degrees=True).apply([0,0,depth-.39])
   tf['feet']=ft.tolist()
   tf['targetHeight']=(tf['handR'][1]+tf['handL'][1])*.5-ft[1]
   stage(name,'stock',rec,{'transfer':tf})
   bench_bindings.setdefault(mode,[]).append(dict(recipe=ware,ware=product,ordinal=order,clip=name,feet=ft.tolist(),yawDeg=angle,origin=origin.tolist(),handR=tf['handR'],handL=tf['handL'],prop=prop,scale=scale,rotation=rotation))
# Preview original prop geometry in the same socket frame used by the native runtime.
for rec in project['recipes']:
 for t in rec['toolStations']:
  key=t['prop'];obname='Held tool | '+key
  if bpy.data.objects.get(obname):continue
  ob=tool(key);ob.name=obname
  socket=ix['ToolSocket'+t['side']];con=ob.constraints.new('CHILD_OF');con.target=rig;con.subtarget=r.names[socket]
  corr=frame(Rot.from_quat(D['sockets']['ToolSocket'+t['side']]['nativeCorrectionXYZW']),[0,0,0])
  con.inverse_matrix=Matrix(Bi[socket]@C@bind[socket]@corr@CI)
  channel='preview '+key
  for act in actions:
   rig.animation_data.action=act
   name=act.name.split(' |')[0]
   use=any(name in [rr['castRecipe']['clip'],tt['takeClip'],tt['returnClip'],{'htFarm':'thresh_sheaf','htVineyard':'sort_clusters'}.get(HOUSE)] for rr in project['recipes'] for tt in rr['toolStations'] if tt['prop']==key)
   rig[channel]=1. if use else 0.;rig.keyframe_insert(data_path='["'+channel+'"]',frame=1)
  for prop in ('hide_render','hide_viewport'):
   drive=ob.driver_add(prop).driver;var=drive.variables.new();var.name='visible';var.type='SINGLE_PROP';var.targets[0].id=rig;var.targets[0].data_path='["'+channel+'"]';drive.expression='visible < 0.5'
rig.animation_data.action=actions[0];scene.frame_set(1);scene.frame_end=61
bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(FOOD/(HOUSE+'.blend')),compress=True)
(OUT/'manifest.json').write_text(json.dumps(dict(buildingKind=HOUSE,model=D['model'],sourceSHA256=D['sourceSHA256'],modelSHA256=hashlib.sha256((ASSETS/D['model']).read_bytes()).hexdigest(),clips=manifest,effects=effects,slotBindings=slot_bindings if HOUSE=='htBakery' else next(iter(slot_bindings.values())),benchBindings=bench_bindings,stationBindings=station_bindings,recipeBindings=({'reap_wheat':'thresh_sheaf'} if HOUSE=='htFarm' else {'snip_grapes':'sort_clusters'} if HOUSE=='htVineyard' else {})),indent=2))
(FOOD/(HOUSE+'-audit.json')).write_text(json.dumps(reports,indent=2))
