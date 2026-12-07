"""Stage the authored, material-split shipping meshes for Blender without editing their files."""
import hashlib
import json
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
ASSETS = ROOT / 'assets'
OUT = ASSETS / 'building-roofs-v1'
sys.path.insert(0, str(ROOT / 'scripts/pipeline'))
from building_exterior_lod import Mesh

# A replacement uses the old pivot and node name. Omitted source nodes stay in the original prefab.
REPLACE = {
    'htBakery': ['Roof', 'RoofDormerCap', 'RoofCuringRack'],
    'htStables': ['RoofHayHall', 'RoofLoadingDormer'],
    'htMill': ['RoofMillCap', 'RoofPorch', 'RoofMealStore'],
    'htInn': ['RoofMain', 'RoofFrontGable', 'RoofDormer', 'RoofPorch'],
}
MAT = 'scheme1-v3/shared/Materials/TimberAndStone.xml'

def field(node, key):
    return node.find(f'attribute[@name="{key}"]').get('value')

def retained(kind, name, slot, mesh, triangles, xyz):
    """Copy the complete original glazed/lightable facades into small preserved meshes."""
    if kind != 'htInn' or name not in ('RoofFrontGable', 'RoofDormer'):
        return np.zeros(len(triangles), dtype=bool)
    if slot:
        return np.ones(len(triangles), dtype=bool)
    swatch = np.floor(mesh.uv[triangles[:, 0]] * 8).astype(int) @ np.array([1, 8])
    # Original pair of painted shutters, their rims and wooden framing. New wall behind the window.
    return np.isin(swatch, [22, 24])

def ranges(indices):
    return [[int(a[0]), int(a[-1])+1] for a in np.split(indices, np.flatnonzero(np.diff(indices) != 1)+1) if len(a)]

def prepare(kind, temp):
    prefab = ASSETS / ('inn-counter-v1/Prefab.xml' if kind == 'htInn' else f'interiors-v1/buildings/{kind}/Prefab.xml')
    temp.mkdir(parents=True, exist_ok=True)
    records = {}
    for node in ET.parse(prefab).getroot().findall('node'):
        name = field(node, 'Name')
        offset = np.fromstring(field(node, 'Position'), sep=' ')
        comp = node.find('component')
        model = field(comp, 'Model').split(';')[1]
        materials = field(comp, 'Material').split(';')[1:]
        mesh = Mesh(ASSETS / model)
        xyz = mesh.xyz.copy() + offset
        records[name] = {'model':model, 'pivot':offset.tolist(), 'materials':materials,
                         'sha256':hashlib.sha256((ASSETS/model).read_bytes()).hexdigest(),
                         'boundsUm':np.stack([xyz.min(0),xyz.max(0)]).round(5).tolist(),
                         'groupTriangles':[len(t) for t in mesh.groups]}
        material_ids = []
        keep_groups = []
        for i,tri in enumerate(mesh.groups):
            material_ids.extend([i]*len(tri))
            keep_groups.append(retained(kind,name,i,mesh,tri,xyz))
        mask = np.concatenate(keep_groups)
        np.savez(temp / f'{name}.npz', vertices=xyz.astype('f4'),
                 uv=mesh.uv, color=mesh.vertices[:,24:28], normal=mesh.vertices[:,12:24].copy().view('<f4'),
                 tri=np.concatenate(mesh.groups), mat=np.array(material_ids,'i2'),keep=mask)
        if mask.any():
            source_groups = [g[k] for g,k in zip(mesh.groups, keep_groups)]
            ids, remap = np.unique(np.concatenate(source_groups).ravel(), return_inverse=True)
            start = 0
            groups = []
            for g in source_groups:
                groups.append(remap[start:start+g.size].reshape(-1,3))
                start += g.size
            Mesh.save(OUT / kind / f'{name}Window.mdl', mesh.header, mesh.vertices[ids], groups)
            records[name]['sourceTrianglesRetainedByGroupHalfOpen'] = [ranges(np.flatnonzero(k)) for k in keep_groups]
    (temp/'source.json').write_text(json.dumps(records,indent=2))

if __name__ == '__main__':
    for kind in REPLACE: prepare(kind, Path(sys.argv[1]) / kind)
