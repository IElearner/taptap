"""Raise the loaded hand and its tool together over the actual ceramic rim."""
import math
import sys
import numpy as np
from mathutils import Vector,Matrix
from scipy.spatial.transform import Rotation

def clear(h,check_arm=False):
    sys.path.insert(0,str(h['root']/'docs/recovery/playtest-blender-v2/clock/dining-v3'))
    from check_cup_clearance import fixtures,mesh,tri_tree
    h['scene'].frame_set(h['pickup'])
    r=h['r'];sg=h['side'];a,f,w=[h['part'](sg+z)for z in ('Arm','ForeArm','Hand')]
    socket=h['part'](h['prop']['socket']);update=h['update'];frame=h['frame']
    sp,fs=mesh(h['ASSETS']/h['read'](h['ASSETS']/'tripo-cast-v1/workstation-profiles.json')['props']['tableSpoon']['model'])
    chair,offset,table,clay=fixtures()[1 if sg=='Right'else 0]
    ts=np.arange(25,37.001,.25);poses=[];needs=[]
    corr=Rotation.from_euler('x',90,degrees=True)
    grip=np.asarray(h['prop']['propGrip']);B=h['B'];ib=h['ib'];C=h['C'];sj=r.ix[h['prop']['socket']]
    for t in ts:
        frame(t)
        n=C.T@np.asarray(socket.matrix)@ib[sj]@C@h['bind'][sj]
        q=Rotation.from_matrix(n[:3,:3])*corr;o=n[:3,3]-q.apply(grip)
        xyz=q.apply(sp.xyz)+o
        lift=0
        surf=h['surfaces'][sg]
        if check_arm:
            surf.read();armxyz=surf.full[surf.ids].copy()
        for mm in [0]+list(range(2,84,2)):
            g=tri_tree((xyz+[0,mm*.001,0])[fs])
            if check_arm:
                from mathutils.bvhtree import BVHTree
                hand_geo=BVHTree.FromPolygons((armxyz+[0,0,mm*.001]).tolist(),surf.tris,all_triangles=True)
                if hand_geo.overlap(h['table']):continue
            if not g.overlap(clay) and not g.overlap(table):
                lift=(mm+5)*.001 if mm else 0;break
        needs.append(lift)
        poses.append(([b.matrix.copy()for b in (a,f,w,socket)], [b.matrix_basis.copy()for b in (a,f,w,socket)]))
    if not max(needs):return
    # Smooth overlapping lift pulses over several actual authored key times.
    lifts=[]
    for t in ts:
        value=max(v*math.exp(-((t-u)/1.65)**2) for u,v in zip(ts,needs))
        fade=h['smooth'](min(1,max(0,(t-25)*3),max(0,(37-t)*3))) if check_arm else h['smooth'](min(1,max(0,t-25),max(0,37-t)));lifts.append(value*fade)
    out=[]
    for t,dz,(ms,local) in zip(ts,lifts,poses):
        frame(t)
        for b,m in zip((a,f,w,socket),local):b.matrix_basis=m
        update()
        if dz>1e-8:
            A,E,W=[m.translation for m in ms[:3]]
            target=W+Vector((0,0,dz))
            axis=(target-A).normalized();d=(target-A).length
            l1=(E-A).length;l2=(W-E).length;l=(l1*l1+d*d-l2*l2)/(2*d)
            if l>=l1:
                raise ValueError('Raised wrist exceeds the original arm span')
            u=E-A;u-=axis*axis.dot(u)
            e=A+axis*l+u.normalized()*math.sqrt(max(0,l1*l1-l*l))
            def setq(b,q):
                par=b.parent.matrix@b.parent.bone.matrix_local.inverted()@b.bone.matrix_local
                b.rotation_quaternion=par.to_quaternion().inverted()@q
            setq(a,(E-A).rotation_difference(e-A)@ms[0].to_quaternion());update()
            setq(f,(W-E).rotation_difference(target-e)@ms[1].to_quaternion());update()
            setq(w,ms[2].to_quaternion())
            m=ms[3].copy();m.translation+=Vector((0,0,dz));socket.matrix=m;update()
        out.append([b.matrix_basis.copy()for b in (a,f,w,socket)])
    for t,ls in zip(ts,out):
        for b,m in zip((a,f,w,socket),ls):h['key'](b,m,t)
    h['curves']()
    (h['st']/'spoon-lift.json').write_text(h['json'].dumps({'maximumLiftMM':round(1000*max(lifts),3),'originalPenetrationSamples':sum(v>0 for v in needs)})+'\n')

    return True
