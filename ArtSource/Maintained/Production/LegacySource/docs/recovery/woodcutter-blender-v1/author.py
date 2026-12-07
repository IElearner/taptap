"""Editable woodcutter stage. Run with Blender 4.3 in background from the project root."""
import json
import math
import struct
import sys
from pathlib import Path
from xml.etree import ElementTree as ET

import bpy
import numpy as np
from mathutils import Matrix, Vector, Quaternion
from scipy.spatial.transform import Rotation as R

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/'early-playtest-v1/actor-motion'))
from native_rig import ASSETS, Model, Reader, animation, sample, write_animation
from bake import Overview
OUT=ASSETS/'tripo-cast-v1/woodcutter-blender-v1'
D=json.loads((ASSETS/'tripo-cast-v1/actors.json').read_text())['roles']['utWoodcutter']
PROFILES=json.loads((ASSETS/'tripo-cast-v1/workstation-profiles.json').read_text())
PROPS=PROFILES['props']
r=Model(ASSETS/D['model']);ix=r.ix;bind=np.linalg.inv(r.invbind)
C=np.eye(4);C[:3,:3]=R.from_euler('x',90,degrees=True).as_matrix()@np.diag([-1.,1.,1.])
CI=C.T
I=np.eye(4)
SIDES=('Right','Left')
STRIKE=.58
FIX=R.from_euler('x',90,degrees=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene;scene.render.fps=30
scene.world=bpy.data.worlds.new('Studio');scene.world.use_nodes=True
scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.51,.56,.60,1)
scene.world.node_tree.nodes['Background'].inputs[1].default_value=.37
def v(a):return np.asarray(a,dtype=float)
def unit(a):return a/max(1e-8,np.linalg.norm(a))
def transform(q=None,pos=(0,0,0)):
    a=I.copy();a[:3,3]=pos
    if q is not None:a[:3,:3]=q.as_matrix()
    return a
def vec(x):return Vector(C[:3,:3]@x)
def rgba(mat):
    root=ET.parse(ASSETS/mat).getroot()
    m=bpy.data.materials.new(Path(mat).stem);m.use_nodes=True
    p=m.node_tree.nodes['Principled BSDF']
    tex=root.find("texture[@unit='diffuse']")
    if tex is not None:
        node=m.node_tree.nodes.new('ShaderNodeTexImage')
        node.image=bpy.data.images.load(str(ASSETS/tex.get('name')),check_existing=True)
        m.node_tree.links.new(node.outputs['Color'],p.inputs['Base Color'])
    else:
        attr=root.find("parameter[@name='MatDiffColor']")
        if attr is not None:p.inputs['Base Color'].default_value=[*map(float,attr.get('value').split()[:3]),1]
    p.inputs['Roughness'].default_value=.68
    return m
def mesh(name,path,mats):
    model=Model(ASSETS/path);f=Reader(ASSETS/path)
    f.i=model.start+model.n*model.stride;assert f.take('I')==1
    n,sz=f.take('2I');idx=np.frombuffer(f.buf,'<u'+str(sz),n,f.i);f.i+=n*sz
    faces=[];mid=[]
    for material in range(f.take('I')):
        assert f.take('I')==0 and f.take('I')==1
        _,_,_,_,start,count=f.take('f5I')
        sub=idx[start:start+count].reshape(-1,3)
        faces.extend(sub);mid.extend([material]*len(sub))
    faces=np.asarray(faces);vertices=model.xyz@C[:3,:3].T
    norm=model.field(12,3)
    a,b,c=model.xyz[faces].transpose(1,0,2)
    if np.median((np.cross(b-a,c-a)*norm[faces[:,0]]).sum(1))<0:faces=faces[:,::-1]
    me=bpy.data.meshes.new(name);me.from_pydata(vertices.tolist(),[],faces.tolist());me.update()
    ob=bpy.data.objects.new(name,me);scene.collection.objects.link(ob)
    for material in mats:me.materials.append(rgba(material))
    uv=me.uv_layers.new(name='Original UV');coords=model.field(28,2).copy();coords[:,1]=1-coords[:,1]
    uv.data.foreach_set('uv',coords[faces].astype('f').ravel())
    for polygon,index in zip(me.polygons,mid):polygon.material_index=index;polygon.use_smooth=True
    return ob
