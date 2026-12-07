"""Apply one smooth wrist/pole correction across each entire interference interval."""
import math
import json
from mathutils import Matrix,Vector,Quaternion
from mathutils.bvhtree import BVHTree
import numpy as np
from surface import ArmSurface

def adjust(h):
    scene=h['scene'];side=h['side'];r=h['r'];w=h['src'].ctrl(side+' wrist');e=h['src'].ctrl(side+' elbow')
    trim=scene.objects[side+' | forearm axial fine control'];prop=h['spoon_in_hand'];sp=h['spoon'];rad=math.radians
    edge=h['C3']@h['edge'];active=ArmSurface(h,side)
    tree=lambda v,f:BVHTree.FromPolygons(v,f,all_triangles=True)
    inn=next(o for o in scene.objects if o.name.startswith('Inn | seat'));points=[inn.matrix_world@v.co for v in inn.data.vertices]
    table=tree(points,[tuple(p.vertices) for p in inn.data.polygons if min(-points[i].y for i in p.vertices)>.227])
    plate=next(o for o in scene.objects if o.name.startswith('Original clay plate'))
    clay=tree([plate.matrix_world@v.co for v in plate.data.vertices],[tuple(p.vertices) for p in plate.data.polygons if p.material_index!=2])
    spoonp=np.asarray([v.co[:] for v in sp.data.vertices]);fs=[tuple(p.vertices) for p in sp.data.polygons]
    bf=[f for f in fs if max(-sp.data.vertices[j].co.y for j in f)>.060]
    bodyf=np.array([tuple(p.vertices) for p in h['body'].data.polygons])
    overlap=(r.weights*np.isin(r.joints,[r.ix['Head'],r.ix['Neck']])).sum(1)
    hi,hf=np.unique(bodyf[overlap[bodyf].mean(1)>.51],return_inverse=True);hf=hf.reshape(-1,3).tolist()
    li=h['mouth']['originalHeadFaceVertexIndices'];bary=np.asarray(h['mouth']['barycentric'])
    update=h['update'];frames=np.linspace(1,91,181)
    def setframe(i):
        f=frames[i];scene.frame_set(int(f),subframe=float(f%1));update()
    def sample(i):
        setframe(i);active.read()
        head=tree(active.full[hi].tolist(),hf)
        lip=Vector(bary@active.full[li]);wm=w.matrix_basis.copy();m=wm@prop
        verts=(spoonp@np.asarray(m.to_3x3()).T+np.asarray(m.translation)).tolist()
        pivot=tree(verts,bf).find_nearest(lip)[0] if 80<=i<=105 else m@edge
        return (wm,e.matrix_basis.copy(),trim.rotation_euler.y,head,lip,pivot,h['part'](side+'Arm').head.copy())
    def assess(i,pose,settings,weight,apply=True):
        wm,em,ax,head,lip,pivot,upper=pose; yaw,pole,roll,pitch,bank,front=settings
        m=wm@prop
        if weight and any(settings):
            angle=Quaternion((0,0,1),rad(yaw*weight))@Quaternion((1,0,0),rad(pitch*weight))
            angle=angle@m.to_quaternion()@Quaternion((0,1,0),rad(bank*weight))@m.to_quaternion().inverted()
            qm=angle@m.to_quaternion()
            pm=pivot+angle@(m.translation-pivot)+h['C3']@Vector((0,0,front*.001*weight))
            m=Matrix.LocRotScale(pm,qm,None);wm=m@prop.inverted()
            axis=(wm.translation-upper).normalized()
            em=Matrix.Translation(upper+Quaternion(axis,rad(pole*weight))@(em.translation-upper));ax+=rad(roll*weight)
        w.matrix_basis=wm;e.matrix_basis=em;trim.rotation_euler.y=ax;update();active.read()
        arm=active.geometry()
        verts=(spoonp@np.asarray(m.to_3x3()).T+np.asarray(m.translation)).tolist()
        bowl=tree(verts,bf);whole=tree(verts,fs)
        hits=sum(len(a.overlap(b)) for a,b in [(arm,table),(arm,clay),(whole,table),(bowl,clay),(whole,head),(active.lower_geometry(),head)])
        bend,tw=active.wrist();crease=active.crease()
        gap=bowl.find_nearest(lip)[3]*1000 if 90<=i<=100 else 0
        score=(32+min(hits,120)*.29 if hits else 0)+max(0,crease-4)*.77+max(0,bend-54)*1.35+max(0,abs(tw)-19)*1.35+max(0,gap-10)*1.9
        return score,wm.copy(),em.copy(),ax
    logs=[]
    for iteration in range(5):
        poses=[];penalties=[]
        zero=(0,)*6
        for i in range(181):
            pose=sample(i);poses.append(pose);penalties.append(assess(i,pose,zero,0)[0])
        bad=[i for i,x in enumerate(penalties) if x>2]
        if not bad:break
        groups=[]
        for i in bad:
            if not groups or i-groups[-1][-1]>30:groups.append([])
            groups[-1].append(i)
        changed=0
        for group in sorted(groups,key=lambda s:-max(penalties[i] for i in s)):
            start,end=group[0],group[-1]
            idx=list(range(max(0,start-13),min(180,end+13)+1))
            # Influence eases to zero over 13 runtime samples on either side.
            def influence(i):
                t=max(0,min(1,1-max(0,start-i,i-end)/13))
                return t*t*(3-2*t)
            # Verify peaks plus the approach and departure. The next pass scans
            # all 181 mesh samples, including any missed inter-key graze.
            probes=sorted(set([idx[0],start,end,idx[-1],max(group,key=lambda x:penalties[x])]+[idx[j] for j in np.linspace(0,len(idx)-1,min(10,len(idx))).astype(int)]))
            memo={}
            def grade(params):
                if params in memo:return memo[params]
                scores=[]
                for i in probes:
                    setframe(i);scores.append(assess(i,poses[i],params,influence(i))[0])
                pref=sum(abs(v)*wgt for v,wgt in zip(params,(.025,.025,.055,.07,.07,.18)))
                memo[params]=max(scores)+np.mean(scores)*.8+pref
                return memo[params]
            best=zero
            for stage in range(2):
                for axis,step,limit in [(1,17,80),(0,17,70),(2,9,30),(3,10,25),(4,12,30),(5,5,18)]:
                    candidates=[best]
                    for sign in (-1,1):
                        for factor in ([1,2] if stage==0 else [.5,1]):
                            v=list(best);v[axis]=max(-limit,min(limit,round(v[axis]+sign*step*factor)))
                            candidates.append(tuple(v))
                    best=min(candidates,key=grade)
                    if grade(best)<3.0:break
                if grade(best)<3.0:break
            if best==zero or grade(best)>=grade(zero)-.5:continue
            for i in idx:
                setframe(i);val,wm,em,ax=assess(i,poses[i],best,influence(i))
                h['key'](w,wm,frames[i]);h['key'](e,em,frames[i]);trim.rotation_euler.y=ax;trim.keyframe_insert('rotation_euler',index=1,frame=float(frames[i]))
            logs.append([iteration,start,end,best,round(grade(zero),2),round(grade(best),2)]);changed+=1
        if not changed:break
    (h['project']/'continuous-adjustments.json').write_text(json.dumps(logs,separators=(',',':')))
    scene.frame_set(1);update()
