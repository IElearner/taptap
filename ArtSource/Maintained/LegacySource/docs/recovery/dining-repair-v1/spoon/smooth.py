"""Keep the IK pole and wrist target continuous over the six-second loop."""
import math
import os
import numpy as np
from mathutils import Matrix,Quaternion,Vector


def continuous(h):
    scene,rig=h['scene'],h['rig'];side=h['side'];update=h['update']
    w=h['src'].ctrl(side+' wrist');e=h['src'].ctrl(side+' elbow')
    prop=h['spoon_in_hand'];edge=h['C3']@h['edge'];trim=scene.objects[side+' | forearm axial fine control']
    frames=np.linspace(1,91,181)
    # Replace the upper-arm Locked Track half blend with the same axial roll at
    # the seam. A constant original local-Y rotation cannot switch quaternion
    # interpolation branches while the child forearm takes up the pronation.
    for sid in [side,h['idle']]:
        scene.frame_set(1);update()
        upper=h['part'](sid+'Arm');con=upper.constraints.get('Share rotation through upper arm and elbow')
        if con is None or con.influence==0:continue
        prior=upper.matrix.copy();con.influence=0;update()
        rest=(upper.matrix.inverted()@prior).to_quaternion().to_swing_twist('Y')[1]
        ob=scene.objects.get(sid+' | stable upper axial offset')
        if ob is None:
            import bpy
            ob=bpy.data.objects.new(sid+' | stable upper axial offset',None);scene.collection.objects.link(ob)
            c=upper.constraints.new('COPY_ROTATION');c.name='Constant transverse upper reference';c.target=ob;c.owner_space=c.target_space='LOCAL';c.use_x=False;c.use_y=True;c.use_z=False;c.mix_mode='AFTER'
        ob.rotation_euler.y=rest;update()
    src=[]
    for f in frames:
        scene.frame_set(int(f),subframe=float(f%1));update()
        m=w.matrix_basis@prop
        src.append((m.to_quaternion(),m@edge,e.matrix_basis.translation.copy(),trim.rotation_euler.y))
    # The first, scoop and taste poses stay authored constraints. Damp only
    # changes over time around them, using explicit Blender control poses.
    original=src
    def average(samples,weights):
        q=samples[0][0].copy();total=weights[0]
        pos=Vector();pole=Vector();a=0.
        for i,(v,ww) in enumerate(zip(samples,weights)):
            if i:q=q.slerp(v[0],ww/(total+ww));total+=ww
            pos+=v[1]*ww;pole+=v[2]*ww;a+=v[3]*ww
        return q,pos/sum(weights),pole/sum(weights),a/sum(weights)
    samples=[]
    radius=int(os.environ.get('DINER_SMOOTH_RADIUS','10'))
    for idx,f in enumerate(frames):
        neigh=[src[(idx+i)%180] for i in range(-radius,radius+1)]
        weights=[radius+1-abs(i) for i in range(-radius,radius+1)]
        q,p,po,ax=average(neigh,weights)
        # Ease into each constrained endpoint over roughly a quarter second.
        anchors=[(0,original[0]),(28,original[28]),(90,original[90]),(100,original[100]),(180,original[0])]
        closest,anchor=min(anchors,key=lambda x:abs(x[0]-idx))
        blend=max(0,1-abs(idx-closest)/10)**2
        q=q.slerp(anchor[0],blend);p=p.lerp(anchor[1],blend);po=po.lerp(anchor[2],blend);ax=(1-blend)*ax+blend*anchor[3]
        samples.append((q,p,po,ax))
    for idx,(f,(q,point,pole,ax)) in enumerate(zip(frames,samples)):
        scene.frame_set(int(f),subframe=float(f%1));update()
        desired=Matrix.LocRotScale(point-q@edge,q,None)@prop.inverted()
        upper=h['part'](side+'Arm');fore=h['part'](side+'ForeArm');hand=h['part'](side+'Hand')
        length=(hand.bone.head_local-fore.bone.head_local).length+(fore.bone.head_local-upper.bone.head_local).length
        direction=desired.translation-upper.head
        if idx not in (0,180) and direction.length>length*.987:
            desired.translation=upper.head+direction.normalized()*length*.987
        if os.environ.get('DINER_CANONICAL'):
            # Leave the elbow on the working side of the ribcage and behind
            # the front rail, throughout the lift and return.
            working_sign=1 if side=='Right' else -1
            blend=min(1.,idx/15.,(180-idx)/15.)
            canonical=upper.head+h['C3']@Vector((working_sign*.17,-.19,-.37))
            pole=pole.lerp(canonical,blend)
            if idx not in range(86,103) and idx not in range(24,32):
                native=h['ci'].to_3x3()@(desired.translation-upper.head)
                dz=max(0.,math.sqrt(max(0.,(.43*length)**2-native.x**2-native.y**2))-native.z)
                protect=min(1.,abs(idx-28)/9.,abs(idx-90)/12.,abs(idx-100)/10.,blend)
                desired.translation+=h['C3']@Vector((0,0,dz*protect))
        d=(desired.translation-upper.head).normalized()
        rel=pole-upper.head;projected=rel-d*d.dot(rel)
        if projected.length<.06 and idx not in (0,180):
            hint=h['C3']@Vector((.12 if side=='Right' else -.12,-.2,-.3))
            projected+=.1*(hint-d*d.dot(hint)).normalized()
            pole=upper.head+projected
        h['key'](w,desired,float(f));h['key'](e,Matrix.Translation(pole),float(f))
        trim.rotation_euler.y=ax;trim.keyframe_insert('rotation_euler',index=1,frame=float(f))
    # Consistent signs on each entire final quaternion curve. Inserting a key
    # amongst earlier constraints can otherwise interpolate through zero.
    for name in [w.name,e.name]:
        curves=[rig.animation_data.action.fcurves.find('pose.bones["'+name+'"].rotation_quaternion',index=i) for i in range(4)]
        previous=None
        for ks in zip(*[fc.keyframe_points for fc in curves]):
            q=np.array([k.co.y for k in ks])
            if previous is not None and previous@q<0:
                for k in ks:k.co.y=-k.co.y
                q=-q
            previous=q
        for fc in curves:fc.update()
    scene.frame_set(1);update()