body=mesh('Woodcutter | original skinned mesh',D['model'],D['materials'])
def tool(prop):
    spec=PROPS[prop];return mesh(prop,spec['model'],spec.get('materials') or [spec['material']])
axe=tool('axe');log=tool('tripoLog')
arm=bpy.data.armatures.new('Woodcutter | deform + controls');rig=bpy.data.objects.new('Woodcutter rig',arm)
scene.collection.objects.link(rig);bpy.context.view_layer.objects.active=rig;rig.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
for j,name in enumerate(r.names):
    b=arm.edit_bones.new(name);p=bind[j,:3,3];short=name.split(':')[-1]
    children=[i for i,par in enumerate(r.parents) if par==j and i!=j and 'Socket' not in r.names[i]]
    target=next((ix[side+'HandMiddle1'] for side in SIDES if short==side+'Hand'),None)
    if target is None and children:target=children[0]
    delta=bind[target,:3,3]-p if target is not None else bind[j,:3,1]*.035
    if np.linalg.norm(delta)<.002:delta=np.array([0,.035,0])
    b.head=vec(p);b.tail=vec(p+delta)
    if r.parents[j]!=j:b.parent=arm.edit_bones[r.names[r.parents[j]]]
    b.align_roll(vec(bind[j,:3,2]))
control_names=['Axe','Log','Seat']+[side+' '+part for side in SIDES for part in ('wrist','elbow','ankle','knee')]
for name in control_names:
    b=arm.edit_bones.new('CTRL '+name);b.head=(0,0,0);b.tail=(0,.10,0);b.use_deform=False
bpy.ops.object.mode_set(mode='OBJECT')
controls=arm.collections.new('IK and prop controls')
for n in control_names:
    b=arm.bones['CTRL '+n];controls.assign(b);b.color.palette='THEME04'
rig.show_in_front=True;arm.display_type='STICK'
mod=body.modifiers.new('Original skeleton weights','ARMATURE');mod.object=rig;body.parent=rig
for n in r.names:body.vertex_groups.new(name=n)
for i,(weights,joints) in enumerate(zip(r.weights,r.joints)):
    for weight,j in zip(weights,joints):
        if weight>0:body.vertex_groups[int(j)].add([i],float(weight),'REPLACE')
B=np.stack([np.array(arm.bones[n].matrix_local) for n in r.names])
Bi=np.linalg.inv(B)
# Native rest axes and Blender's bone-Y axes differ; these maps are exact inverses.
def editor(j,w):return C@w@r.invbind[j]@CI@B[j]
def native(j,w):return CI@w@Bi[j]@C@bind[j]
def bone(n):return rig.pose.bones[r.names[ix[n]]]
def ctrl(n):return rig.pose.bones['CTRL '+n]
def ik(side,joint,goal,pole):
    c=bone(side+joint).constraints.new('IK');c.name='Two-bone IK | '+side+' '+joint
    c.target=rig;c.subtarget=ctrl(side+' '+goal).name
    c.pole_target=rig;c.pole_subtarget=ctrl(side+' '+pole).name;c.chain_count=2;c.use_stretch=False
    return c
iks={}
for side in SIDES:
    iks[side+'arm']=ik(side,'ForeArm','wrist','elbow')
    iks[side+'leg']=ik(side,'Leg','ankle','knee')
    for end,goal in [('Hand','wrist'),('Foot','ankle')]:
        con=bone(side+end).constraints.new('COPY_ROTATION');con.name='Follow '+goal+' orientation'
        con.target=rig;con.subtarget=ctrl(side+' '+goal).name;con.target_space='POSE';con.owner_space='POSE'
# Object axes use the actor's transformed native coordinate frame in the stage.
for ob,n in [(axe,'Axe'),(log,'Log')]:
    con=ob.constraints.new('COPY_TRANSFORMS');con.target=rig;con.subtarget=ctrl(n).name
