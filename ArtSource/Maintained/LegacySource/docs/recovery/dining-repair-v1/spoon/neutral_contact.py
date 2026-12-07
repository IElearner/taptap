"""Close the original two-link arm to a registered spoon-rim target with neutral wrist."""
import math
import numpy as np
from mathutils import Matrix,Quaternion,Vector
from mathutils.bvhtree import BVHTree
from surface import ArmSurface

def solve(h):
    side=h['side'];scene=h['scene'];update=h['update'];sp=h['spoon'];G=h['spoon_in_hand'];edge=h['C3']@h['edge']
    W=h['src'].ctrl(side+' wrist');P=h['src'].ctrl(side+' elbow')
    fore=h['fore'];hand=h['hand'];arm=h['part'](side+'Arm');rel=hand.bone.matrix_local.inverted()@fore.bone.head_local;upper=(arm.bone.head_local-fore.bone.head_local).length
    active=ArmSurface(h,side);r=h['r'];co=np.array([v.co[:] for v in sp.data.vertices]);fs=[tuple(p.vertices) for p in sp.data.polygons];bf=[f for f in fs if max(-co[i,1] for i in f)>.060];bi=np.unique(bf)
    bodyf=np.array([tuple(p.vertices) for p in h['body'].data.polygons]);w=(r.weights*np.isin(r.joints,[r.ix['Head'],r.ix['Neck']])).sum(1)
    hi,ind=np.unique(bodyf[w[bodyf].mean(1)>.51],return_inverse=True);ind=ind.reshape(-1,3).tolist()
    tree=lambda v,f:BVHTree.FromPolygons(v,f,all_triangles=True)
    inn=next(o for o in scene.objects if o.name.startswith('Inn | seat'));ip=[inn.matrix_world@v.co for v in inn.data.vertices]
    table=tree(ip,[tuple(p.vertices) for p in inn.data.polygons if min(-ip[i].y for i in p.vertices)>.227])
    plate=next(o for o in scene.objects if o.name.startswith('Original clay plate'));clay=tree([plate.matrix_world@v.co for v in plate.data.vertices],[tuple(p.vertices)for p in plate.data.polygons if p.material_index!=2])
    frames=np.linspace(1,91,181);snap=[]
    for i,f in enumerate(frames):
        scene.frame_set(int(f),subframe=float(f%1));update();active.read();m=W.matrix_basis@G
        lip=Vector(np.asarray(h['mouth']['barycentric'])@active.full[h['mouth']['originalHeadFaceVertexIndices']])
        snap.append((m,arm.head.copy(),lip,tree(active.full[hi].tolist(),ind)))
    def candidate(i,params,do=False):
        m,A,lip,head=snap[i];plane,twist,off,up=params;f=frames[i];sco=1 if side=='Right' else -1
        strength=max(0,min(1,(f-37)/9,(60-f)/9));strength=strength*strength*(3-2*strength)
        q=m.to_quaternion();local=edge.copy()
        towards=Vector((0,-1,.1)).normalized()
        if strength:
            raw=co@np.array(q.to_matrix()).T
            support=Vector(co[bi[np.argmin(raw[bi]@np.array(towards))]])
            local=local.lerp(support,strength)
        point=m@local
        point=point.lerp(lip+towards*(.002+off*.001)+Vector((0,0,up*.001)),strength)
        tool=Matrix.LocRotScale(point-q@local,q,None);wrist=tool@G.inverted();e0=wrist@rel
        delta=point-A;axis=delta.normalized();D=delta.length;lower=(e0-point).length
        xx=max(-upper,min(upper,(upper*upper+D*D-lower*lower)/(2*D)))
        direction=e0-A-axis*axis.dot(e0-A);direction.normalize()
        direction=Quaternion(axis,math.radians(plane)*strength)@direction
        elbow=A+axis*xx+direction*math.sqrt(max(1e-10,upper*upper-xx*xx))
        turn=Quaternion((elbow-point).normalized(),math.radians(twist)*strength)@(e0-point).rotation_difference(elbow-point)
        wrist=Matrix.LocRotScale(point+turn@(wrist.translation-point),turn@wrist.to_quaternion(),None)
        pole=Matrix.Translation(A+(elbow-A)*2.5)
        W.matrix_basis=wrist;P.matrix_basis=pole;update()
        # Actual Blender pole calibration is measured in its solved chain.
        a=(wrist.translation-A).normalized();g=elbow-A;n=fore.head-A
        g-=a*a.dot(g);n-=a*a.dot(n)
        correct=math.atan2(a.dot(n.cross(g)),n.dot(g))
        if abs(correct)>.0008:
            vals=[]
            for amt in (correct,-correct):
                ep=Matrix.Translation(A+Quaternion(a,amt)@(pole.translation-A));P.matrix_basis=ep;update()
                vals.append(((fore.head-elbow).length,ep))
            pole=min(vals,key=lambda z:z[0])[1];P.matrix_basis=pole;update()
        if do:return wrist,pole
        active.read();M=h['evaluated'](sp).matrix_world
        coords=(co@np.array(M.to_3x3()).T+np.array(M.translation)).tolist();whole=tree(coords,fs);bowl=tree(coords,bf);lowerarm=active.lower_geometry();am=active.geometry()
        hits=sum(len(p.overlap(t))for p,t in [(whole,head),(lowerarm,head),(whole,table),(am,table),(bowl,clay),(am,clay)])
        target_error=(M@local-point).length*1000;gap=bowl.find_nearest(lip)[3]*1000 if 46<=f<=51 else 0
        return (50+min(200,hits)*.3 if hits else 0)+max(0,target_error-2)*1.5+max(0,gap-6)*2+active.crease()
    probes=[74,80,86,90,100,106,112];memo={}
    def grade(params):
        if params not in memo:
            vals=[]
            for i in probes:scene.frame_set(int(frames[i]),subframe=float(frames[i]%1));vals.append(candidate(i,params))
            memo[params]=max(vals)+.7*np.mean(vals)+abs(params[0])*.015+abs(params[1])*.025+abs(params[2])*.05
        return memo[params]
    best=(0,0,0,0)
    for cycle in range(2):
        for j,vs in [(0,[-100,-70,-45,-20,0,20,45,70,100]),(1,[-80,-50,-25,0,25,50,80]),(2,[0,2,5,9]),(3,[-6,-3,0,3,6])]:
            c=[best]
            for v in vs:
                x=list(best);x[j]=v;c.append(tuple(x))
            best=min(c,key=grade)
    sols=[]
    for i,f in enumerate(frames):
        scene.frame_set(int(f),subframe=float(f%1));sols.append(candidate(i,best,True))
    for f,(w,e) in zip(frames,sols):h['key'](W,w,float(f));h['key'](P,e,float(f))
    scene.frame_set(1);update()
    print('NEUTRAL CONTACT',best,grade(best),flush=True)
