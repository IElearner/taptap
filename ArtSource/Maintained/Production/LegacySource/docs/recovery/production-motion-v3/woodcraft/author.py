"""Editable Blender stage and native skin/overview bake for the four woodcraft shops."""
import hashlib
import json
import math
from pathlib import Path
import sys

from scipy.spatial.transform import Rotation as Rot, Slerp
import numpy as np
import bpy
from mathutils import Matrix
from scipy.interpolate import PchipInterpolator

TASK=Path(__file__).resolve().parent
ROOT=TASK.parents[3]
HOUSE=sys.argv[sys.argv.index('--')+1]
BANK=json.loads((TASK.parent/'effective-profiles.json').read_bytes().rstrip(b'\0'))['buildings'][HOUSE]
actor=BANK['actor']
HERE=ROOT/'docs/recovery/woodcutter-blender-v1'
# Reuse the approved Blender/native rest-axis conversion and original vertex-weight import.
factory=(HERE/'author.py').read_text().split('def set_socket(')[0]
factory=factory.replace('HERE=Path(__file__).resolve().parent','')
factory=factory.replace("OUT=ASSETS/'tripo-cast-v1/woodcutter-blender-v1'","OUT=ASSETS/'production-motion-v3'/HOUSE")
factory=factory.replace("D=json.loads((ASSETS/'tripo-cast-v1/actors.json').read_text())['roles']['utWoodcutter']","D=actor")
factory=factory.replace("axe=tool('axe');log=tool('tripoLog')","axe=tool(BANK['recipes'][0]['castRecipe']['tools'][0]['prop']);log=tool(BANK['recipes'][0]['castRecipe']['workpiece']['prop'])")
factory=factory.replace("Woodcutter",HOUSE)
exec(compile(factory,str(HERE/'author.py'),'exec'),globals())
OUT.mkdir(parents=True,exist_ok=True)
scene.render.fps=24
# Legs keep the original planted/transport lower-body poses exactly.
for side in SIDES:
 for name in ['Leg','Foot']:
  for constraint in list(bone(side+name).constraints):bone(side+name).constraints.remove(constraint)
for b in rig.pose.bones:b.rotation_mode='QUATERNION'
scene.frame_start=1
records={};checks={};bindings={};effects={}
overview=Overview(type('Performer',(),{'r':r})(),D)
identity=Rot.identity()
def raw_sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def point(m):return m[:3,3]
def euler(vals):return Rot.from_euler('YXZ',[vals[1],vals[0],vals[2]],degrees=True)
def ease(u):
 u=float(np.clip(u,0,1));return u*u*(3-2*u)
def between(a,b,u):return a+(b-a)*u
def rotmix(a,b,u):return a*Rot.from_rotvec((a.inv()*b).as_rotvec()*u)
def blend_local(a,b,w):
 if w<=0:return a.copy()
 if w>=1:return b.copy()
 qa=Rot.from_matrix(a[:,:3,:3]);qb=Rot.from_matrix(b[:,:3,:3])
 out=a.copy();out[:,:3,:3]=(qa*Rot.from_rotvec((qa.inv()*qb).as_rotvec()*w)).as_matrix()
 out[:,:3,3]=between(a[:,:3,3],b[:,:3,3],w);return out
def evaluated():
 bpy.context.view_layer.update()
 ev=rig.evaluated_get(bpy.context.evaluated_depsgraph_get())
 return np.stack([native(j,np.array(ev.pose.bones[n].matrix)) for j,n in enumerate(r.names)])
def socket_key(short,m,w,f):
 j=ix[short];p=r.parents[j]
 basis=Bi[j]@B[p]@np.linalg.inv(editor(p,w[p]))@editor(j,m)
 b=rig.pose.bones[r.names[j]];b.matrix_basis=Matrix(basis)
 for path in ['location','rotation_quaternion']:b.keyframe_insert(path,frame=f,group=r.names[j])
