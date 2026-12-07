"""Fit relaxed standing arms and a continuous, collision-checked reach in Blender."""
import itertools
import os
import math
import json
import numpy as np
from mathutils import Matrix,Quaternion,Vector
from mathutils.bvhtree import BVHTree

def improve(h,initial):
    from landmarks import hand_frame
    scene=h['scene'];rig=h['rig'];r=h['r'];part=h['part'];update=h['update'];key=h['key'];frame=h['frame']
    table=h['table'];chair=h['chair'];offset=np.asarray(h['offset']);start=h['start']
    first={};logs=[]
    rad=math.radians
    def local_from_world(b,q):
        parent=b.parent.matrix@b.parent.bone.matrix_local.inverted()@b.bone.matrix_local
        return parent.to_quaternion().inverted()@q
    def rotate(b,q,base):
        local=local_from_world(b,q)
        b.matrix_basis=Matrix.LocRotScale(base.translation,local,None)
    def shape(surf,f):
        surf.read()
        pts=(surf.full[surf.ids]+offset*h['approach_weight'](f)).tolist()
        geo=BVHTree.FromPolygons(pts,surf.tris,all_triangles=True)
        return len(geo.overlap(table)),len(geo.overlap(chair)),surf.crease()
    for side,surf in h['surfaces'].items():
        old=initial[0][side]
        if old['armTable']==0 and old['armChair']==0 and old['fold']<10:continue
        frame(1)
        arm,fore,hand=[part(side+z)for z in ('Arm','ForeArm','Hand')]
        oldw=hand.head.copy()
        f0=hand.bone.head_local-fore.bone.head_local;u0=fore.bone.head_local-arm.bone.head_local
        f0.normalize();u0.normalize()
        palm=hand_frame(lambda n:part(n).bone.head_local,side,'')[0].col[2]
        out=1 if arm.head.x>0 else -1
        rows=[]
        for ux,uy,fx,fy,roll in itertools.product([.15,.37,-.07],[.06,-.20,.30],[.06,-.21,.26],[.16,.4,.69],[-30,0,30]):
            qa=Vector((out*ux,uy,-1)).normalized();qf=Vector((out*fx,-fy,-1)).normalized()
            delta=f0.rotation_difference(qf);pn=delta@palm;pn-=qf*qf.dot(pn)
            want=Vector((-out,-.05,.02));want-=qf*qf.dot(want)
            a=math.atan2(qf.dot(pn.cross(want)),pn.dot(want))
            q=Quaternion(qf,a+rad(roll))@delta
            upper=(q@u0).rotation_difference(qa)@q
            rotate(arm,upper@arm.bone.matrix_local.to_quaternion(),start[r.ix[side+'Arm']]);update()
            rotate(fore,q@fore.bone.matrix_local.to_quaternion(),start[r.ix[side+'ForeArm']])
            hand.rotation_quaternion=Quaternion();update()
            tablehits,ch,fold=shape(surf,1)
            score=(1000+min(100,ch+tablehits) if ch+tablehits else 0)+max(0,fold-5)*10
            score+=(hand.head-oldw).length*85+max(0,qa.y-.22)*15+abs(roll)*.035
            rows.append((score,[b.matrix_basis.copy() for b in (arm,fore,hand)],(tablehits,ch,fold)))
        best=min(rows,key=lambda v:v[0])
        first[side]=[round(best[0],2),list(best[2])]
        for name,m in zip(('Arm','ForeArm','Hand'),best[1]):start[r.ix[side+name]]=m
    if first:
        for f in h['knots']:
            if f<h['pickup']:h['key_body'](f)
        h['curves']()
    last=h['pickup'];dense=os.environ.get('SEAT_TIGHT')=='1';times=list(np.arange(1,last+.01,.25 if dense else .5))
    for side,surf in h['surfaces'].items():
        out=1 if side=='Left' else -1
        arm,fore,hand=[part(side+z)for z in ('Arm','ForeArm','Hand')]
        bs=(arm,fore,hand)
        # Store FK control samples in Blender. Every trial uses the evaluated
        # geometry of this character. No optimizer writes deform matrices.
        for iteration in range(4):
            snapshots={};scores={};ends={}
            for f in times:
                frame(f)
                aa,cc,fold=shape(surf,f)
                snapshots[f]=[b.matrix_basis.copy()for b in bs]
                ends[f]=(aa,cc,fold)
            def severity(aa,cc,fold,f):
                # A prescribed seated endpoint may already touch the chair.
                # Preserve it and shorten the preceding contact interval.
                u=(f-1)/(last-1)
                nearend=max(0,(u-.90)/.10)
                aa=max(0,aa-ends[last][0]*nearend)
                cc=max(0,cc-ends[last][1]*nearend)
                threshold=max(8,ends[1][2]*(1-u)**7,ends[last][2]*u**7)
                return (70+min(aa+cc,100)*.42 if aa+cc>.2 else 0)+max(0,fold-threshold)*2.6
            for f,(aa,cc,fold) in ends.items():scores[f]=severity(aa,cc,fold,f)
            bad=[f for f in times[1:-1] if scores[f]>1]
            if not bad:break
            intervals=[]
            for f in bad:
                if not intervals or f-intervals[-1][-1]>3.5:intervals.append([])
                intervals[-1].append(f)
            improved=False
            for group in sorted(intervals,key=lambda g:-max(scores[t]for t in g)):
                lo,hi=group[0],group[-1]
                a=max(1,lo-7);z=min(last,hi+7)
                probes=sorted(set([lo,hi,max(group,key=lambda f:scores[f])]+[times[int(round(t*2))]for t in np.linspace(a-1,z-1,7)]))
                if dense:probes=[t for t in times if a<=t<=z]
                def weight(f):
                    if f<=a or f>=z:return 0
                    left=(f-a)/max(6.,lo-a);right=(z-f)/max(6.,z-hi)
                    return h['smooth'](min(1,left,right))
                def pose(f,settings):
                    u=weight(f)
                    frame(f)
                    for b,m in zip(bs,snapshots[f]):b.matrix_basis=m
                    update()
                    if not u or not any(settings):return
                    pitch,bank,yaw,elbow,roll,wrist,uproll=settings
                    q=Quaternion((0,0,1),rad(yaw*out*u))@Quaternion((0,1,0),rad(bank*out*u))@Quaternion((1,0,0),rad(pitch*u))
                    rotate(arm,q@arm.matrix.to_quaternion()@Quaternion((0,1,0),rad(uproll*u)),snapshots[f][0]);update()
                    ray=(fore.head-arm.head).cross(hand.head-fore.head)
                    if ray.length<.005:ray=Vector((out,0,0))
                    q=Quaternion(ray.normalized(),rad(elbow*u))@fore.matrix.to_quaternion()@Quaternion((0,1,0),rad(roll*u))
                    rotate(fore,q,snapshots[f][1])
                    if wrist:hand.rotation_quaternion=snapshots[f][2].to_quaternion().slerp(Quaternion(),min(1,wrist*.01*u))
                    update()
                memo={}
                def grade(settings):
                    if settings not in memo:
                        vals=[]
                        for f in probes:
                            pose(f,settings)
                            t,c,fold=shape(surf,f);val=severity(t,c,fold,f)
                            bend,twist=surf.wrist();val+=max(0,bend-60)*.6+max(0,abs(twist)-38)*.5
                            elbow_lift=fore.head.z-arm.head.z
                            val+=max(0,elbow_lift+.005)*60
                            vals.append(val)
                        memo[settings]=max(vals)+sum(vals)/len(vals)+sum(abs(x)*k for x,k in zip(settings,[.035,.04,.035,.036,.028,.006,.026]))
                    return memo[settings]
                zero=(0,)*7;best=zero
                for stage in range(2):
                    for j,step,limit in [(0,22,73),(1,23,65),(3,27,75),(2,30,80),(4,35,105),(5,48,100),(6,35,100)]:
                        candidates=[best]
                        for v in (-2,-1,1,2):
                            par=list(best);par[j]=round(max(0 if j==5 else -limit,min(limit,best[j]+v*step/(1+stage))))
                            candidates.append(tuple(par))
                        best=min(candidates,key=grade)
                        if grade(best)<3:break
                    if grade(best)<3:break
                if best==zero or grade(best)>=grade(zero)-1:continue
                solutions=[]
                for f in times:
                    if a<=f<=z:
                        pose(f,best);solutions.append((f,[b.matrix_basis.copy()for b in bs]))
                for f,v in solutions:
                    for b,m in zip(bs,v):key(b,m,f)
                h['curves']();improved=True
                logs.append([side,iteration,lo,hi,best,round(grade(zero),2),round(grade(best),2)])
            if not improved:break
    (h['st']/'authoring.json').write_text(json.dumps(dict(standingArmFits=first,clearanceArcs=logs),indent=2)+'\n')