log.scale=(1.46,1.057528,1.057528)
# COPY_TRANSFORMS owns scale too, so store the display scale in the mesh object via a child pivot.
con=log.constraints[0];log.constraints.remove(con)
pivot=bpy.data.objects.new('Log socket preview',None);scene.collection.objects.link(pivot)
con=pivot.constraints.new('COPY_TRANSFORMS');con.target=rig;con.subtarget=ctrl('Log').name;log.parent=pivot
def control(name,m,key=None):
    b=ctrl(name);b.matrix_basis=Matrix(m)
    if key is not None:
        b.keyframe_insert('location',frame=key,group='CTRL '+name)
        b.keyframe_insert('rotation_quaternion',frame=key,group='CTRL '+name)
def set_fk(local,frame):
    world=r.world(local);w=np.stack([editor(j,w) for j,w in enumerate(world)])
    for j,name in enumerate(r.names):
        p=r.parents[j]
        mat=Bi[j]@w[j] if p==j else Bi[j]@B[p]@np.linalg.inv(w[p])@w[j]
        b=rig.pose.bones[name];b.matrix_basis=Matrix(mat)
        for key in ('location','rotation_quaternion'):b.keyframe_insert(key,frame=frame,group=name)
    return world
def calibrate():
    # Calibrate actual Blender IK pole-roll for the edit-bone axes on this Mixamo rig.
    for side in SIDES:
        for kind,(prox,mid,end,goal,pole) in [('arm',('Arm','ForeArm','Hand','wrist','elbow')),('leg',('UpLeg','Leg','Foot','ankle','knee'))]:
            joints=[ix[side+x] for x in (prox,mid,end)]
            a,b,c=[bind[j,:3,3] for j in joints];ray=unit(c-a)
            perp=unit(b-a-ray*((b-a)@ray))
            control(side+' '+goal,editor(joints[-1],bind[joints[-1]]))
            control(side+' '+pole,transform(pos=vec(b+perp*.5)))
            con=iks[side+kind];con.pole_angle=0;bpy.context.view_layer.update()
            def direction():
                p=np.array(bone(side+mid).head)-np.array(bone(side+prox).head)
                ar=C[:3,:3]@ray
                return unit(p-ar*(p@ar))
            orig=direction();goalvec=C[:3,:3]@perp;ar=C[:3,:3]@ray
            angle=np.arctan2(ar@np.cross(orig,goalvec),orig@goalvec)
            con.pole_angle=float(angle);bpy.context.view_layer.update()
            if direction()@goalvec<.995:con.pole_angle=float(-angle);bpy.context.view_layer.update()
            print('pole',side,kind,round(con.pole_angle,4),round(direction()@goalvec,4))
calibrate()
def set_socket(short,world,src_world,f):
    j=ix[short];p=r.parents[j]
    # Sockets in the installed model are independent children of the pelvis.
    local=Bi[j]@B[p]@np.linalg.inv(editor(p,src_world[p]))@editor(j,world)
    b=rig.pose.bones[r.names[j]];b.matrix_basis=Matrix(local)
    for k in ('location','rotation_quaternion'):b.keyframe_insert(k,frame=f,group=short)
def basis_yx(y,x):
    y=unit(y);z=unit(np.cross(x,y));x=unit(np.cross(y,z))
    return R.from_matrix(np.stack([x,y,z],axis=1))
def aim_z(ray,blade_down):
    z=unit(ray);x=unit(np.cross(blade_down,z));y=np.cross(z,x)
    return R.from_matrix(np.stack([x,y,z],axis=1))
def interval(u,keys):
    for (a,*left),(b,*right) in zip(keys,keys[1:]):
        if u<=b+1e-7:
            t=min(1,max(0,(u-a)/(b-a)));t=t*t*(3-2*t)
            return v(left)*(1-t)+v(right)*t
    return v(keys[-1][1:])
# Axes at impact match the game's measured axe tip, independent of camera or tree species.
chop_keys=[(0,.143,.945,.235,-32,-5,-8,-7,-1,.005),
           (.19,.032,1.025,.286,48,-25,-14,-15,-3,-.008),
           (.36,.113,1.143,.215,102,-63,11,-23,-7,-.026),
           (.415,.125,1.177,.215,105,-71,15,-24,-7,-.028),
           (.49,.096,1.088,.330,40,-38,8,-11,-4,-.005),
           (STRIKE,.045,.8782,.438,-23,0,0,17,8,.035),
           (.63,.039,.873,.437,-24,2,1,19,10,.036),
           (.74,.057,.924,.354,-25,-2,2,15,8,.026),
           (1,.143,.945,.235,-32,-5,-8,-7,-1,.005)]
