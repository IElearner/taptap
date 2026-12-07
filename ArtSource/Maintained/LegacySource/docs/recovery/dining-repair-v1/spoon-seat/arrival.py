"""Ease the free hand onto its authored lap support as the chair stops moving."""
import math,itertools
import numpy as np
from mathutils import Vector,Quaternion
from mathutils.bvhtree import BVHTree

def adjust(h):
    part=h['part'];s=h['idle'];frame=h['frame'];arm=part(s+'Arm');surf=h['surfaces'][s];update=h['update']
    ts=np.arange(19,25.001,.25);snap=[]
    for t in ts:
        frame(t);snap.append((arm.matrix_basis.copy(),arm.matrix.to_quaternion()))
    def use(t,knobs):
        i=int(round((t-19)*4));base,world=snap[i]
        frame(t);v=math.sin(math.pi*(t-19)/6)**1.25
        rotation=Quaternion((0,0,1),math.radians(knobs[2]*v))@Quaternion((0,1,0),math.radians(knobs[1]*v))@Quaternion((1,0,0),math.radians(knobs[0]*v))
        ref=arm.parent.matrix@arm.parent.bone.matrix_local.inverted()@arm.bone.matrix_local
        arm.rotation_quaternion=ref.to_quaternion().inverted()@rotation@world;update()
    def grade(knobs):
        scores=[]
        for t in ts[:-1]:
            use(t,knobs);surf.read();v=surf.full[surf.ids]+np.asarray(h['offset'])*h['approach_weight'](t)
            tree=BVHTree.FromPolygons(v.tolist(),surf.tris,all_triangles=True)
            chair=len(tree.overlap(h['chair']));scores.append(max(0,chair-40)*15+chair*.1+len(tree.overlap(h['table']))*20+max(0,surf.crease()-8)*3)
        return max(scores)+sum(scores)/len(scores)+sum(abs(x)for x in knobs)*.04
    best=(0,0,0)
    for step in (12,5,2):
        for j in (0,1,2):
            t=[]
            for off in (-2,-1,0,1,2):
                k=list(best);k[j]+=step*off;t.append(tuple(k))
            best=min(t,key=grade)
    solutions=[]
    for t in ts:use(t,best);solutions.append(arm.matrix_basis.copy())
    for t,m in zip(ts,solutions):h['key'](arm,m,t)
    h['curves']()
    (h['st']/'arrival.json').write_text(h['json'].dumps(dict(armArcDegrees=best))+'\n')
