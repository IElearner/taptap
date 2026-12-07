"""Blender 4.3.2. Original actor mesh, weights, finger pose and native edit axes."""
from pathlib import Path
import sys,json,math,hashlib
import numpy as np
from scipy.spatial.transform import Rotation as R
from scipy.interpolate import PchipInterpolator
TASK=Path(__file__).resolve().parent
HOUSE=sys.argv[sys.argv.index('--')+1]
profile=json.loads((TASK.parent/'effective-profiles.json').read_text().rstrip('\0'))['buildings'][HOUSE]
D=profile['actor']
REC=TASK.parent.parent
factory=(REC/'woodcutter-blender-v1/author.py').read_text().split('def set_socket(')[0]
factory=factory.replace('HERE=Path(__file__).resolve().parent',"HERE=REC/'woodcutter-blender-v1'").replace("D=json.loads((ASSETS/'tripo-cast-v1/actors.json').read_text())['roles']['utWoodcutter']","").replace("OUT=ASSETS/'tripo-cast-v1/woodcutter-blender-v1'","OUT=ASSETS/'production-motion-v3'/HOUSE").replace('Woodcutter',HOUSE)
exec(compile(factory,'accepted-rig-factory','exec'))
Rot=R
helper=(REC/'crop-care-v1/author_watering.py').read_text()
exec(helper[helper.index('def skin('):helper.index('# Contact references')])
OUT.mkdir(parents=True,exist_ok=True)
axe.hide_render=log.hide_render=axe.hide_viewport=log.hide_viewport=True
for side in SIDES:
    iks[side+'leg'].mute=True
    iks[side+'arm'].mute=True
    for end in ('Foot','Hand'):
        for con in bone(side+end).constraints:con.mute=True
rig.animation_data_create()
def localpoint(p,c):
    return R.from_euler('y',-c['yawDeg'],degrees=True).apply(np.array(p)-c['feet'])
def orientation(xyz):
    x,y,z=xyz
    return R.from_euler('YXZ',[y,x,z],degrees=True)
def write_keys(act):
    curves={(fc.data_path,fc.array_index):fc for fc in act.fcurves}
    for b in rig.pose.bones:
        channels=[curves.get((b.path_from_id('rotation_quaternion'),i)) for i in range(4)]
        if not all(channels):continue
        prev=None
        for keys in zip(*(fc.keyframe_points for fc in channels)):
            q=np.array([k.co.y for k in keys])
            if prev is not None and q@prev<0:
                q=-q
                for k,val in zip(keys,q):k.co.y=float(val)
            prev=q
    for fc in act.fcurves:
        for k in fc.keyframe_points:k.interpolation='LINEAR'
