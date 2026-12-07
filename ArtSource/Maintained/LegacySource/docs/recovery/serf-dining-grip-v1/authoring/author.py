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
import rig as src

rig,body,scene=src.rig,src.body,src.scene
rig.name='utSerf | editable dining rig'
body.name='utSerf | original weighted skin'
r=src.r
assets=src.ASSETS
out=assets/'tripo-cast-v1/serf-dining-grip-v1'
v4=assets/'tripo-cast-v1/playtest-blender-v2/dining-spoon-v4/actions.json'
old=json.loads(v4.read_text())['utSerf']['dine']
base=src.animation(assets/old['file'])[1]
props=src.PROPS['tableSpoon']
landmarks=json.loads((SOURCES/'dining-spoon-v4/hand-calibration/right-surface-patches.json').read_text())['surfacePatches']
mouth=json.loads((SOURCES/'dining-b/faces/utSerf.json').read_text())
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
        s=name.split(':')[-1]
        if s.startswith('RightHand') or s in ('RightArm','RightForeArm','ToolSocketR'):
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

sys.path.insert(0,str(HERE))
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
# Restore the original multi-map game materials from the V4 reference scene.
with bpy.data.libraries.load(str(SOURCES/'dining-spoon-v4/body-clearance/utSerf-dine.blend'),link=False) as (avail,lib):
    names=list(src.D['materials'])+list(props['materials'])
    lib.materials=[n for n in names if n in avail.materials]
for ob,labels in [(body,src.D['materials']),(spoon,props['materials'])]:
    for slot,label in enumerate(labels):
        if bpy.data.materials.get(label):ob.data.materials[slot]=bpy.data.materials[label]

# Active right arm gets IK. Approved sitting legs and inactive arm use original
# V4 pose curves. Leave no interactive IK on those unanimated sides.
for side in ('Left','Right'):
    for suffix in ('Leg','Foot'):
        for con in list(part(side+suffix).constraints):part(side+suffix).constraints.remove(con)
    if side=='Left':
        for suffix in ('ForeArm','Hand'):
            for con in list(part(side+suffix).constraints):part(side+suffix).constraints.remove(con)
fore=part('RightForeArm')
hand=part('RightHand')
arm_ik=fore.constraints[0]
arm_ik.iterations=160
arm_ik.mute=True
hand.constraints[0].mute=True
update()

def flex(name,normal,degrees):
    b=part('RightHand'+name)
    n=b.bone.matrix_local.to_3x3().inverted()@normal
    axis=Vector((0,1,0)).cross(n).normalized()
    b.rotation_mode='QUATERNION'
    b.rotation_quaternion=Quaternion(axis,rad(degrees))

# Gentle cascade, with progressively greater flexion away from the index.
palm,palm_n=skin_point('palm',True)
for digit,angles in {'Index':(33,42,17),'Middle':(36,44,17),'Ring':(52,58,24),'Pinky':(58,60,25)}.items():
    for phalanx,angle in enumerate(angles,1):flex(digit+str(phalanx),palm_n,angle)
for name,angle in [('Ring',5),('Pinky',9)]:
    knuckle=part('RightHand'+name+'1')
    inward=part('RightHandMiddle1').bone.head_local-knuckle.bone.head_local
    local=knuckle.bone.matrix_local.to_3x3().inverted()@inward.normalized()
    knuckle.rotation_quaternion=Quaternion(Vector((0,1,0)).cross(local).normalized(),rad(angle))@knuckle.rotation_quaternion
