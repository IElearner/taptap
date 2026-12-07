"""Balance axial rotation between neighboring native arm bones without moving the hand."""
import math
import numpy as np
from mathutils import Quaternion


def fit(h):
    surf=h['surfaces'][h['side']];frame=h['frame'];update=h['update'];part=h['part'];side=h['side']
    a,f,w=[part(side+n)for n in ('Arm','ForeArm','Hand')];bs=(a,f,w)
    # Start before grasp so any needed change at park appears gradually.
    ts=np.arange(15,37.001,.25);snap=[]
    for t in ts:
        frame(t);snap.append(([b.matrix.copy()for b in bs],[b.matrix_basis.copy()for b in bs]))
    def pose(t,values,store=False):
        frame(t);i=int(round((t-15)*4));ms,local=snap[i]
        for b,m in zip(bs,local):b.matrix_basis=m
        update()
        for b,m,angle in zip(bs,ms,(*values,0)):
            ref=b.parent.matrix@b.parent.bone.matrix_local.inverted()@b.bone.matrix_local
            b.rotation_quaternion=ref.to_quaternion().inverted()@m.to_quaternion()@Quaternion((0,1,0),math.radians(float(angle)));update()
        if store:return [b.matrix_basis.copy()for b in bs]
        surf.read();g=surf.geometry()
        if t<25:
            from mathutils.bvhtree import BVHTree
            v=surf.full[surf.ids]+np.asarray(h['offset'])*h['approach_weight'](t)
            g=BVHTree.FromPolygons(v.tolist(),surf.tris,all_triangles=True)
        hits=len(g.overlap(h['table']))+len(g.overlap(h['chair']));fold=surf.crease();bend,tw=surf.wrist()
        return (95+min(hits,120)*.60 if hits else 0)+max(0,fold-3)*2.8+max(0,abs(tw)-38)*.42+max(0,bend-56)*.4
    nodes=list(range(15,38));past={};prev={};history=[]
    for t in nodes:
        angles=[0] if t in (15,37) else list(range(-100,101,20))
        scored=[]
        for up in angles:
            for low in angles:
                pair=(up,low);sc=pose(t,pair)+.009*(abs(up)+abs(low))
                scored.append((sc,pair))
        fine=[]
        for sc,(up,low)in sorted(scored)[:6]:
            if len(angles)>1:
                fine.extend((pose(t,(up+x,low+y))+.009*(abs(up+x)+abs(low+y)),(up+x,low+y))for x in (-8,0,8) for y in (-8,0,8))
        candidates={k:val for val,k in [*scored,*fine]}
        parents={};now={}
        if t==15:now={(0,0):0};parents[(0,0)]=None
        else:
            for k,val in candidates.items():
                row=min((cost+.055*(abs(old[0]-k[0])+abs(old[1]-k[1]))+.24*max(abs(old[0]-k[0]),abs(old[1]-k[1]))+1.8*max(0,abs(old[0]-k[0])-17,abs(old[1]-k[1])-17),old)for old,cost in prev.items())
                now[k]=val+row[0];parents[k]=row[1]
        # Keep plausible alternatives until the frozen zero-twist endpoint.
        prev=dict(sorted(now.items(),key=lambda x:x[1])[:35]);history.append(parents)
    path=[];k=(0,0)
    for links in reversed(history):
        path.append(k);k=links[k]
    path=path[::-1];keys=[]
    for t in ts:
        par=tuple(np.interp(t,nodes,np.asarray(path)[:,i])for i in (0,1));keys.append(pose(t,par,True))
    for t,ms in zip(ts,keys):
        for b,m in zip(bs,ms):h['key'](b,m,t)
    h['curves']();(h['st']/'twist-distribution.json').write_text(h['json'].dumps(dict(frames=nodes,upperAndForearmDegrees=path))+'\n')