class Actor:pass
actor=Actor();actor.r=r
overview=Overview(actor,D)
manifest=dict(buildingKind=HOUSE,model=D['model'],sourceSHA256=D['sourceSHA256'],modelSHA256=hashlib.sha256((ASSETS/D['model']).read_bytes()).hexdigest(),clips={},effects={})
reports={}
# Preparatory lift and follow-through angles vary with tool and workpiece.
lifts=dict(feed_trough=(-24,0,29),groom_horse=(-8,11,13),portion_meat=(-47,8,-6),flesh_hide=(-5,0,4),cast_float=(-53,19,-9),finish_sword_blank=(-43,6,1),finish_pike_blank=(-30,-12,9),fit_crossbow_hardware=(-16,3,2),shape_shield=(-33,7,-15),shape_plate=(-48,-4,10))
def stage(recipe,name,transfer=None,back=False,groom=None):
    c=recipe['castRecipe'];kind=c['clip'];field=c.get('field',c);tools=field['tools']
    src=D['clips'][kind if groom else name];duration,tracks=animation(ASSETS/src['file'])
    if groom:
        duration=groom['end']-groom['start'];tracks=groom_tracks
    work_duration,work_tracks=animation(ASSETS/D['clips'][kind]['file'])
    ref=sample(r,work_tracks,work_duration*.55);wref=r.world(ref)
    grips={s:surface_grip(ref,wref,s,'ToolSocket'+s[0]) for s in SIDES}
    action=bpy.data.actions.new(name);action.use_fake_user=True;rig.animation_data.action=action
    stroke=c['stroke']['keyframes'];hit=.5 if transfer else (.5 if groom else stroke[1]['phase'])
    offsets=np.array([i['tipOffset'] for i in stroke]);offsets[0]*=1.35;offsets[-1]=offsets[0]
    path=PchipInterpolator([i['phase'] for i in stroke],offsets,axis=0)
    phase_angle=PchipInterpolator([0,hit*.43,hit,min(1,hit+.13),1],[.66,1,0,.09,.66])
    count=max(18,round(duration*16))
    phases=sorted(set([*np.linspace(0,1,count+1),hit]))
    orientation_history={}
    begin_rotations={}
    for u in phases:
        f=1+u*duration*30
        scene.frame_set(int(f),subframe=f-int(f))
        # Blender inserts fractional-time keys. Sample the original lower body and fingers.
        local=sample(r,tracks,u*duration+(groom['start'] if groom else 0))
        bank_pose=r.world(sample(r,tracks,(0 if u==1 else u)*duration+groom['start'])) if groom else None
        local=sample(r,tracks,(groom['contact'] if groom else duration*.5))
        authored_reference=r.world(local)
        for side,sign in [('Right',1),('Left',-1)]:
            hand=ix[side+'Hand']
            local[hand,:3,:3]=r.base[hand,:3,:3]@R.from_euler('xyz',[9+5*float(phase_angle(u)),sign*6,0],degrees=True).as_matrix()
        if not transfer and HOUSE not in ('htSwine','htTannery'):
            # Keep the face behind the working plane while the arm articulates.
            # Counter-rotate the neck to retain the gaze on the task.
            if not groom:
                set_world_rotation(local,'Spine1',R.from_euler('x',-18,degrees=True))
                set_world_rotation(local,'Neck',R.from_euler('x',-12,degrees=True))
            else:
                set_world_rotation(local,'Neck',R.from_euler('xz',[-20,25],degrees=True))
                set_world_rotation(local,'Head',R.from_euler('xz',[-9,7],degrees=True))
        if not transfer:
            bend=float(phase_angle(u))
            set_world_rotation(local,'Spine',R.from_euler('xyz',[3-6*bend,2.5*bend,-1.5*bend],degrees=True))
        w=r.world(local);goals={};qs={}
        for i,t in enumerate(tools):
            side='Right' if t['side']=='R' else 'Left'
            yaw=R.from_euler('y',-field['yawDeg'],degrees=True)
            q=yaw*orientation(t['workRotation']);origin=localpoint(t['workGrip'],field)
            if groom:
                source_socket=bank_pose[ix[t['socket']]]
                q=R.from_matrix(source_socket[:3,:3])*FIX;origin=source_socket[:3,3].copy()
            elif transfer:
                tool_match=t['side']==transfer['side']
                p=1-u if back else u
                if tool_match:
                    park=localpoint(transfer['grip'],transfer)
                    parkq=R.from_euler('y',-transfer['yawDeg'],degrees=True)*orientation(transfer['rotation'])*orientation(transfer.get('parkRotation',[0,0,0]))
                    carry=np.array([.23 if side=='Right' else -.23,.86,.24])
                    ease=lambda x: x*x*(3-2*x)
                    if p<.5:
                        a=ease(2*p);origin=(1-a)*np.array([carry[0],.77,.12])+a*park;q=parkq
                    else:
                        a=ease(2*p-1);origin=(1-a)*park+a*carry;q=parkq*R.from_rotvec((parkq.inv()*q).as_rotvec()*a)
                else:origin=np.array([.23 if side=='Right' else -.23,.86,.24])
            elif i==0:
                q=R.from_euler('xyz',np.array(lifts[kind])*phase_angle(u),degrees=True)*q
                if kind=='cast_float':
                    origin+=np.array([.13,.065,.035])*phase_angle(u)
                else:
                    origin=localpoint(t['workTarget'],field)+path(u)-q.apply(t['tip'])
                    if HOUSE in ('htButchers','htArmorSmithy','htWeaponSmithy'):
                        origin+=np.array([.09,0,.06])*phase_angle(u)
            goals[side]=origin;qs[side]=q
            if not transfer and 'secondaryGrip' in t:
                goals['Left']=origin+q.apply(t['secondaryGrip']);qs['Left']=q
        for side,sign in [('Right',1),('Left',-1)]:
            h=ix[side+'Hand'];s=ix['ToolSocket'+side[0]]
            if side not in goals:
                goals[side]=(w[ix[side+'Arm'],:3,3]+np.array([sign*.055,-.24,.09])) if groom else np.array([sign*.23,.89,.17]);qs[side]=R.from_matrix(wref[s,:3,:3])*FIX
            # Solve upper arm and the rigid forearm-palm segment together.
            # The grip stays on the skin even when a very small foal needs a low reach.
            upper=ix[side+'Arm'];fore=ix[side+'ForeArm'];shoulder=w[upper,:3,3]
            upper_length=np.linalg.norm(r.base[fore,:3,3]);hand_local=local[h]
            fore_to_grip=hand_local[:3,3]+hand_local[:3,:3]@grips[side]
            fore_length=np.linalg.norm(fore_to_grip)
            ray=unit(goals[side]-shoulder)
            distance=np.clip(np.linalg.norm(goals[side]-shoulder),abs(upper_length-fore_length)+.001,upper_length+fore_length-.001)
            pole_vec=np.array([sign*.48,-.68,-.32])
            if groom:
                start_ray=unit(authored_reference[ix['ToolSocket'+side[0]],:3,3]-authored_reference[upper,:3,3])
                options=[np.array([sign*.6,-.65,-.4]),np.array([sign*.65,-.05,-.6]),np.array([sign*.08,-.95,-.02])]
                pole_vec=min(options,key=lambda p:abs(unit(p)@start_ray))
            normal=unit(pole_vec-ray*(ray@pole_vec))
            center=(upper_length**2+distance**2-fore_length**2)/(2*distance)
            elbow=shoulder+ray*center+normal*np.sqrt(max(0,upper_length**2-center**2))
            target=shoulder+ray*distance
            def align(refq,source,dest):
                old=unit(refq.apply(source));new=unit(dest);axis=np.cross(old,new)
                return R.from_rotvec(unit(axis)*np.arctan2(np.linalg.norm(axis),np.clip(old@new,-1,1)))*refq
            uq=align(orientation_history.get(upper,R.from_matrix(authored_reference[upper,:3,:3])),r.base[fore,:3,3],elbow-shoulder)
            fq=align(orientation_history.get(fore,R.from_matrix(authored_reference[fore,:3,:3])),fore_to_grip,target-elbow)
            if groom:
                if u==0:begin_rotations.update({upper:uq,fore:fq})
                if u==1:uq,fq=begin_rotations[upper],begin_rotations[fore]
                orientation_history.update({upper:uq,fore:fq})
            local[upper,:3,:3]=w[r.parents[upper],:3,:3].T@uq.as_matrix()
            local[fore,:3,:3]=uq.inv().as_matrix()@fq.as_matrix()
            control(side+' elbow',transform(pos=vec(elbow)),f)
        solved=set_fk(local,f)
        for side in SIDES:
            h=ix[side+'Hand'];matrix=transform(qs[side]*FIX.inv(),solved[h,:3,3]+solved[h,:3,:3]@grips[side])
            socket_key('ToolSocket'+side[0],matrix,solved,f)
            control(side+' wrist',editor(h,solved[h]),f)
    action.pose_markers.new('Rack grip' if transfer else 'Workpiece contact').frame=round(1+hit*duration*30)
    write_keys(action)
    times=np.unique(np.r_[np.linspace(0,duration,round(duration*30)+1),hit*duration]);world=[]
    for t in times:
        fr=1+t*30;scene.frame_set(int(fr),subframe=fr-int(fr));world.append(evaluated())
    world=np.array(world);loc=np.stack([world[:,j] if j==p else np.linalg.inv(world[:,p])@world[:,j] for j,p in enumerate(r.parents)],axis=1)
    file=OUT/(name+'.ani');write_animation(file,duration,times,{n:(3,loc[:,j]) for j,n in enumerate(r.names)})
    raw=bytearray(file.read_bytes());reader=Reader(file);reader.name();reader.take('f')
    for _ in range(reader.take('I')):
        reader.name();mask,n=reader.take('BI');keys=np.ndarray((n,8),'<f4',raw,reader.i);reader.i+=n*32
        for k in range(1,n):
            if keys[k-1,4:]@keys[k,4:]<0:keys[k,4:]*=-1
    file.write_bytes(raw)
    indices=np.unique(np.r_[np.linspace(0,len(times)-1,9).astype(int),np.argmin(abs(times-hit*duration))])
    frames=[overview.write(OUT/(name+'-%03d.mdl'%j),world[j]) for j in indices]
    entry=dict(file=str(file.relative_to(ASSETS)),duration=duration,frames=frames,phases=(times[indices]/duration).tolist(),fullBody=True,contact=duration*hit,mode='transfer' if transfer else 'work')
    if transfer:entry['oneShot']=True
    manifest['clips'][name]=entry
    w=world[np.argmin(abs(times-hit*duration))];t=transfer or tools[0];socket=w[ix[t['socket']]];tip=socket[:3,3]+(R.from_matrix(socket[:3,:3])*FIX).apply(t['tip'])
    desired=localpoint(t['grip'],t) if transfer else localpoint(t['workTarget'],field)
    if groom:
        srcw=r.world(sample(r,groom_tracks,groom['contact']))[ix[t['socket']]]
        desired=srcw[:3,3]+(R.from_matrix(srcw[:3,:3])*FIX).apply(t['tip'])
    error=np.linalg.norm((socket[:3,3] if transfer else tip)-desired)
    reports[name]={'maxWristDeg':max(math.degrees((neutral_hand(side,w).inv()*R.from_matrix(w[ix[side+'Hand'],:3,:3])).magnitude()) for side in SIDES for w in world),'targetErrorM':float(error)}
    if not transfer:
        manifest['effects'][name]=dict(phase=hit,socket=t['socket'],tip=t['tip'],prop=t['prop'],contactActor=tip.tolist(),expectedActor=desired.tolist(),binding=field.get('targetBinding',t['targetBinding']))
    print('BAKED',name,reports[name],flush=True)
