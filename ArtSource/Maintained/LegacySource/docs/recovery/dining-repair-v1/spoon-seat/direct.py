"""Lift a parked spoon along one short arc, with independent native fingers and an anatomical elbow pole."""
import math
import numpy as np
from mathutils import Vector, Quaternion, Matrix
from scipy.spatial.transform import Rotation


def create(h):
    side=h['side'];frame=h['frame'];part=h['part'];update=h['update'];r=h['r'];C=h['C']
    a,f,w=[part(side+s) for s in ('Arm','ForeArm','Hand')]
    socket=part(h['prop']['socket']);sj=r.ix[h['prop']['socket']]
    fix=Rotation.from_euler('x',90,degrees=True);grip=h['prop']['propGrip'];surf=h['surfaces'][side]
    auth=h['here'].parent/'spoon'/h['role']/h['clip']/'anatomy.json'
    marks=h['read'](auth) if auth.exists() else h['read'](h['here'].parents[1]/'playtest-blender-v2/dining-spoon-v4/hand-calibration/right-surface-patches.json')['surfacePatches']
    def prop_transform():
        n=C.T@np.asarray(socket.matrix)@h['ib'][sj]@C@h['bind'][sj]
        q=Rotation.from_matrix(n[:3,:3])*fix;m=np.eye(4);m[:3,:3]=q.as_matrix();m[:3,3]=n[:3,3]-q.apply(grip)
        return Matrix(C@m@C.T)
    data=[]
    for t in (25,37):
        frame(t);surf.read();P=prop_transform();m=w.matrix.copy()
        cells=[np.asarray(marks[d]['barycentric'])@surf.full[marks[d]['nativeVertexIDs']] for d in ('thumbPad','indexPad')]
        pinch=Vector((cells[0]+cells[1])*.5)
        arm=[x.matrix.copy()for x in (a,f,w)]
        data.append((P,m.inverted()@pinch,P.inverted()@pinch,P.to_quaternion().inverted()@m.to_quaternion(),arm,[x.matrix_basis.copy()for x in h['rig'].pose.bones]))
    P0,L0,G0,Q0,arm0,_=data[0];P1,L1,G1,Q1,arm1,_=data[1]
    pin0=P0@G0;pin1=P1@G1
    originals=[x for x in h['rig'].pose.bones if x.name in r.names]
    frame(25);base0=[b.matrix_basis.copy()for b in originals]
    frame(37);base1=[b.matrix_basis.copy()for b in originals]
    def bend(t):return t*t*(3-2*t)
    def loc(b,q):
        ref=b.parent.matrix@b.parent.bone.matrix_local.inverted()@b.bone.matrix_local
        b.rotation_quaternion=ref.to_quaternion().inverted()@q
    def raw(t):
        u=(t-25)/12;s=bend(u);v=1-s
        for b,b0,b1 in zip(originals,base0,base1):b.matrix_basis=h['blend'](b0,b1,s)
        update()
        rot=P0.to_quaternion().slerp(P1.to_quaternion(),s)
        p=pin0.lerp(pin1,s)+Vector((0,0,.050*math.sin(math.pi*u)**2))
        rel=G0.lerp(G1,s);P=Matrix.LocRotScale(p-rot@rel,rot,None)
        qw=rot@Q0.slerp(Q1,s)
        target=p-qw@L0.lerp(L1,s)
        A=a.head.copy();axis=(target-A).normalized();D=(target-A).length
        ln1=(arm0[1].translation-arm0[0].translation).length;ln2=(arm0[2].translation-arm0[1].translation).length
        d=max(-ln1,min(ln1,(ln1*ln1+D*D-ln2*ln2)/(2*D)))
        e0=arm0[1].translation.lerp(arm1[1].translation,s)
        pole=e0-A;pole-=axis*axis.dot(pole)
        if pole.length<.001:pole=Vector((0,.1,-.2));pole-=axis*axis.dot(pole)
        E=A+axis*d+pole.normalized()*math.sqrt(max(1e-9,ln1*ln1-d*d))
        for bone,direction,ind in [(a,E-A,0),(f,target-E,1)]:
            ref=arm0[ind].to_quaternion().slerp(arm1[ind].to_quaternion(),s)
            vec=arm0[ind].to_quaternion().inverted()@(arm0[ind+1].translation-arm0[ind].translation)
            loc(bone,(ref@vec).rotation_difference(direction)@ref);update()
        loc(w,qw);update()
        pn=np.asarray(Matrix(C).transposed()@P@Matrix(C));q=Rotation.from_matrix(pn[:3,:3])
        sm=np.eye(4);sm[:3,:3]=(q*fix.inv()).as_matrix();sm[:3,3]=pn[:3,3]+q.apply(grip)
        socket.matrix=Matrix(C@sm@r.invbind[sj]@C.T@h['B'][sj]);update()
        return [b.matrix_basis.copy()for b in originals]
    times=np.arange(25,37.001,.25);samples=[base0]+[raw(t)for t in times[1:-1]]+[base1]
    for t,ms in zip(times,samples):
        for b,m in zip(originals,ms):h['key'](b,m,t)
    h['curves']()