for phalanx,angles in enumerate([(-14,8,24),(-3,4,6),(0,0,8)],1):
    b=part('RightHandThumb'+str(phalanx))
    from mathutils import Euler
    b.rotation_quaternion=Euler(tuple(rad(x) for x in angles),'XYZ').to_quaternion()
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
eff.parent=rig.data.edit_bones[r.names[r.ix['RightHandThumb3']]]
eff.use_deform=False
ee=rig.data.edit_bones.new('Grip | index pulp')
ee.head=index0-ix_n0*.012;ee.tail=index0
ee.parent=rig.data.edit_bones[r.names[r.ix['RightHandIndex3']]]
ee.use_deform=False
me=rig.data.edit_bones.new('Grip | middle bearing')
me.head=mid0-mid_n0*.012;me.tail=mid0
me.parent=rig.data.edit_bones[r.names[r.ix['RightHandMiddle3']]]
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
grip_roll=rad(-95)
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
for i,a in enumerate((25,18,12),1):rot_limit(part('RightHandIndex'+str(i)),a)
update()
thumb,thumb_n=skin_point('thumbPad');index,index_n=skin_point('indexPad')
print('CALIBRATION', (thumb-index).length,thumb_n.dot((index-thumb).normalized()), index_n.dot((thumb-index).normalized()),thumb_n.dot(index_n))
pinch=(thumb+index)*.5
# The bowl projects beyond the fingertips; the tail lies back toward the web
# of the first two digits. Plane normal interpolates the two actual pad normals.
up=(thumb-index).normalized()
web=(part('RightHandIndex1').head+part('RightHandThumb2').head)*.5
forward=pinch-web
forward=(forward-up*forward.dot(up)).normalized()
local_y=-forward
local_x=local_y.cross(up).normalized()
grip_basis=Matrix((local_x,local_y,up)).transposed()
grip_basis=grip_basis@Matrix.Rotation(rad(-95),3,'Y')
spoon_pose=grip_basis.to_4x4()
spoon_pose.translation=pinch-grip_basis@((top+bottom)*.5)
spoon_in_hand=hand.matrix.inverted()@spoon_pose
# The radial surface of the third finger supports the next section of the
# handle, farther from the bowl than the pinch. Use the near face on the real
# shaft at this specific longitudinal station.
middle_bone=rig.pose.bones['Grip | middle bearing']
middle_bone.lock_ik_x=middle_bone.lock_ik_y=middle_bone.lock_ik_z=True
mp,mn=skin_point('middleRadial')
near=spoon_pose.inverted()@mp
cross_center=C3@Vector((0,.010,-.079))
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
for joint,angle in enumerate((26,15,10),1):rot_limit(part('RightHandMiddle'+str(joint)),angle)
update()
for _ in range(3):
    delta=mp_goal-skin_point('middleRadial')[0]
    if delta.length<.0006:break
    middle_goal.location+=delta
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
socket_j=r.ix['ToolSocketR']
attachment=new_empty('Game | ToolSocketR in original native basis')
attachment.parent=spoon
native_correction=Matrix.Rotation(rad(-90),4,'X')
attachment.matrix_basis=C@Matrix.Translation(Vector(props['grip']))@native_correction@bind[socket_j].inverted()@ci@B[socket_j]
con=part('ToolSocketR').constraints.new('COPY_TRANSFORMS')
con.name='Native socket follows spoon grip'
con.target=attachment;con.target_space='WORLD';con.owner_space='WORLD'
arm_ik.mute=False
hand.constraints[0].mute=False
rot_limit(part('RightArm'),95)
fore.ik_stretch=0
# The calibrated pole determines the bend plane. Forearm pronation is keyed on
# an additional swing-twist control below, rather than twisting the wrist alone.
scene['requested_model']='gpt-6.2-astra'
scene['task_name']='carrier_grip_blender_v1 / reassigned to utSerf right-hand dining'
act=bpy.data.actions.new('dine')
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
        st=.68+.12*(1-math.cos(phase*2*math.pi))*.5
        lc=src.sample(r,base,st)
        lc[r.ix['Hips'],2,3]-=.108
        fk_pose(lc,f)
        scene.frame_set(f);update()
        lip=lip_position()
        p=Vector(pos) if pos else lip+Vector((0,.0,.016+(0 if f==46 else .002)))
        adjust=-30.0*{1:.4,8:.8,15:1,22:.65,80:.25,86:.4,91:.4}.get(f,0)
        q=utensil_rotation(heading+adjust,pitch,bank)
        origin=p-q@edge
        m=C@Matrix.LocRotScale(origin,q,None)@ci
        desired=m@spoon_in_hand.inverted()
        key(src.ctrl('Right wrist'),desired,f)
        # Low and beside the rib cage. Wrist remains in front of this elbow.
        upper=Vector(r.world(lc)[r.ix['RightArm'],:3,3])
        pole=Vector((.17,-.05,-.34))
        lifted={31:.6,39:.9,46:1.0,51:1.0,59:.9,69:.5}.get(f,0)
        elbow=upper+pole.lerp(Vector((.085,-.33,-.13)),lifted)
        key(src.ctrl('Right elbow'),Matrix.Translation(C3@elbow),f)
    for fc in act.fcurves:
        for k in fc.keyframe_points:
            k.interpolation='BEZIER';k.handle_left_type=k.handle_right_type='AUTO_CLAMPED'

key_goals()

# Preserve the elbow-to-wrist direction, sharing pronation with the forearm.
# X is the transverse forearm reference in the original Blender rest frame.
fore_j=r.ix['RightForeArm'];hand_j=r.ix['RightHand']
roll_ref=B[hand_j].to_3x3().inverted() @ B[fore_j].to_3x3().col[0]
roll_goal=new_empty('Arm | forearm roll reference')
roll_goal.parent=rig;roll_goal.parent_type='BONE';roll_goal.parent_bone=src.ctrl('Right wrist').name
roll_goal.location=roll_ref*1.8-Vector((0,src.ctrl('Right wrist').length,0))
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
parent=edit[r.names[r.ix['RightShoulder']]]
for suffix in ('Arm','ForeArm'):
    original=edit[r.names[r.ix['Right'+suffix]]]
    mech=edit.new('Mechanism | '+suffix)
    mech.head=original.head.copy();mech.tail=original.tail.copy();mech.roll=original.roll
    mech.parent=parent;mech.use_deform=False;parent=mech
