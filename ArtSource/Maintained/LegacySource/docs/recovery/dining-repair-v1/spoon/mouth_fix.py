"""Fit a real metal rim vertex to the registered lip, testing the head geometry."""
import math
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree
import numpy as np
from surface import ArmSurface


def touch(h):
    scene=h['scene'];side=h['side'];r=h['r'];update=h['update']
    body=h['body'];spoon=h['spoon'];wrist=h['src'].ctrl(side+' wrist');elbow=h['src'].ctrl(side+' elbow')
    spoon_rel=h['spoon_in_hand'];tri=np.array([tuple(f.vertices) for f in body.data.polygons])
    sw=(r.weights*np.isin(r.joints,[r.ix['Head'],r.ix['Neck']])).sum(axis=1)
    hids,hf=np.unique(tri[sw[tri].mean(1)>.50],return_inverse=True);hf=hf.reshape(-1,3).tolist()
    bp=np.array([v.co[:] for v in spoon.data.vertices])
    sf=[tuple(f.vertices) for f in spoon.data.polygons if max(-spoon.data.vertices[j].co.y for j in f.vertices)>.060]
    ids=np.unique(sf)
    lipids=h['mouth']['originalHeadFaceVertexIndices'];bw=np.asarray(h['mouth']['barycentric'])
    inn=next(o for o in scene.objects if o.name.startswith('Inn | seat'))
    ip=[inn.matrix_world@v.co for v in inn.data.vertices]
    tf=[tuple(p.vertices) for p in inn.data.polygons if min(-ip[i].y for i in p.vertices)>.227]
    table=BVHTree.FromPolygons(ip,tf,all_triangles=True)
    trim=scene.objects[side+' | forearm axial fine control']
    src=[]
    for f in np.arange(39,59.01,.5):
        scene.frame_set(int(f),subframe=float(f%1));update();src.append((float(f),wrist.matrix_basis.copy(),elbow.matrix_basis.copy(),trim.rotation_euler.y))
    surface=ArmSurface(h,side)
    solutions=[]
    for f,wm,em,ax in src:
        scene.frame_set(int(f),subframe=float(f%1));update();surface.read()
        if f<=40 or f>=58:
            solutions.append((f,wm,em,ax));continue
        lip=bw@surface.full[lipids]
        hf_tree=BVHTree.FromPolygons(surface.full[hids].tolist(),hf,all_triangles=True)
        original=wm@spoon_rel
        q=original.to_quaternion();p=original.translation
        strength=min(1,max(0,(f-40)/6),max(0,(58-f)/7))
        strength=strength*strength*(3-2*strength)
        raw=bp@np.asarray(q.to_matrix()).T
        # The editor's -Y faces forward. Probe different lip surface normals
        # on the actual original face to account for each nose, beard and chin.
        directions=[np.array((x,-1,z)) for x,z in [(0,0),(.25,0),(-.25,0),(0,.35),(0,-.35),(.5,.2),(-.5,.2),(.5,-.2),(-.5,-.2),(0,.7),(0,-.7),(.8,.2),(-.8,.2)]]
        candidates=[]
        for d in directions:
            d=d/np.linalg.norm(d);idx=ids[np.argmin(raw[ids]@d)]
            for separation in (.002,.004,.007,.010,.014):
                centre=lip+d*separation-raw[idx]
                blended=np.asarray(p)*(1-strength)+centre*strength
                t=BVHTree.FromPolygons((raw+blended).tolist(),sf,all_triangles=True)
                if t.overlap(hf_tree):continue
                if BVHTree.FromPolygons((raw+blended).tolist(),[tuple(p.vertices) for p in spoon.data.polygons],all_triangles=True).overlap(hf_tree):continue
                gap=t.find_nearest(Vector(lip))[3]
                # Prefer small, gradual corrections and side views where the
                # mouth remains visible. Use actual surface distance at taste.
                score=np.linalg.norm(blended-np.asarray(p))*.23+gap*strength
                candidates.append((score,blended,gap))
                break
        if not candidates:solutions.append((f,wm,em,ax));continue
        upper=h['part'](side+'Arm').head.copy()
        originals=[]
        for base_score,translation,gap in sorted(candidates,key=lambda x:x[0])[:5]:
            m=original.copy();m.translation=Vector(translation)
            wgoal=m@spoon_rel.inverted()
            wrist.matrix_basis=wgoal
            axis=(wgoal.translation-upper).normalized()
            for offset in (0,9,-9,20,-20,32,-32):
                delta=Quaternion(axis,math.radians(offset))
                egoal=Matrix.Translation(upper+delta@(em.translation-upper))
                elbow.matrix_basis=egoal
                for extra in (0,-8,8):
                    trim.rotation_euler.y=ax+math.radians(extra);update();surface.read()
                    crease=surface.crease();hit=len(surface.geometry().overlap(table))+len(surface.lower_geometry().overlap(hf_tree))
                    bend,tw=surface.wrist()
                    grade=base_score*70+max(0,gap-.009)*500+abs(offset)*.011+abs(extra)*.016+max(0,bend-53)+max(0,abs(tw)-20)+crease*1.5+(120+hit if hit else 0)
                    originals.append((grade,wgoal.copy(),egoal,trim.rotation_euler.y))
                    if not hit and crease<4 and bend<53 and abs(tw)<20:break
                if len(originals) and originals[-1][0]<2:break
            if originals[-1][0]<1:break
        _,bestw,beste,bestt=min(originals,key=lambda x:x[0])
        solutions.append((f,bestw,beste,bestt))
    for f,m,e,a in solutions:
        h['key'](wrist,m,f);h['key'](elbow,e,f)
        trim.rotation_euler.y=a;trim.keyframe_insert('rotation_euler',index=1,frame=f)
    for fc in h['act'].fcurves:
        for k in fc.keyframe_points:k.handle_left_type=k.handle_right_type='AUTO_CLAMPED'
    scene.frame_set(1);update()
