"""Settle each original finger pad onto its own side of the loaded spoon shaft."""
import math
import numpy as np
from mathutils import Quaternion,Vector
from mathutils.geometry import barycentric_transform
from mathutils.bvhtree import BVHTree
from scipy.spatial.transform import Rotation

def settle(h):
    side=h['side'];r=h['r'];frame=h['frame'];update=h['update'];part=h['part'];surf=h['surfaces'][side]
    patchpath=h['here'].parent/'spoon'/h['role']/h['clip']/'anatomy.json'
    patches=h['read'](patchpath)if patchpath.is_file()else h['read'](h['here'].parents[1]/'playtest-blender-v2/dining-spoon-v4/hand-calibration/right-surface-patches.json')['surfacePatches']
    spoon=h['scene'].objects['Original table spoon']
    geom=np.array([v.co[:]for v in spoon.data.vertices]);faces=[tuple(p.vertices)for p in spoon.data.polygons if np.mean([-geom[j,1] for j in p.vertices])<-.016]
    shaft=BVHTree.FromPolygons(geom.tolist(),faces,all_triangles=True)
    C=h['C'];sj=r.ix[h['prop']['socket']]
    names=(('Thumb','thumbPad'),('Index','indexPad'),('Middle','middleRadial'));ts=np.arange(25,37.001,.25)
    roots={d:[part(side+'Hand'+d+str(k)) for k in (1,2,3)]for d,_ in names}
    snapshots={};qfix=Rotation.from_euler('x',90,degrees=True);grip=np.array(h['prop']['propGrip'])
    for t in ts:
        frame(t)
        n=C.T@np.asarray(part(h['prop']['socket']).matrix)@h['ib'][sj]@C@h['bind'][sj]
        rot=Rotation.from_matrix(n[:3,:3])*qfix;origin=n[:3,3]-rot.apply(grip)
        M=np.eye(4);M[:3,:3]=rot.as_matrix();M[:3,3]=origin;M=C@M@C.T
        snapshots[t]=M
    # A fingertip can roll across neighboring triangles during the pickup.
    # Follow an actual material point on the same anatomically oriented pad.
    from check_cup_clearance import mesh
    _,tri=mesh(h['ASSETS']/h['definition']['model'])
    rest=np.asarray([v.co[:]for v in h['body'].data.vertices])
    padtris={};J=(r.weights[:,:,None]*(r.joints[:,:,None]==np.arange(len(r.names)))).sum(1)
    for digit,label in names:
        mark=patches[label];ids=mark['nativeVertexIDs'];coords=rest[ids];n=np.cross(coords[1]-coords[0],coords[2]-coords[0]);n/=np.linalg.norm(n)
        ctr=np.asarray(mark['barycentric'])@coords
        which=[j for j,name in enumerate(r.names) if side+'Hand'+digit in name]
        choose=tri[np.isin(J[tri].mean(1).argmax(1),which)];pts=rest[choose];nr=np.cross(pts[:,1]-pts[:,0],pts[:,2]-pts[:,0]);nr/=np.maximum(1e-12,np.linalg.norm(nr,axis=1,keepdims=True))
        keep=(np.linalg.norm(pts.mean(1)-ctr,axis=1)<.022)&(nr@n>-.12)
        padtris[digit]=np.vstack([choose[keep],ids])
    solutions=[]
    before=[];after=[]
    for t in ts:
        frame(t);tool=snapshots[t];inv=np.linalg.inv(tool);sol={}
        for digit,label in names:
            patch=patches[label];ids=patch['nativeVertexIDs'];weights=np.array(patch['barycentric'])
            bones=roots[digit];original=[b.matrix_basis.copy()for b in bones]
            def point():
                surf.read();return Vector(weights@surf.full[ids])
            def closest(v):
                local=inv[:3,:3]@np.asarray(v)+inv[:3,3];hit,_,_,gap=shaft.find_nearest(Vector(local))
                return Vector(tool[:3,:3]@np.asarray(hit)+tool[:3,3]),gap
            p=point();goal,old=closest(p)
            if h['os'].environ.get('SEAT_ROLLINGPAD')=='1':
                # Reattach the working landmark to the closest point of this
                # pad. Only the material triangle and barycentrics change.
                raw=surf.full.copy();lf=padtris[digit];vv=np.unique(lf)
                localraw=raw@inv[:3,:3].T+inv[:3,3]
                tree=BVHTree.FromPolygons(localraw.tolist(),lf.tolist(),all_triangles=True)
                best=(old,None)
                for j in np.unique(faces):
                    hit,n,idx,dist=tree.find_nearest(Vector(geom[j]))
                    if dist<best[0]:
                        verts=lf[idx];coords=localraw[verts]
                        u=barycentric_transform(hit,*map(Vector,coords),Vector((1,0,0)),Vector((0,1,0)),Vector((0,0,1)))
                        best=(dist,(verts,np.asarray(u),geom[j]))
                for j in vv:
                    hit,n,idx,dist=shaft.find_nearest(Vector(localraw[j]))
                    if dist<best[0]:best=(dist,([j],np.array([1.]),np.asarray(hit)))
                if best[1] is not None:
                    old,(ids,weights,hit)=best
                    p=point();goal=Vector(tool[:3,:3]@hit+tool[:3,3])
            if t==37 or old<.0016:
                sol[digit]=original;continue
            target=goal+(p-goal).normalized()*.00055
            # Move the identified pad using actual rotations about its three
            # original finger joints. The evaluated skin determines acceptance.
            for _ in range(10 if h['os'].environ.get('SEAT_KNUCKLES')=='1' else 5):
                for b,base in zip(reversed(bones),reversed(original)):
                    current=point();dst=(target-current).length
                    if dst<.0006:break
                    vec=current-b.head;want=target-b.head
                    if min(vec.length,want.length)<.003:continue
                    turn=vec.rotation_difference(want)
                    delta=min(.78,math.radians(12)/max(.0001,turn.angle))
                    ang=Quaternion().slerp(turn,delta);q=b.matrix.to_quaternion();pre=b.rotation_quaternion.copy()
                    parent=b.parent.matrix@b.parent.bone.matrix_local.inverted()@b.bone.matrix_local
                    targetq=parent.to_quaternion().inverted()@ang@q
                    maxang=math.radians(72 if h['os'].environ.get('SEAT_KNUCKLES')=='1' else (45 if digit=='Middle' else 28))*min(1,(37-t)/1.5)
                    relative=base.to_quaternion().rotation_difference(targetq);angle=min(relative.angle,2*math.pi-relative.angle)
                    if angle>maxang:targetq=base.to_quaternion().slerp(targetq,maxang/angle)
                    b.rotation_quaternion=targetq;update()
                    if (point()-target).length>dst+.00005:b.rotation_quaternion=pre;update()
            corrected=point();_,gap=closest(corrected)
            if gap>old:
                for b,m in zip(bones,original):b.matrix_basis=m
                update();gap=old
            # Never push a finger into the wood. Favor the bounded source pose
            # in cases where the parked handle lies very close to the surface.
            surf.read()
            if surf.geometry().overlap(h['table']):
                corrected=[b.matrix_basis.copy() for b in bones];gap=old
                for fraction in (.70,.42,.22,.10,0):
                    for b,base,result in zip(bones,original,corrected):b.matrix_basis=h['blend'](base,result,fraction)
                    update();p1=point()
                    if not surf.geometry().overlap(h['table']):
                        _,gap=closest(p1);break
            before.append(old);after.append(gap)
            sol[digit]=[b.matrix_basis.copy()for b in bones]
        solutions.append(sol)
    for t,sol in zip(ts,solutions):
        for digit,label in names:
            for b,m in zip(roots[digit],sol[digit]):h['key'](b,m,t)
    for digit,label in names:
        for b,m in zip(roots[digit],solutions[0][digit]):h['park'][r.names.index(b.name)]=m
    for f in h['knots']:
        if f<25:h['key_body'](f)
    h['curves']()
    (h['st']/'finger-fit.json').write_text(h['json'].dumps(dict(adjustedPads=len(before),originalMaxMM=round(1000*max(before,default=0),2),fittedMaxMM=round(1000*max(after,default=0),2)))+'\n')
