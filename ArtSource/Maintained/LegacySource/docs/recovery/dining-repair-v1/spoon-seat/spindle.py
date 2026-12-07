"""Keep the cuff with the hand and fit the original clavicle and elbow to that reach."""
import math,itertools
import numpy as np
from mathutils import Quaternion,Vector

def fit(h):
    r=h['r'];side=h['side'];part=h['part'];frame=h['frame'];update=h['update'];surf=h['surfaces'][side]
    bones=[part(side+seg) for seg in ('Shoulder','Arm','ForeArm','Hand')]
    c,a,f,w=bones
    spine=part('Spine');socket=part(h['prop']['socket']);sj=r.ix[h['prop']['socket']]
    from scipy.spatial.transform import Rotation
    corr=Rotation.from_euler('x',90,degrees=True);C=h['C'];shafts={}
    sourceSpine={}
    patch=h['here'].parent/'spoon'/h['role']/h['clip']/'anatomy.json'
    marks=h['read'](patch) if patch.is_file() else h['read'](h['here'].parents[1]/'playtest-blender-v2/dining-spoon-v4/hand-calibration/right-surface-patches.json')['surfacePatches']
    ts=np.arange(25,37.001,.25);poses={}
    for t in ts:
        frame(t);surf.read()
        n=C.T@np.asarray(socket.matrix)@h['ib'][sj]@C@h['bind'][sj]
        q=Rotation.from_matrix(n[:3,:3])*corr;o=n[:3,3]-q.apply(h['prop']['propGrip'])
        shafts[t]=(Vector(C[:3,:3]@o),Vector(C[:3,:3]@q.apply((0,0,1))))
        sourceSpine[t]=spine.matrix_basis.copy()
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
        x,z,turn,uproll,swivel,tilt,neutral,spin,lean,bank=settings
        v=h['smooth']((37-t)/12)
        o,ray=shafts[t];center=o+ray*ray.dot(mid-o)
        roll=Quaternion(ray,math.radians(spin*v));flip=roll@Quaternion(pin,math.radians(tilt*v))
        W=center+roll@(mid-center)+flip@(W-mid);qw=flip@qw
        # Shift the shoulder by rotating an original spine joint, retaining the
        # exact arm lengths and allowing a natural lean toward a distant grip.
        spine.matrix_basis=sourceSpine[t];update()
        sq=Quaternion((0,1,0),math.radians(bank*v))@Quaternion((1,0,0),math.radians(lean*v))@spine.matrix.to_quaternion()
        local(spine,sq);update()
        C=c.head.copy()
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
        if store:return [b.matrix_basis.copy()for b in [spine,*bones]]
        surf.read();geo=surf.geometry();hits=len(geo.overlap(h['table']))+len(geo.overlap(h['chair']));fold=surf.crease()
        bend,roll=surf.wrist()
        sc=(80+min(120,hits)*.38 if hits else 0)+max(0,fold-5)*2+max(0,bend-51)*.9+max(0,abs(roll)-24)*.9
        sc+=deficit*2700+max(0,miss-.00015)*4900+max(0,f.head.z-a.head.z+.02)*80
        # A shoulder may follow a short reach. Prefer to leave its bind location
        # near the source if the torso, elbow and wrist already fit.
        sc+=max(0,(a.head-A).length-.08)*64
        idle=h['surfaces'][h['idle']];idle.read();ig=idle.geometry();ih=len(ig.overlap(h['table']))+len(ig.overlap(h['chair']))
        sc+= (50+min(90,ih)*.25) if ih else 0
        return sc
    probes=[25,26.5,28,30,32,34,35.5,37];memo={}
    def grade(k):
        if k not in memo:
            vals=[];prev=None;diff=[]
            for t in probes:
                vals.append(pose(t,k));q=[b.matrix_basis.to_quaternion()for b in bones]
                if prev:diff.extend(math.degrees(2*math.acos(min(1,abs(a.dot(b)))))/(t-last)for a,b in zip(q,prev))
                prev=q;last=t
            memo[k]=max(vals)+.85*np.mean(vals)+max(0,max(diff)-22)*1.2+sum(abs(n)*j for n,j in zip(k,(.02,.02,.012,.008,.009,.014,.004,.013,.09,.09)))
        return memo[k]
    seeds=[]
    for spin,tilt,neutral,lean in itertools.product((-150,-100,-50,0,50,100,150),(-85,-35,0,35,85),(0,100),(-18,8)):
        k=(0,0,0,0,0,tilt,neutral,spin,lean,0);seeds.append((grade(k),k))
    best=min(seeds)[1]
    for _,k in sorted(seeds)[:3]:
        for scale in (1,.5,.25):
            for i,step,lim in ((7,25,180),(8,12,36),(9,13,32),(5,21,145),(0,21,85),(1,22,85),(2,35,170),(4,32,170),(3,37,175),(6,30,100)):
                opts=[k]
                for n in (-2,-1,1,2):
                    alt=list(k);alt[i]=round(max(0 if i==6 else -lim,min(lim,alt[i]+step*n*scale)));opts.append(tuple(alt))
                k=min(opts,key=grade)
            if grade(k)<3:break
        if grade(k)<grade(best):best=k
        if grade(best)<3:break
    sols=[pose(t,best,True)for t in ts]
    for t,ms in zip(ts,sols):
        for b,m in zip([spine,*bones],ms):h['key'](b,m,t)
    for b,m in zip([spine,*bones],sols[0]):h['park'][r.names.index(b.name)]=m
    for t in h['knots']:
        if t<25:h['key_body'](t)
    h['curves']();(h['st']/'spindle.json').write_text(h['json'].dumps({'controls':best,'score':round(grade(best),3)},indent=2)+'\n')
