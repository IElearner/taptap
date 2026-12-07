"""Register individual neutral-hand skin triangles by anatomy and directed rays."""
import json

from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform


def hand_frame(joint, side, digit):
    at = lambda name: joint(side+'Hand'+name)
    long = (at(digit+'3')-at(digit+'2') if digit else at('Middle1')-at(''))
    scale = long.length
    long.normalize()
    radial = at('Index1')-at('Pinky1')
    radial = (radial-long*long.dot(radial)).normalized()
    # Reflection from native to editor coordinates reverses handedness.
    palm = radial.cross(long).normalized() * (1 if side=='Right' else -1)
    return Matrix((long,radial,palm)).transposed(), scale


def register(src, side, folder):
    source = src.Model(src.ASSETS/'tripo-cast-v1/utSerf/utSerf.mdl')
    import numpy as np
    bind = np.linalg.inv(source.invbind)
    template = json.loads((folder/'dining-spoon-v4/hand-calibration/right-surface-patches.json').read_text())['surfacePatches']
    src_joint=lambda name:src.vec(bind[source.ix[name],:3,3])
    joint=lambda name:src.bone(name).bone.head_local.copy()
    me=src.body.data
    points=[v.co.copy() for v in me.vertices]
    result={}
    for label,digit in [('palm',''),('dorsum',''),('thumbPad','Thumb'),('indexPad','Index'),('middleRadial','Middle')]:
        sample=template[label]
        ref, ref_scale=hand_frame(src_joint,'Right',digit)
        frame, scale=hand_frame(joint,side,digit)
        suffix='Hand'+(digit+'3' if digit else '')
        reference=src_joint('Right'+suffix)
        center=joint(side+suffix)+frame @ (ref.inverted() @ (src.vec(sample['nativePositionM'])-reference))*(scale/ref_scale)
        axis=(frame @ (ref.inverted() @ src.vec(sample['nativeOutwardNormal']))).normalized()
        # Restrict rays to this finger's native weighted triangles. An adjacent
        # finger, sleeve, or back of the hand cannot become a substitute target.
        allowed={j for n,j in src.r.ix.items() if (n.startswith(side+'Hand'+digit) if digit else n==side+'Hand' or n.startswith(side+'Hand') and n.endswith('1'))}
        weights=np.sum(src.r.weights*np.isin(src.r.joints,list(allowed)),axis=1)
        faces=[list(p.vertices) for p in me.polygons if sum(weights[v] for v in p.vertices)>1.20]
        tree=BVHTree.FromPolygons(points,faces,all_triangles=True)
        step=scale*.10
        offsets=[(0,0)]+[(i,j) for rings in range(1,16) for i in range(-rings,rings+1) for j in range(-rings,rings+1) if max(abs(i),abs(j))==rings]
        for i,j in offsets:
            origin=center+axis*.15+frame.col[0]*i*step+frame.col[1]*j*step
            hit,normal,index,_=tree.ray_cast(origin,-axis,.30)
            if hit is None:continue
            ids=faces[index]
            tri=[points[k] for k in ids]
            if (tri[1]-tri[0]).cross(tri[2]-tri[0]).dot(axis)<0:
                ids=[ids[0],ids[2],ids[1]]
                tri=[points[k] for k in ids]
            bary=barycentric_transform(hit,*tri,Vector((1,0,0)),Vector((0,1,0)),Vector((0,0,1)))
            result[label]={'nativeVertexIDs':ids,'barycentric':list(bary),'rayOffsetInPhalanxLengths':[i*.10,j*.10],'outwardRayEditor':list(axis)}
            break
        else:raise ValueError('No matching anatomical surface: '+side+label)
    return result
