"""Edit and bake one seated Serf spoon cycle with Blender's dependency graph."""
import hashlib
import json
import math
import os
import sys
from pathlib import Path
from types import SimpleNamespace

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[3]
SOURCES=ROOT/'docs/recovery/playtest-blender-v2'
sys.path.insert(0,str(SOURCES/'carrier'))
# Import only the original MDL armature/mesh builder and its calibrated pole axes.
# It constructs a fresh scene, without opening or overwriting an earlier .blend.
sys.path.insert(0,str(HERE))
import import_rig as src
from landmarks import register, hand_frame
role=src.ROLE
side=os.environ['DINER_HAND']
idle='Left' if side=='Right' else 'Right'
sign=1 if side=='Right' else -1
socket='ToolSocket'+side[0]
clip='dine' if sign==1 else 'dine_left'
project=Path(os.environ.get('DINER_WORK',str(HERE)))/role/clip
project.mkdir(parents=True,exist_ok=True)

rig,body,scene=src.rig,src.body,src.scene
rig.name=role+' | editable dining rig'
body.name=role+' | original weighted skin'
r=src.r
assets=src.ASSETS
out=assets/'tripo-cast-v1/dining-repair-v1/spoon'
bank=assets/'tripo-cast-v1/playtest-blender-v2/actions.json'
old=json.loads(bank.read_text())['roles'][role]['clips'][clip]
baseline=json.loads(bank.read_text())['roles'][role]['clips']['dine']
if role=='utSerf':
    baseline=json.loads((assets/'tripo-cast-v1/serf-dining-grip-v1/actions.json').read_text())[role]['dine']
duration,base=src.animation(assets/baseline['file'])
settings=json.loads((HERE/'calibration.json').read_text()).get(role,{}).get(side,{})
cant=float(os.environ.get('DINER_CANT',settings.get('shaftCant',0)))
bank_adjust=float(os.environ.get('DINER_BANK',settings.get('bowlBank',0)))
props=src.PROPS['tableSpoon']
landmarks=register(src,side,SOURCES)
(project/'anatomy.json').write_text(json.dumps(landmarks,indent=2))
facefiles=list(SOURCES.glob('dining-?/faces/dine_left/'+role+'.json')) if side=='Left' else []
facefile=next(iter(facefiles),next(SOURCES.glob('dining-?/faces/'+role+'.json')))
mouth=json.loads(facefile.read_text())
C=Matrix(src.C)
C3=C.to_3x3()
ci=C.inverted()
B=[Matrix(m) for m in src.B]
bind=[Matrix(m) for m in src.bind]
rad=math.radians
eye=Matrix.Identity(4)
fps=15
frames=91
update=bpy.context.view_layer.update
scene.render.fps=fps
scene.frame_start=1
scene.frame_end=frames
bpy.context.preferences.filepaths.save_version=0

def part(name):return src.bone(name)

def new_empty(name,size=.008):
    ob=bpy.data.objects.new(name,None)
    scene.collection.objects.link(ob)
    ob.empty_display_type='SPHERE'
    ob.empty_display_size=size
    return ob

def evaluated(obj):return obj.evaluated_get(bpy.context.evaluated_depsgraph_get())

def skin_point(label,rest=False):
    patch=landmarks[label]
    verts=body.data.vertices if rest else evaluated(body).data.vertices
    points=[verts[i].co.copy() for i in patch['nativeVertexIDs']]
    p=sum((w*v for w,v in zip(patch['barycentric'],points)),Vector())
    n=(points[1]-points[0]).cross(points[2]-points[0]).normalized()
    return p,n

def lip_position():
    verts=evaluated(body).data.vertices
    return ci.to_3x3() @ sum((w*verts[i].co for w,i in zip(mouth['barycentric'],mouth['originalHeadFaceVertexIndices'])),Vector())

def editor(j,w):
    return C @ w @ bind[j].inverted() @ ci @ B[j]

def key(pb,m,frame):
    oldq=pb.rotation_quaternion.copy()
    pb.matrix_basis=m
    q=pb.rotation_quaternion.copy()
    q.make_compatible(oldq)
    pb.rotation_quaternion=q
    for prop in ('location','rotation_quaternion'):
        pb.keyframe_insert(prop,frame=frame,group=pb.name)

def author_pose(pb,m):
    pb.rotation_mode='QUATERNION'
    pb.matrix_basis=m

def rot_limit(pb,angle):
    pb.ik_stretch=0
    pb.use_ik_limit_y=True
    pb.ik_min_y=rad(-angle)
    pb.ik_max_y=rad(angle)

def fk_pose(local,frame):
    world=r.world(local)
    for j,name in enumerate(r.names):
        s=name.split(':')[-1].removeprefix('mixamorig')
        if any(s.startswith(sid+'Hand') or s in (sid+'Arm',sid+'ForeArm') for sid in (side,idle)) or s==socket:
            continue
        p=r.parents[j]
        wm=editor(j,Matrix(world[j]))
        basis=B[j].inverted()@wm if p==j else B[j].inverted()@B[p]@editor(p,Matrix(world[p])).inverted()@wm
        key(rig.pose.bones[name],basis,frame)

# V4 supplied an actual Inn chair/table, served meat plate and parked cup,
# already in the selected avatar's local coordinates. Append just these fixtures.
fixtures=['Inn | original chair and two-place table','Original clay plate with meat','Original parked earthen cup']
with bpy.data.libraries.load(str(SOURCES/'dining-spoon-v4/body-clearance/utSerf-dine.blend'),link=False) as (avail,lib):
    lib.objects=fixtures
