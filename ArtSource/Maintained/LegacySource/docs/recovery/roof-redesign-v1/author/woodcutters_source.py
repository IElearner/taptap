"""Read the active woodcutters shell and preserve the oak shutters, amber glazing and hardware."""
from pathlib import Path
import json
import sys
sys.dont_write_bytecode=True
import numpy as np
from source_meshes import ASSETS,OUT,Mesh,prepare,ranges

KIND='htWoodcutters'
def stage(cache):
    folder=cache/KIND
    prepare(KIND,folder)
    from source_meshes import ROOT,HERE
    sys.path.insert(0,str(HERE.parent/'sol'))
    from audit_contracts import Lua
    lua=Lua()
    try:
        script_path=str(ROOT/'scripts'/'?.lua')
        nav=lua.run('package.path='+json.dumps(script_path+';')+'''..package.path
return require('scheme1.Library').navigation.htWoodcutters''')
    finally:
        lua.call('lua_close')
    (folder/'nav.json').write_text(json.dumps(nav))
    records=json.loads((folder/'source.json').read_text())
    source=records['Roof']
    mesh=Mesh(ASSETS/source['model'])
    masks=[]
    for i,tri in enumerate(mesh.groups):
        cell=np.floor(mesh.uv[tri[:,0]]*8).astype(int)@np.array([1,8])
        masks.append(np.isin(cell,[22,24]) if i==0 else np.ones(len(tri),bool))
    groups=[t[m] for t,m in zip(mesh.groups,masks)]
    ids,remap=np.unique(np.concatenate(groups).ravel(),return_inverse=True)
    ends=np.cumsum([g.size for g in groups])[:-1]
    pieces=[part.reshape(-1,3) for part in np.split(remap,ends)]
    Mesh.save(OUT/KIND/'RoofWindow.mdl',mesh.header,mesh.vertices[ids],pieces)
    source['sourceTrianglesRetainedByGroupHalfOpen']=[ranges(np.flatnonzero(mask)) for mask in masks]
    with np.load(folder/'Roof.npz') as old: buffers=dict(old)
    buffers['keep']=np.concatenate(masks)
    np.savez(folder/'Roof.npz',**buffers)
    (folder/'source.json').write_text(json.dumps(records,indent=2))
if __name__=='__main__':stage(Path(sys.argv[1]))
