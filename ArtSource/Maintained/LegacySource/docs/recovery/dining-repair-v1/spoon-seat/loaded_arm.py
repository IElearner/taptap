"""Refit elbow and forearm around an exact loaded hand and stationary spoon contact."""
import json
import math
import os
import itertools
import numpy as np
from mathutils import Quaternion, Vector
from mathutils.bvhtree import BVHTree

def fit(h):
    r=h['r'];side=h['side'];surf=h['surfaces'][side];frame=h['frame'];part=h['part'];update=h['update']
    a,f,w=[part(side+k) for k in ('Arm','ForeArm','Hand')]
    poses={};start=h['pickup'];points=list(np.arange(start,37.001,.25))
    def twist(q,angle):return q@Quaternion((0,1,0),math.radians(angle))
    def local(b,q):
        rest=b.parent.matrix@b.parent.bone.matrix_local.inverted()@b.bone.matrix_local
        b.rotation_quaternion=rest.to_quaternion().inverted()@q
    patch=h['here'].parent/'spoon'/h['role']/h['clip']/'anatomy.json'
    marks=h['read'](patch) if patch.is_file() else h['read'](h['here'].parents[1]/'playtest-blender-v2/dining-spoon-v4/hand-calibration/right-surface-patches.json')['surfacePatches']
    clamp={}
    for t in points:
        frame(t);surf.read()
        pads=[Vector(np.asarray(marks[z]['barycentric'])@surf.full[marks[z]['nativeVertexIDs']])for z in ('thumbPad','indexPad')]
        clamp[t]=((pads[0]+pads[1])*.5,(pads[1]-pads[0]).normalized())
        poses[t]=(a.head.copy(),f.head.copy(),w.head.copy(),a.matrix.to_quaternion(),f.matrix.to_quaternion(),w.matrix.to_quaternion(),[b.matrix_basis.copy()for b in [a,f,w]])
    length=(f.bone.head_local-a.bone.head_local).length
    restf=w.bone.head_local-f.bone.head_local;resta=f.bone.head_local-a.bone.head_local
    qs=[b.bone.matrix_local.to_quaternion()for b in (a,f,w)]
    targett=h['table'];chair=h['chair'];upperbody=h['body'];sm=h['smooth']
    Aend,Eend,Wend,qaEnd,qfEnd,qwEnd,_=poses[37]
    refForeInHand=qwEnd.inverted()@(Wend-Eend);refUpperInHand=qwEnd.inverted()@(Eend-Aend)
    def pose(t,params,mode,store=False):
        phi,uproll,foreRoll=params[:3];tilt=params[3]if len(params)>3 else 0;A,E,W,qa,qf,qw,locals_=poses[t]
        frame(t)
        for b,m in zip((a,f,w),locals_):b.matrix_basis=m
        update()
        weight=sm(max(0,min(1,(37-t)/12)))
        factor=1. if mode in (2,3,4,5) else weight
        Wold=W.copy();deficit=0.
        if mode in (4,5):
            mid,pin=clamp[t];turn=Quaternion(pin,math.radians(tilt*weight))
            W=mid+turn@(W-mid);qw=turn@qw
            phi*=weight;uproll*=weight;foreRoll*=weight
        if mode==2:
            phi*=weight;uproll*=weight;foreRoll*=weight
        if factor and (mode or any(params)):
            axis=(W-A).normalized();v=E-A
            depth=v.dot(axis);old=(v-axis*depth).normalized()
            L1=(E-A).length;L2=(Wold-E).length;D=(W-A).length
            ideal=(L1*L1+D*D-L2*L2)/(2*D);deficit=max(0,abs(ideal)-L1)
            depth=max(-L1,min(L1,ideal));R=math.sqrt(max(.000000001,L1*L1-depth*depth))
            neutral=qw@qs[2].inverted()
            if mode:
                e0=W-(qw@refForeInHand if mode in (2,3,4) else neutral@restf)
                newdir=e0-A-axis*axis.dot(e0-A)
                direction=newdir.normalized() if newdir.length>.006 else old
            else:direction=old
            direction=Quaternion(axis,math.radians(phi))@direction
            turn=math.atan2(axis.dot(old.cross(direction)),old.dot(direction))
            e=A+axis*depth+(Quaternion(axis,turn*factor)@old)*R
            baseA=(E-A).rotation_difference(e-A)@qa
            baseF=(Wold-E).rotation_difference(W-e)@qf
            if mode in (2,3,4):
                destA=twist((qw@refUpperInHand).rotation_difference(e-A)@qw@qwEnd.inverted()@qaEnd,uproll)
                destF=twist((qw@refForeInHand).rotation_difference(W-e)@qw@qwEnd.inverted()@qfEnd,foreRoll)
            elif mode:
                destA=twist((neutral@resta).rotation_difference(e-A)@neutral@qs[0],uproll)
                destF=twist((neutral@restf).rotation_difference(W-e)@neutral@qs[1],foreRoll)
            else:destA=twist(baseA,uproll);destF=twist(baseF,foreRoll)
            local(a,baseA.slerp(destA,factor));update()
            local(f,baseF.slerp(destF,factor));update()
            local(w,qw);update()
        if store:return [b.matrix_basis.copy()for b in (a,f,w)]
        surf.read();g=surf.geometry();hits=len(g.overlap(targett))+len(g.overlap(chair));fold=surf.crease()
        bend,roll=surf.wrist()
        elbow=float(f.head.z-a.head.z)
        return deficit*8000+max(0,(w.head-W).length-.00012)*7000+(65+min(100,hits)*.45 if hits else 0)+max(0,fold-5)*1.7+max(0,bend-53)*1.2+max(0,abs(roll)-27)*.95+max(0,elbow+.035)*55
    probes=[25,26,27.5,29,30.5,32,33.5,35,36.25,37]
    memo={}
    def grade(settings,mode):
        k=tuple(settings)+(mode,)
        if k not in memo:
            vals=[];previous=None;speeds=[]
            for t in probes:
                vals.append(pose(t,settings,mode))
                qs0=[b.matrix_basis.to_quaternion()for b in (a,f,w)]
                if previous:
                    speeds.extend(math.degrees(2*math.acos(min(1,abs(qa.dot(qb)))))/(t-last) for qa,qb in zip(qs0,previous))
                previous=qs0;last=t
            memo[k]=max(vals)+.85*np.mean(vals)+max(0,max(speeds,default=0)-19)*1.4+.008*sum(abs(x)for x in settings)
        return memo[k]
    best=(0,0,0);mode=0
    for m in (2,0,1):
        trial=(0,0,0)
        for span in (55,28,14):
            for j in (0,2,1):
                vs=[]
                for off in (-2,-1,0,1,2):
                    c=list(trial);c[j]=max(-160,min(160,c[j]+off*span))
                    vs.append(tuple(c))
                trial=min(vs,key=lambda x:grade(x,m))
            if grade(trial,m)<2:break
        if grade(trial,m)<grade(best,mode):best,mode=trial,m
        if grade(best,mode)<2:break
    if os.environ.get('SEAT_HINGE')=='1':
        for m in (4,5):
            seeds=[]
            for tilt,plane in itertools.product((-120,-75,-35,0,40,85,130,175),(-90,-40,0,40,90,160)):
                k=(plane,0,0,tilt);seeds.append((grade(k,m),k))
            for _,trial in sorted(seeds)[:3]:
                for span in (42,20,9):
                    for j in (3,0,2,1):
                        opts=[]
                        for n in (-2,-1,0,1,2):
                            par=list(trial);par[j]=min(180,max(-180,par[j]+n*span));opts.append(tuple(par))
                        trial=min(opts,key=lambda x:grade(x,m))
                    if grade(trial,m)<2:break
                if grade(trial,m)<grade(best,mode):best,mode=trial,m
                if grade(best,mode)<3:break
            if grade(best,mode)<3:break
    rec={'mode':mode,'controlDegrees':list(best),'score':round(grade(best,mode),3),'originalScore':round(grade((0,0,0),0),3)}
    precise=os.environ.get('SEAT_PRECISE')=='1'
    solutions=None
    if precise:
        # Select continuous neighboring elbow and roll poses over the real
        # loaded hand. All transforms are evaluated on the Blender deform rig.
        nodes=[25,26.5,28,29.5,31,32.5,34,35.5,37]
        candidates=[]
        def sample_pose(t,k):
            cost=pose(t,k,3)
            q=np.array([tuple(b.rotation_quaternion.normalized()) for b in (a,f,w)])
            return (float(cost),np.asarray(k,dtype=float),q)
        def delta(q,p):
            return np.degrees(2*np.arccos(np.clip(np.abs(np.sum(q*p,axis=-1)),0,1)))
        prev=[]
        for t in reversed(nodes):
            if t==37:
                base=sample_pose(t,(0,0,0));prev=[(0,base,[base])];continue
            vals={}
            def take(k):
                k=tuple(int(round(((j+180)%360)-180))for j in k)
                if k not in vals:vals[k]=sample_pose(t,k)
                return vals[k]
            for pars in itertools.product((-135,-90,-45,0,45,90,135,179),(-90,0,90,179),(-90,-45,0,45,90,179)):take(pars)
            def rank(row):
                cost,k,q=row
                trans=min(pcost+max(0,float(delta(q,p[2]).max())-27)*1.6+float(delta(q,p[2]).sum())*.04 for pcost,p,_ in prev)
                return cost+trans
            top=sorted(vals.values(),key=rank)[:6]
            for step in (22,9):
                for row in top:
                    k=row[1]
                    for axis in range(3):
                        for sign in (-1,1):
                            alt=k.copy();alt[axis]+=sign*step;take(alt)
                top=sorted(vals.values(),key=rank)[:6]
            layer=[]
            for row in vals.values():
                cost,k,q=row
                def edge(old):
                    num,p,_=old;v=delta(q,p[2])
                    return num+max(0,float(v.max())-26)*2.1+float(v.sum())*.045
                old=min(prev,key=edge);total=edge(old)+cost*2.8+sum(abs(k))*.005
                layer.append((total,row,old[2]+[row]))
            layer.sort(key=lambda item:item[0])
            # Retain different solutions on the elbow circle for the next time.
            prev=[]
            for item in layer:
                if not prev or all(delta(item[1][2],p[1][2]).max()>12 for p in prev):
                    prev.append(item)
                    if len(prev)>=9:break
            base=prev[0][0]
            prev=[(v-base,p,arr) for v,p,arr in prev]
        chain=prev[0][2][::-1]
        controls=np.rad2deg(np.unwrap(np.deg2rad(np.stack([r[1]for r in chain])),axis=0))
        params_at=lambda t:tuple(np.interp(t,nodes,controls[:,j]) for j in range(3))
        solutions=[(t,pose(t,params_at(t),3,True)) for t in points]
        rec['preciseSourceSamples']=[(t,np.round(row[1],1).tolist(),round(row[0],3)) for t,row in zip(nodes,chain)]
    if solutions is not None or mode or any(best):
        if solutions is None:solutions=[(t,pose(t,best,mode,True))for t in points]
        for t,values in solutions:
            for b,m in zip((a,f,w),values):h['key'](b,m,t)
        for b,m in zip((a,f,w),solutions[0][1]):h['park'][r.names.index(b.name)]=m
        for t in h['knots']:
            if t<h['pickup']:h['key_body'](t)
        h['curves']()
    (h['st']/'loaded-arm.json').write_text(json.dumps(rec,indent=2)+'\n')