for ob in lib.objects:
    scene.collection.objects.link(ob)

sys.path.append(str(HERE.parents[1]/'serf-dining-grip-v1/authoring'))
from fixtures import complete_furniture
complete_furniture(src,lib.objects[0])

# Current checkpoint 4395 eats bread. Preserve the served dinnerware's original
# local transform, shader slots and scale, and load the deployed bread mesh.
served=next(o for o in scene.objects if o.name=='Original clay plate with meat')
food_mats=[m.name for m in served.data.materials]
bread=src.mesh('Original clay plate with bread','dining-food-v2/Meshes/plateMealBread.mdl',food_mats)
update()
bread.matrix_world=served.matrix_world.copy()
assert .65<bread.matrix_world.translation.z<.67,bread.matrix_world.translation
bread.data.flip_normals()
for slot,mat in enumerate(served.data.materials):bread.data.materials[slot]=mat
bpy.data.objects.remove(served,do_unlink=True)

spoon=src.mesh('Original table spoon',props['model'],props['materials'])
for ob,model in [(spoon,src.Model(assets/props['model'])),(body,r)]:
    ob.data.flip_normals()
    original_normals=model.field(12,3)@src.C[:3,:3].T
    ob.data.normals_split_custom_set_from_vertices(original_normals.tolist())
# Materials are loaded from each role's original definition.
for sid in (side,idle):
    for suffix in ('Leg','Foot'):
        for con in list(part(sid+suffix).constraints):part(sid+suffix).constraints.remove(con)
fore=part(side+'ForeArm')
hand=part(side+'Hand')
arm_ik=fore.constraints[0]
arm_ik.iterations=160
arm_ik.mute=True
hand.constraints[0].mute=True
update()

def flex(name,normal,degrees):
    b=part(side+'Hand'+name)
    n=b.bone.matrix_local.to_3x3().inverted()@normal
    axis=Vector((0,1,0)).cross(n).normalized()
    b.rotation_mode='QUATERNION'
    b.rotation_quaternion=Quaternion(axis,rad(degrees))

# Gentle cascade, with progressively greater flexion away from the index.
palm,palm_n=skin_point('palm',True)
for digit,angles in {'Index':(33,42,17),'Middle':(36,44,17),'Ring':(52,58,24),'Pinky':(58,60,25)}.items():
    for phalanx,angle in enumerate(angles,1):flex(digit+str(phalanx),palm_n,angle)
for name,angle in [('Ring',5),('Pinky',9)]:
    knuckle=part(side+'Hand'+name+'1')
    inward=part(side+'HandMiddle1').bone.head_local-knuckle.bone.head_local
    local=knuckle.bone.matrix_local.to_3x3().inverted()@inward.normalized()
    knuckle.rotation_quaternion=Quaternion(Vector((0,1,0)).cross(local).normalized(),rad(angle))@knuckle.rotation_quaternion
for phalanx,angles in enumerate([(-14,8,24),(-3,4,6),(0,0,8)],1):
    b=part(side+'HandThumb'+str(phalanx))
    from mathutils import Euler
    b.rotation_quaternion=Euler(tuple(rad(x*v) for x,v in zip(angles,(1,sign,sign))),'XYZ').to_quaternion()
    rot_limit(b,(67,24,13)[phalanx-1])
