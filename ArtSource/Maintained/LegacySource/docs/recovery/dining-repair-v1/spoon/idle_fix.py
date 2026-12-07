"""Hold the inactive hand beside the character's supported, stationary thigh."""
from mathutils import Matrix,Vector,Quaternion
from mathutils.bvhtree import BVHTree
import numpy as np
from surface import ArmSurface

def relax(h):
    scene=h['scene'];idle=h['idle'];update=h['update'];part=h['part'];arm=ArmSurface(h,idle)
    ob=next(o for o in scene.objects if o.name.startswith('Inn | seat'))
    p=[ob.matrix_world@v.co for v in ob.data.vertices]
    table=BVHTree.FromPolygons(p,[tuple(t.vertices) for t in ob.data.polygons if min(-p[i].y for i in t.vertices)>.227],all_triangles=True)
    hand=part(idle+'Hand');con=next(c for c in hand.constraints if c.type=='COPY_ROTATION')
    con.influence=0.;hand.matrix_basis=Matrix.Identity(4)
    wrist=h['src'].ctrl(idle+' wrist');elbow=h['src'].ctrl(idle+' elbow')
    trim=scene.objects[idle+' | forearm axial fine control'];sign=1 if idle=='Right' else -1
    scene.frame_set(1);update()
    wm=wrist.matrix_basis.copy();em=elbow.matrix_basis.copy();upper=part(idle+'Arm').head.copy()
    options=[]
    # The hand follows the straight continuation of that forearm. Keep all
    # absolute wrist/pole position controls constant; the torso still breathes.
    for z,x,y in [(0,0,0),(-.025,0,0),(-.050,0,0),(-.075,0,-.01),(-.10,0,-.025),(-.12,0,-.035),(-.14,0,-.04),(-.14,.025,-.04),(-.12,.04,-.055),(-.14,-.025,-.05)]:
        w=wm.copy();w.translation+=h['C3']@Vector((x*sign,y,z));axis=(w.translation-upper).normalized()
        for angle in [0,-15,15,-30,30,-50,50,-70,70,-95,95]:
            e=Matrix.Translation(upper+Quaternion(axis,np.radians(angle))@(em.translation-upper))
            bad=[]
            for f in (1,24,46,69,91):
                scene.frame_set(f);wrist.matrix_basis=w;elbow.matrix_basis=e;trim.rotation_euler.y=0;update();arm.read()
                hits=len(arm.geometry().overlap(table));bad.append((200+hits if hits else 0)+arm.crease())
            cost=max(bad)+.2*np.mean(bad)+abs(angle)*.015+abs(z)*15+abs(y)*30+abs(x)*40
            options.append((cost,w.copy(),e.copy()))
            if max(bad)<3:break
        if max(bad)<3:break
    _,bestw,beste=min(options,key=lambda x:x[0])
    for f in np.linspace(1,91,181):
        h['key'](wrist,bestw,float(f));h['key'](elbow,beste,float(f));trim.rotation_euler.y=0;trim.keyframe_insert('rotation_euler',index=1,frame=float(f))
    scene.frame_set(1);update()
