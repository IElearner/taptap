"""Editable carrier rig constructed from the deployed MDL. Run with Blender 4.3 in background from the project root."""
import os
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
sys.path.insert(0,str(HERE.parents[1]/'early-playtest-v1/actor-motion'))
from native_rig import ASSETS, Model, Reader, animation, sample, write_animation
from bake import Overview
OUT=ASSETS/'tripo-cast-v1/playtest-blender-v2/carrier'
ROLE=os.environ['DINER_ROLE']
definitions=json.loads((ASSETS/'tripo-cast-v1/actors.json').read_text())['roles']
definitions.update({k:v['definition'] for k,v in json.loads((ASSETS/'occupation-characters-v1/actors.json').read_text())['roles'].items()})
D=definitions[ROLE].copy()
BASE_MODEL=D["model"]
if "seatedModel" in D:D["model"]=D["seatedModel"]["model"]
PROFILES=json.loads((ASSETS/'tripo-cast-v1/workstation-profiles.json').read_text())
PROPS=PROFILES['props']
r=Model(ASSETS/D['model']);ix=r.ix;bind=np.linalg.inv(r.invbind)
C=np.eye(4);C[:3,:3]=R.from_euler('x',90,degrees=True).as_matrix()@np.diag([-1.,1.,1.])
CI=C.T
I=np.eye(4)
SIDES=('Right','Left')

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
    m=bpy.data.materials.new(str(mat));m.use_nodes=True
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
    for channel in ('normal','specular'):
        element=root.find("texture[@unit='"+channel+"']")
        if element is None:continue
        node=m.node_tree.nodes.new('ShaderNodeTexImage')
        node.image=bpy.data.images.load(str(ASSETS/element.get('name')),check_existing=True)
        node.image.colorspace_settings.name='Non-Color'
        if channel=='normal':
            convert=m.node_tree.nodes.new('ShaderNodeNormalMap')
            m.node_tree.links.new(node.outputs['Color'],convert.inputs['Color'])
            m.node_tree.links.new(convert.outputs['Normal'],p.inputs['Normal'])
        else:
            convert=m.node_tree.nodes.new('ShaderNodeSeparateColor')
            m.node_tree.links.new(node.outputs['Color'],convert.inputs[0])
            m.node_tree.links.new(convert.outputs['Red'],p.inputs['Roughness'])
            m.node_tree.links.new(convert.outputs['Green'],p.inputs['Metallic'])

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
body=mesh('Carrier | original skinned mesh',D['model'],D['materials'])
arm=bpy.data.armatures.new('Carrier | deform + controls');rig=bpy.data.objects.new('Carrier rig',arm)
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
control_names=['Cargo']+[side+' '+part for side in SIDES for part in ('wrist','elbow','ankle','knee')]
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