update()
index,index_n=skin_point('indexPad')
thumb0,n0=skin_point('thumbPad',True)
index0,ix_n0=skin_point('indexPad',True)
mid0,mid_n0=skin_point('middleRadial',True)
bpy.context.view_layer.objects.active=rig
rig.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
eff=rig.data.edit_bones.new('Grip | thumb pulp')
eff.head=thumb0-n0*.012
eff.tail=thumb0
eff.parent=rig.data.edit_bones[r.names[r.ix[side+'HandThumb3']]]
eff.use_deform=False
ee=rig.data.edit_bones.new('Grip | index pulp')
ee.head=index0-ix_n0*.012;ee.tail=index0
ee.parent=rig.data.edit_bones[r.names[r.ix[side+'HandIndex3']]]
ee.use_deform=False
me=rig.data.edit_bones.new('Grip | middle bearing')
me.head=mid0-mid_n0*.012;me.tail=mid0
me.parent=rig.data.edit_bones[r.names[r.ix[side+'HandMiddle3']]]
me.use_deform=False
bpy.ops.object.mode_set(mode='OBJECT')
eff=rig.pose.bones['Grip | thumb pulp']
eff.lock_ik_x=eff.lock_ik_y=eff.lock_ik_z=True
update()
# The goal lives in the original hand's frame, so the pinch persists at every
# spoon orientation. Shaft cross section is ray-cast on the ORIGINAL spoon only.
station_z=-.061
mid=C3@Vector((0,.012,station_z))
top=spoon.ray_cast(mid+Vector((0,0,.05)),Vector((0,0,-1)),distance=.12)[1]
bottom=spoon.ray_cast(mid-Vector((0,0,.05)),Vector((0,0,1)),distance=.12)[1]
grip_roll=rad(float(os.environ.get('DINER_GRIPROLL',settings.get('gripRoll',-95)))*sign)
# At the chosen roll, pads oppose across the actual width of the shaft.
section_normal=Matrix.Rotation(-grip_roll,3,'Y') @ Vector((0,0,1))
shaft_center=(top+bottom)*.5
top=spoon.ray_cast(shaft_center+section_normal*.06,-section_normal,distance=.12)[1]
bottom=spoon.ray_cast(shaft_center-section_normal*.06,section_normal,distance=.12)[1]
thickness=(top-bottom).length
target=new_empty('Grip | thumb opposition goal')
target.rotation_mode='QUATERNION'
raw_thumb,thumb_n=skin_point('thumbPad')
orient=thumb_n.rotation_difference(-index_n) @ eff.matrix.to_quaternion()
target.matrix_world=Matrix.LocRotScale(index+index_n*thickness,orient,None)
# Child to hand while retaining the current target transform.
parent_frame=hand.matrix @ Matrix.Translation((0,hand.length,0))
target.parent=rig;target.parent_type='BONE';target.parent_bone=hand.name
target.matrix_parent_inverse=parent_frame.inverted()
ik=eff.constraints.new('IK');ik.name='Oppose thumb pulp to index pulp'
ik.chain_count=4;ik.target=target;ik.use_tail=True;ik.use_stretch=False
ik.use_rotation=True;ik.orient_weight=.85;ik.iterations=240
update()
# Index closes the remaining distance. Both tips have individually labelled
# surface normals so that each palmar surface must face its shaft face.
thumb,thumb_n=skin_point('thumbPad')
index,index_n=skin_point('indexPad')
opposition=(thumb_n-index_n).normalized()
ei=rig.pose.bones['Grip | index pulp']
ei.lock_ik_x=ei.lock_ik_y=ei.lock_ik_z=True
igoal=new_empty('Grip | index opposition goal')
igoal.rotation_mode='QUATERNION'
iq=index_n.rotation_difference(-opposition) @ ei.matrix.to_quaternion()
igoal.matrix_world=Matrix.LocRotScale(thumb+opposition*thickness,iq,None)
igoal.parent=rig;igoal.parent_type='BONE';igoal.parent_bone=hand.name
igoal.matrix_parent_inverse=parent_frame.inverted()
ii=ei.constraints.new('IK');ii.name='Curl index pulp against handle';ii.target=igoal
ii.chain_count=4;ii.use_tail=True;ii.use_stretch=False;ii.use_rotation=True;ii.orient_weight=.34;ii.iterations=240
for i,a in enumerate((25,18,12),1):rot_limit(part(side+'HandIndex'+str(i)),a)
update()
# Correct skin movement left by nonrigid fingertip weights. Distribute the
# closure between both fingers in the hand-local editing pose.
for _ in range(12 if settings.get("correctPads",True) else 0):
    thumb,tn=skin_point('thumbPad');index,inn=skin_point('indexPad')
    v=thumb-index
    if v.length<thickness+.00035 and v.length>thickness-.00035:break
    step=v.normalized()*max(-.003,min(.003,(v.length-thickness)*.5))
    target.location-=step;igoal.location+=step
    if abs(tn.dot(inn))<.5:
        ii.orient_weight=.18
    update()
thumb,thumb_n=skin_point('thumbPad');index,index_n=skin_point('indexPad')
print('CALIBRATION', (thumb-index).length,thumb_n.dot((index-thumb).normalized()), index_n.dot((thumb-index).normalized()),thumb_n.dot(index_n))
pinch=(thumb+index)*.5
# The bowl projects beyond the fingertips; the tail lies back toward the web
# of the first two digits. Plane normal interpolates the two actual pad normals.
up=(thumb-index).normalized()
web=(part(side+'HandIndex1').head+part(side+'HandThumb2').head)*.5
forward=pinch-web
forward=(forward-up*forward.dot(up)).normalized()
local_y=-forward
local_x=local_y.cross(up).normalized()
grip_basis=Matrix((local_x,local_y,up)).transposed()
grip_basis=grip_basis@Matrix.Rotation(rad(cant*sign),3,'Z')@Matrix.Rotation(grip_roll,3,'Y')
spoon_pose=grip_basis.to_4x4()
spoon_pose.translation=pinch-grip_basis@((top+bottom)*.5)
spoon_in_hand=hand.matrix.inverted()@spoon_pose
if os.environ.get('DINER_SPAN'):
    e_local=hand.bone.matrix_local.inverted()@fore.bone.head_local
    print('NEUTRAL_SPAN',(spoon_in_hand@(C3@Vector((0,.008,.101)))-e_local).length,flush=True)
# The radial surface of the third finger supports the next section of the
# handle, farther from the bowl than the pinch. Use the near face on the real
# shaft at this specific longitudinal station.
middle_bone=rig.pose.bones['Grip | middle bearing']
middle_bone.lock_ik_x=middle_bone.lock_ik_y=middle_bone.lock_ik_z=True
mp,mn=skin_point('middleRadial')
near=spoon_pose.inverted()@mp
support_station=float(os.environ.get('DINER_SUPPORT',settings.get('supportStation',-.079)))
cross_center=C3@Vector((0,.010,support_station))
ray=near-cross_center;ray.y=0;ray.normalize()
ok,pt,surf_normal,_=spoon.ray_cast(cross_center+ray*.06,-ray,distance=.12)
assert ok
mp_goal=spoon_pose@pt
middle_goal=new_empty('Grip | middle radial support')
middle_goal.location=mp_goal
middle_goal.parent=rig;middle_goal.parent_type='BONE';middle_goal.parent_bone=hand.name
middle_goal.matrix_parent_inverse=parent_frame.inverted()
mc=middle_bone.constraints.new('IK');mc.name='Radial side of middle finger bears the shaft'
mc.target=middle_goal;mc.chain_count=4;mc.use_stretch=False;mc.use_rotation=False;mc.iterations=160
for joint,angle in enumerate((26,15,10),1):rot_limit(part(side+'HandMiddle'+str(joint)),angle)
update()
for _ in range(22):
    delta=mp_goal-skin_point('middleRadial')[0]
    if delta.length<.0004:break
    middle_goal.location+=delta
    update()

