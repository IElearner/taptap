"""Author and bake a standing-to-seated transition on each character's original skeleton."""
import hashlib
import json
import math
import os
from pathlib import Path
import sys
from types import SimpleNamespace

import bpy
import numpy as np
from mathutils import Matrix,Quaternion,Vector
from mathutils.bvhtree import BVHTree
from scipy.spatial.transform import Rotation

here=Path(__file__).resolve().parent
root=here.parents[3]
sys.path.insert(0,str(root/'docs/recovery/early-playtest-v1/actor-motion'))
sys.path.insert(0,str(here.parent/'spoon'))
sys.path.insert(0,str(here))
from native_rig import ASSETS,Model,animation,sample,write_animation
from bake import Overview
from surface import ArmSurface

role=os.environ['DINER_ROLE']
side=os.environ['DINER_HAND']
clip='dine' if side=='Right' else 'dine_left'
read=lambda f:json.loads(f.read_text())
sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
loop=read(ASSETS/'tripo-cast-v1/dining-repair-v1/spoon/actions.json')[role][clip]
source_blend=root/loop['authoringBlend']
defs=read(ASSETS/'tripo-cast-v1/actors.json')['roles']
defs.update({k:v['definition']for k,v in read(ASSETS/'occupation-characters-v1/actors.json')['roles'].items()})
definition=defs[role].copy()
definition['model']=loop.get('model',definition['model'])
idlefile=ASSETS/definition['clips']['idle'].get('file',str(Path(definition['model']).parent/'idle.ani'))
bank=read(ASSETS/'tripo-cast-v1/playtest-blender-v2/actions.json')['roles'][role]['clips']['dine']
oldfile=ASSETS/bank['file']
original=ASSETS/loop['file']
assert sha(original)==loop['animationSHA256']
st=here/role/clip;dest=ASSETS/'tripo-cast-v1/dining-repair-v1/spoon-seat'/role
st.mkdir(exist_ok=True,parents=True);dest.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.open_mainfile(filepath=str(source_blend))
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene;scene.frame_start=1;scene.frame_end=37;scene.render.fps=30
body=scene.objects[role+' | original weighted skin'];rig=body.parent
r=Model(ASSETS/definition['model'])
C=np.eye(4);C[:3,:3]=[[-1,0,0],[0,0,-1],[0,1,0]]
B=np.stack([np.asarray(rig.data.bones[n].matrix_local) for n in r.names])
ib=np.linalg.inv(B);bind=np.linalg.inv(r.invbind)
dg=bpy.context.evaluated_depsgraph_get();update=bpy.context.view_layer.update
evaluated=lambda ob:ob.evaluated_get(dg)
def part(n):return rig.pose.bones[r.names[r.ix[n]]]
def basis(world):
    edit=C@world@r.invbind@C.T@B
    local=ib@B[r.parents]@np.linalg.inv(edit[r.parents])@edit
    local[0]=ib[0]@edit[0]
    return [Matrix(v) for v in local]
def smooth(v):v=max(0,min(1,v));return v*v*(3-2*v)
def blend(a,b,v):
    return Matrix.LocRotScale(a.translation.lerp(b.translation,v),a.to_quaternion().slerp(b.to_quaternion(),v),None)
def key(b,m,f):
    old=b.rotation_quaternion.copy();b.matrix_basis=m
    q=b.rotation_quaternion.copy();q.make_compatible(old);b.rotation_quaternion=q
    for prop in ('location','rotation_quaternion'):b.keyframe_insert(prop,frame=f,group=b.name)
def allpose(t,tracks):return r.world(sample(r,tracks,t))
stand=allpose(0,animation(idlefile)[1]);sit=allpose(0,animation(original)[1])
start,end=basis(stand),basis(sit)
od,ot=animation(oldfile);old0=basis(allpose(0,ot));old1=basis(allpose(.18*od,ot))
parity='even' if side=='Right' else 'odd'
bridge=read(ASSETS/'tripo-cast-v1/dining-repair-v1/transfers/actions.json')[role]['dine_course_'+parity]
bridgefile=ASSETS/bridge['file']
if sha(bridgefile)!=bridge['animationSHA256']:
    per_clip=here.parent/'transfers'/'studios'/role/('dine_course_'+parity)/'entry.json'
    fresh=read(per_clip)
    assert fresh['animationSHA256']==sha(bridgefile),(role,clip,'bridge update in progress')
    bridge=fresh
assert bridge['foodSHA256']==sha(original) and bridge['animationSHA256']==sha(bridgefile)
prop=bridge['bridgeUtensils'][0]
bd,bt=animation(bridgefile);parkTime=bd*prop['to'];pickup=25
park=basis(allpose(parkTime,bt))
idle='Left' if side=='Right' else 'Right'
def inactive(n):
    return any(idle+word in n for word in ('Shoulder','Arm','ForeArm','Hand')) or n=='ToolSocket'+idle[0]
