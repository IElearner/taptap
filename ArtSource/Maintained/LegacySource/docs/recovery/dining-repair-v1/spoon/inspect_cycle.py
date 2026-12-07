"""Measure Blender's evaluated mesh throughout the seated cycle, including folds."""
from collections import defaultdict
import json
import math

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def inspect(h):
    body,spoon,scene=h['body'],h['spoon'],h['scene']
    r=h['r'];side=h['side'];mesh=body.data
    faces=np.array([list(p.vertices) for p in mesh.polygons])
    pts=np.array([list(v.co) for v in mesh.vertices])
    def bones(*names):return list({r.ix[n] for n in names})
    def masks(*joints):return np.sum(r.weights*np.isin(r.joints,list(joints)),axis=1)[faces].mean(axis=1)
    index=r.ix
    fore=masks(index[side+'ForeArm']);hand=masks(index[side+'Hand'])
    active=masks(*[i for n,i in index.items() if n.startswith(side+'Hand') or n in (side+'ForeArm',side+'Arm')])
    head=masks(*bones('Head','Neck'))
    def normals(points,triangles):
        a,b,c=points[triangles].transpose(1,0,2)
        v=np.cross(b-a,c-a);area=np.linalg.norm(v,axis=1)
        return v/np.maximum(area[:,None],1.e-12),area
    base_norm,area=normals(pts,faces)
    # Weld UV splits solely for measuring dihedral angles. Native vertices and
    # the positions passed to the runtime retain their original indices.
    _,weld=np.unique(pts.round(5),axis=0,return_inverse=True)
    edgefaces=defaultdict(list)
    for fi in np.flatnonzero((fore+hand>.55)&(area>1e-8)):
        a,b,c=weld[faces[fi]]
        for i,j in ((a,b),(b,c),(c,a)):edgefaces[tuple(sorted((i,j)))].append(fi)
    pairs=np.asarray([pair for pair in edgefaces.values() if len(pair)==2],dtype=int).reshape(-1,2)
    def angles(normals):
        return np.degrees(np.arccos(np.clip((normals[pairs[:,0]]*normals[pairs[:,1]]).sum(axis=1),-1.,1.)))
    rest=angles(base_norm)
    lengths=np.max([np.linalg.norm(pts[faces[:,i]]-pts[faces[:,j]],axis=1) for i,j in ((0,1),(1,2),(2,0))],axis=0)
    elongated=lengths*lengths/np.maximum(area,1e-10)>3.2
    use=(rest<50)&(elongated[pairs].any(axis=1))&(lengths[pairs].max(axis=1)>.024)
    # The forearm shaft and wrist are separate from the inner-elbow crease
    # and proximal finger joints. Report both regions under their own names.
    eb=h['fore'].bone.head_local;wr=h['hand'].bone.head_local
    axis=np.asarray((wr-eb).normalized());length=(wr-eb).length
    fraction=((pts[faces].mean(axis=1)-np.array(eb))@axis)/length
    eligible=use.copy()
    use &= (fraction[pairs].mean(axis=1)>.42)&(fraction[pairs].mean(axis=1)<1.12)
    def tree(vertices,triangles):return BVHTree.FromPolygons(vertices,triangles,all_triangles=True)
    def geometry(ob):
        return [ob.matrix_world@v.co for v in ob.data.vertices],np.array([list(p.vertices) for p in ob.data.polygons])
    inn=next(o for o in scene.objects if o.name.startswith('Inn | seat'))
    pv,pf=geometry(inn);table=tree(pv,[f.tolist() for f in pf if min(-pv[i].y for i in f)>.227])
    plate=next(o for o in scene.objects if o.name.startswith('Original clay plate'))
    pv,pf=geometry(plate);food=tree(pv,pf[[p.material_index==2 for p in plate.data.polygons]].tolist());clay=tree(pv,pf[[p.material_index!=2 for p in plate.data.polygons]].tolist())
    spoonpts,spoonfaces=geometry(spoon)
    bowlfaces=[list(f) for f in spoonfaces if max(-spoon.data.vertices[i].co.y for i in f)>.060]
    shaftfaces=[list(f) for f in spoonfaces if max(-spoon.data.vertices[i].co.y for i in f)<=.060]
    headfaces=faces[head>.52].tolist();armfaces=faces[active>.55].tolist()
    from surface import ArmSurface
    idle=ArmSurface(h,h['idle'])
    ph=scene.frame_current;rows=[]
    for k in np.linspace(1,91,181):
        scene.frame_set(int(k),subframe=float(k%1));h['update']()
        ob=h['evaluated'](body);co=np.empty(3*r.n,dtype='f');ob.data.vertices.foreach_get('co',co);co=co.reshape(-1,3)
        normal,areas=normals(co,faces);fold=angles(normal)
        idx=np.where(use)[0];idx=idx[(fold[idx]-rest[idx]).argmax()] if idx.size else 0
        sk=h['evaluated'](h['rig']).pose.bones
        handbone=sk[h['hand'].name];forebone=sk[h['fore'].name]
        bind=handbone.bone.parent.matrix_local.inverted()@handbone.bone.matrix_local
        local=bind.inverted()@forebone.matrix.inverted()@handbone.matrix
        twist=math.degrees(local.to_quaternion().to_swing_twist('Y')[1])
        so=h['evaluated'](spoon)
        sv=[so.matrix_world@v.co for v in so.data.vertices]
        bv=co.tolist()
        bowl=tree(sv,bowlfaces);shaft=tree(sv,shaftfaces);arm=tree(bv,armfaces);face=tree(bv,headfaces)
        overlaps=lambda x,y:len(x.overlap(y))
        idle.full[:]=co
        idle_mesh=idle.geometry()
        idle_bend,idle_twist=idle.wrist()
        rows.append(dict(idleTable=overlaps(idle_mesh,table),idleCreaseExcess=round(idle.crease(),2),idleWristBend=round(idle_bend,2),idleWristTwist=round(idle_twist,2),frame=float(k),wristTwist=round(twist,2),wristBend=round(math.degrees((handbone.head-forebone.head).angle(sk[h['part'](side+'HandMiddle1').name].head-handbone.head)),2),worstHinge=dict(faces=pairs[idx].tolist(),neutral=round(float(rest[idx]),2),posed=round(float(fold[idx]),2)),elbowCreases=int(((fold>95)&(fold-rest>65)&eligible&(fraction[pairs].mean(axis=1)<=.42)).sum()),newDeepHinges=int(((fold>95)&(fold-rest>65)&use).sum()),bowlHead=overlaps(bowl,face),spoonTable=overlaps(bowl,table)+overlaps(shaft,table),armTable=overlaps(arm,table),armPlate=overlaps(arm,clay),bowlPlate=overlaps(bowl,clay),bowlFood=overlaps(bowl,food)))
    (h['project']/'cycle-inspection.json').write_text(json.dumps(rows,separators=(',',':'))+'\n')
    scene.frame_set(ph)