# Finger opposition is solved once in the anatomical hand frame. Freeze the
# evaluated local rotations for playback. The editable IK targets and switch
# remain in the file for subsequent artist adjustments.
digits=[part(side+'Hand'+d+str(j)) for d in ('Index','Middle','Thumb') for j in (1,2,3)]
rest_grip={b.name:rig.convert_space(pose_bone=b,matrix=b.matrix.copy(),from_space='POSE',to_space='LOCAL') for b in digits}
for constraint in (ik,ii,mc):constraint.mute=True
for b in digits:b.matrix_basis=rest_grip[b.name]
update()

spoon.parent=rig;spoon.parent_type='BONE';spoon.parent_bone=hand.name
spoon.matrix_parent_inverse=Matrix.Translation((0,-hand.length,0))
spoon.matrix_basis=spoon_in_hand
update()
# Named reference points are all independent of a closest-face search on a hand.
for name,p in [('middle radial support',skin_point('middleRadial')[0]),('thumb pulp',thumb),('index pulp',index),('palm',skin_point('palm')[0]),('hand dorsum',skin_point('dorsum')[0])]:
    ob=new_empty('Grip | '+name)
    ob.parent=rig;ob.parent_type='BONE';ob.parent_bone=hand.name
    ob.matrix_basis=parent_frame.inverted()@Matrix.Translation(p)
mark=new_empty('Spoon | opposed shaft section')
mark.parent=spoon;mark.location=(top+bottom)*.5
edge=Vector((0,.008,.101))
mark=new_empty('Spoon | bowl rim');mark.parent=spoon;mark.location=C3@edge
# Bake the same physical point the game uses: mesh origin + rotated propGrip.
socket_j=r.ix[socket]
attachment=new_empty('Game | ToolSocketR in original native basis')
attachment.parent=spoon
native_correction=Matrix.Rotation(rad(-90),4,'X')
attachment.matrix_basis=C@Matrix.Translation(Vector(props['grip']))@native_correction@bind[socket_j].inverted()@ci@B[socket_j]
con=part(socket).constraints.new('COPY_TRANSFORMS')
con.name='Native socket follows spoon grip'
con.target=attachment;con.target_space='WORLD';con.owner_space='WORLD'
arm_ik.mute=False
hand.constraints[0].mute=False
rot_limit(part(side+'Arm'),95)
fore.ik_stretch=0
# The calibrated pole determines the bend plane. Forearm pronation is keyed on
# an additional swing-twist control below, rather than twisting the wrist alone.
scene['requested_model']='gpt-6.2-astra'
scene['task_name']=role+' '+clip+' seated cycle'
act=bpy.data.actions.new(clip)
rig.animation_data_create();rig.animation_data.action=act
act.use_fake_user=True

# Spoon rim points in native actor space and heading angles. The movement
# sweeps across the food, then up and inward to the lips before a softer return.
# Each row is a native Blender control pose, not a matrix optimization result.
keys=[
 (1, (.062,.762,.480),-48,-34,3),
 (8, (.047,.736,.487),-50,-43,2),
 (15,(.022,.725,.498),-49,-49,0),
 (22,(.033,.808,.504),-60,-29,0),
 (31,(.033,.883,.492),-81,2,1),
 (39,(.035,.968,.462),-96,16,2),
 (46,None,-94,21,2),
 (51,None,-94,21,2),
 (59,(.047,.959,.465),-94,13,2),
 (69,(.058,.860,.497),-82,-8,0),
 (80,(.075,.793,.499),-59,-27,1),
 (86,(.067,.772,.489),-52,-30,2),
 (91,(.062,.762,.480),-48,-34,3),
]

def utensil_rotation(yaw,pitch,bank):
    return Quaternion((0,1,0),rad(yaw))@Quaternion((1,0,0),rad(-pitch))@Quaternion((0,0,1),rad(bank))

