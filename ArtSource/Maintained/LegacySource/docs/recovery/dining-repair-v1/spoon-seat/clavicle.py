"""Keep the cuff with the hand and fit the original clavicle and elbow to that reach."""
import math,itertools,os
import numpy as np
from mathutils import Quaternion,Vector

def fit(h):
    r=h['r'];side=h['side'];part=h['part'];frame=h['frame'];update=h['update'];surf=h['surfaces'][side]
    bones=[part(side+seg) for seg in ('Shoulder','Arm','ForeArm','Hand')]
    c,a,f,w=bones
    patch=h['here'].parent/'spoon'/h['role']/h['clip']/'anatomy.json'
    marks=h['read'](patch) if patch.is_file() else h['read'](h['here'].parents[1]/'playtest-blender-v2/dining-spoon-v4/hand-calibration/right-surface-patches.json')['surfacePatches']
    ts=np.arange(25,37.001,.25);poses={}
    for t in ts:
        frame(t);surf.read()
        pads=[Vector(np.asarray(marks[z]['barycentric'])@surf.full[marks[z]['nativeVertexIDs']])for z in ('thumbPad','indexPad')]
        poses[t]=([b.matrix.copy()for b in bones],(pads[0]+pads[1])*.5,(pads[1]-pads[0]).normalized())
    C0,A0,E0,W0=[m.translation for m in poses[37][0]]
    qc0,qa0,qf0,qw0=[m.to_quaternion() for m in poses[37][0]]
    lc=(A0-C0).length;la=(E0-A0).length;lf=(W0-E0).length
    vecC=qc0.inverted()@(A0-C0);vecA=qa0.inverted()@(E0-A0);vecF=qf0.inverted()@(W0-E0)
    relative=qw0.inverted()@qf0
    relNeutral=w.bone.matrix_local.to_quaternion().inverted()@f.bone.matrix_local.to_quaternion()
    def qaxis(j,v):return Quaternion([(1,0,0),(0,1,0),(0,0,1)][j],math.radians(v))
    def local(b,q):
        ref=b.parent.matrix@b.parent.bone.matrix_local.inverted()@b.bone.matrix_local
        b.rotation_quaternion=ref.to_quaternion().inverted()@q
    def pose(t,settings,store=False):
        frame(t)
        ms,mid,pin=poses[t];C,A,E,W=[m.translation for m in ms];qc,qa,qf,qw=[m.to_quaternion()for m in ms]
        x,z,turn,uproll,swivel,tilt,neutral=settings
        v=h['smooth']((37-t)/12)
        flip=Quaternion(pin,math.radians(tilt*v));W=mid+flip@(W-mid);qw=flip@qw
        qfore=qw@relative.slerp(relNeutral,neutral*.01*v)@qaxis(0,x*v)@qaxis(2,z*v)@qaxis(1,turn*v)
        E=W-qfore@vecF
        ray=E-C;D=ray.length;axis=ray.normalized()
        along=(lc*lc+D*D-la*la)/(2*D);deficit=max(0,abs(along)-lc)
        along=max(-lc,min(lc,along));rad=math.sqrt(max(1e-10,lc*lc-along*along))
        prev=A-C;prev-=axis*axis.dot(prev)
        if prev.length<.0001:prev=qa@Vector((1,0,0));prev-=axis*axis.dot(prev)
        point=C+axis*along+Quaternion(axis,math.radians(swivel*v))@prev.normalized()*rad
        qclav=(qc@vecC).rotation_difference(point-C)@qc
        target=qfore@qf0.inverted()@qa0
        qupper=(target@vecA).rotation_difference(E-point)@target@qaxis(1,uproll*v)
        local(c,qclav);update();local(a,qupper);update();local(f,qfore);update();local(w,qw);update()
        miss=(w.head-W).length
        if store:return [b.matrix_basis.copy()for b in bones]
        surf.read();geo=surf.geometry();hits=len(geo.overlap(h['table']))+len(geo.overlap(h['chair']));fold=surf.crease()
        bend,roll=surf.wrist()
        sc=(80+min(120,hits)*.38 if hits else 0)+max(0,fold-5)*2+max(0,bend-51)*.9+max(0,abs(roll)-24)*.9
        sc+=deficit*2700+max(0,miss-.00015)*4900+max(0,f.head.z-a.head.z+.02)*80
        # A shoulder may follow a short reach. Prefer to leave its bind location
        # near the source if the torso, elbow and wrist already fit.
        sc+=max(0,(a.head-A).length-.08)*64
        return sc
    probes=[25,26.5,28,30,32,34,35.5,37];memo={}
    def grade(k):
        if k not in memo:
            vals=[];prev=None;diff=[]
            for t in probes:
                vals.append(pose(t,k));q=[b.matrix_basis.to_quaternion()for b in bones]
                if prev:diff.extend(math.degrees(2*math.acos(min(1,abs(a.dot(b)))))/(t-last)for a,b in zip(q,prev))
                prev=q;last=t
            memo[k]=max(vals)+.85*np.mean(vals)+max(0,max(diff)-(15 if os.environ.get('SEAT_TRAVEL')=='1' else 22))*(4.0 if os.environ.get('SEAT_TRAVEL')=='1' else 1.2)+sum(abs(n)*j for n,j in zip(k,(.02,.02,.012,.008,.009,.014,.004)))
        return memo[k]
    seeds=[]
    for x,z,tilt,neutral in itertools.product((-34,0,34),(-40,0,40),(-75,-30,0,30,75,120),(0,100)):
        k=(x,z,0,0,0,tilt,neutral);seeds.append((grade(k),k))
    best=min(seeds)[1]
    for _,k in sorted(seeds)[:3]:
        for scale in (1,.5,.25):
            for i,step,lim in ((5,26,165),(0,18,90),(1,22,95),(2,32,165),(4,36,165),(3,38,175),(6,30,100)):
                opts=[k]
                for n in (-2,-1,1,2):
                    c0=list(k);c0[i]=round(max(0 if i==6 else -lim,min(lim,c0[i]+step*n*scale)));opts.append(tuple(c0))
                k=min(opts,key=grade)
            if grade(k)<2:break
        if grade(k)<grade(best):best=k
        if grade(best)<2:break
    sols=[pose(t,best,True)for t in ts]
    for t,ms in zip(ts,sols):
        for b,m in zip(bones,ms):h['key'](b,m,t)
    for b,m in zip(bones,sols[0]):h['park'][r.names.index(b.name)]=m
    for t in h['knots']:
        if t<25:h['key_body'](t)
    h['curves']();(h['st']/'clavicle.json').write_text(h['json'].dumps({'controls':best,'score':round(grade(best),3)},indent=2)+'\n')