bpy.ops.object.mode_set(mode='OBJECT')
upper_mech=rig.pose.bones['Mechanism | Arm'];lower_mech=rig.pose.bones['Mechanism | ForeArm']
rot_limit(upper_mech,95);lower_mech.ik_stretch=0
arm_ik=lower_mech.constraints.new('IK');arm_ik.name='Solve shoulder and elbow to wrist • fixed lengths'
arm_ik.target=rig;arm_ik.subtarget=src.ctrl('Right wrist').name
arm_ik.pole_target=rig;arm_ik.pole_subtarget=src.ctrl('Right elbow').name
arm_ik.pole_angle=pole_angle;arm_ik.use_stretch=False;arm_ik.chain_count=2;arm_ik.iterations=160
for suffix in ('Arm','ForeArm'):
    b=part('Right'+suffix);c=b.constraints.new('COPY_TRANSFORMS')
    c.name='Evaluated two-link arm';c.target=rig;c.subtarget='Mechanism | '+suffix
    c.owner_space=c.target_space='POSE'
    b.constraints.move(len(b.constraints)-1,0)
update()

def point_at(obj,focus):
    obj.rotation_euler=(focus-obj.location).to_track_quat('-Z','Y').to_euler()

def stage():
    scene.render.engine='CYCLES'
    scene.cycles.samples=24
    scene.cycles.use_denoising=False
    scene.render.image_settings.file_format='JPEG'
    scene.render.image_settings.quality=94
    scene.render.resolution_percentage=100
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
    scene.render.filepath=str(HERE/(os.getenv('REVIEW_PREFIX','study-02-')+name+'.jpg'))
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
        for n in ('RightArm','RightForeArm','RightHand'):
            b=sk[part(n).name]
            vals[n]=list(ci.to_3x3()@b.head)
        fk=sk[fore.name]; hk=sk[hand.name]
        vals['wristBend']=math.degrees((hk.head-fk.head).angle(sk[part('RightHandMiddle1').name].head-hk.head))
        vals['wristTargetErrorM']=(sk[hand.name].head-sk[src.ctrl('Right wrist').name].head).length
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
    (HERE/'pose-check.json').write_text(json.dumps(rows,indent=2)+'\n')

def review():
    scene.frame_set(31);update()
    aim=Vector((0,-.30,.76))
    view('front',(0,-1,.14),aim,1.68,(630,700))
    view('side',(-1,-.15,.12),aim,1.68,(630,700))
    view('table',(-.92,-1,.42),aim,1.73,(760,740))
    pts=[skin_point(n)[0] for n in ('thumbPad','indexPad','palm')]
    sp=evaluated(spoon).matrix_world
    focus=.58*((pts[0]+pts[1])*.5)+.30*(sp@(C3@edge))+.12*pts[2]
    view('grip',(-.32,-1,.69),focus,.345,(800,620))
    view('grip-side',(1,-.25,.37),focus,.345,(800,620))
    for f,n in [(15,'scoop'),(46,'taste'),(69,'return')]:
        scene.frame_set(f);update()
        view(n,(-.74,-1,.31),Vector((0,-.32,.91)),1.10,(710,650))

def pose_four():
    scene.frame_set(31);update()
    # Same camera ray as the user's screenshot and its matching native face.
    ray=(-1,-.15,.12)
    view('side',ray,Vector((0,-.30,.76)),1.68,(630,700))
    ev=evaluated(body)
    ob=ev.data.vertices
    center=(ob[402].co+ob[394].co+ob[4849].co)/3
    view('forearm',ray,center,.24,(680,480))

stage()
inspect()
if os.environ.get('DINING_POSE4'):pose_four()
if os.environ.get('DINING_REVIEW'):
    review()
if os.environ.get('DINING_AUDIT'):
    from audit import scan
    scan(globals())

