"""Simplify the skinned serf in the target pose, with welded geometry and per-corner UVs."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

import numpy as np

def simplify_blender(source, target):
    import bpy
    arrays = np.load(source)
    positions, faces, uv = (arrays[k] for k in ('positions','faces','uv'))
    # Weld source vertices split at texture seams, retaining the separate UVs on loops.
    _, first, mapping = np.unique(positions.round(6), axis=0, return_index=True, return_inverse=True)
    mesh = bpy.data.meshes.new('posed serf')
    mesh.from_pydata(positions[first].tolist(), [], mapping[faces].tolist())
    mesh.update()
    layer = mesh.uv_layers.new()
    layer.data.foreach_set('uv', uv[faces].astype('f').ravel())
    obj = bpy.data.objects.new('serf',mesh)
    bpy.context.collection.objects.link(obj)
    mod = obj.modifiers.new('overview','DECIMATE')
    mod.ratio = min(1.,1750/len(faces))
    simplified = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    simplified.calc_loop_triangles()
    loops = np.array([tuple(tri.loops) for tri in simplified.loop_triangles])
    vertices = np.array([loop.vertex_index for loop in simplified.loops])
    xyz = np.array([tuple(v.co) for v in simplified.vertices])
    normal = np.array([tuple(v.normal) for v in simplified.vertices])
    texcoords = np.array([tuple(c.uv) for c in simplified.uv_layers.active.data])
    # Native vertex records carry UVs per vertex rather than per triangle corner.
    records = np.c_[xyz[vertices],normal[vertices],texcoords]
    records, indices = np.unique(records[loops].reshape(-1,8),axis=0,return_inverse=True)
    np.savez(target,records=records,indices=indices.reshape(-1,3))

def write_pose(r, world, path):
    from tripo_sawmill_native import C, Writer, tangent_frame
    glb = r.g
    node = next(n for n in glb.nodes if 'skin' in n)
    prim, = glb.g['meshes'][node['mesh']]['primitives']
    skin = glb.g['skins'][node['skin']]
    inverse = glb.accessor(skin['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
    transforms = np.stack([world[r.joints.index(j)]@C@inverse[i] if j in r.joints else np.zeros((4,4))
                          for i,j in enumerate(skin['joints'])])
    attr = prim['attributes']
    raw = glb.accessor(attr['POSITION'])
    weights = glb.accessor(attr['WEIGHTS_0'])
    weights = weights/weights.sum(1,keepdims=True)
    bones = glb.accessor(attr['JOINTS_0'])
    posed = np.einsum('nkij,nj,nk->ni',transforms[bones],np.c_[raw,np.ones(len(raw))],weights)[:,:3]
    faces = glb.accessor(prim['indices']).reshape(-1,3)[:,[0,2,1]]
    uv = glb.accessor(attr['TEXCOORD_0'])
    with tempfile.TemporaryDirectory() as tmp:
        source,target = (Path(tmp)/name for name in ['full.npz','low.npz'])
        np.savez(source,positions=posed,faces=faces,uv=uv)
        subprocess.run([os.environ.get('BLENDER','blender'),'-b','-t','1','--python-exit-code','1',
                        '--python',__file__,'--',str(source),str(target)],check=True,stdout=subprocess.DEVNULL)
        low = np.load(target)
        records,indices = low['records'],low['indices']
    xyz,normals,uv = records[:,:3], records[:,3:6], records[:,6:]
    assert 1600 <= len(indices) <= 1800 and np.isfinite(records).all()
    tangents = tangent_frame(xyz,normals,uv,indices.ravel())
    packed = np.zeros((len(records),15),dtype='<f4')
    packed[:,:3],packed[:,3:6],packed[:,7:9],packed[:,9:13],packed[:,13:] = xyz,normals,uv,tangents,uv
    packed.view('<u4')[:,6] = 0xffffffff
    w = Writer()
    w.b.extend(b'UMD2')
    w.pack('III',1,len(records),6)
    w.pack('8I',3,259,1286,1026,772,2050,0,0)
    w.b.extend(packed.tobytes())
    w.pack('III',1,indices.size,2)
    w.b.extend(indices.astype('<u2').tobytes())
    w.pack('IIIfIIIII',1,0,1,0.,0,0,0,0,indices.size)
    w.pack('II',0,0)
    low,high = xyz.min(0),xyz.max(0)
    w.floats(low);w.floats(high);w.floats((low+high)/2)
    w.pack('BIBI',0,0,0,0)
    w.save(path)

if __name__=='__main__':
    simplify_blender(*sys.argv[sys.argv.index('--')+1:])
