"""Measure the two hinges bordering the identified forearm triangle."""
import math
import numpy as np

def measure(stage):
    body,scene,rig=stage['body'],stage['scene'],stage['rig']
    from mathutils import Vector
    rows=[]
    for f in np.linspace(1,91,181):
        scene.frame_set(int(f),subframe=float(f%1));stage['update']()
        verts=stage['evaluated'](body).data.vertices
        P=lambda ids:[verts[j].co.copy() for j in ids]
        normals=[]
        for face in [(394,361,4849),(402,394,4849),(402,4849,4954)]:
            a,b,c=P(face);normals.append((b-a).cross(c-a).normalized())
        joint=stage['evaluated'](rig).pose.bones
        w=joint[stage['hand'].name];e=joint[stage['fore'].name]
        rest=w.bone.parent.matrix_local.inverted()@w.bone.matrix_local
        rel=rest.inverted()@e.matrix.inverted()@w.matrix
        _,twist=rel.to_quaternion().to_swing_twist('Y')
        finger=joint[stage['part']('RightHandMiddle1').name]
        rows.append([f,*[math.degrees(normals[i].angle(normals[i+1])) for i in (0,1)],math.degrees(twist),math.degrees((w.head-e.head).angle(finger.head-w.head))])
    return np.array(rows)
