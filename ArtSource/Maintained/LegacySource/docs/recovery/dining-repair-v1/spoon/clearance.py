"""Adjust Blender control curves against evaluated facial, arm and fixture meshes."""
import math
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree
import numpy as np


def adjust(h):
    r,side=h['r'],h['side'];body=h['body'];scene=h['scene'];spoon=h['spoon']
    key,update=h['key'],h['update'];C3=h['C3']
    def tree(v,f):return BVHTree.FromPolygons(v,f,all_triangles=True)
    verts=lambda ob:[ob.matrix_world@v.co for v in ob.data.vertices]
    face=lambda ob:[tuple(p.vertices) for p in ob.data.polygons]
    inn=next(o for o in scene.objects if o.name.startswith('Inn | seat'))
    iv=verts(inn);table=tree(iv,[f for f in face(inn) if min(-iv[i].y for i in f)>.227])
    plate=next(o for o in scene.objects if o.name.startswith('Original clay plate'))
    clay=tree(verts(plate),[tuple(p.vertices) for p in plate.data.polygons if p.material_index!=2])
    bf=np.asarray(face(body))
    def faces(joints):
        w=(r.weights*np.isin(r.joints,joints)).sum(axis=1)[bf].mean(axis=1)
        selected=bf[w>.52]
        used,remap=np.unique(selected,return_inverse=True)
        return used.tolist(),remap.reshape(-1,3).tolist()
    armids,armfaces=faces([j for n,j in r.ix.items() if n.startswith(side+'Hand') or n in (side+'Arm',side+'ForeArm')])
    headids,headfaces=faces([r.ix['Head'],r.ix['Neck']])
    bowls=[f for f in face(spoon) if max(-spoon.data.vertices[i].co.y for i in f)>.060]
    wrist=h['src'].ctrl(side+' wrist');elbow=h['src'].ctrl(side+' elbow')
    def arm():
        v=h['evaluated'](body).data.vertices
        return tree([v[i].co.copy() for i in armids],armfaces)
    def head():
        v=h['evaluated'](body).data.vertices
        return tree([v[i].co.copy() for i in headids],headfaces)
    def bowl():return tree(verts(h['evaluated'](spoon)),bowls)
    source=[]
    # Snapshot unadjusted values before adding keys, to prevent corrections
    # from accumulating along the same F-curve on successive passes.
    frames=range(1,92)
    for f in frames:
        scene.frame_set(f);update()
        source.append((f,wrist.matrix_basis.copy(),elbow.matrix_basis.copy()))
    changes=[]
    for f,wm,em in source:
        scene.frame_set(f);update()
        wrist.matrix_basis=wm;elbow.matrix_basis=em;update()
        va=arm();error=len(va.overlap(table))+len(va.overlap(clay))
        if 25<=f<=70:
            surface=head();offset=0.
            while offset<.060 and bowl().overlap(surface):
                offset+=.003
                wm.translation+=C3@Vector((0,0,.003))
                wrist.matrix_basis=wm;update()
            if offset:
                wm.translation+=C3@Vector((0,0,.0025))
                wrist.matrix_basis=wm;update()
        else:offset=0.
        if error:
            upper=h['part'](side+'Arm').head.copy()
            axis=(wm.translation-upper).normalized()
            direction=em.translation-upper
            trials=[]
            for degrees in (0,10,-10,20,-20,32,-32,44,-44,60,-60,80,-80,100,-100):
                v=upper+Quaternion(axis,math.radians(degrees))@direction
                elbow.matrix_basis=Matrix.Translation(v);update()
                skin=arm()
                contacts=len(skin.overlap(table))+len(skin.overlap(clay))
                trials.append((contacts,abs(degrees),degrees,v.copy()))
                if not contacts:break
            _,_,angle,position=min(trials,key=lambda x:(x[0],x[1]))
            if angle:
                margin=angle+math.copysign(5,angle)
                candidate=upper+Quaternion(axis,math.radians(margin))@direction
                elbow.matrix_basis=Matrix.Translation(candidate);update()
                skin=arm()
                if not skin.overlap(table) and not skin.overlap(clay):position=candidate
            em=Matrix.Translation(position)
        else:angle=0
        changes.append((f,wm.copy(),em.copy(),round(offset,4),angle))
    for f,wm,em,offset,angle in changes:
        key(wrist,wm,f);key(elbow,em,f)
    # Use bounded handles on control keys. Explicitly copy seam values.
    key(wrist,changes[0][1],91);key(elbow,changes[0][2],91)
    for fc in h['act'].fcurves:
        for k in fc.keyframe_points:
            k.interpolation='BEZIER';k.handle_left_type=k.handle_right_type='AUTO_CLAMPED'
    scene.frame_set(1);update()
    import json
    (h['project']/'route-adjustments.json').write_text(json.dumps([[f,off,a] for f,_,__,off,a in changes]))