def key_goals():
    for f,pos,heading,pitch,bank in keys:
        phase=(f-1)/90
        # Existing V4 includes sitting down and rising. Sample the settled
        # interval only. Idle arm and both legs preserve this approved posture.
        st=duration*(.36+.14*(1-math.cos(phase*2*math.pi))*.5)
        lc=src.sample(r,base,duration*phase if role=='utSerf' else st)
        
        fk_pose(lc,f)
        scene.frame_set(f);update()
        lip=lip_position()
        p=Vector(pos) if pos else lip+Vector((0,.0,.012+(0 if f==46 else .002)))
        if pos:
            p.x*=sign
            lift={22:.14,31:.45,39:.78,59:.77,69:.38,80:.08}.get(f,0)
            p.y+=(lip.y-1.03)*lift
            p.z+=(lip.z-.37)*lift
        key_idle(lc,f)
        adjust=-30.0*{1:.4,8:.8,15:1,22:.65,80:.25,86:.4,91:.4}.get(f,0)
        q=utensil_rotation(sign*(heading+adjust),pitch,sign*(bank+bank_adjust))
        origin=p-q@edge
        m=C@Matrix.LocRotScale(origin,q,None)@ci
        desired=m@spoon_in_hand.inverted()
        key(src.ctrl(side+' wrist'),desired,f)
        # Low and beside the rib cage. Wrist remains in front of this elbow.
        upper=Vector(r.world(lc)[r.ix[side+'Arm'],:3,3])
        arm_length=(fore.bone.head_local-hand.bone.head_local).length+(fore.bone.head_local-part(side+'Arm').bone.head_local).length
        pole=Vector((sign*.32,-.20,-.58))*arm_length
        lifted={31:.6,39:.9,46:1.0,51:1.0,59:.9,69:.5}.get(f,0)
        wrist=ci.to_3x3()@desired.translation
        fore_rest=hand.bone.head_local-fore.bone.head_local
        fore_neutral=ci.to_3x3()@(desired.to_quaternion()@hand.bone.matrix_local.to_quaternion().inverted()@fore_rest)
        reach=(wrist-upper).normalized()
        natural=-fore_neutral+reach*reach.dot(fore_neutral)
        artistic=pole.lerp(Vector((sign*.16,-.68,-.23))*arm_length,lifted)
        artistic=(artistic-reach*artistic.dot(reach)).normalized()
        bend=natural.normalized().lerp(artistic,.22).normalized()
        elbow=upper+bend*arm_length
        key(src.ctrl(side+' elbow'),Matrix.Translation(C3@elbow),f)
    for fc in act.fcurves:
        for k in fc.keyframe_points:
            k.interpolation='BEZIER';k.handle_left_type=k.handle_right_type='AUTO_CLAMPED'

def key_idle(lc,frame):
    """Place the inactive hand down the outside of this character's thigh."""
    w=r.world(lc)
    anatomy=lambda name:part(name).bone.head_local.copy()
    palm_frame,_=hand_frame(anatomy,idle,'')
    # Reference basis columns are longitudinal, radial and normal.
    normal=palm_frame.col[2]
    long=palm_frame.col[0]
    # Orient the palmar side toward the thigh, with fingertips down/forward.
    inward=C3@Vector((sign,-.12,.04)).normalized()
    direction=C3@Vector((-.08*sign,-.91,.40)).normalized()
    rotation=long.rotation_difference(direction)
    projected=inward-direction*inward.dot(direction)
    current=rotation@normal
    current=(current-direction*current.dot(direction)).normalized()
    projected.normalize()
    twist=math.atan2(direction.dot(current.cross(projected)),current.dot(projected))
    orient=Quaternion(direction,twist)@rotation@part(idle+'Hand').bone.matrix_local.to_quaternion()
    shoulder=Vector(w[r.ix[idle+'Arm'],:3,3])
    hip=Vector(w[r.ix[idle+'UpLeg'],:3,3])
    knee=Vector(w[r.ix[idle+'Leg'],:3,3])
    # Ray at the thigh surface in the seated mesh, filtered by original body
    # weights, includes trousers and aprons. Wrist sits beside the hit.
    focus=hip.lerp(knee,.20)
    focus.z=min(focus.z,.20)
    # Original forearm and hand are outside this labelled triangle set.
    from mathutils.bvhtree import BVHTree
    if not hasattr(key_idle,'polys'):
        joints=[r.ix[n] for n in (idle+'UpLeg',idle+'Leg','Hips')]
        weights=(r.weights*np.isin(r.joints,joints)).sum(axis=1)
        key_idle.polys=[list(p.vertices) for p in body.data.polygons if sum(weights[i] for i in p.vertices)>1.35]
    verts=[v.co for v in evaluated(body).data.vertices]
    tree=BVHTree.FromPolygons(verts,key_idle.polys,all_triangles=True)
    hit=tree.ray_cast(C3@Vector((-sign*.75,focus.y,focus.z)),C3@Vector((sign,0,0)),.9)[0]
    surface=(ci.to_3x3()@hit).x if hit is not None else hip.x-sign*.10
    wrist=Vector((surface-sign*.027,focus.y+.076,focus.z-.043))
    key(src.ctrl(idle+' wrist'),Matrix.LocRotScale(C3@wrist,orient,None),frame)
    key(src.ctrl(idle+' elbow'),Matrix.Translation(C3@(shoulder+Vector((-sign*.21,-.28,-.23)))),frame)
    for digit,angle in [('Index',6),('Middle',8),('Ring',12),('Pinky',16)]:
        for j in (1,2,3):
            pb=part(idle+'Hand'+digit+str(j))
            local=pb.bone.matrix_local.to_3x3().inverted()@normal
            pb.rotation_quaternion=Quaternion(Vector((0,1,0)).cross(local).normalized(),rad(angle))

key_goals()