catalog={}
actions={}
racklib=json.loads((ASSETS/D['rackBank']['manifest']).read_text())
rackbase=animation(ASSETS/D['rackBank']['animation'])[1]
gait=animation(ASSETS/'tripo-cast-v1/body-motion/utWoodcutter-gait.ani')[1]
def getbase(n):
    c=D['clips'][n]
    return animation(ASSETS/c.get('file',D['animationRoot']+n+'.ani'))[1]
chopbase=getbase('fell_tree')
def stage(name,source,kind,length,*,slot=None):
    count=round(length*30)+1
    action=bpy.data.actions.new(name+' | controls');action.use_fake_user=True
    rig.animation_data_create();rig.animation_data.action=action
    base=getbase(source)
    duration=D['clips'][source]['duration']
    times=np.linspace(0,1,count)
    if kind=='chop':
        # The impact holds frame 30 before recoil. Runtime uses this same normalized time.
        assert abs(times[29]-STRIKE)<1.e-6
    if slot:
        src=racklib['slots']['htWoodcutters']['wtTrunk']['output'][str(slot)]
    def grip_center(w,side):
        j=ix[side+'Hand'];rest=w[j]
        tip=(2*w[ix[side+'HandThumb3'],:3,3]+w[ix[side+'HandIndex3'],:3,3]+w[ix[side+'HandMiddle3'],:3,3])*.25
        return rest[:3,:3].T@(tip-rest[:3,3])
    for k,u in enumerate(times):
        f=k+1;scene.frame_set(f)
        local=sample(r,base,u*duration)
        if kind=='place':
            # The native rack bank runs pickup forward; placement plays its time backwards.
            local=sample(r,rackbase,src['end']-u*(src['end']-src['start']))
        walking=kind in ('shoulder','carry','walk')
        if walking:sample(r,gait,u%1,local)
        oldworld=r.world(local)
        seated=0.
        if kind=='rest':
            seated=min(1,u/.18,(1-u)/.18)
            seated=seated*seated*(3-2*seated)
            h=ix['Hips'];local[h]=r.base[h].copy()
            local[h,:3,3]+=v([0,-.174*seated,-.034*seated])
            local[h,:3,:3]=R.from_euler('x',-7*seated,degrees=True).as_matrix()@local[h,:3,:3]
            for key in ('Spine','Spine1','Spine2','Neck'):
                local[ix[key],:3,:3]=r.base[ix[key],:3,:3]
        control('Seat',C@transform(pos=[0.,0. if kind=='rest' else -8.,-.56*(1-seated)])@CI,f)
        if kind=='chop':
            original=local
            local=sample(r,chopbase,D['clips']['fell_tree']['events']['contact'])
            for j,n in enumerate(r.names):
                if any(digit in n for digit in ('Thumb','Index','Middle','Ring','Pinky')):local[j]=original[j]
            g=interval(u,chop_keys)
            pitch,yaw=g[4],g[3]
            aq=R.from_euler('y',yaw,degrees=True)*R.from_euler('x',pitch,degrees=True)*R.from_euler('z',g[5],degrees=True)
            grip=g[:3]
            twist,lean,shift=g[6:]
            twist=-twist
            # Distribute the body rotation from pelvis to chest. Keep gaze on the notch.
            for j,scale in [('Hips',.20),('Spine',.34),('Spine1',.29),('Spine2',.17),('Neck',-.40)]:
                idx=ix[j];w=r.world(local);p=r.parents[idx]
                q=R.from_euler('y',twist*scale,degrees=True)*R.from_euler('x',lean*scale,degrees=True)
                parent=I[:3,:3] if p==idx else w[p,:3,:3]
                local[idx,:3,:3]=parent.T@q.as_matrix()@parent@local[idx,:3,:3]
            local[ix['Hips'],:3,3]+=v([-.032*(shift/.043),-.049-max(0,shift)*.60,.01+shift])
        elif kind=='shoulder':
            aq=aim_z(v([.035,.47,-.88]),v([0,-1,0]))
            grip=v([.259,.957,.189])+v([.006*math.sin(2*math.pi*u),.008*math.cos(4*math.pi*u),.009*math.sin(2*math.pi*u)])
        elif kind in ('takeaxe','returnaxe'):
            event=D['clips'][source]['events']['attach' if kind=='takeaxe' else 'detach']/length
            contact=r.world(sample(r,base,event*duration))[ix['ToolSocketR']]
            parkq=R.from_matrix(contact[:3,:3])*FIX
            readyq=aim_z(v([.035,.47,-.88]),v([0,-1,0]))
            leave=(u-event)/(1-event) if kind=='takeaxe' else (event-u)/event
            reach=(u/event if kind=='takeaxe' else (1-u)/(1-event))
            leave=min(1,max(0,leave));leave=leave*leave*(3-2*leave)
            reach=min(1,max(0,reach));reach=reach*reach*(3-2*reach)
            aq=parkq*R.from_rotvec((parkq.inv()*readyq).as_rotvec()*leave)
            grip=contact[:3,3]*(1-leave)+v([.259,.965,.189])*leave+v([0,.07*math.sin(math.pi*leave),0])
        else:
            aq=R.identity();grip=v([0.,0.,0.])
        # The working arms and legs start from the native neutral bone axes.
        # A preceding hand-authored elbow roll must not turn the IK bend plane over.
        for side in SIDES:
            for segment in ('Arm','ForeArm','UpLeg','Leg'):
                j=ix[side+segment];local[j,:3,:3]=r.base[j,:3,:3]
        sw=set_fk(local,f)
        if kind in ('carry','place'):
            spine=ix['Spine2'];back=sw[spine]@r.invbind[spine]
            aq=R.from_matrix(back[:3,:3])*aim_z(v([.62,.77,-.11]),v([0,-.2,-1.]))
            grip=(back@v([-.14,.775,-.242,1]))[:3]
        hidden=v([0,-8.,0])
        control('Axe',C@transform(aq,grip if kind in ('shoulder','chop','takeaxe','returnaxe','carry','place') else hidden)@CI,f)
        # Log takes a broad horizontal cradle. The end of each rack clip uses its real grasp and socket.
        logq=R.identity()
        if kind=='place':
            cargo=sw[ix['CargoSocket'],:3,3].copy()
            transition=min(1,u*2)
            cargo=(1-transition)*v([0.,.78,.26])+transition*cargo
        else:cargo=v([0.,.78+(math.sin(4*math.pi*u)*.012 if kind=='carry' else 0),.26])
        loggrip=v([.00023,-.054551,-.089243])*v([1.46,1.057528,1.057528])
        origin=cargo-loggrip
        if kind=='place':
            station=PROFILES['buildings']['htWoodcutters']['recipes']['wtTrunk']['slots']['output'][slot-1]
            tr=station['transfer'];room=R.from_euler('y',-tr['yawDeg'],degrees=True)
            parked=room.apply(v(station['origin'])-tr['feet'])
            mark=room.apply((v(tr['handL'])+tr['handR'])*.5-tr['feet'])
            rack=R.from_euler('y',station['rotation'][1]-tr['yawDeg'],degrees=True)
            tilt=transition*transition*(3-2*transition)
            logq=R.from_rotvec(rack.as_rotvec()*tilt)
            anchor=(1-tilt)*loggrip+tilt*rack.inv().apply(mark-parked)
            origin=cargo-logq.apply(anchor) if u<.5 else parked
        control('Log',C@transform(logq,origin if kind in ('carry','place') else hidden)@CI,f)
        set_socket('CargoSocket',transform(logq*FIX.inv(),cargo),sw,f)
        for side,sign in [('Right',1),('Left',-1)]:
            shoulder=sw[ix[side+'Arm'],:3,3]
            hand=ix[side+'Hand'];palm=grip_center(sw,side)
            target=sw[hand,:3,3].copy()
            pace=math.sin(u*math.tau)*sign if walking else 0.
            pole=shoulder+v([sign*.34,-.25,-.15])
            if kind=='chop' or kind in ('shoulder','takeaxe','returnaxe') and side=='Right':
                ray=aq.apply([0,0,1])
                if kind=='chop':
                    slide=interval(u,[(0,.21),(.415,.195),(STRIKE,.125),(.74,.145),(1,.21)])[0]
                    p=grip+ray*(slide if side=='Right' else -.072)
                    lifted=min(1,max(0,(grip[1]-.99)/.14))
                    # Lead arm down the shaft; heel of the left hand near the butt.
                    pole=shoulder+v([sign*.46,-.23+.16*lifted,.16])
                    hint=p-(shoulder+v([sign*.135,-.14+.07*lifted,.075]))
                    palm_normal=unit(v([-sign*.88,-.20,.29]))
                else:
                    p=grip;pole=shoulder+v([sign*.38,-.22,-.11])
                    hint=p-(shoulder+v([sign*.12,-.16,-.065]))
                    palm_normal=unit(v([-sign*.91,-.15,.36]))
                handq=basis_yx(hint,-palm_normal)
                target=p-handq.apply(palm)
                if kind in ('takeaxe','returnaxe'):
                    idleq=basis_yx(v([sign*.09,-.94,.17]),v([sign,0,.08]))
                    handq=idleq*R.from_rotvec((idleq.inv()*handq).as_rotvec()*reach)
                    target=(1-reach)*(shoulder+v([sign*.084,-.386,.055]))+reach*(p-handq.apply(palm))
                # The origin of the game prop stays at its exported pivot while
                # the two anatomical grips travel independently along the shaft.
                pivot=grip if side=='Right' else p
                set_socket('ToolSocket'+side[0],transform(aq*FIX.inv(),pivot),sw,f)
            elif kind in ('carry','place'):
                p=cargo+v([sign*.191,-.006,.01])
                if kind=='place':
                    original=sw[ix['ToolSocket'+side[0]],:3,3]
                    p=p*(1-transition)+original*transition
                pole=shoulder+v([sign*.28,-.31,-.19])
                hint=v([-sign*.31,.16,.91])
                handq=basis_yx(hint,v([sign*.26,-.95,.08]))
                target=p-handq.apply(palm)
                if side=='Right':set_socket('ToolSocketR',transform(aq*FIX.inv(),grip),sw,f)
                else:set_socket('ToolSocketL',transform(handq,p),sw,f)
            elif kind=='rest':
                hips=sw[ix['Hips'],:3,3]
                p=hips+v([sign*.215,.046,.205])
                target=(1-seated)*(shoulder+v([sign*.075,-.39,.045]))+seated*p
                handq=basis_yx(v([-sign*.2,-.46,1]),v([sign*.45,.75,.04]))
            else:
                target=shoulder+v([sign*.084,-.386,.055+pace*.108])
                handq=basis_yx(v([sign*.09,-.94,.17+pace*.19]),v([sign,0,.08]))
            control(side+' wrist',editor(hand,transform(handq,target)),f)
            control(side+' elbow',transform(pos=vec(pole)),f)
            foot=ix[side+'Foot'];footW=oldworld[foot].copy() if kind!='chop' else sw[foot].copy()
            if kind=='rest':
                footW=bind[foot].copy();footW[:3,3]+=v([sign*.022,0,(.29+sign*.035)*seated])
            if kind=='chop':
                footW=bind[foot].copy();footW[:3,3]+=v([sign*.046,0,-sign*.123])
                footW[:3,:3]=R.from_euler('y',sign*9,degrees=True).as_matrix()@footW[:3,:3]
            control(side+' ankle',editor(foot,footW),f)
            knee=sw[ix[side+'UpLeg'],:3,3]+v([sign*.085,-.32,.38])
            control(side+' knee',transform(pos=vec(knee)),f)
    for fc in action.fcurves:
        for key in fc.keyframe_points:key.interpolation='LINEAR'
    actions[name]=(action,count,length,kind)
    print('ACTION',name,count,flush=True)
