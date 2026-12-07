"""Check the sampled real utensil, character and seat-two furniture in Blender."""
from mathutils.bvhtree import BVHTree
from collections import Counter
import json
import math
import numpy as np


def scan(h):
    rig,body,spoon=h['rig'],h['body'],h['spoon']
    scene=h['scene'];dep=h['bpy'].context.evaluated_depsgraph_get()
    def objgeo(ob):
        ev=ob.evaluated_get(dep)
        return [ev.matrix_world@v.co for v in ev.data.vertices], [tuple(p.vertices) for p in ev.data.polygons]
    def tree(v,f):return BVHTree.FromPolygons(v,f,all_triangles=True)
    inn=next(o for o in scene.objects if o.name.startswith('Inn | seat'))
    gv,gf=objgeo(inn)
    table=tree(gv,[p for p in gf if min(-gv[i].y for i in p)>.227])
    plate=next(o for o in scene.objects if o.name.startswith('Original clay plate'))
    pv,pf=objgeo(plate)
    food=tree(pv,[f for f,p in zip(pf,plate.data.polygons) if p.material_index==2])
    clay=tree(pv,[f for f,p in zip(pf,plate.data.polygons) if p.material_index!=2])
    bv,bf=objgeo(body)
    groups=[]
    for face in bf:
        weights=Counter()
        for v in face:
            for g in body.data.vertices[v].groups:weights[body.vertex_groups[g.group].name.split(':')[-1]]+=g.weight
        groups.append(weights.most_common(1)[0][0])
    active=np.array([g.startswith(('RightHand','RightForeArm','RightArm')) for g in groups])
    arm_faces=[face for face,used in zip(bf,active) if used]
    arm_groups=[name for name,used in zip(groups,active) if used]
    lower_arm=[face for face,n in zip(bf,groups) if n=='RightForeArm' or n.startswith('RightHand')]
    headbody=[face for face,n in zip(bf,groups) if n in ('Head','Neck','Spine','Spine1','Spine2','Hips')]
    propfaces=[tuple(p.vertices) for p in spoon.data.polygons]
    bowlhead=[f for f in propfaces if max(-spoon.data.vertices[i].co.y for i in f)>.06]
    shaft=[f for f in propfaces if f not in bowlhead]
    rows=[]
    for k in np.linspace(1,h['frames'],2*h['frames']-1):
        scene.frame_set(int(k),subframe=float(k%1));h['update']()
        ev=body.evaluated_get(dep)
        bv=[v.co.copy() for v in ev.data.vertices]
        sp=spoon.evaluated_get(dep)
        sv=[sp.matrix_world@v.co for v in sp.data.vertices]
        bodytree=tree(bv,bf);shafttree=tree(sv,shaft);bowltree=tree(sv,bowlhead);arms=tree(bv,arm_faces);torso=tree(bv,headbody)
        collisions=Counter(groups[i] for i in {a for a,b in bodytree.overlap(shafttree)})
        row={'frame':k,'shaftContacts':dict(collisions),'bowlBody':dict(Counter(groups[i] for i in {a for a,b in bodytree.overlap(bowltree)})),
             'bowlFood':len(bowltree.overlap(food)), 'bowlPlate':len(bowltree.overlap(clay)),
             'shaftTable':len(shafttree.overlap(table)),'bowlTable':len(bowltree.overlap(table)),
             'armTable':len(arms.overlap(table)), 'handPlate':len(arms.overlap(clay))}
        bones=rig.evaluated_get(dep).pose.bones
        H,E,F=[bones[h['part'](n).name].head.copy() for n in ('RightHand','RightForeArm','RightHandMiddle1')]
        lower=tree(bv,lower_arm)
        row['forearmOrHandTorsoOverlaps']=len(lower.overlap(torso))
        w=bones[h['hand'].name];e=bones[h['fore'].name]
        wrist_rest=w.bone.parent.matrix_local.inverted() @ w.bone.matrix_local
        swing=wrist_rest.inverted() @ e.matrix.inverted() @ w.matrix
        _,twist=swing.to_quaternion().to_swing_twist('Y')
        row['wristAxialDegrees']=math.degrees(twist)
        row['tableGroups']=dict(Counter(arm_groups[i] for i in {a for a,b in arms.overlap(table)}))
        row['wristBendDegrees']=math.degrees((H-E).angle(F-H))
        rows.append(row)
    (h['HERE']/'cycle-audit.json').write_text(json.dumps(rows,indent=2)+'\n')
    print('CYCLE',[(k,[r['frame'] for r in rows if r[k]][::2]) for k in ('bowlBody','bowlFood','bowlPlate','shaftTable','armTable','handPlate')])