# Preserve the elbow-to-wrist direction, sharing pronation with the forearm.
# X is the transverse forearm reference in the original Blender rest frame.
def build_arm(side):
    fore=part(side+'ForeArm')
    arm_ik=src.iks[side+'arm']
    fore_j=r.ix[side+'ForeArm'];hand_j=r.ix[side+'Hand']
    roll_ref=B[hand_j].to_3x3().inverted() @ B[fore_j].to_3x3().col[0]
    roll_goal=new_empty('Arm | forearm roll reference')
    roll_goal.parent=rig;roll_goal.parent_type='BONE';roll_goal.parent_bone=src.ctrl(side+' wrist').name
    roll_goal.location=roll_ref*1.8-Vector((0,src.ctrl(side+' wrist').length,0))
    roll=fore.constraints.new('LOCKED_TRACK');roll.name='Pronation | preserve forearm length and bend plane'
    roll.target=roll_goal;roll.track_axis='TRACK_X';roll.lock_axis='LOCK_Y';roll.influence=1.0
    
    # Blender runs IK after the owner's other constraints. Solve the two-link arm
    # on identical nondeforming mechanism bones so that axial roll genuinely acts
    # AFTER the elbow/wrist positions have been solved on the deform chain.
    pole_angle=arm_ik.pole_angle
    fore.constraints.remove(arm_ik)
    bpy.context.view_layer.objects.active=rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    edit=rig.data.edit_bones
    parent=edit[r.names[r.ix[side+'Shoulder']]]
    for suffix in ('Arm','ForeArm'):
        original=edit[r.names[r.ix[side+suffix]]]
        mech=edit.new('Mechanism | '+side+suffix)
        mech.head=original.head.copy();mech.tail=original.tail.copy();mech.roll=original.roll
        mech.parent=parent;mech.use_deform=False;parent=mech
    bpy.ops.object.mode_set(mode='OBJECT')
    upper_mech=rig.pose.bones['Mechanism | '+side+'Arm'];lower_mech=rig.pose.bones['Mechanism | '+side+'ForeArm']
    rot_limit(upper_mech,95);lower_mech.ik_stretch=0
    arm_ik=lower_mech.constraints.new('IK');arm_ik.name='Solve shoulder and elbow to wrist • fixed lengths'
    arm_ik.target=rig;arm_ik.subtarget=src.ctrl(side+' wrist').name
    arm_ik.pole_target=rig;arm_ik.pole_subtarget=src.ctrl(side+' elbow').name
    arm_ik.pole_angle=pole_angle;arm_ik.use_stretch=False;arm_ik.chain_count=2;arm_ik.iterations=160
    for suffix in ('Arm','ForeArm'):
        b=part(side+suffix);c=b.constraints.new('COPY_TRANSFORMS')
        c.name='Evaluated two-link arm';c.target=rig;c.subtarget='Mechanism | '+side+suffix
        c.owner_space=c.target_space='POSE'
        b.constraints.move(len(b.constraints)-1,0)
    # Balance the proximal twist against the wrist controller while leaving the
    # anatomical elbow position and the non-deforming IK solution untouched.
    upper=part(side+'Arm')
    reference=new_empty(side+' | upper arm roll reference')
    reference.parent=rig;reference.parent_type='BONE';reference.parent_bone=src.ctrl(side+' wrist').name
    ref=B[hand_j].to_3x3().inverted()@B[r.ix[side+'Arm']].to_3x3().col[0]
    reference.location=ref*1.8-Vector((0,src.ctrl(side+' wrist').length,0))
    twist=upper.constraints.new('LOCKED_TRACK')
    twist.name='Share rotation through upper arm and elbow'
    twist.target=reference;twist.track_axis='TRACK_X';twist.lock_axis='LOCK_Y'
    twist.influence=float(os.environ.get('DINER_UPPER_ROLL',settings.get('upperRoll',.5)))
    trim=new_empty(side+' | forearm axial fine control')
    trim.rotation_mode='XYZ'
    trim_con=fore.constraints.new('COPY_ROTATION')
    trim_con.name='Fine rotation about forearm anatomical axis'
    trim_con.target=trim;trim_con.owner_space=trim_con.target_space='LOCAL'
    trim_con.use_x=False;trim_con.use_y=True;trim_con.use_z=False;trim_con.mix_mode='AFTER'
    update()
    
    

build_arm(side)
build_arm(idle)

def point_at(obj,focus):
    obj.rotation_euler=(focus-obj.location).to_track_quat('-Z','Y').to_euler()

def stage():
    scene.render.engine='CYCLES'
    scene.render.use_persistent_data=True
    scene.cycles.samples=5
    scene.cycles.use_denoising=False
    scene.render.image_settings.file_format='JPEG'
    scene.render.image_settings.quality=94
    scene.render.resolution_percentage=62
    scene.view_settings.view_transform='AgX'
    world=scene.world.node_tree.nodes['Background']
    world.inputs[0].default_value=(.38,.40,.44,1)
    world.inputs[1].default_value=.72
    for name,loc,power,size in [('Left window',(-2,-3,4),260,3),('Fill',(3,-1.2,2.2),160,2.5),('Soft rim',(0,2,3),130,2.5)]:
        light=bpy.data.lights.new(name,'AREA');light.energy=power;light.size=size
        ob=bpy.data.objects.new(name,light);scene.collection.objects.link(ob)
        ob.location=loc;point_at(ob,Vector((0,-.30,.85)))
    data=bpy.data.cameras.new('Review');data.type='ORTHO'
    cam=bpy.data.objects.new('Review',data);scene.collection.objects.link(cam)
    scene.camera=cam

def view(name,ray,center,size,dims):
    cam=scene.camera;cam.location=center+Vector(ray).normalized()*4
    point_at(cam,center);cam.data.ortho_scale=size
    scene.render.resolution_x,scene.render.resolution_y=dims
    scene.render.filepath=str(project/(name+'.jpg'))
    bpy.ops.render.render(write_still=True)

