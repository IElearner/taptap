"""Check exact surface intersections of shipping animated pieces against new static coverings."""
import json
from pathlib import Path
import sys
import struct

import numpy as np
from mathutils.bvhtree import BVHTree

HERE=Path(__file__).resolve().parent
ASSETS=HERE.parents[3]/'assets'
cache=Path(sys.argv[sys.argv.index('--')+1])
def load(path):
    raw=path.read_bytes()
    count,els=struct.unpack_from('<II',raw,8)
    assert struct.unpack_from(f'<{els}I',raw,16)==(3,259,1286,1026,772,2050)
    start=24+4*els
    xyz=np.ndarray((count,3),'<f4',raw,start,(60,4)).astype(float)
    start+=count*60
    n,nids,width=struct.unpack_from('<III',raw,start)
    ids=np.frombuffer(raw,'<u'+str(width),nids,start+12).reshape(-1,3).astype(int)
    return xyz,ids
def tree(v,f):
    return BVHTree.FromPolygons(v.tolist(),f.tolist(),all_triangles=True)
data={}
for kind in ('htBakery','htMill','htInn','htStables'):
    m=json.loads((HERE/(kind+'-interface.json')).read_text())
    parts={}
    for p in m['replacementMeshes']:
        v,t=load(ASSETS/p['model']);v+=p['pivot']
        parts[p['node']]=(tree(v,t),v.min(0),v.max(0))
    checks={}
    original=m['originalNodes']
    names=[n for n in original if n in ('Door','DoorRight','Rotor','Millstone','ServingCounter','Stair','UpperLanding','WindshaftBearings') or n.startswith('StallGate')]
    for name in names:
        with np.load(cache/kind/(name+'.npz')) as a:v=a['vertices'].astype(float);f=a['tri']
        pivot=original[name]['pivot']
        if name=='Rotor':axis='Z';angles=range(0,360,5)
        elif name=='Millstone':axis='Y';angles=range(0,360,10)
        elif 'Door' in name or 'Gate' in name:axis='Y';angles=range(-100,101,5)
        else:axis='Y';angles=[0]
        hits={}
        delta=v-pivot
        for angle in angles:
            theta=np.deg2rad(angle);c=np.cos(theta);s=np.sin(theta)
            rot=np.array([[c,-s,0],[s,c,0],[0,0,1]]) if axis=='Z' else np.array([[c,0,s],[0,1,0],[-s,0,c]])
            points=delta@rot.T+pivot
            lo=points.min(0);hi=points.max(0)
            nearby={n:t for n,(t,low,high) in parts.items() if np.all(lo<=high) and np.all(hi>=low)}
            if not nearby:continue
            src=tree(points,f)
            for n,t in nearby.items():
                touching=t.overlap(src)
                if touching:hits.setdefault(n,[]).append([angle,len(touching)])
        checks[name]={'axis':axis,'degreeRangeStep':[angles[0],angles[-1],(angles[1]-angles[0]) if len(angles)>1 else 0],'triangleIntersections':hits}
    data[kind]=checks
(HERE/'motion-clearance.json').write_text(json.dumps(data,indent=2))
print('OVERLAPS',[(k,n,d['triangleIntersections']) for k,c in data.items() for n,d in c.items() if d['triangleIntersections']])