def pose(t):return transform(t[0],t[1])
def controlled_hand(side,ref,goal,grip,w):
 hand=ix[side+'Hand'];fore=ix[side+'ForeArm']
 neutral=Rot.from_matrix(w[fore,:3,:3]@r.base[hand,:3,:3])
 delta=(neutral.inv()*ref).as_rotvec()
 q=neutral*Rot.from_rotvec(delta*min(1,math.radians(46)/max(1.e-8,np.linalg.norm(delta))))
 control(side+' wrist',editor(hand,transform(q,goal-q.apply(grip))))
def normalize_curves(action):
 for b in rig.pose.bones:
  path=b.path_from_id('rotation_quaternion')
  curves=[action.fcurves.find(path,index=i) for i in range(4)]
  if not all(curves):continue
  previous=None
  for keys in zip(*(fc.keyframe_points for fc in curves)):
   q=np.array([k.co.y for k in keys])
   if previous is not None and q@previous<0:
    q=-q
    for k,vv in zip(keys,q):k.co.y=float(vv)
   previous=q
 for fc in action.fcurves:
  for key in fc.keyframe_points:key.interpolation='LINEAR'
def normalize_file(path):
 reader=Reader(path);reader.name();reader.take('f');buf=bytearray(path.read_bytes())
 for _ in range(reader.take('I')):
  reader.name();mask,n=reader.take('BI');assert mask==3
  keys=np.ndarray((n,8),'<f4',buf,reader.i);reader.i+=n*32
  for j in range(1,n):
   if keys[j,4:]@keys[j-1,4:]<0:keys[j,4:]*=-1
 path.write_bytes(buf)