def inspect():
    rows=[]
    for frame in (1,8,15,22,31,39,46,51,59,69,80,86,91):
        scene.frame_set(frame);update()
        sp=evaluated(spoon).matrix_world
        true_edge=sp@(C3@edge)
        p=lip_position()
        sk=evaluated(rig).pose.bones
        vals={}
        for n in (side+'Arm',side+'ForeArm',side+'Hand'):
            b=sk[part(n).name]
            vals[n]=list(ci.to_3x3()@b.head)
        fk=sk[fore.name]; hk=sk[hand.name]
        vals['wristBend']=math.degrees((hk.head-fk.head).angle(sk[part(side+'HandMiddle1').name].head-hk.head))
        vals['wristTargetErrorM']=(sk[hand.name].head-sk[src.ctrl(side+' wrist').name].head).length
        vals['rim']=list(ci.to_3x3()@true_edge);vals['lip']=list(p)
        for name in ('thumbPad','indexPad','middleRadial','palm','dorsum'):
            point,normal=skin_point(name)
            l=sp.inverted()@point
            hit,closest,_,_=spoon.closest_point_on_mesh(l)
            vals[name]={'gapMM':1000*(l-closest).length,'spoonLocal':list(ci.to_3x3()@l)}
        p1,n1=skin_point('thumbPad');p2,n2=skin_point('indexPad')
        axis=(p2-p1).normalized()
        vals['thumbNormalIntoGap']=n1.dot(axis)
        vals['indexNormalIntoGap']=n2.dot(-axis)
        vals['opposingNormals']=n1.dot(n2)
        vals['frame']=frame;rows.append(vals)
    (project/'pose-check.json').write_text(json.dumps(rows,indent=2)+'\n')

def review():
    scene.frame_set(31);update()
    aim=Vector((0,-.30,.76))
    view('front',(-sign*.11,-1,.18),aim,1.68,(630,700))
    view('side',(-sign,-.15,.12),aim,1.68,(630,700))
    for f,n in [(15,'scoop'),(46,'taste'),(69,'return')]:
        scene.frame_set(f);update()
        view(n,(-sign*.74,-1,.31),Vector((0,-.32,.91)),1.10,(710,650))

if os.environ.get('DINING_EXPORT') or os.environ.get('DINER_STUDY_GUIDE'):
    if os.environ.get('DINER_FIT','1')=='1':
        from fit_route import fit
        if os.environ.get('DINER_GLOBAL_GUIDE'):
            from guide import guide
            from idle_fix import relax
            guide(globals());relax(globals())
        else:
            fit(globals())
        from mouth_fix import touch
        if not os.environ.get('DINER_STUDY_GUIDE'):touch(globals())
        if os.environ.get('DINER_GLOBAL_GUIDE') and not os.environ.get('DINER_STUDY_GUIDE'):
            from smooth import continuous
            from clear_smooth import adjust
            continuous(globals());adjust(globals())
            if os.environ.get('DINER_EXACT_FOREARM'):
                from neutral_contact import solve
                solve(globals())
    else:
        from clearance import adjust
        adjust(globals())
stage()
inspect()

if os.environ.get('DINING_REVIEW'):
    review()
if os.environ.get('DINING_EXPORT') or os.environ.get('DINING_GEOMETRY') or os.environ.get('DINER_STUDY_GUIDE'):
    from inspect_cycle import inspect as inspect_geometry
    inspect_geometry(globals())

def hand_review():
    import bmesh
    scene.frame_set(31);update()
    deps=bpy.context.evaluated_depsgraph_get();ev=evaluated(body)
    me=bpy.data.meshes.new_from_object(ev,preserve_all_data_layers=True,depsgraph=deps)
    study=bpy.data.objects.new('Temporary evaluated right hand',me);scene.collection.objects.link(study)
    include={g.index for g in body.vertex_groups if g.name.endswith(side+'ForeArm') or side+'Hand' in g.name}
    drop=[p.index for p in me.polygons if sum(g.weight for i in p.vertices for g in body.data.vertices[i].groups if g.group in include)<1.4]
    bm=bmesh.new();bm.from_mesh(me);bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm,geom=[bm.faces[i] for i in drop],context='FACES');bm.to_mesh(me);bm.free()
    others=[o for o in scene.objects if o.type=='MESH' and o not in (spoon,study) and not o.hide_render]
    for ob in others:ob.hide_render=True
    _,n=skin_point('palm');ax=(part(side+'HandIndex1').head-part(side+'HandPinky1').head).normalized()
    sp=evaluated(spoon).matrix_world
    focal=(skin_point('indexPad')[0]+skin_point('thumbPad')[0])*.30+(sp@(C3@edge))*.28+hand.head*.12
    for name,ray in [('hand-palm',n+ax*.52),('hand-back',-n+ax*.28),('hand-profile',ax-n*.35)]:
        view(name,ray,focal,.335,(720,580))
    for ob in others:ob.hide_render=False
    bpy.data.objects.remove(study,do_unlink=True);bpy.data.meshes.remove(me)

if os.environ.get('DINING_HANDS'):
    hand_review()

def save_stage(destination):
    scene.frame_set(31);update()
    cam=scene.camera
    focus=Vector((0,-.27,.77));cam.location=focus+Vector((-.8,-1,.35)).normalized()*4
    point_at(cam,focus);cam.data.ortho_scale=1.72
    scene.render.resolution_x=800;scene.render.resolution_y=780
    for a in bpy.context.screen.areas:
        if a.type=='VIEW_3D':a.spaces.active.region_3d.view_perspective='CAMERA'
    for f,n in [(1,'Begin scoop'),(15,'Gather food'),(31,'Lift'),(46,'At lips'),(69,'Lower'),(91,'Loop seam')]:
        scene.timeline_markers.new(n,frame=f)
    for o in scene.objects:o.select_set(False)
    rig.select_set(True);bpy.context.view_layer.objects.active=rig
    # Keep the original high-resolution maps accessible in the shared project
    # without duplicating every Inn texture in each editable review.
    for im in bpy.data.images:
        if not im.filepath:continue
        real=Path(bpy.path.abspath(im.filepath,library=im.library))
        if not real.is_file():raise FileNotFoundError(real)
        im.filepath='//'+os.path.relpath(real,destination.parent)
    bpy.ops.wm.save_as_mainfile(filepath=str(destination),compress=True,relative_remap=False)


