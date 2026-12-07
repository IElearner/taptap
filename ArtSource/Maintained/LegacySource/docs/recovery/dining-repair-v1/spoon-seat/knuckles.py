"""Clear the knuckles above a horizontal handle before closing the original finger joints."""
import math
import numpy as np
from mathutils import Vector

def raise_hand(h):
    s=h['side'];bs=[h['part'](s+k)for k in ('Arm','ForeArm','Hand')]
    a,f,w=bs;socket=h['part'](h['prop']['socket']);update=h['update'];frame=h['frame'];surf=h['surfaces'][s]
    ts=np.arange(25,37.001,.25);sources=[]
    for t in ts:
        frame(t);sources.append([b.matrix.copy()for b in (*bs,socket)])
    def pose(i,raise_mm,save=False):
        frame(ts[i]);ms=sources[i];A,E,W=[m.translation for m in ms[:3]];target=W+Vector((0,0,raise_mm*.001))
        ax=(target-A).normalized();d=(target-A).length;l1=(E-A).length;l2=(W-E).length
        along=max(-l1,min(l1,(l1*l1+d*d-l2*l2)/(2*d)));e=E-A;e-=ax*ax.dot(e)
        el=A+ax*along+e.normalized()*math.sqrt(max(1e-10,l1*l1-along*along))
        for b,q in [(a,(E-A).rotation_difference(el-A)@ms[0].to_quaternion()),(f,(W-E).rotation_difference(target-el)@ms[1].to_quaternion()),(w,ms[2].to_quaternion())]:
            par=b.parent.matrix@b.parent.bone.matrix_local.inverted()@b.bone.matrix_local
            b.rotation_quaternion=par.to_quaternion().inverted()@q;update()
        socket.matrix=ms[3];update()
        if save:return [b.matrix_basis.copy()for b in (*bs,socket)]
        surf.read();return len(surf.geometry().overlap(h['table']))
    needed=[]
    for i,t in enumerate(ts):
        lifts=[z for z in range(0,57,2)if pose(i,z)==0]
        needed.append(min(lifts)+1 if lifts and min(lifts)>0 else 0)
    if not max(needed):return
    envelope=[max(z*math.exp(-((t-b)/1.4)**2) for z,b in zip(needed,ts))*h['smooth']((37-t)*2)for t in ts]
    keys=[pose(i,z,True)for i,z in enumerate(envelope)]
    for t,ms in zip(ts,keys):
        for b,m in zip((*bs,socket),ms):h['key'](b,m,t)
    for b,m in zip((*bs,socket),keys[0]):h['park'][h['r'].names.index(b.name)]=m
    for t in h['knots']:
        if t<25:h['key_body'](t)
    h['curves']()
    (h['st']/'knuckle-clearance.json').write_text(h['json'].dumps(dict(maximumWristLiftMM=max(envelope),parkWristLiftMM=envelope[0]))+'\n')