def author(h,t,name,kind):
 old=D['clips'][name];du,tracks=animation(ASSETS/old['file'])
 socket=t['socket'];saw=socket=='SawSocket'
 srcdef=actor['sockets'][socket]
 correction=Rot.from_quat(srcdef['nativeCorrectionXYZW'])
 # The socket is the saw's centre. Other props are attached at their primary grip.
 primary=np.asarray(t['primaryGrip']);secondary=np.asarray(t.get('secondaryGrip',[0,0,0]))
 carried={'Right':primary if saw else np.zeros(3)}
 if 'secondaryGrip' in t:carried['Left']=secondary if saw else secondary-primary
 yaw=Rot.from_euler('y',h['yawDeg'],degrees=True);feet=np.array(h['feet'])
 target=yaw.inv().apply(np.array(t['workTarget'])-feet)

 # workRotation is tool-local to actor unless a station explicitly gives a rotated binding.
 workq=euler(t['workRotation'])
 tip=np.asarray(t['tip'])-(0 if saw else primary)
 center=target-workq.apply(tip)
 action=bpy.data.actions.new(name+' | constrained');action.use_fake_user=True
 rig.animation_data_create();rig.animation_data.action=action
 fcount=max(3,round(du*24)+1)
 contact_phase=[.28,.50,.72] if kind=='work' else []
 sawstroke=PchipInterpolator([0,.13,.20,.29,.38,.49,.59,.70,.79,.87,1],[0,0,-.087,.093,-.082,.092,-.079,.081,-.064,0,0])
 plane=PchipInterpolator([0,.12,.18,.31,.41,.52,.62,.73,.82,.89,1],[0,0,-.08,.084,-.064,.070,-.05,.055,-.025,0,0])
 # Three continuous transfer poses share the actual rack and carried grips.
 # In particular, a free hand does not pivot around a tool that is still on the rack.
 carry_file=D['clips'][t['carryClip']]['file'];carry_local=sample(r,animation(ASSETS/carry_file)[1],0)
 carry_w=r.world(carry_local)
 work_ref=r.world(sample(r,tracks,du*.52)) if kind=='work' else None
 refs={}
 if kind in ['take','return']:
  take_clip=D['clips'][t['takeClip']]
  take_du,take_tracks=animation(ASSETS/take_clip['file'])
  idle_du,idle_tracks=animation(ASSETS/D['clips']['idle']['file'])
  rest_local=sample(r,idle_tracks,0);rack_local=sample(r,take_tracks,take_du*.5)
  rest=r.world(rest_local);rack=r.world(rack_local);loaded=r.world(carry_local)
  for side in SIDES:
   j=ix[side+'Hand'];grip=carried.get(side,np.zeros(3))
   sm=rack[ix[socket]];rq=Rot.from_matrix(sm[:3,:3])*correction
   offset=rack[j,:3,:3].T@(point(sm)+rq.apply(grip)-point(rack[j])) if side in carried else np.zeros(3)
   m=loaded[ix[socket]];qq=Rot.from_matrix(m[:3,:3])*correction
   end_offset=loaded[j,:3,:3].T@(point(m)+qq.apply(grip)-point(loaded[j])) if side in carried else np.zeros(3)
   refs[side]=(rest[j],rack[j],loaded[j],offset,end_offset)
 records_by_frame=[]
 for f,u in enumerate(np.linspace(0,1,fcount),1):
  scene.frame_set(f)
  local=sample(r,tracks,du*u)
  if not saw and kind=='work':
   local=blend_local(carry_local,local,ease(u/.15)*ease((1-u)/.15))
  if not saw and kind in ['take','return']:
   ph=u if kind=='take' else 1-u
   local=blend_local(rest_local,rack_local,ease(ph/.5)) if ph<=.5 else blend_local(rack_local,carry_local,ease((ph-.5)/.5))
  stable_plane=kind=='work' and t['prop']=='plane'
  if stable_plane:local=carry_local.copy()
  ref=r.world(local)
  S=ref[ix[socket]];q0=Rot.from_matrix(S[:3,:3])*correction;p0=point(S)
  # Fingers keep the supplied action pose; solve the whole hand around the same
  # calibrated grip point through the motion, including the untouched free hand.
  q,p=q0,p0.copy()
  weight=ease(u/.15)*ease((1-u)/.15) if kind=='work' else 0
  if kind=='work':
   if saw:
    displacement=np.array([sawstroke(u),0,0])
    cycle=math.cos(6*math.pi*u);lean=3.2*math.sin(6*math.pi*u)
   elif t['prop']=='plane':
    displacement=np.array([0,.018*max(0,min(1,-float(plane.derivative()(u)))),plane(u)])
    cycle=math.cos(8*math.pi*u);lean=3.1*math.sin(8*math.pi*u)
   else:
    # Press on the seam then pull a short arc back toward the worker.
    cycle=math.cos(8*math.pi*u);rise=(1+cycle)*.5
    displacement=np.array([.032*math.sin(4*math.pi*u),.082*rise,-.042*rise])
    lean=2.2*math.sin(4*math.pi*u)
   if t['prop']=='plane':q=rotmix(q0,workq,weight)
   else:q=rotmix(q0,workq,weight)
   p=between(p0,center+displacement,weight)
   # Shoulder counterrotation and ribcage lead; feet and source finger keys stay authored.
   for bn,share in [('Spine',.35),('Spine1',.35),('Spine2',.30)]:
    j=ix[bn];par=r.parents[j];ww=r.world(local)
    twist=Rot.from_euler('yx',[lean*share*weight,1.6*share*weight],degrees=True).as_matrix()
    local[j,:3,:3]=ww[par,:3,:3].T@twist@ww[par,:3,:3]@local[j,:3,:3]
  elif kind=='take' or kind=='return':
   # Maintain the measured rack and carrying endpoints. A short vertical clearance
   # as the hands collect/park the tool separates the lift from the turn.
   phase=1-u if kind=='return' else u
   lift=ease((phase-.50)/.13)*ease((.95-phase)/.19)
   p+=np.array([0,.030*lift,.012*lift])
  if kind in ['take','return']:
   ph=u if kind=='take' else 1-u
   # Hold the socket still on its rack while the hands approach.
   sq=Rot.from_matrix(rack[ix[socket],:3,:3])*correction
   cq=Rot.from_matrix(loaded[ix[socket],:3,:3])*correction
   v=ease((ph-.5)/.5);q=rotmix(sq,cq,v)
   p=between(point(rack[ix[socket]]),point(loaded[ix[socket]]),v)+np.array([0,.036*math.sin(math.pi*v),0])
  if not saw and t['prop']=='plane' and kind in ['take','return']:
   arm_blend=weight if kind=='work' else ease(ph/.15)*ease((1-ph)/.20)
   for side in SIDES:
    for suffix in ['Arm','ForeArm']:
     j=ix[side+suffix]
     source=Rot.from_matrix(local[j,:3,:3]);neutral=Rot.from_matrix(r.base[j,:3,:3])
     local[j,:3,:3]=rotmix(source,neutral,arm_blend).as_matrix()
  w=set_fk(local,f);goals={}
  for side in SIDES:
   j=ix[side+'Hand'];qref=Rot.from_matrix(ref[j,:3,:3])
   srcGrip=ref[j,:3,:3].T@(p0+q0.apply(carried[side])-point(ref[j])) if side in carried else np.zeros(3)
   if side in carried:
    goal=p+q.apply(carried[side]);href=q*q0.inv()*qref
   else:
    href=qref;goal=point(ref[j]);srcGrip=np.zeros(3)
   if kind in ['take','return']:
    rest_h,rack_h,load_h,srcGrip,end_grip=refs[side];v=ease(ph/.5)
    if ph>.5:srcGrip=between(srcGrip,end_grip,ease((ph-.5)/.5))
    qrest=Rot.from_matrix(rest_h[:3,:3]);qr=Rot.from_matrix(rack_h[:3,:3]);qc=Rot.from_matrix(load_h[:3,:3])
    href=rotmix(qrest,qr,v) if ph<=.5 else rotmix(qr,qc,ease((ph-.5)/.5))
    if side in carried:
     goal=p+q.apply(carried[side])
     if ph<.5:goal=between(point(rest_h)+qrest.apply(srcGrip),goal,v)
     if not saw and side=='Left':
      # The joiner's right hand lifts the plane, then the left hand takes the tote.
      # The left palm never tries to reach around the tool while it sits on its peg.
      srcGrip=end_grip
      free=between(point(rest_h)+qrest.apply(srcGrip),point(rack_h)+qr.apply(srcGrip),v)
      engage=ease((ph-.50)/.30)
      goal=between(free,p+q.apply(carried[side]),engage)
    else:goal=between(point(rest_h),point(rack_h),v) if ph<=.5 else between(point(rack_h),point(load_h),ease((ph-.5)/.5))
   if stable_plane:
    def offsets(ww):
     wrist=ww[j];sm=ww[ix[socket]];qq=Rot.from_matrix(sm[:3,:3])*correction
     return wrist[:3,:3].T@(point(sm)+qq.apply(carried[side])-point(wrist))
    srcGrip=between(offsets(carry_w),offsets(work_ref),weight)
    goal=p+q.apply(carried[side])
    href=rotmix(Rot.from_matrix(carry_w[j,:3,:3]),Rot.from_matrix(work_ref[j,:3,:3]),weight)
   # The original approach/release hand is free. Preserve its station-relative path.
   pole=point(ref[ix[side+'ForeArm']]);sh=point(ref[ix[side+'Arm']]);wrist=point(ref[j]);ray=unit(wrist-sh)
   away=pole-sh-ray*((pole-sh)@ray)
   if np.linalg.norm(away)<.015:away=np.array([1 if side=='Right' else -1,-.28,.12])
   poleTarget=pole+unit(away)*.45
   if not saw and kind=='work':
    poleTarget=between(poleTarget,sh+np.array([.46 if side=='Right' else -.46,-.39,.11]),weight)
   if kind in ['take','return']:
    def pole_at(world):
     mid=point(world[ix[side+'ForeArm']]);shoulder=point(world[ix[side+'Arm']])
     direction=unit(point(world[ix[side+'Hand']])-shoulder);vector=mid-shoulder
     return mid+.45*unit(vector-direction*(vector@direction))
    poleTarget=between(sh+np.array([.48 if side=='Right' else -.48,-.19,.06]),pole_at(loaded),ease((ph-.57)/.39))
   control(side+' elbow',transform(pos=vec(poleTarget)))
   control(side+' wrist',editor(j,transform(href,goal-href.apply(srcGrip))))
   goals[side]=(href,goal,srcGrip)
  for _ in range(4):
   solved=evaluated()
   for side,(href,goal,g) in goals.items():
    if not saw and t['prop']=='plane' and kind in ['take','return']:
     j=ix[side+'Hand'];fidx=ix[side+'ForeArm']
     # Interpolate these pronation keys in forearm space. Crossing a half-turn
     # in a world-rotation clamp can choose a different quaternion hemisphere.
     if ph<=.5:relative=rotmix(Rot.from_matrix(rest_local[j,:3,:3]),Rot.from_matrix(rack_local[j,:3,:3]),ease(ph/.5))
     else:relative=rotmix(Rot.from_matrix(rack_local[j,:3,:3]),Rot.from_matrix(carry_local[j,:3,:3]),ease((ph-.5)/.5))
     href=rotmix(Rot.from_matrix(solved[fidx,:3,:3])*relative,href,ease((ph-.78)/.20))
    controlled_hand(side,href,goal,g,solved)
  solved=evaluated()
  # Resolve the wrist limit on the settled forearm without moving its IK target again.
  for side,(href,goal,g) in goals.items():
   wrist=ix[side+'Hand'];fore=ix[side+'ForeArm']
   neutral=Rot.from_matrix(solved[fore,:3,:3]@r.base[wrist,:3,:3])
   delta=(neutral.inv()*Rot.from_matrix(solved[wrist,:3,:3])).as_rotvec()
   if np.linalg.norm(delta)>math.radians(46):
    qh=neutral*Rot.from_rotvec(delta*math.radians(46)/np.linalg.norm(delta))
    control(side+' wrist',editor(wrist,transform(qh,point(solved[wrist]))))
  solved=evaluated()
  for side in SIDES:
   for part in ('elbow','wrist'):
    control(side+' '+part,np.array(ctrl(side+' '+part).matrix_basis),f)
  socket_key(socket,transform(q*correction.inv(),p),solved,f)
  control('Axe',C@transform(q,p)@CI,f)
  wp=h['workpiece'];lp=yaw.inv().apply(np.array(wp['origin'])-feet)
  control('Log',C@transform(yaw.inv()*euler(wp.get('rotation',[0,0,0])),lp)@CI,f)
  records_by_frame.append((p,q,goals))
 normalize_curves(action)
 times=np.linspace(0,du,round(du*60)+1);worlds=[];locals=[]
 for time in times:
  exact=1+time*(fcount-1)/du;lo=int(exact);scene.frame_set(lo,subframe=exact-lo)
  ww=evaluated();worlds.append(ww);locals.append(np.stack([ww[j] if j==par else np.linalg.inv(ww[par])@ww[j] for j,par in enumerate(r.parents)]))
 worlds=np.asarray(worlds);locals=np.asarray(locals)
 file=OUT/(name+'.ani');write_animation(file,du,times,{n:(3,locals[:,j]) for j,n in enumerate(r.names)});normalize_file(file)
 ndx=np.unique(np.round(np.linspace(0,len(times)-1,15 if kind=='work' else 9)).astype(int))
 frames=[overview.write(OUT/(name+'-%03d.mdl'%i),worlds[i]) for i in ndx]
 entry={key:v for key,v in old.items() if key not in ['frames','phases','file','duration','minGroundM','stanceAdjustmentLocalNative']}
 entry.update(file=str(file.relative_to(ASSETS)),duration=du,fullBody=True,frames=frames,phases=[float(times[i]/du) for i in ndx],mode='work' if kind=='work' else 'walk' if kind=='carry' else 'transfer')
 if kind in ['take','return']:
  event='attach' if kind=='take' else 'detach';entry.update(oneShot=True,events={event:du*.5})
  if not saw and 'Left' in carried:entry['secondaryGripFromApproachPhase']=.80
 if kind=='work':
  # A middle tooth of the saw passes the same kerf during each cutting stroke.
  event_phase=[.27,.48,.69] if saw else [.28,.50,.71] if t['prop']=='plane' else [.375,.625]
  entry['contact']=du*event_phase[0]
  entry['events']={'contact':entry['contact']}
  action_effect={'kind':'sawdust' if saw else 'shaving' if t['prop']=='plane' else 'seamPull',
    'phase':event_phase,'stationLocalPosition':t['workTarget'],'tool':t['prop'],'clip':name}
  marker={'sawdust':'wood_chip','shaving':'wood_chip'}.get(action_effect['kind'])
  effects[name]=[]
  if marker:
   for ph in event_phase:
    at=int(round(ph*(len(times)-1)));sm=worlds[at,ix[socket]];qm=Rot.from_matrix(sm[:3,:3])*correction
    tipLocal=qm.inv().apply(target-point(sm)) if saw else tip
    actual=point(sm)+qm.apply(tipLocal)
    effects[name].append(dict(clip=name,kind=marker,phase=float(times[at]/du),anchor='workTarget',socket=socket,tip=tipLocal.tolist(),expectedActor=actual.tolist(),stationLocalPosition=(feet+yaw.apply(actual)).tolist()))
 wrist=max(np.rad2deg((Rot.from_matrix(np.repeat(r.base[ix[side+'Hand'],:3,:3][None],len(times),axis=0)).inv()*Rot.from_matrix(locals[:,ix[side+'Hand'],:3,:3])).magnitude()).max() for side in SIDES)
 bone_error=max(np.max(np.abs(np.linalg.norm(worlds[:,ix[side+bn],:3,3]-worlds[:,ix[side+par],:3,3],axis=1)-np.linalg.norm(bind[ix[side+bn],:3,3]-bind[ix[side+par],:3,3]))) for side in SIDES for bn,par in [('ForeArm','Arm'),('Hand','ForeArm'),('Leg','UpLeg'),('Foot','Leg')])
 adjacent=max(np.rad2deg((Rot.from_matrix(locals[:-1,ix[side+bn],:3,:3]).inv()*Rot.from_matrix(locals[1:,ix[side+bn],:3,:3])).magnitude()).max() for side in SIDES for bn in ['Arm','ForeArm','Hand'])
 checks[name]={'maxWristDegrees':float(wrist),'maxAdjacentUpperLimbRotationDegreesAt60Hz':float(adjacent),'maxBoneLengthErrorM':float(bone_error),'samples':len(times)}
 records[name]=entry
 print('WOODCRAFT_BAKE',name,checks[name],flush=True)
 return action