def bake():
    from scipy.spatial.transform import Rotation as R
    from mathutils import Quaternion
    dst=out/role/(clip+'.ani')
    dst.parent.mkdir(exist_ok=True,parents=True)
    times=np.linspace(0,6,181)
    world=[]
    prop_frames=[]
    for t in times:
        frame=1+t*fps
        scene.frame_set(int(frame),subframe=frame%1);update()
        ev=evaluated(rig)
        pose=np.stack([np.array(ev.pose.bones[n].matrix) for n in r.names])
        world.append(src.CI@pose@src.Bi@src.C@src.bind)
        prop_frames.append(np.array(ci@evaluated(spoon).matrix_world@C))
    world=np.asarray(world)
    local=np.linalg.inv(world[:,r.parents])@world
    local[:,0]=world[:,0]
    fixed=[i for i,n in enumerate(r.names) if i and 'Socket' not in n]
    bone_error=np.linalg.norm(local[:,:,:,3][:,fixed,:3]-r.base[fixed,:3,3],axis=-1).max()
    assert bone_error < .0001, bone_error
    src.write_animation(dst,6,times,{name:(3,local[:,i]) for i,name in enumerate(r.names)})
    readback=src.animation(dst)[1]
    worlds=np.stack([r.world(src.sample(r,readback,t)) for t in times])
    socket_track=worlds[:,socket_j]
    rot=R.from_matrix(socket_track[:,:3,:3]) * R.from_euler('x',90,degrees=True)
    observed=socket_track[:,:3,3]-rot.apply(props['grip'])
    prop_frames=np.array(prop_frames)
    pos_err=np.max(np.linalg.norm(observed-prop_frames[:,:3,3],axis=1))
    ang_err=np.rad2deg((rot.inv()*R.from_matrix(prop_frames[:,:3,:3])).magnitude()).max()
    assert pos_err<.0001 and ang_err<.005, (pos_err,ang_err)
    ov=src.Overview(SimpleNamespace(r=r),src.D)
    phases=old['phases']
    fars=[]
    for u in phases:
        w=r.world(src.sample(r,readback,6*u))
        fars.append(ov.write(dst.parent/(clip+'-%03d.mdl'%round(100*u)),w))
    mark=json.loads((project/'pose-check.json').read_text())[6]
    def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
    e={'file':str(dst.relative_to(assets)),'animationSHA256':sha(dst),
       'modelSHA256':sha(assets/src.D['model']),'model':src.D['model'],'baseModelSHA256':sha(assets/src.BASE_MODEL),'baseModel':src.BASE_MODEL,'sourceSHA256':sha(assets/old['file']),
       'bodyBaseline':{'file':baseline['file'],'sourcePhaseRange':[0,1] if role=='utSerf' else [.36,.50],'pelvisOffsetNative':[0,0,0]},'fullBody':True,'duration':6,'contact':3,'mouthPhase':.5,'seatedLoop':True,
       'attachPhase':0,'detachPhase':1,'supportHeight':.36,'socket':socket,
       'prop':'tableSpoon','propGrip':props['grip'],'propScale':[1,1,1],
       'phases':phases,'frames':fars,'placement':old['placement'],
       'mouth':{'lipTargetNative':mark['lip'],'propEdgeLocal':list(edge),'spoonBowlEdgeTargetNative':mark['rim']},
       'service':{'hand':side,'socket':socket,'prop':'tableSpoon','propGrip':props['grip'],
                  'matchingSeats':old['service']['matchingSeats'],'parkOrigin':old['service']['parkOrigin'],'parkRotationXYZW':[0,0,0,1],
                  'attachPhase':0,'detachPhase':1,'sipPhase':.5,'rigidPalm':True,'rimMarkLocal':list(edge),
                  'gripMarkLocal':[0,.010,station_z]}}
    (project/'entry.json').write_text(json.dumps(e,separators=(',',':'))+'\n')
    metrics={'originalDeformBones':len(r.names),'samples':len(times),'durationSeconds':6,
             'nativeRestLengthErrorMM':1000*float(bone_error),'readbackSpoonOriginErrorMM':1000*float(pos_err),
             'readbackSpoonAngleErrorDeg':float(ang_err),'readbackSeamHeadMM':1000*float(np.linalg.norm(worlds[0,:,:3,3]-worlds[-1,:,:3,3],axis=1).max()),
             'readbackSeamAngleDeg':float(np.rad2deg((R.from_matrix(worlds[0,:,:3,:3]).inv()*R.from_matrix(worlds[-1,:,:3,:3])).magnitude()).max()),
             'sourceModel':str(src.D['model']),'sourceModelSHA256':e['modelSHA256'],'animationSHA256':sha(dst),
             'originalV4IndexSHA256':sha(bank),'runtimeIndexSHA256':sha(bank)}
    (project/'bake-check.json').write_text(json.dumps(metrics,indent=2)+'\n')
    save_stage(project/'cycle.blend')
    print('EXPORTED',metrics,flush=True)
if os.environ.get('DINING_EXPORT'):
    bake()

if os.environ.get('DINING_STAGE'):
    save_stage(project/'cycle.blend')
