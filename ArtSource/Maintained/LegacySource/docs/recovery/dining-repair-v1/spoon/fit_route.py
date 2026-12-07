"""Author a bounded Blender control path using the role's original evaluated skin."""
import math
import json
import os
from mathutils import Vector,Matrix,Quaternion
from mathutils.bvhtree import BVHTree
import numpy as np
from surface import ArmSurface


def fit(h, correction=0):
    scene=h['scene'];update=h['update'];body=h['body'];spoon=h['spoon'];side=h['side'];idle=h['idle']
    prop_in_hand=h['spoon_in_hand'];edge=h['C3']@h['edge']
    wrist=h['src'].ctrl(side+' wrist');elbow=h['src'].ctrl(side+' elbow')
    radi=math.radians;key=h['key']
    matrices=lambda ob:[ob.matrix_world@v.co for v in ob.data.vertices]
    tree=lambda v,f:BVHTree.FromPolygons(v,f,all_triangles=True)
    faces=lambda ob:[tuple(f.vertices) for f in ob.data.polygons]
    inn=next(o for o in scene.objects if o.name.startswith('Inn | seat'))
    v=matrices(inn);table=tree(v,[f for f in faces(inn) if min(-v[i].y for i in f)>.227])
    plate=next(o for o in scene.objects if o.name.startswith('Original clay plate'))
    clay=tree(matrices(plate),[tuple(p.vertices) for p in plate.data.polygons if p.material_index!=2])
    sfaces=faces(spoon);bowlfaces=[f for f in sfaces if max(-spoon.data.vertices[i].co.y for i in f)>.060]
    r=h['r'];bf=np.asarray(faces(body));w=(r.weights*np.isin(r.joints,[r.ix['Head'],r.ix['Neck']])).sum(axis=1)
    hids,hfaces=np.unique(bf[w[bf].mean(1)>.52],return_inverse=True);hfaces=hfaces.reshape(-1,3).tolist()
    arms={s:ArmSurface(h,s) for s in [side,idle]}
    active=arms[side];trim=scene.objects[side+' | forearm axial fine control']
    it=scene.objects[idle+' | forearm axial fine control']
    # Maintain the idle wrist outside this original trouser/apron surface,
    # steering the elbow behind the table if the local chair has a cross rail.
    idlew=h['src'].ctrl(idle+' wrist');idlee=h['src'].ctrl(idle+' elbow')
    frames=sorted(set(range(1,92,3))|{k[0] for k in h['keys']})
    def setframe(f):
        scene.frame_set(int(f),subframe=float(f%1));update()
    if correction:
        selected=set()
        for f in np.linspace(1,91,181):
            setframe(f);active.read();arms[idle].read()
            actmesh=active.geometry();idlemesh=arms[idle].geometry()
            head=tree(active.full[hids].tolist(),hfaces)
            actual=tree(matrices(h['evaluated'](spoon)),bowlfaces)
            bad=actmesh.overlap(table) or actmesh.overlap(clay) or idlemesh.overlap(table) or actual.overlap(head)
            bad=bad or actual.overlap(clay) or actual.overlap(table) or active.crease()>10 or arms[idle].crease()>12 or active.wrist()[0]>59
            if bad:
                selected.update((max(1.,f-.5),f,min(91.,f+.5)))
        if not selected:return
        frames=sorted(selected|{1,91})
    changes=[];base=[]
    for f in frames:
        setframe(f)
        base.append((f,wrist.matrix_basis.copy(),elbow.matrix_basis.copy(),idlew.matrix_basis.copy(),idlee.matrix_basis.copy(),math.degrees(trim.rotation_euler.y),math.degrees(it.rotation_euler.y)))
    previous=(0,0,0,0,0)
    for f,wm,em,iw,ie,base_trim,base_idletrim in base:
        setframe(f)
        surface=arms[idle]
        idlew.matrix_basis=iw;idlee.matrix_basis=ie;it.rotation_euler.y=radi(base_idletrim);update()
        surface.read()
        if surface.geometry().overlap(table):
            for dz,dy in [(z,y) for y in (0,-.016,-.032) for z in (-.015,-.030,-.045,-.060,-.080,-.100)]:
                iw2=iw.copy();iw2.translation+=h['C3']@Vector((0,dy,dz));idlew.matrix_basis=iw2;update();surface.read()
                if not surface.geometry().overlap(table):iw=iw2;break
        if surface.crease()>0:
            fore=h['part'](idle+'ForeArm');hand=h['part'](idle+'Hand')
            rest=fore.bone.matrix_local.inverted()@hand.bone.matrix_local
            straight=(fore.matrix@rest).to_quaternion()
            options=[]
            original=iw.to_quaternion()
            for amount in (0,.25,.5,.75,1):
                desired=Matrix.LocRotScale(iw.translation,original.slerp(straight,amount),None)
                idlew.matrix_basis=desired
                for a in (0,-9,9,-18,18):
                    it.rotation_euler.y=radi(a+base_idletrim);update();surface.read()
                    mesh=surface.geometry()
                    merit=surface.crease()*1.6+(130 if mesh.overlap(table) else 0)+amount*5+abs(a)*.05
                    options.append((merit,desired.copy(),a+base_idletrim))
            _,iw,ax=min(options,key=lambda x:x[0])
            idlew.matrix_basis=iw;it.rotation_euler.y=radi(ax);update()
        idletrim=it.rotation_euler.y
        upper=h['part'](side+'Arm').head.copy()
        raw_prop=wm@prop_in_hand;target=raw_prop@edge
        hmat=h['evaluated'](body).data.vertices
        head=tree([hmat[int(i)].co.copy() for i in hids],hfaces)
        spoon_points=[v.co.copy() for v in spoon.data.vertices]
        trial_cache={}
        def trial(values):
            if values in trial_cache:return trial_cache[values]
            yaw,pole,axial,pitch,bank=values
            # The rim is the rotation pivot. Changing the heading can move the
            # elbow and palm without disturbing the sampled bite on the food.
            p=raw_prop.copy()
            orient=Quaternion((0,0,1),radi(yaw))@Quaternion((1,0,0),radi(pitch))@p.to_quaternion()@Quaternion((0,1,0),radi(bank))
            prop=Matrix.LocRotScale(target-orient@edge,orient,None)
            offset=0
            if 24<=f<=72:
                while offset<.065 and tree([prop@v for v in spoon_points],bowlfaces).overlap(head):
                    offset+=.004;prop.translation+=h['C3']@Vector((0,0,.004))
                if offset:prop.translation+=h['C3']@Vector((0,0,.003))
            wristmat=prop@prop_in_hand.inverted()
            axis=(wristmat.translation-upper).normalized()
            elbowmat=Matrix.Translation(upper+Quaternion(axis,radi(pole))@(em.translation-upper))
            wrist.matrix_basis=wristmat;elbow.matrix_basis=elbowmat;trim.rotation_euler.y=radi(axial+base_trim)
            update();active.read()
            crease=active.crease();skin=active.geometry()
            hits=len(skin.overlap(table))+len(skin.overlap(clay))
            bowl=tree([prop@v for v in spoon_points],bowlfaces)
            hits+=len(bowl.overlap(clay))+len(bowl.overlap(table))
            bend,twist=active.wrist()
            merit=(110+min(hits,150)*.60 if hits else 0)+crease*1.3+max(0,bend-48)*1.9+max(0,abs(twist)-15)*1.5
            merit+=max(0,offset-.025)*250+abs(bend)*.04+abs(twist)*.04
            regular=sum(abs(x)*w for x,w in zip(values,[.07,.04,.13,.4,.3]))
            change=sum(abs(x-y)*w for x,y,w in zip(values,previous,[.09,.075,.12,.2,.18]))
            trial_cache[values]=(merit+regular+change,merit,wristmat,elbowmat,offset,crease,hits,bend,twist)
            return trial_cache[values]
        zero=(0,0,0,0,0);best=min([zero,previous],key=lambda x:trial(x)[0])
        if trial(best)[1]>3.5:
            for stage in range(2):
                for i,step,limit in [(0,22,66),(1,28,112),(2,11,32),(3,10,22),(4,12,28)]:
                    mask=(1,2) if stage==0 else (.5,1)
                    candidates=[best]
                    for multiple in mask:
                        for sign in [-1,1]:
                            opt=list(best);opt[i]=int(max(-limit,min(limit,opt[i]+step*multiple*sign)));candidates.append(tuple(opt))
                    best=min(candidates,key=lambda x:trial(x)[0])
                    if trial(best)[1]<3.5:break
                if trial(best)[1]<3.5:break
        _,_,neww,newe,offset,crease,hits,bend,twist=trial(best)
        absolute=list(best);absolute[2]+=base_trim
        changes.append((f,neww,newe,iw,ie,idletrim,absolute,offset,crease,hits,bend,twist))
        previous=best
    for k,row in enumerate(changes):
        f=row[0]
        _,wm,em,iw,ie,idletrim,values,*_=changes[0] if f==91 else row
        for ctrl,m in [(wrist,wm),(elbow,em),(idlew,iw),(idlee,ie)]:key(ctrl,m,f)
        for ob,ang in [(trim,radi(values[2])),(it,idletrim)]:
            ob.rotation_euler.y=ang;ob.keyframe_insert('rotation_euler',index=1,frame=f)
    for ob in [h['rig'],trim,it]:
        for fc in ob.animation_data.action.fcurves:
            for k in fc.keyframe_points:k.interpolation='BEZIER';k.handle_left_type=k.handle_right_type='AUTO_CLAMPED'
    (h['project']/('route-adjustments.json' if not correction else 'route-refinement-%d.json'%correction)).write_text(json.dumps([[row[0],*row[6:]] for row in changes],separators=(',',':')))
    scene.frame_set(1);update()
    if correction<2:fit(h,correction+1)
