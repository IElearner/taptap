"""Transport the verified rigid forearm-to-fingertip shape along a short lifting arc.

The elbow lies at the intersection of the upper-arm and elbow-to-pinch spheres.
Forearm roll is determined by maintaining the angle between the opposed pads
and the longitudinal spoon axis. Neither bone stretching nor wrist twist is
needed to pick up a horizontal handle.
"""
import itertools,math,os
import numpy as np
from mathutils import Quaternion,Vector,Matrix
from mathutils.bvhtree import BVHTree
from scipy.spatial.transform import Rotation


def create(h):
    side=h['side'];frame=h['frame'];part=h['part'];update=h['update'];r=h['r'];C=h['C'];surf=h['surfaces'][side]
    a,f,w=[part(side+s)for s in ('Arm','ForeArm','Hand')]
    c=part(side+'Shoulder');socket=part(h['prop']['socket']);sj=r.ix[h['prop']['socket']]
    corr=Rotation.from_euler('x',90,degrees=True);grip=h['prop']['propGrip']
    patch=h['here'].parent/'spoon'/h['role']/h['clip']/'anatomy.json'
    marks=h['read'](patch)if patch.is_file()else h['read'](h['here'].parents[1]/'playtest-blender-v2/dining-spoon-v4/hand-calibration/right-surface-patches.json')['surfacePatches']
    frame(37);surf.read()
    def material(d):
        m=marks[d];return Vector(np.asarray(m['barycentric'])@surf.full[m['nativeVertexIDs']])
    pin=(material('thumbPad')+material('indexPad'))*.5
    pinAxis=(material('thumbPad')-material('indexPad')).normalized()
    n=h['sit'][sj];rot=Rotation.from_matrix(n[:3,:3])*corr
    pr=np.eye(4);pr[:3,:3]=rot.as_matrix();pr[:3,3]=n[:3,3]-rot.apply(grip)
    P1=Matrix(C@pr@C.T);pr0=np.eye(4);pr0[:3,3]=h['prop']['parkOrigin'];P0=Matrix(C@pr0@C.T)
    pinIn=P1.inverted()@pin;stem=Vector(C[:3,:3]@np.array([0.,0.,1.]));unitStem=P1.to_quaternion()@stem
    across=pinAxis.dot(unitStem)
    E=f.head.copy();A=a.head.copy();W=w.head.copy();long=(pin-E).normalized();la=(E-A).length;lf=(pin-E).length
    elbowRest=E-A
    qf=f.matrix.to_quaternion();qa=a.matrix.to_quaternion();qw=w.matrix.to_quaternion()
    origC=c.matrix.copy();origA=a.matrix.copy();cbase=c.matrix_basis.copy();jointR=w.matrix_basis.copy()
    anatomical=os.environ.get('SEAT_HINGE_PLANE')=='1'
    def basis(direction,normal):
        direction=direction.normalized();normal=normal-direction*direction.dot(normal)
        normal=normal.normalized()
        return Matrix([direction,normal,direction.cross(normal)]).transposed().to_quaternion()
    endNormal=elbowRest.cross(long).normalized()
    ua=basis(elbowRest,endNormal);uf=basis(long,endNormal)
    sgn=-1 if long.cross(pinAxis).dot(unitStem)>0 else 1
    shape=h['end'];native=list(h['rig'].pose.bones[n] for n in r.names)
    for b,m in zip(native,shape):b.matrix_basis=m
    update()
    scene=h['scene'];spoon=scene.objects['Original table spoon'];sp=np.array([v.co[:]for v in spoon.data.vertices])
    tris=[tuple(x.vertices)for x in spoon.data.polygons if np.mean([-sp[j,1]for j in x.vertices])<-.016]
    shaft=BVHTree.FromPolygons(sp.tolist(),tris,all_triangles=True)
    def loc(b,q):
        ref=b.parent.matrix@b.parent.bone.matrix_local.inverted()@b.bone.matrix_local
        b.rotation_quaternion=ref.to_quaternion().inverted()@q
    def pose(u,k,save=False):
        pole,lift,slide,armroll,clx,clz,other=k
        s=h['smooth'](u);v=1-s
        c.matrix_basis=cbase;update()
        cq=Quaternion((0,0,1),math.radians(clz*v))@Quaternion((1,0,0),math.radians(clx*v))@origC.to_quaternion()
        loc(c,cq);update();nowA=a.head.copy()
        q=P0.to_quaternion().slerp(P1.to_quaternion(),s)
        G=(P0@pinIn).lerp(P1@pinIn,s)+Vector((0,0,lift*.001*math.sin(math.pi*u)**2))
        S=q@stem;G+=S*(slide*.001*v)
        pr=Matrix.LocRotScale(G-q@(pinIn+stem*(slide*.001*v)),q,None)
        axis=(G-nowA).normalized();d=(G-nowA).length
        b=(la*la+d*d-lf*lf)/(2*max(d,.001));reach=max(0,abs(b)-la);b=max(-la,min(la,b))
        e=E-nowA;e-=axis*axis.dot(e)
        if e.length<.002:e=Vector((0,1,0));e-=axis*axis.dot(e)
        el=nowA+axis*b+(Quaternion(axis,math.radians(pole*v))@e.normalized())*math.sqrt(max(1.e-10,la*la-b*b))
        direction=(G-el).normalized()
        normal=(el-nowA).cross(direction)
        if normal.length<.0001:normal=axis.cross(e)
        normal=normal.normalized()
        align=basis(direction,normal)@uf.inverted() if anatomical else long.rotation_difference(direction)
        pad=align@pinAxis;parallel=pad.dot(direction)*S.dot(direction)
        X=pad.dot(S)-parallel;Y=direction.cross(pad).dot(S)
        mag=math.hypot(X,Y);best=math.atan2(Y,X);arc=math.acos(max(-1,min(1,(across-parallel)/max(1.e-9,mag))))
        angs=[(best+z*arc+math.pi)%(2*math.pi)-math.pi for z in (-1,1)]
        # Follow the branch coincident with the frozen arm at the final pose.
        # A distinct parked bearing is explored by gradually blending branches.
        ang=min(angs,key=abs)
        if other:
            otherAng=max(angs,key=abs);diff=(otherAng-ang+math.pi)%(2*math.pi)-math.pi;ang+=diff*v
        if anatomical:
            ang=best+sgn*arc
            if other:
                # A consistent second parked bearing can rotate toward the
                # endpoint without changing branches at a half-turn.
                phi0=math.atan2(long.cross(pinAxis).dot(unitStem),pinAxis.dot(unitStem)-pinAxis.dot(long)*unitStem.dot(long))
                ang=best-sgn*arc-2*phi0*s
        turn=Quaternion(direction,ang)@align
        # Use the terminal forearm frame as a material coordinate system.
        # An axial upper-arm adjustment is the only independent roll control.
        dest=turn@qa
        uq=(turn@elbowRest).rotation_difference(el-nowA)@dest@Quaternion((0,1,0),math.radians(armroll*v))
        if anatomical:uq=basis(el-nowA,normal)@ua.inverted()@qa@Quaternion((0,1,0),math.radians(armroll*v))
        loc(a,uq);update();loc(f,turn@qf);update();w.matrix_basis=jointR;update()
        if save:
            pn=C.T@np.asarray(pr)@C;sr=Rotation.from_matrix(pn[:3,:3])
            sm=np.eye(4);sm[:3,:3]=(sr*corr.inv()).as_matrix();sm[:3,3]=pn[:3,3]+sr.apply(grip)
            socket.matrix=Matrix(C@sm@r.invbind[sj]@C.T@h['B'][sj]);update()
            return [bone.matrix_basis.copy() for bone in (c,a,f,w,socket)]
        surf.read();geo=surf.geometry();hits=len(geo.overlap(h['table']))+len(geo.overlap(h['chair']))
        fold=surf.crease();m=np.asarray(pr.inverted());gaps=[]
        for label in ('thumbPad','indexPad','middleRadial'):
            pad=material(label);gaps.append(1000*shaft.find_nearest(Vector(m[:3,:3]@np.asarray(pad)+m[:3,3]))[3])
        sc=reach*7000+(160+min(200,hits)*.8 if hits else 0)+max(0,fold-5)*2.4
        sc+=sum(max(0,gap-3)*mult for gap,mult in zip(gaps,(1.5,1.5,.25)))+max(0,f.head.z-a.head.z+.032)*110
        return sc
    memo={}
    def grade(k):
        if k not in memo:
            vals=[];qs=[];ticks=(0,.15,.32,.5,.68,.84,1)
            for u in ticks:
                vals.append(pose(u,k))
                qs.append(np.array([tuple(b.matrix_basis.to_quaternion())for b in (c,a,f)]))
            dots=np.abs(np.sum(np.asarray(qs)[1:]*np.asarray(qs)[:-1],axis=2))
            speeds=np.degrees(2*np.arccos(np.minimum(1,dots)))/(np.diff(ticks)[:,None]*12)
            memo[k]=max(vals)+.8*np.mean(vals)+max(0,float(speeds.max())-20)*2.2+sum(abs(a)*b for a,b in zip(k,(.01,.003,.018,.012,.05,.045,.2)))
        return memo[k]
    seeds=[]
    for pole,slide,flip in itertools.product(range(-150,181,30),(-18,0,18),(0,1)):
        k=(pole,55,slide,0,0,0,flip);seeds.append((grade(k),k))
    best=min(seeds)[1]
    for _,k in sorted(seeds)[:4]:
        for scale in (1,.5,.25):
            for j,step,lim in ((0,25,175),(4,15,45),(5,18,55),(3,35,170),(2,7,34),(1,16,110)):
                opts=[k]
                for n in (-2,-1,1,2):
                    d=list(k);d[j]=round(max(18 if j==1 else -lim,min(lim,d[j]+n*step*scale)));opts.append(tuple(d))
                k=min(opts,key=grade)
            if grade(k)<3:break
        if grade(k)<grade(best):best=k
        if grade(best)<3:break
    ts=np.arange(25,37.001,.25);keys=[pose((t-25)/12,best,True)for t in ts]
    controls=[c,a,f,w,socket]
    for t,ms in zip(ts,keys):
        for b,m in zip(native,shape):h['key'](b,m,t)
        if t<37:
            for b,m in zip(controls,ms):h['key'](b,m,t)
    h['park'][:]=[m.copy()for m in shape]
    for b,m in zip(controls,keys[0]):h['park'][r.names.index(b.name)]=m
    for t in h['knots']:
        if t<25:h['key_body'](t)
    h['curves']()
    (h['st']/'locked.json').write_text(h['json'].dumps(dict(controls=list(best),score=round(grade(best),4)))+'\n')