actions=[]
for record in BANK['recipes']:
 h=record['castRecipe'];t=h['tools'][0];k=next(iter(h['outputs']))
 bindings[k]=dict(work=h['clip'],take=t['takeClip'],carry=t['carryClip'],put=t['returnClip'])
 for nm,kind in [(h['clip'],'work'),(t['takeClip'],'take'),(t['carryClip'],'carry'),(t['returnClip'],'return')]:
  if nm not in records:actions.append(author(h,t,nm,kind))
manifest=dict(buildingKind=HOUSE,model=D['model'],sourceSHA256=D['sourceSHA256'],modelSHA256=raw_sha(ASSETS/D['model']),clips=records,bindings=bindings,effects=[item for events in effects.values() for item in events])
(OUT/'manifest.json').write_text(json.dumps(manifest,separators=(',',':'))+'\n')
(TASK/(HOUSE+'-bake.json')).write_text(json.dumps(checks,indent=2)+'\n')
rig.animation_data.action=actions[0];scene.frame_end=round(records[BANK['recipes'][0]['castRecipe']['clip']]['duration']*24)+1;scene.frame_set(round(scene.frame_end*.5))
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(TASK/(HOUSE+'.blend')),compress=True)
print('WOODCRAFT_BAKE_DONE',HOUSE,len(records),flush=True)