stage('fell_tree','fell_tree','chop',50/30)
stage('carry_tool_htWoodcutters_wtTrunk','carry_tool_htWoodcutters_wtTrunk','shoulder',1.)
for mode,kind in [('take','takeaxe'),('return','returnaxe')]:
    n=mode+'_tool_htWoodcutters_wtTrunk_1';stage(n,n,kind,D['clips'][n]['duration'])
stage('idle','idle','idle',2.)
stage('walk','walk','walk',1.)
stage('carry_generic','carry_generic','carry',1.)
stage('rest_recline','rest_recline','rest',3.)
for slot in (1,4,6):stage('rack_put_'+str(slot),'put_generic','place',1.60,slot=slot)
def camera_at(cam,loc,centre):
    cam.location=loc;cam.rotation_euler=(Vector(centre)-cam.location).to_track_quat('-Z','Y').to_euler()
def lamp(name,loc,power,size,color):
    l=bpy.data.lights.new(name,'AREA');l.energy=power;l.shape='DISK';l.size=size;l.color=color
    ob=bpy.data.objects.new(name,l);scene.collection.objects.link(ob);camera_at(ob,loc,(0,0,.8))
lamp('Softbox | key',(-2.5,-3.5,4),300,3.0,(1,.92,.79))
lamp('Softbox | fill',(2.6,-2.1,2.5),200,3.3,(.78,.87,1))
lamp('Softbox | rim',(0.9,2.3,3.2),290,2.5,(1,.88,.72))
# Seat dimensions and support height come from the installed woodcutter rest profile.
seat_pivot=bpy.data.objects.new('Rest bench | reference socket',None);scene.collection.objects.link(seat_pivot)
c=seat_pivot.constraints.new('COPY_TRANSFORMS');c.target=rig;c.subtarget='CTRL Seat'
wood=bpy.data.materials.new('Bench wood');wood.diffuse_color=(.19,.091,.042,1)
for label,dim,centre in [('Oak seat',(.93,.39,.052),(0,-.05,.364)),('Left trestle',(.09,.30,.338),(-.35,-.05,.169)),
                         ('Right trestle',(.09,.30,.338),(.35,-.05,.169))]:
    bpy.ops.mesh.primitive_cube_add(size=1);o=bpy.context.object;o.name=label;o.dimensions=dim;o.parent=seat_pivot
    o.location=centre;o.data.materials.append(wood)
