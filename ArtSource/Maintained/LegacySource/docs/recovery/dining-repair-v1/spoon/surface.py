"""Measure longitudinal wrist hinges and physical fixture clearance in Blender."""
from collections import defaultdict
import math
import numpy as np
from mathutils.bvhtree import BVHTree


def unit(a):
    return a/np.maximum(np.linalg.norm(a,axis=-1,keepdims=True),1e-12)

class ArmSurface:
    def __init__(self,h,side):
        self.h=h;mesh=h['body'].data;r=h['r'];self.side=side
        self.full=np.empty((r.n,3),'f')
        mesh.vertices.foreach_get('co',self.full.ravel())
        f=np.array([list(p.vertices) for p in mesh.polygons]);p=self.full
        w=lambda jj:np.sum(r.weights*np.isin(r.joints,jj),axis=1)[f].mean(axis=1)
        base=w([r.ix[side+'ForeArm'],r.ix[side+'Hand']])
        a,b,c=p[f].transpose(1,0,2);area=np.linalg.norm(np.cross(b-a,c-a),axis=1)
        lens=np.max([np.linalg.norm(p[f[:,i]]-p[f[:,j]],axis=1) for i,j in ((0,1),(1,2),(2,0))],axis=0)
        ed=defaultdict(list);_,weld=np.unique(p.round(5),axis=0,return_inverse=True)
        for j in np.flatnonzero((base>.55)&(area>1e-8)):
            A,B,C=weld[f[j]]
            for u,v in ((A,B),(B,C),(C,A)):ed[tuple(sorted((u,v)))].append(j)
        pair=np.array([l for l in ed.values() if len(l)==2],int)
        eb=h['part'](side+'ForeArm').bone.head_local;wr=h['part'](side+'Hand').bone.head_local
        frac=((p[f].mean(axis=1)-np.asarray(eb))@np.asarray((wr-eb).normalized()))/(wr-eb).length
        norm=unit(np.cross(b-a,c-a))
        def angle(n,pair):return np.degrees(np.arccos(np.clip((n[pair[:,0]]*n[pair[:,1]]).sum(axis=1),-1.,1.)))
        rest=angle(norm,pair);reg=(rest<50)&((lens*lens/np.maximum(area,1e-10)>3.2)[pair].any(1))&(lens[pair].max(1)>.024)&(frac[pair].mean(1)>.42)&(frac[pair].mean(1)<1.12)
        self.original=rest[reg];self.tri=f[pair[reg]]
        self.ids,self.tris=np.unique(f[w([j for n,j in r.ix.items() if n.startswith(side+'Hand') or n in (side+'Arm',side+'ForeArm')])>.52],return_inverse=True)
        self.tris=self.tris.reshape(-1,3).tolist()
        self.lower_ids,self.lower_faces=np.unique(f[w([j for n,j in r.ix.items() if n.startswith(side+'Hand') or n==side+'ForeArm'])>.51],return_inverse=True)
        self.lower_faces=self.lower_faces.reshape(-1,3).tolist()
    def read(self):
        self.h['evaluated'](self.h['body']).data.vertices.foreach_get('co',self.full.ravel())
    def geometry(self):
        return BVHTree.FromPolygons(self.full[self.ids].tolist(),self.tris,all_triangles=True)
    def lower_geometry(self):
        return BVHTree.FromPolygons(self.full[self.lower_ids].tolist(),self.lower_faces,all_triangles=True)
    def crease(self):
        if not len(self.original):return 0
        a,b,c=self.full[self.tri].transpose(2,0,1,3)
        normals=unit(np.cross(b-a,c-a));angle=np.degrees(np.arccos(np.clip((normals[:,0]*normals[:,1]).sum(axis=1),-1,1)))
        excessive=np.minimum(angle-83,angle-self.original-50)
        return max(0,float(excessive.max()))
    def wrist(self):
        part=self.h['part'];fore=part(self.side+'ForeArm');hand=part(self.side+'Hand')
        relative=(fore.bone.matrix_local.inverted()@hand.bone.matrix_local).inverted()@fore.matrix.inverted()@hand.matrix
        twist=math.degrees(relative.to_quaternion().to_swing_twist('Y')[1])
        bend=math.degrees((hand.head-fore.head).angle(part(self.side+'HandMiddle1').head-hand.head))
        return bend,twist