# The opposite hand is empty throughout. Keep its own relaxed seated bones
# rather than transfer its sibling motion from the wine course.
for j,n in enumerate(r.names):
    if inactive(n):park[j]=end[j]
sampletimes=np.linspace(parkTime,0,161)
branch=[r.ix[side+z] for z in ('Arm','ForeArm','Hand')]
joints=np.stack([sample(r,bt,t)[branch,:3,:3] for t in sampletimes])
delta=Rotation.from_matrix(joints[:-1].reshape(-1,3,3)).inv()*Rotation.from_matrix(joints[1:].reshape(-1,3,3))
length=np.rad2deg(delta.magnitude()).reshape(-1,3).max(1)
path=np.cumsum(np.r_[0,.35+length]);path/=path[-1]
def bridge_time(u):
    return float(np.interp(u,path,sampletimes))
def approach_weight(f):return max(0,1-(f-1)/(pickup-1))
rig.animation_data_clear()
for b in rig.pose.bones:
    for con in list(b.constraints):b.constraints.remove(con)
    b.rotation_mode='QUATERNION';b.matrix_basis=Matrix.Identity(4)
rig.animation_data_create();rig.animation_data.action=bpy.data.actions.new(role+' | stand, settle, reach '+side)
for ob in scene.objects:
    if ob.type=='EMPTY':ob.hide_render=True
scene.objects['Original table spoon'].hide_render=True
# Use the physical approach from Scene.lua. Movement stays on the fixture
# preview only; the game supplies this same actor offset independently.
inn=next(o for o in scene.objects if o.name.startswith('Inn | seat'))
station=read(ASSETS/'tripo-cast-v1/workstation-profiles.json')['buildings']['htInn']['recipes']['dining']['dining'][1 if side=='Right' else 0]
approach=Rotation.from_euler('y',-station['yawDeg'],degrees=True).apply(np.asarray(station['approach'])-station['feet'])
offset=Vector(C[:3,:3]@approach)
for ob in [x for x in scene.objects if x.type=='MESH' and (x==inn or x.name.startswith(('Original clay','Original wine','Game parked','Original table')))]:
    base=ob.location.copy()
    for f,shift in [(1,1),(pickup,0),(37,0)]:
        ob.location=base-offset*shift;ob.keyframe_insert('location',frame=f)
    for fc in ob.animation_data.action.fcurves:
        for k in fc.keyframe_points:k.interpolation='LINEAR'
scene.frame_set(37);update()
pv=[inn.matrix_world@v.co for v in inn.data.vertices]
chairfaces=[list(f.vertices) for f in inn.data.polygons if max(-pv[j].y for j in f.vertices)<.238]
tablefaces=[list(f.vertices) for f in inn.data.polygons if min(-pv[j].y for j in f.vertices)>.227]
chair=BVHTree.FromPolygons(pv,chairfaces,all_triangles=True)
table=BVHTree.FromPolygons(pv,tablefaces,all_triangles=True)
H=dict(scene=scene,rig=rig,body=body,r=r,part=part,evaluated=evaluated)
surfaces={s:ArmSurface(H,s)for s in ('Left','Right')}
bodyfaces=np.asarray([tuple(f.vertices) for f in body.data.polygons])
def region(names,threshold=.55):
    ids=[j for n,j in r.ix.items() if any(n==tok or (tok.endswith('*') and n.startswith(tok[:-1]))for tok in names)]
    mask=(r.weights*np.isin(r.joints,ids)).sum(1)
    ix,faces=np.unique(bodyfaces[mask[bodyfaces].mean(1)>threshold],return_inverse=True)
    return ix,faces.reshape(-1,3).tolist()
legs={s:region([s+'Leg',s+'Foot',s+'Toe*']) for s in ('Right','Left')}
thigh=region(['Hips','LeftUpLeg','RightUpLeg'])
def meshgeo(co,reg):
    ids,fs=reg;return BVHTree.FromPolygons(co[ids].tolist(),fs,all_triangles=True)
