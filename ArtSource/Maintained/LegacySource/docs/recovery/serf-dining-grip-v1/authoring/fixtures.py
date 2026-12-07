"""Extract intact pieces of timber from the Inn's original building mesh at seat 2."""
import importlib.util
import sys
from pathlib import Path
from xml.etree import ElementTree as ET

import bpy
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from mathutils import Matrix,Vector,Quaternion
from math import radians

def complete_furniture(src,old):
    inn=src.PROFILES['buildings']['htInn']
    seat=inn['recipes']['dining']['dining'][1]
    prefab=ET.parse(src.ASSETS/inn['prefab'])
    def attr(node,k):return node.find("attribute[@name='"+k+"']").get('value')
    structure=next(n for n in prefab.findall('node') if attr(n,'Name')=='Structure')
    mdl=attr(structure.find('component'),'Model').split(';')[1]
    model=src.Model(src.ASSETS/mdl)
    file=src.Reader(src.ASSETS/mdl)
    file.i=model.start+model.n*model.stride
    assert file.take('I')==1
    n,size=file.take('2I')
    indices=np.frombuffer(file.buf,'<u'+str(size),n,file.i)
    file.i+=n*size
    allfaces=[];materials=[]
    for slot in range(file.take('I')):
        assert file.take('I')==0 and file.take('I')==1
        _,_,_,_,start,count=file.take('f5I')
        fac=indices[start:start+count].reshape(-1,3)
        allfaces.extend(fac);materials.extend([slot]*len(fac))
    faces=np.asarray(allfaces)
    yaw=Quaternion((0,1,0),radians(-seat['yawDeg']))
    points=(model.xyz+np.fromstring(attr(structure,'Position'),sep=' ')-seat['feet'])@np.asarray(yaw.to_matrix()).T
    unique,vertex_lookup=np.unique(points.round(5),axis=0,return_inverse=True)
    fs=vertex_lookup[faces]
    edges=fs[:,[0,1,1,2,2,0]].reshape(-1,2).T
    _,islands=connected_components(coo_matrix((np.ones(edges.shape[1]),edges),shape=(len(unique),len(unique))),directed=False)
    selected=[]
    for i in np.unique(islands):
        verts=unique[islands==i];lo=verts.min(0);hi=verts.max(0)
        chair=lo[0]>-.25 and hi[0]<.25 and lo[2]>-.30 and hi[2]<.238
        table=lo[0]>-.375 and hi[0]<.375 and lo[2]>.227 and hi[2]<1.34
        if (chair or table) and hi[1]>.09 and hi[1]<.88 and lo[1]>-.07:selected.append(i)
    mask=np.isin(islands[fs[:,0]],selected)
    faces=faces[mask]
    verts=points@src.C[:3,:3].T
    normals=model.field(12,3)@np.asarray(yaw.to_matrix()).T@src.C[:3,:3].T
    a,b,c=verts[faces].transpose(1,0,2)
    if np.median((np.cross(b-a,c-a)*normals[faces[:,0]]).sum(1))<0:faces=faces[:,::-1]
    used,reverse=np.unique(faces,return_inverse=True)
    data=bpy.data.meshes.new('Seat 2 | intact chair and table')
    data.from_pydata(verts[used].tolist(),[],reverse.reshape(-1,3).tolist())
    data.update()
    for mat in old.data.materials:data.materials.append(mat)
    uvs=model.field(28,2).copy();uvs[:,1]=1-uvs[:,1]
    data.uv_layers.new(name='Original UV').data.foreach_set('uv',uvs[faces].astype('f').ravel())
    for poly,slot in zip(data.polygons,np.asarray(materials)[mask]):poly.material_index=slot;poly.use_smooth=True
    old.data=data
    old.name='Inn | seat 2, complete two-place table and chair'
