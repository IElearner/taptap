"""Author a parked pickup around the verified loop's opposed thumb/index contact line."""
import itertools,json,math,os
import numpy as np
from mathutils import Matrix,Quaternion,Vector
from mathutils.bvhtree import BVHTree
from scipy.spatial.transform import Rotation

def fit(h):
    r=h['r'];side=h['side'];frame=h['frame'];part=h['part'];update=h['update'];surf=h['surfaces'][side]
    a,f,w=[part(side+k)for k in ('Arm','ForeArm','Hand')];socket=part(h['prop']['socket']);sj=r.ix[h['prop']['socket']]
    C=Matrix(h['C']);table=h['table'];chair=h['chair'];clayob=next(o for o in h['scene'].objects if o.name.startswith('Original clay plate'))
    frame(37)
    clay=BVHTree.FromPolygons([clayob.matrix_world@v.co for v in clayob.data.vertices],[tuple(x.vertices) for x in clayob.data.polygons if x.material_index!=2],all_triangles=True)
    spoon=h['scene'].objects['Original table spoon'];sp=np.asarray([v.co[:] for v in spoon.data.vertices]);fs=[tuple(x.vertices)for x in spoon.data.polygons]
    shaft=BVHTree.FromPolygons(sp.tolist(),[tri for tri in fs if max(-sp[j,1]for j in tri)<0],all_triangles=True)
    overhead=os.environ.get('SEAT_OVERHEAD')=='1'
    lo=h['loop'];auth=h['here'].parent/'spoon'/h['role']/h['clip']/'anatomy.json'
    if auth.is_file():marks=json.loads(auth.read_text())
    else:
        marks=json.loads((h['here'].parents[1]/'playtest-blender-v2/dining-spoon-v4/hand-calibration/right-surface-patches.json').read_text())['surfacePatches']
    surf.read();pinches=[]
    for label in ('thumbPad','indexPad','middleRadial'):
        p=marks[label];pinches.append(Vector(np.asarray(p['barycentric'])@surf.full[p['nativeVertexIDs']]))
    prop0=h['prop'];fix=Rotation.from_euler('x',90,degrees=True)
    ref=h['sit'][sj];rot=Rotation.from_matrix(ref[:3,:3])*fix
    native=np.eye(4);native[:3,:3]=rot.as_matrix();native[:3,3]=ref[:3,3]-rot.apply(prop0['propGrip'])
    P1=C@Matrix(native)@C.transposed();P0=C@Matrix.Translation(Vector(prop0['parkOrigin']))@C.transposed()
    pins=[P1.inverted()@v for v in pinches];pivot=(pins[0]+pins[1])/2
    axle=(pins[1]-pins[0]).normalized();stem=C.to_3x3()@Vector((0,0,1))
    base=[b.matrix.copy()for b in (a,f,w)];A,E,W=[m.translation for m in base];qa0,qf0,qw0=[m.to_quaternion()for m in base]
    G=P1.inverted()@base[2];upL=(E-A).length;foreL=(W-E).length
    handup=qw0.inverted()@(E-A);handfore=qw0.inverted()@(W-E)
    ih=qw0.inverted();ctrl=[b for b in (a,f,w,socket)]
    def local(b,q):
        rest=b.parent.matrix@b.parent.bone.matrix_local.inverted()@b.bone.matrix_local
        b.rotation_quaternion=rest.to_quaternion().inverted()@q
    def apply(u,pars,save=False):
        angle,plane,uproll,froll,griproll,shift,lift=pars
        s=h['smooth'](u);v=1-s
        # Interpolate the registered pinch, which remains on the handle.
        q=P0.to_quaternion().slerp(P1.to_quaternion(),s)
        center=(P0@pivot).lerp(P1@pivot,s)+Vector((0,0,lift*.001*math.sin(math.pi*u)**2))
        P=Matrix.LocRotScale(center-q@pivot,q,None)
        if overhead:
            nativeSign=1 if side=='Right' else -1
            original=(G.translation-pivot).normalized()
            wristDir=C.to_3x3()@Vector((nativeSign*math.sin(math.radians(griproll)),max(.18,math.cos(math.radians(griproll))),-math.sin(math.radians(shift+32)))).normalized()
            oriented=Quaternion(wristDir,math.radians(angle))@original.rotation_difference(wristDir)
            mat=Quaternion().slerp(oriented,v)
        else:mat=Quaternion(axle,math.radians(angle*v))@Quaternion(stem,math.radians(griproll*v))
        pivoted=Matrix.Translation(pivot+stem*((0 if overhead else shift)*.001*v))@mat.to_matrix().to_4x4()@Matrix.Translation(-pivot)
        hand=P@pivoted@G;target=hand.translation;hq=hand.to_quaternion()
        reach=target-A;D=reach.length;axis=reach.normalized()
        excess=max(0,D-upL-foreL+.00015,abs(upL-foreL)-D+.00015)
        d=(upL*upL+D*D-foreL*foreL)/(2*max(D,.001))
        d=max(-upL,min(upL,d));wristRef=hq@ih@qf0
        if overhead:
            neutralFore=hq@w.bone.matrix_local.to_quaternion().inverted()@f.bone.matrix_local.to_quaternion()
            wristRef=wristRef.slerp(neutralFore,v)
        restVector=qf0.inverted()@(W-E)
        e0=target-wristRef@restVector;v0=e0-A;v0-=axis*axis.dot(v0)
        if v0.length<.001:v0=E-A-axis*axis.dot(E-A)
        e=A+axis*d+(Quaternion(axis,math.radians(plane*v))@v0.normalized())*math.sqrt(max(.00000001,upL*upL-d*d))
        qA=(hq@handup).rotation_difference(e-A)@hq@ih@qa0@Quaternion((0,1,0),math.radians(uproll*v))
        qF=(wristRef@restVector).rotation_difference(target-e)@wristRef@Quaternion((0,1,0),math.radians(froll*v))
        local(a,qA);update();local(f,qF);update();local(w,hq);update()
        if save:
            pn=np.asarray(C.transposed()@P@C);rot=Rotation.from_matrix(pn[:3,:3])
            sm=np.eye(4);sm[:3,:3]=(rot*fix.inv()).as_matrix();sm[:3,3]=pn[:3,3]+rot.apply(prop0['propGrip'])
            socket.matrix=Matrix(h['C']@sm@r.invbind[sj]@h['C'].T@h['B'][sj]);update()
            return [b.matrix_basis.copy()for b in ctrl]
        surf.read();g=surf.geometry();hits=len(g.overlap(table))+len(g.overlap(chair))
        m=np.asarray(P);metal=BVHTree.FromPolygons((sp@m[:3,:3].T+m[:3,3]).tolist(),fs,all_triangles=True)
        hard=len(metal.overlap(table))+len(metal.overlap(clay))
        bend,tw=surf.wrist();fold=surf.crease();hm=(w.head-target).length
        val=(85+min(120,hits)*.45 if hits else 0)+(80+min(120,hard)*.5 if hard else 0)
        val+=max(0,fold-4)*2.1+max(0,bend-52)*1.35+max(0,abs(tw)-24)*.8
        val+=excess*4000+max(0,hm-.0001)*4500+max(0,f.head.z-a.head.z+.04)*80
        if overhead:
            inv=np.asarray(P.inverted())
            for label,weight in [('thumbPad',2.),('indexPad',2.),('middleRadial',.45)]:
                mark=marks[label];pos=np.asarray(mark['barycentric'])@surf.full[mark['nativeVertexIDs']]
                gap=1000*shaft.find_nearest(Vector(inv[:3,:3]@pos+inv[:3,3]))[3]
                val+=max(0,gap-2)*weight
        return val
    memo={}
    def grad(k):
        if k not in memo:
            vs=[apply(u,k)for u in (0,.15,.32,.5,.68,.84,1)]
            memo[k]=max(vs)+.9*np.mean(vs)+sum(abs(x)*y for x,y in zip(k,[.015,.011,.008,.008,.025,.04,.002]))
        return memo[k]
    seeds=[]
    for tilt,pole in itertools.product([-105,-75,-45,-15,0,20,45,75,110,150,180],[-105,-55,0,55,105,175]):
        for sideways in ((-35,0,35)if overhead else (0,)):
            k=(tilt,pole,0,0,sideways,0,66);seeds.append((grad(k),k))
    best=min(seeds)[1]
    for _,seed in sorted(seeds)[:3]:
        trial=seed
        for scale in (1,.5,.25):
            for j,step,lim in [(0,32,180),(1,40,180),(3,30,170),(2,45,180),(4,25,110),(5,8,25),(6,20,110)]:
                candidates=[trial]
                for sign in (-2,-1,1,2):
                    k=list(trial);k[j]=round(max(20 if j==6 else -lim,min(lim,k[j]+sign*step*scale)));candidates.append(tuple(k))
                trial=min(candidates,key=grad)
            if grad(trial)<3:break
        if grad(trial)<grad(best):best=trial
        if grad(best)<3:break
    ts=np.arange(25,37.001,.25)
    keys=[apply((t-25)/12,best,True) for t in ts]
    # Hold the seated lower body, relaxed idle arm and three-digit grip. All
    # loaded elbow/forearm/key positions were evaluated on the matching rig.
    for t,ms in zip(ts,keys):
        for j,n in enumerate(r.names):h['key'](h['rig'].pose.bones[n],h['end'][j],t)
        for b,m in zip(ctrl,ms):h['key'](b,m,t)
    for j in range(len(r.names)):h['park'][j]=h['end'][j]
    for b,m in zip(ctrl,keys[0]):h['park'][r.names.index(b.name)]=m
    for t in h['knots']:
        if t<25:h['key_body'](t)
    h['curves']()
    (h['st']/'rigid-pickup.json').write_text(json.dumps({'degreesCantPoleUpperForearmShaft_slideMM_liftMM':list(best),'score':round(grad(best),3)},indent=2)+'\n')