frames=np.arange(1,38)
knots=(1,4,7,10,13,16,19,21,23,25,*np.arange(25.5,37.01,.5))
def key_body(f):
    if f>=pickup:
        b=basis(allpose(bridge_time((f-pickup)/(37-pickup)),bt))
        for j,n in enumerate(r.names):
            mat=end[j] if f==37 or inactive(n) else b[j]
            key(rig.pose.bones[n],mat,f)
        return
    u=(f-1)/(pickup-1)
    m=basis(allpose(.18*od*u,ot))
    for j,n in enumerate(r.names):
        b=rig.pose.bones[n];short=n.split(':')[-1]
        if any(short.startswith(s+'Hand') or short in (s+'Arm',s+'ForeArm',s+'Shoulder') for s in ('Right','Left')) or 'Socket' in short:
            w=smooth((u-.03)/.97) if side in short else smooth(u)
            mat=blend(start[j],park[j],w)
        else:
            # Reference body/legs keep their own seated timing; the original
            # idle endpoint and the frozen role-specific seated endpoint are exact.
            q=m[j].to_quaternion()
            diff0=start[j].to_quaternion()@old0[j].to_quaternion().inverted()
            diff1=park[j].to_quaternion()@old1[j].to_quaternion().inverted()
            t=smooth(u)
            mat=Matrix.LocRotScale(m[j].translation+(start[j].translation-old0[j].translation)*(1-t)+(park[j].translation-old1[j].translation)*t,diff0.slerp(diff1,t)@q,None)
        if f==1:mat=start[j]
        if f==37:mat=end[j]
        key(b,mat,f)
for f in knots:key_body(f)
def curves():
    groups={}
    for fc in rig.animation_data.action.fcurves:
        if fc.data_path.endswith('rotation_quaternion'):
            groups.setdefault(fc.data_path,{})[fc.array_index]=fc
    for group in groups.values():
        if len(group)!=4:continue
        prev=None
        for points in zip(*(group[i].keyframe_points for i in range(4))):
            value=np.array([p.co.y for p in points])
            if prev is not None and value@prev<0:
                value=-value
                for p,v in zip(points,value):p.co.y=float(v)
            prev=value
        for fc in group.values():fc.update()
    for fc in rig.animation_data.action.fcurves:
        for k in fc.keyframe_points:
            k.interpolation='BEZIER';k.handle_left_type=k.handle_right_type='AUTO_CLAMPED'
curves()
def frame(f):
    scene.frame_set(int(f),subframe=float(f%1));update()
def sample_body(f):
    frame(f);first=surfaces['Right'];first.read()
    co=first.full.copy();placed=co+np.asarray(offset)*approach_weight(f)
    return co,placed
def inspect(f):
    co,placed=sample_body(f);row={}
    for s,surf in surfaces.items():
        surf.full[:]=co
        bend,twist=surf.wrist();fold=surf.crease()
        geo=BVHTree.FromPolygons(placed[surf.ids].tolist(),surf.tris,all_triangles=True)
        shin=meshgeo(placed,legs[s])
        row[s]=dict(fold=round(fold,2),wristBend=round(bend,2),wristTwist=round(twist,2),
                    armTable=len(geo.overlap(table)),armChair=len(geo.overlap(chair)),shinTable=len(shin.overlap(table)),shinChair=len(shin.overlap(chair)))
    pelvis=meshgeo(placed,thigh);row['lapSeatPairs']=len(pelvis.overlap(chair));row['lapTablePairs']=len(pelvis.overlap(table))
    return row
def stats():
    return [dict(frame=float(f),**inspect(f)) for f in np.arange(1,37.01,.5)]
if os.environ.get('SEAT_LOCKED')=='1':
    from locked import create
    create(globals())
if os.environ.get('SEAT_DIRECT')=='1':
    from direct import create
    create(globals())
if os.environ.get('SEAT_RIGID')=='1':
    from rigid import fit
    fit(globals())
from lift import clear
for clearance_pass in range(3):
    if not clear(globals()):break
if os.environ.get('SEAT_SPINDLE')=='1':
    from spindle import fit
    fit(globals())
elif os.environ.get('SEAT_CLAVICLE')=='1':
    from clavicle import fit
    fit(globals())
elif os.environ.get('SEAT_RIGID')!='1' and os.environ.get('SEAT_LOADED','1')=='1':
    from loaded_arm import fit
    fit(globals())
if os.environ.get('SEAT_KNUCKLES')=='1':
    from knuckles import raise_hand
    raise_hand(globals())
if os.environ.get('SEAT_DIGITS')=='1':
    from fingers import settle
    settle(globals())
if os.environ.get('SEAT_CENTER')=='1':
    from nudge import center
    center(globals())
baseline=stats()
if os.environ.get('SEAT_ADJUST','1')=='1':
    from adjust import improve
    improve(globals(),baseline)
if os.environ.get('SEAT_BALANCE')=='1':
    from roll_balance import fit
    fit(globals())
previous_entry=None
if os.environ.get('SEAT_RETIME_EXISTING')=='1':
    previous_entry=read(st/'entry.json')
    with bpy.data.libraries.load(str(st/'seat.blend'),link=False) as (src,dst):
        dst.actions=[n for n in src.actions if n.startswith(role+' | stand, settle, reach')]
    assert dst.actions, 'Missing editable native armature action'
    rig.animation_data.action=dst.actions[0]
if os.environ.get('SEAT_TIMING','1')=='1':
    from timing import distribute
    distribute(globals())
