"""Check the candidate against live navigation centers, carried-axe paths, stairs and swinging door."""
import json
from pathlib import Path
import struct
import sys

import numpy as np
from mathutils.bvhtree import BVHTree

here=Path(__file__).resolve().parent
assets=here.parents[3]/'assets'
staged=Path(sys.argv[sys.argv.index('--')+1])/'htWoodcutters'
meta=json.loads((here/'htWoodcutters-interface.json').read_text())
contract=json.loads((here.parent/'sol'/'woodcutters-baseline-contracts.json').read_text())['buildings']['htWoodcutters']
nav=json.loads((staged/'nav.json').read_text())
def native(path):
    raw=path.read_bytes()
    nv,ne=struct.unpack_from('<II',raw,8)
    off=24+ne*4
    v=np.ndarray((nv,3),'<f4',raw,off,(60,4)).astype(float)
    off+=nv*60
    _,nt,width=struct.unpack_from('<3I',raw,off)
    return v,np.frombuffer(raw,'<u'+str(width),nt,off+12).astype(int).reshape(-1,3)
def tree(v,t):
    return BVHTree.FromPolygons(v.tolist(),t.tolist(),all_triangles=True)
def source(name):
    with np.load(staged/(name+'.npz')) as d:return d['vertices'].astype(float),d['tri'].copy()
candidate={}
for spec in meta['replacementMeshes']:
    v,t=native(assets/spec['model']);candidate[spec['node']]=tree(v+spec['pivot'],t)
legacy={n:tree(*source(n)) for n in meta['hideOrReplaceSourceNodes']}
def clearance(p,trees):
    point=[p[0],p[1]+.015,p[2]]
    hits=[tr.ray_cast(point,(0,1,0),12)[3] for tr in trees.values()]
    return min([12.]+[h+.015 for h in hits if h is not None])
def interpolated(path,step=.075):
    out=[path[0]]
    for a,b in zip(path,path[1:]):
        a,b=np.array(a),np.array(b)
        out+=np.linspace(a,b,max(2,int(np.ceil(np.linalg.norm(a-b)/step))+1))[1:].tolist()
    return out
families={}
for i,layer in enumerate(nav['layers']):
    heights={(r,c):y for r,c,y in layer.get('heights',[])}
    pts=[[nav['x0']+(c-1)*nav['step'],heights.get((r,c),layer['y']),nav['z0']+(r-1)*nav['step']]
         for r,row in enumerate(layer['rows'],1) for c,ch in enumerate(row,1) if ch=='.']
    families['nav layer '+str(i+1)]=pts
for i,link in enumerate(nav['links']):families['stair link '+str(i+1)]=interpolated(link['points'])
for name,path in contract['base']['routes'].items():families['route '+name]=interpolated(path)
for name,pt in contract['base']['anchors'].items():
    if isinstance(pt,list) and len(pt)==3:families['anchor '+name]=[pt]
for i,pt in enumerate(contract['base']['slots']['output']):
    families['log stock '+str(i+1)]=[pt]
for kind,lights in [('exterior',contract['base']['lights']),('interior',contract['interior']['lights'])]:
    for i,light in enumerate(lights):
        families[kind+' light '+str(i+1)]=[light['position']]
for n in ('Stair','UpperLanding'):
    v,t=source(n);tri=v[t];normal=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
    horizontal=(normal[:,1]>.03)&(normal[:,1]>.98*np.linalg.norm(normal,axis=1))
    tri=tri[horizontal]
    samples=tri.mean(1)
    families[n+' tread/landing surface']=samples.tolist()
summary={}
for name,points in families.items():
    old=np.array([clearance(pt,legacy) for pt in points]);new=np.array([clearance(pt,candidate) for pt in points])
    idx=int(new.argmin());summary[name]={'sampleCount':len(points),'oldMin':round(float(old.min()),4),'newMin':round(float(new.min()),4),
        'lowestAt':[round(float(v),4) for v in points[idx]],
        'below2mWhereOriginalAtLeast2m':int(np.sum((new<2)&(old>=2)))}
sweep={}
for name in ('Stair','UpperLanding','UpperLoft','FlameLantern','Door'):
    v,t=source(name);pivot=np.array(meta['originalNodes'][name]['pivot']);counts={}
    for angle in range(-100,101,5) if name=='Door' else [0]:
        c=np.cos(np.deg2rad(angle));s=np.sin(np.deg2rad(angle))
        rot=np.array([[c,0,s],[0,1,0],[-s,0,c]])
        src=tree((v-pivot)@rot.T+pivot,t)
        for node,tr in candidate.items():
            overlaps=tr.overlap(src)
            if overlaps:counts.setdefault(node,{})[str(angle)]=len(overlaps)
    sweep[name]=counts
audit={'candidateOnly':True,'sourcePrefab':meta['sourcePrefab'],'description':'Vertical clearance against replaced roofs in meters. 12 m means open sky through the ray test. Ground grid includes areas outside the house. Source geometry protected by SHA; door swept every 5 degrees in both directions to 100 degrees.','clearance':summary,'triangleIntersections':sweep}
(here/'woodcutters-clearance.json').write_text(json.dumps(audit,indent=2))
print('CLEARANCE',[(n,p['newMin'],p['below2mWhereOriginalAtLeast2m']) for n,p in summary.items()])
print('INTERSECTIONS',sweep)
