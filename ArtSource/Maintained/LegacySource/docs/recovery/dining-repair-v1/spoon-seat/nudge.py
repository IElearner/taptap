"""Center the held shaft between the two original fingertip surfaces at pickup."""
import itertools,math
import numpy as np
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
from scipy.spatial.transform import Rotation


def boundary_edges(faces):
    faces=np.asarray(faces)
    return np.unique(np.sort(np.concatenate([faces[:,[0,1]],faces[:,[1,2]],faces[:,[2,0]]]),axis=1),axis=0)

def interior_distance(a,b):
    p=a[:,None,0];q=b[None,:,0];u=a[:,None,1]-p;v=b[None,:,1]-q;w=p-q
    dot=lambda x,y:np.sum(x*y,axis=-1)
    uu=dot(u,u);vv=dot(v,v);uv=dot(u,v);uw=dot(u,w);vw=dot(v,w);den=uu*vv-uv*uv
    with np.errstate(divide='ignore',invalid='ignore'):
        ss=(uv*vw-vv*uw)/den;tt=(uu*vw-uv*uw)/den
        valid=(den>1e-18)&(ss>=0)&(ss<=1)&(tt>=0)&(tt<=1)
        return float(np.where(valid,np.linalg.norm(w+ss[...,None]*u-tt[...,None]*v,axis=2),np.inf).min())

def center(h):
    s=h['side'];frame=h['frame'];part=h['part'];update=h['update'];surf=h['surfaces'][s];r=h['r']
    c=h['C'];sj=r.ix[h['prop']['socket']];socket=part(h['prop']['socket'])
    a,f,w=[part(s+k)for k in ('Arm','ForeArm','Hand')];bs=(a,f,w,socket)
    marks=h['read'](h['here'].parent/'spoon'/h['role']/h['clip']/'anatomy.json')
    sp=h['scene'].objects['Original table spoon'];v=np.array([v.co[:]for v in sp.data.vertices]);tri=np.array([tuple(p.vertices)for p in sp.data.polygons]);handle=tri[-v[tri,1].mean(1)<-.016]
    shaft=BVHTree.FromPolygons(v.tolist(),handle.tolist(),all_triangles=True);tips=np.unique(handle)
    from check_cup_clearance import mesh
    _,tr=mesh(h['ASSETS']/h['definition']['model'])
    rest=np.array([v.co[:] for v in h['body'].data.vertices])
    J=(r.weights[:,:,None]*(r.joints[:,:,None]==np.arange(len(r.names)))).sum(1);label=J[tr].mean(1).argmax(1);patches=[]
    for digit,name in [('Thumb','thumbPad'),('Index','indexPad')]:
        mark=marks[name];ids=mark['nativeVertexIDs'];coords=rest[ids];n=np.cross(coords[1]-coords[0],coords[2]-coords[0]);n/=np.linalg.norm(n)
        center=np.array(mark['barycentric'])@coords;js=[j for j,name in enumerate(r.names)if s+'Hand'+digit in name]
        fs=tr[np.isin(label,js)];pts=rest[fs];norm=np.cross(pts[:,1]-pts[:,0],pts[:,2]-pts[:,0]);norm/=np.maximum(1e-12,np.linalg.norm(norm,axis=1,keepdims=True))
        choose=fs[(np.linalg.norm(pts.mean(1)-center,axis=1)<.022)&(norm@n>-.12)];ids,tris=np.unique(np.vstack([choose,ids]),return_inverse=True)
        faces=tris.reshape(-1,3);patches.append((ids,faces.tolist(),boundary_edges(faces)))
    toolEdges=v[boundary_edges(handle)]
    def sample(t):
        frame(t);M=socket.matrix.copy();n=c.T@np.asarray(M)@h['ib'][sj]@c@h['bind'][sj];q=Rotation.from_matrix(n[:3,:3])*Rotation.from_euler('x',90,degrees=True)
        p=np.eye(4);p[:3,:3]=q.as_matrix();p[:3,3]=n[:3,3]-q.apply(h['prop']['propGrip'])
        return [b.matrix.copy()for b in bs],np.linalg.inv(c@p@c.T)
    probes=np.arange(25,27.51,.25);snap=[sample(t) for t in probes]
    def pose(t,vec,save=False):
        frame(t);ms,inv=snap[int(round((t-25)*4))]
        A,E,W=[m.translation for m in ms[:3]];weight=h['smooth']((27.5-t)/2.5);delta=Vector(vec)*.001*weight
        target=W+delta;ax=(target-A).normalized();D=(target-A).length;la=(E-A).length;lf=(W-E).length
        along=max(-la,min(la,(la*la+D*D-lf*lf)/(2*D)));pole=E-A;pole-=ax*ax.dot(pole)
        el=A+ax*along+pole.normalized()*math.sqrt(max(1e-10,la*la-along*along))
        for b,m,turn in [(a,ms[0],(E-A).rotation_difference(el-A)),(f,ms[1],(W-E).rotation_difference(target-el))]:
            par=b.parent.matrix@b.parent.bone.matrix_local.inverted()@b.bone.matrix_local
            b.rotation_quaternion=par.to_quaternion().inverted()@turn@m.to_quaternion();update()
        ref=w.parent.matrix@w.parent.bone.matrix_local.inverted()@w.bone.matrix_local;w.rotation_quaternion=ref.to_quaternion().inverted()@ms[2].to_quaternion();update()
        socket.matrix=ms[3];update()
        if save:return [b.matrix_basis.copy()for b in bs]
        surf.read();hard=len(surf.geometry().overlap(h['table']));gaps=[]
        for ids,faces,edges in patches:
            xyz=surf.full[ids]@inv[:3,:3].T+inv[:3,3]
            g=BVHTree.FromPolygons(xyz.tolist(),faces,all_triangles=True)
            dist=0 if g.overlap(shaft) else min(min(shaft.find_nearest(Vector(x))[3]for x in xyz),min(g.find_nearest(Vector(x))[3]for x in v[tips]))
            if dist:dist=min(dist,interior_distance(xyz[edges],toolEdges))
            gaps.append(dist*1000)
        return 70+hard*.35 if hard else max(gaps)+.12*sum(gaps)
    scaled=[(v,.5*np.mean([pose(t,v) for t in (25,25.25,25.75)])+pose(25,v)+.022*np.linalg.norm(v)) for v in itertools.product((-4,-2,0,2,4),repeat=3)]
    opt=min(scaled,key=lambda x:x[1]);best=opt[0]
    if h['os'].environ.get('SEAT_FINE_CENTER')=='1':
        def grade(v):
            return max(pose(t,v) for t in (25,25.25,25.5,25.75,26))+pose(25,v)*.3+.015*np.linalg.norm(v)
        for step in (5,2,1):
            for j in (0,1,2):
                opts=[]
                for diff in (-2,-1,0,1,2):
                    k=list(best);k[j]+=step*diff;opts.append(tuple(k))
                best=min(opts,key=grade)
        opt=(best,grade(best))
    ks=[pose(t,best,True)for t in probes]
    for t,ms in zip(probes,ks):
        for b,m in zip(bs,ms):h['key'](b,m,t)
    for b,m in zip(bs,ks[0]):h['park'][r.names.index(b.name)]=m
    for t in h['knots']:
        if t<25:h['key_body'](t)
    h['curves']();(h['st']/'pad-centering.json').write_text(h['json'].dumps(dict(shiftMM=best,score=opt[1]))+'\n')