if os.environ.get('SEAT_POSTFIT')=='1':
    from adjust import improve
    improve(globals(),stats())
    for attempt in range(3):
        if not clear(globals(),True):break
if os.environ.get('SEAT_ARRIVE')=='1':
    from arrival import adjust
    adjust(globals())
rows=stats()
(st/'surface.json').write_text(json.dumps(rows,separators=(',',':'))+'\n')
def matrices(f):
    frame(f);ev=evaluated(rig).pose.bones
    return C.T@np.stack([np.asarray(ev[n].matrix)for n in r.names])@ib@C@bind
def error(a,b):
    return [float(np.linalg.norm(a[:,:3,3]-b[:,:3,3],axis=1).max()*1000),float(np.rad2deg((Rotation.from_matrix(a[:,:3,:3]).inv()*Rotation.from_matrix(b[:,:3,:3])).magnitude()).max())]
# Native interpolation is sampled densely to retain the checked loaded
# spoon/finger path, especially for a short 1.2-second transition.
frames=np.arange(1,37.001,.25)
w=np.stack([matrices(f)for f in frames]);local=np.linalg.inv(w[:,r.parents])@w;local[:,0]=w[:,0]
file=dest/(clip+'.ani');times=(frames-1)/30
write_animation(file,1.2,times,{n:(3,local[:,j])for j,n in enumerate(r.names)})
duration,tracks=animation(file);native=np.stack([allpose(t,tracks) for t in times])
first_error=error(native[0],stand);end_error=error(native[-1],sit)
static=[i for i,n in enumerate(r.names) if not any(s+t in n for s in ('Right','Left') for t in ('Arm','ForeArm','Hand'))]
first_body_error=error(native[0][static],stand[static])
assert max(first_body_error+end_error)<.02,(first_body_error,end_error)
steps={}
for s in ('Right','Left'):
    for suf in ('Arm','ForeArm','Hand'):
        q=Rotation.from_matrix(local[::4,r.ix[s+suf],:3,:3]);steps[s+suf]=round(float(np.rad2deg((q[:-1].inv()*q[1:]).magnitude()).max()),4)
ov=Overview(SimpleNamespace(r=r),definition)
phases=[0,.0833333333,.1666666667,.25,.3333333333,.4166666667,.50,.5833333333,2/3,.75,.8333333333,.9166666667,1]
fars=[ov.write(dest/(clip+'-%03d.mdl'%round(t*100)),allpose(duration*t,tracks))for t in phases]
from prop import preview
preview(scene,times,native,r,prop,approach,C)
frame(19);scene.camera.location=Vector((1.85,-3.2,1.6));focus=Vector((0,-.16,.77));scene.camera.rotation_euler=(focus-scene.camera.location).to_track_quat('-Z','Y').to_euler();scene.camera.data.ortho_scale=1.85
for image in bpy.data.images:
    if image.filepath and not image.packed_file:
        absolute=Path(bpy.path.abspath(image.filepath))
        assert absolute.is_file(),(role,absolute)
        image.filepath='//'+os.path.relpath(absolute,st)
bpy.ops.wm.save_as_mainfile(filepath=str(st/'seat.blend'),compress=True,relative_remap=False)
entry=dict(file=str(file.relative_to(ASSETS)),duration=duration,fullBody=True,seatTransition=True,forLoop=clip,sourceLoopSHA256=sha(original),source=loop['file'],animationSHA256=sha(file),model=definition['model'],modelSHA256=sha(ASSETS/definition['model']),supportHeight=loop['supportHeight'],phases=phases,frames=fars,approachEndPhase=2/3,attachPhase=2/3,detachPhase=1,prop=prop['prop'],socket=prop['socket'],propGrip=prop['propGrip'],propScale=prop['propScale'],parkOrigin=prop['parkOrigin'],parkRotationXYZW=prop['parkRotationXYZW'],bridgeSource=bridge['file'],bridgeSHA256=bridge['animationSHA256'],standingSource=str(idlefile.relative_to(ASSETS)),standingSourceSHA256=sha(idlefile),authoringBlend=str((st/'seat.blend').relative_to(root)))
if previous_entry:
    entry.update(retimedFromSHA256=previous_entry['animationSHA256'],bridgeSource=previous_entry['bridgeSource'],bridgeSHA256=previous_entry['bridgeSHA256'])
(st/'entry.json').write_text(json.dumps(entry,separators=(',',':'))+'\n')
(st/'readback.json').write_text(json.dumps(dict(startErrorMMAndDeg=first_error,standingBodyErrorMMAndDeg=first_body_error,endErrorMMAndDeg=end_error,nativeSamples=len(frames),meshSamples=len(rows),maxJointStepDeg=steps,approachOffsetNative=approach.tolist(),animationSHA256=sha(file)),indent=2)+'\n')
