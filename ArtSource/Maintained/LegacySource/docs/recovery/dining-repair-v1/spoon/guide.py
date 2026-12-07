"""Choose one continuous IK guide for a loop from individual Blender test poses."""
import itertools,json,math,os
from mathutils import Matrix,Vector,Quaternion
from mathutils.bvhtree import BVHTree
import numpy as np
from surface import ArmSurface

def guide(h):
    side=h['side'];sg=h['sign'];r=h['r'];scene=h['scene'];update=h['update'];src=h['src']
    active=ArmSurface(h,side);w=src.ctrl(side+' wrist');e=src.ctrl(side+' elbow');trim=scene.objects[side+' | forearm axial fine control']
    prop=h['spoon_in_hand'];sp=h['spoon'];edge=h['C3']@h['edge'];rad=math.radians
    arm=h['part'](side+'Arm');arm.constraints.get('Share rotation through upper arm and elbow').influence=0.
    import bpy
    upref=bpy.data.objects.new(side+' | constant upper roll',None);scene.collection.objects.link(upref)
    constraint=arm.constraints.new('COPY_ROTATION');constraint.name='Upper longitudinal roll';constraint.target=upref
    constraint.owner_space=constraint.target_space='LOCAL';constraint.use_x=False;constraint.use_z=False;constraint.mix_mode='AFTER'
    exact=os.environ.get('DINER_EXACT_FOREARM')=='1'
    if exact:
        # Aim the deform forearm in exactly the hand's native neutral frame.
        # The two-link mechanism still determines its head; the reach sphere
        # below supplies a compatible elbow/wrist pair without changing length.
        fore=h['fore'];hand=h['hand'];goal=bpy.data.objects.new(side+' | neutral wrist orientation',None);scene.collection.objects.link(goal)
        goal.parent=rig=h['rig'];goal.parent_type='BONE';goal.parent_bone=w.name
        orient=hand.bone.matrix_local.to_quaternion().inverted()@fore.bone.matrix_local.to_quaternion()
        goal.matrix_basis=Matrix.LocRotScale(Vector((0,-w.length,0)),orient,None)
        c=fore.constraints.new('COPY_ROTATION');c.name='Matched native forearm and wrist orientation'
        c.target=goal;c.owner_space=c.target_space='WORLD'
    scene.objects[h['idle']+' | forearm axial fine control'].rotation_euler.y=0
    inn=next(o for o in scene.objects if o.name.startswith('Inn | seat'));v=[inn.matrix_world@t.co for t in inn.data.vertices]
    table=BVHTree.FromPolygons(v,[tuple(f.vertices)for f in inn.data.polygons if min(-v[i].y for i in f.vertices)>.227],all_triangles=True)
    plate=next(o for o in scene.objects if o.name.startswith('Original clay plate'))
    clay=BVHTree.FromPolygons([plate.matrix_world@v.co for v in plate.data.vertices],[tuple(f.vertices)for f in plate.data.polygons if f.material_index!=2],all_triangles=True)
    bodyfaces=np.array([tuple(f.vertices) for f in h['body'].data.polygons]);head_weight=(r.weights*np.isin(r.joints,[r.ix['Head'],r.ix['Neck']])).sum(1)
    hid,hfaces=np.unique(bodyfaces[head_weight[bodyfaces].mean(1)>.51],return_inverse=True);hfaces=hfaces.reshape(-1,3).tolist()
    src_verts=[v.co.copy() for v in sp.data.vertices];spfaces=[tuple(f.vertices) for f in sp.data.polygons]
    heads={};snapshots={}
    for f in [int(k[0])for k in h['keys']]:
        scene.frame_set(f);update()
        active.read();heads[f]=BVHTree.FromPolygons(active.full[hid].tolist(),hfaces,all_triangles=True)
        m=w.matrix_basis@prop;snapshots[f]=(m,m@edge,arm.head.copy())
    def pose(f,params):
        yaw,xpole,zpole,ypole,trimdeg,pitch,bank,upperdeg=params
        upref.rotation_euler.y=rad(upperdeg)
        m,point,upper=snapshots[f]
        q=Quaternion((0,0,1),rad(yaw*sg))@Quaternion((1,0,0),rad(pitch))@m.to_quaternion()@Quaternion((0,1,0),rad(bank))
        target=Matrix.LocRotScale(point-q@edge,q,None)@prop.inverted()
        if os.environ.get('DINER_NEUTRAL_GUIDE'):
            # The rim and the native neutral wrist/forearm define a fixed
            # second link. Intersect its reach about the rim with the original
            # upper-arm reach, then drive the original Blender two-bone IK.
            fore=h['fore'];hand=h['hand']
            elbow_in_hand=hand.bone.matrix_local.inverted()@fore.bone.head_local
            neutral=target@elbow_in_hand
            length=(fore.bone.head_local-arm.bone.head_local).length
            reach=(point-upper);D=reach.length;axis=reach.normalized()
            lower=(neutral-point).length
            x=max(-length,min(length,(length*length+D*D-lower*lower)/(2*D)))
            normal=neutral-upper-axis*axis.dot(neutral-upper)
            if normal.length<.001:normal=h['C3']@Vector((sg*.3,-.2,-.3))
            n=Quaternion(axis,rad(xpole*100))@normal.normalized()
            goal=upper+axis*x+n*math.sqrt(max(.00001,length*length-x*x))
            A=(neutral-point).rotation_difference(goal-point)
            # Axial orientation of the spoon/forearm assembly around the
            # constrained contact ray still leaves both physical marks fixed.
            A=Quaternion((goal-point).normalized(),rad(zpole*75))@A
            target=Matrix.LocRotScale(point+A@(target.translation-point),A@target.to_quaternion(),None)
            pole=upper+(goal-upper)*2.5
            return target,Matrix.Translation(pole),rad(trimdeg)
        pole=upper+h['C3']@Vector((xpole*sg,ypole,zpole))
        return target,Matrix.Translation(pole),rad(trimdeg)
    def setpose(tw,ep,ax):
        w.matrix_basis=tw; e.matrix_basis=ep;trim.rotation_euler.y=ax;update()
        if not exact:return ep
        A=arm.head.copy();axis=(tw.translation-A).normalized()
        neutral=tw@(h['hand'].bone.matrix_local.inverted()@h['fore'].bone.head_local)
        want=neutral-A;want=(want-axis*axis.dot(want)).normalized()
        got=h['fore'].head-A;got=(got-axis*axis.dot(got)).normalized()
        angle=math.atan2(axis.dot(got.cross(want)),got.dot(want))
        if abs(angle)<.0001:return ep
        choices=[]
        for signed in (angle,-angle):
            v=Matrix.Translation(A+Quaternion(axis,signed)@(ep.translation-A))
            e.matrix_basis=v;update();choices.append(((h['fore'].head-neutral).length,v))
        out=min(choices,key=lambda x:x[0])[1];e.matrix_basis=out;update();return out
    memo={}
    def grade(params):
        if params in memo:return memo[params]
        scores=[];seps=[]
        for f in (1,15,22,31,39,46,59,69,80):
            scene.frame_set(f);tw,ep,ax=pose(f,params);ep=setpose(tw,ep,ax);active.read()
            mesh=active.geometry();hits=len(mesh.overlap(table))+len(mesh.overlap(clay))
            face=heads[f];hits+=len(active.lower_geometry().overlap(face))
            # A small forward lip adjustment follows this pass; active hand
            # and forearm must nevertheless be outside the actual head.
            if f not in (46,):hits+=len(BVHTree.FromPolygons([(tw@prop)@v for v in src_verts],spfaces,all_triangles=True).overlap(face))
            bend,twist=active.wrist();crease=active.crease()
            upper=arm.head;reach=(tw.translation-upper);v=ep.translation-upper;axis=reach.normalized()
            elbow=h['part'](side+'ForeArm').head
            inside=max(0,sg*(h['ci'].to_3x3()@(upper-elbow)).x-.035)
            score=(60+min(120,hits)*.37 if hits else 0)+1.3*max(0,crease-3)+1.5*max(0,bend-48)+1.5*max(0,abs(twist)-18)+max(0,.12-reach.length)*250+max(0,.14-(v-axis*axis.dot(v)).length)*300+inside*90
            scores.append(score);seps.append((tw.translation-elbow).length)
        val=max(scores)+np.mean(scores)*1.4+sum(abs(i)*j for i,j in zip(params,[.025,.08,.05,.05,.06,.08,.08,.045]))
        memo[params]=val;return val
    # Each trial is a single guide throughout the motion. No per-frame pole
    # changes or interpolated switches between two elbow IK branches.
    best=(0,.18,-.32,-.18,0,0,0,0)
    for _ in range(2):
        for i,values in [(0,[-65,-45,-30,-15,0,15,30,45,65]),(1,[-.30,-.12,.06,.18,.34,.50]),(2,[-.54,-.38,-.20,-.05,.10,.26]),(3,[-.44,-.30,-.16,0,.20,.35]),(4,[-25,-15,-8,0,8,15,25]),(5,[-20,-10,0,10,20]),(6,[-25,-12,0,12,25]),(7,[-70,-45,-25,0,25,45,70])]:
            candidates=[best]
            for v in values:
                row=list(best);row[i]=v;candidates.append(tuple(row))
            best=min(candidates,key=grade)
    if grade(best)>18:
        # Different constant elbow sectors can have identical penalties at the
        # beginning. Try an orthogonal starting configuration before accepting.
        seeds=sorted([(a,b,c,d,0,0,0,0) for a,b,c,d in itertools.product((-45,0,45),(-.15,.25),(-.35,.12),(-.30,.14))],key=grade)[:2]
        for start in seeds:
            trial=start
            for i,values in [(0,[-75,-50,-25,0,25,50,75]),(4,[-20,-10,0,10,20]),(5,[-18,0,18]),(6,[-20,0,20]),(1,[-.25,0,.25,.50]),(3,[-.40,-.18,.10,.30]),(7,[-80,-55,-30,0,30,55,80])]:
                candidates=[trial]
                for v in values:
                    row=list(trial);row[i]=v;candidates.append(tuple(row))
                trial=min(candidates,key=grade)
            if grade(trial)<grade(best):best=trial
    for f in snapshots:
        scene.frame_set(f);tw,ep,ax=pose(f,best);ep=setpose(tw,ep,ax);h['key'](w,tw,f);h['key'](e,ep,f);trim.rotation_euler.y=ax;trim.keyframe_insert('rotation_euler',index=1,frame=f)
    (h['project']/'guide.json').write_text(json.dumps({'parameters':best,'score':grade(best),'trials':len(memo)}))
    scene.frame_set(1);update()