cam_data=bpy.data.cameras.new('Review camera');cam=bpy.data.objects.new(cam_data.name,cam_data)
scene.collection.objects.link(cam);scene.camera=cam;cam.data.type='ORTHO';cam.data.ortho_scale=1.94
camera_at(cam,(.5,-3.5,1.45),(0,-.09,.8))
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.012));floor=bpy.context.object;floor.name='Studio floor'
m=bpy.data.materials.new('Warm grey floor');m.diffuse_color=(.34,.35,.32,1);floor.data.materials.append(m)
scene.render.engine='CYCLES';scene.cycles.samples=8;scene.cycles.use_denoising=False
scene.render.resolution_x=384;scene.render.resolution_y=384;scene.render.resolution_percentage=100
scene.view_settings.view_transform='AgX';scene.render.image_settings.file_format='PNG'
# Keep independent full-body baked Actions next to the editable controls in the project.
class Stub:pass
stub=Stub();stub.r=r
overview=Overview(stub,D)
report={}
def bake():
    for name,(act,count,length,kind) in actions.items():
        rig.animation_data.action=act;worlds=[];locals_=[];tip=[];grips=[];elbows=[]
        for f in range(1,count+1):
            scene.frame_set(f)
            evaluated=rig.evaluated_get(bpy.context.evaluated_depsgraph_get())
            w=np.stack([native(j,np.array(evaluated.pose.bones[n].matrix)) for j,n in enumerate(r.names)])
            local=np.stack([w[j] if j==p else np.linalg.inv(w[p])@w[j] for j,p in enumerate(r.parents)])
            worlds.append(w);locals_.append(local)
            if kind=='chop':
                socket=w[ix['ToolSocketR']];q=R.from_matrix(socket[:3,:3])*FIX
                tip.append(socket[:3,3]+q.apply(PROPS['axe']['tip']))
                grips.extend([w[ix['ToolSocket'+s[0]],:3,3] for s in SIDES])
                elbows.extend([w[ix[s+'ForeArm'],:3,3] for s in SIDES])
        local=np.stack(locals_);worlds=np.stack(worlds)
        file=OUT/(name+'.ani')
        write_animation(file,length,np.linspace(0,length,count),{n:(3,local[:,j]) for j,n in enumerate(r.names)})
        phases={'chop':[0,.16,.28,.36,.42,.48,.54,.58,.64,.76,.88],
                'shoulder':list(np.arange(8)/8),'takeaxe':[0,.25,.52,.75,1.],'returnaxe':[0,.25,.48,.75,1.],'carry':list(np.arange(8)/8),'walk':list(np.arange(8)/8),
                'place':[0,.17,.33,.5,.67,.83,1.],'rest':[0,.18,.35,.5,.68,.82,1.],
                'idle':[0,.25,.5,.75]}[kind]
        indices=sorted(set(round(t*(count-1)) for t in phases))
        name_root=str(file.relative_to(ASSETS)).removesuffix('.ani')
        frames=[overview.write(OUT/(name+'-'+str(k)+'.mdl'),worlds[k]) for k in indices]
        if kind=='chop':
            for label,array in [('tip',tip),('grips',grips),('elbows',elbows)]:
                report[label]={'min':np.min(array,axis=0).round(5).tolist(),'max':np.max(array,axis=0).round(5).tolist()}
            report['tipPath']=[{'phase':k/(count-1),'position':p.round(5).tolist()} for k,p in enumerate(tip)]
        catalog[name]={'file':str(file.relative_to(ASSETS)),'duration':length,'phases':[k/(count-1) for k in indices],
                       'frames':frames}
        if kind=='chop':catalog[name]['contact']=length*STRIKE
        if kind=='rest':catalog[name]['supportHeight']=.39
        baked=bpy.data.actions.new(name+' | baked deform');baked.use_fake_user=True
        # The duplicate armature has no constraints and plays these channels verbatim.
        for j,n in enumerate(r.names):
            p=r.parents[j]
            mat=np.stack([Bi[j]@editor(j,w[j]) if p==j else
                          Bi[j]@B[p]@np.linalg.inv(editor(p,w[p]))@editor(j,w[j]) for w in worlds])
            q=R.from_matrix(mat[:,:3,:3]).as_quat();q=np.roll(q,1,axis=1)
            for k in range(1,len(q)):
                if q[k]@q[k-1]<0:q[k]*=-1
            for path,data in [('location',mat[:,:3,3]),('rotation_quaternion',q)]:
                for ind in range(data.shape[1]):
                    fc=baked.fcurves.new(data_path=rig.pose.bones[n].path_from_id(path),index=ind,action_group=n)
                    fc.keyframe_points.add(count);fc.keyframe_points.foreach_set('co',np.c_[np.arange(1,count+1),data[:,ind]].ravel())
                    for point in fc.keyframe_points:point.interpolation='LINEAR'
        print('BAKED',name,count,flush=True)
    (OUT/'actions.json').write_text(json.dumps(catalog,separators=(',',':'))+'\n')
    (HERE/'swing-envelope.json').write_text(json.dumps(report,indent=2)+'\n')
bake()
baked_preview=rig.copy();baked_preview.data=rig.data.copy();baked_preview.name='Woodcutter | baked playback rig'
scene.collection.objects.link(baked_preview);baked_preview.hide_render=True;baked_preview.hide_set(True)
for p in baked_preview.pose.bones:
    for c in list(p.constraints):p.constraints.remove(c)
baked_preview.animation_data_create();baked_preview.animation_data.action=bpy.data.actions['fell_tree | baked deform']
sys.path.insert(0,str(HERE))
from link_grips import install
error=install(scene,rig)
(HERE/'control-verification.json').write_text(json.dumps({'maximumHandMatrixDelta':error},indent=2)+'\n')
rig.animation_data.action=actions['fell_tree'][0];scene.frame_start=1;scene.frame_end=51;scene.frame_set(22)
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True);bpy.context.view_layer.objects.active=rig
bpy.ops.file.pack_all();bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'Woodcutter.blend'),compress=True)