for recipe in profile['recipes']:
    c=recipe['castRecipe'];stage(recipe,c['clip'])
    for t in recipe['toolStations']:
        for key,back in [('takeClip',False),('returnClip',True)]:
            if t[key] not in manifest['clips']:stage(recipe,t[key],t,back)
if HOUSE=='htStables':
    bank_path=next((ASSETS/'tripo-animals-v1/grooming').glob('*/groom-horse-bank.json'))
    bank=json.loads(bank_path.read_text())
    bank_file=bank_path.with_name('groom_horse_bank.ani')
    assert hashlib.sha256(bank_file.read_bytes()).hexdigest()==bank['animationSHA256']
    _,groom_tracks=animation(bank_file)
    manifest['groomBindings']={}
    for slot,rows in bank['slots'].items():
        manifest['groomBindings'][slot]={}
        for age,row in rows.items():
            name='groom_horse_pen'+slot+'_age'+age
            stage(profile['recipes'][0],name,groom=row)
            manifest['groomBindings'][slot][age]=name
rig.animation_data.action=bpy.data.actions[profile['recipes'][0]['castRecipe']['clip']]
scene.frame_set(1);scene.frame_end=round(1+rig.animation_data.action.frame_range[1]);bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(TASK/(HOUSE+'.blend')),compress=True)
(TASK/(HOUSE+'-audit.json')).write_text(json.dumps(reports,indent=2));(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2))