def hand_review():
    import bmesh
    scene.frame_set(31);update()
    deps=bpy.context.evaluated_depsgraph_get();ev=evaluated(body)
    me=bpy.data.meshes.new_from_object(ev,preserve_all_data_layers=True,depsgraph=deps)
    study=bpy.data.objects.new('Temporary evaluated right hand',me);scene.collection.objects.link(study)
    include={g.index for g in body.vertex_groups if g.name.endswith('RightForeArm') or 'RightHand' in g.name}
    drop=[p.index for p in me.polygons if sum(g.weight for i in p.vertices for g in body.data.vertices[i].groups if g.group in include)<1.4]
    bm=bmesh.new();bm.from_mesh(me);bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm,geom=[bm.faces[i] for i in drop],context='FACES');bm.to_mesh(me);bm.free()
    others=[o for o in scene.objects if o.type=='MESH' and o not in (spoon,study) and not o.hide_render]
    for ob in others:ob.hide_render=True
    _,n=skin_point('palm');ax=(part('RightHandIndex1').head-part('RightHandPinky1').head).normalized()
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
    dst=out/'utSerf/dine.ani'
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
    socket=worlds[:,socket_j]
    rot=R.from_matrix(socket[:,:3,:3]) * R.from_euler('x',90,degrees=True)
    observed=socket[:,:3,3]-rot.apply(props['grip'])
    prop_frames=np.array(prop_frames)
    pos_err=np.max(np.linalg.norm(observed-prop_frames[:,:3,3],axis=1))
    ang_err=np.rad2deg((rot.inv()*R.from_matrix(prop_frames[:,:3,:3])).magnitude()).max()
    assert pos_err<.0001 and ang_err<.005, (pos_err,ang_err)
    ov=src.Overview(SimpleNamespace(r=r),src.D)
    phases=old['phases']
    fars=[]
    for u in phases:
        w=r.world(src.sample(r,readback,6*u))
        fars.append(ov.write(dst.parent/('dine-%03d.mdl'%round(100*u)),w))
    mark=json.loads((HERE/'pose-check.json').read_text())[6]
    def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
    e={'file':str(dst.relative_to(assets)),'animationSHA256':sha(dst),
       'modelSHA256':sha(assets/src.D['model']),'sourceSHA256':sha(assets/old['file']),
       'fullBody':True,'duration':6,'contact':3,'mouthPhase':.5,'seatedLoop':True,
       'attachPhase':0,'detachPhase':1,'supportHeight':.36,'socket':'ToolSocketR',
       'prop':'tableSpoon','propGrip':props['grip'],'propScale':[1,1,1],
       'phases':phases,'frames':fars,'placement':old['placement'],
       'mouth':{'lipTargetNative':mark['lip'],'propEdgeLocal':list(edge),'spoonBowlEdgeTargetNative':mark['rim']},
       'service':{'hand':'Right','socket':'ToolSocketR','prop':'tableSpoon','propGrip':props['grip'],
                  'matchingSeats':[2,4,6],'parkOrigin':old['service']['parkOrigin'],'parkRotationXYZW':[0,0,0,1],
                  'attachPhase':0,'detachPhase':1,'sipPhase':.5,'rigidPalm':True,'rimMarkLocal':list(edge),
                  'gripMarkLocal':[0,.010,station_z]}}
    (out/'actions.json').write_text(json.dumps({'utSerf':{'dine':e}},separators=(',',':'))+'\n')
    metrics={'originalDeformBones':len(r.names),'samples':len(times),'durationSeconds':6,
             'nativeRestLengthErrorMM':1000*float(bone_error),'readbackSpoonOriginErrorMM':1000*float(pos_err),
             'readbackSpoonAngleErrorDeg':float(ang_err),'readbackSeamHeadMM':1000*float(np.linalg.norm(worlds[0,:,:3,3]-worlds[-1,:,:3,3],axis=1).max()),
             'readbackSeamAngleDeg':float(np.rad2deg((R.from_matrix(worlds[0,:,:3,:3]).inv()*R.from_matrix(worlds[-1,:,:3,:3])).magnitude()).max()),
             'sourceModel':str(src.D['model']),'sourceModelSHA256':e['modelSHA256'],'animationSHA256':sha(dst),
             'originalV4IndexSHA256':sha(v4),'runtimeIndexSHA256':sha(v4.parent.parent/'actions.json')}
    (HERE/'bake-check.json').write_text(json.dumps(metrics,indent=2)+'\n')
    save_stage(HERE/'utSerf-dine-final.blend')
    print('EXPORTED',metrics,flush=True)
if os.environ.get('DINING_EXPORT'):
    bake()

if os.environ.get('DINING_STAGE'):
    save_stage(HERE/'utSerf-dine-final.blend')
if os.environ.get('DINING_FOLD'):
    from fold import measure
    for value in map(float,os.getenv('ROLL_INFLUENCES','.78').split(',')):
        roll.influence=value;update()
        rows=measure(globals())
        np.savetxt(HERE/'forearm-inspection/final-cycle.csv' if value==1 else '/tmp/serf-fold-%.2f.csv'%value,rows,delimiter=',',header='frame,496-516,516-591,wristTwist,wristBend')
        print('FOLD',value,'maximum',np.round(abs(rows[:,1:]).max(axis=0),1),'keys',np.round(rows[[0,14,28,42,60,76,90,116,136,158],1:],0).tolist(),flush=True)
