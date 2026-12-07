"""Assemble the active four-building selection and verify sources, UMD2 triangles and author hashes."""
import json
from hashlib import sha256
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
import numpy as np
sys.dont_write_bytecode=True
from source_meshes import ASSETS,OUT,HERE,ROOT,Mesh,field
from freeze import record,packed

prior=json.loads((HERE/'history-v1/candidate-freeze.json').read_text())
versions=['htBakery','htStables','htMill','htWoodcutters']
assert sha256((HERE/'candidate-freeze.json').read_bytes()).digest()==sha256((HERE/'history-v1/candidate-freeze.json').read_bytes()).digest()
blocked={'htInn':{'status':'USER_REJECTED','rejectedByUser':True,'doNotApply':True,'activePrefab':'inn-counter-v1/Prefab.xml','keepCurrentGameBuilding':True}}
data={'candidateOnly':True,'version':2,'publishedBaseline':prior['publishedBaseline'],'coordinates':prior['coordinates'],
      'activeSelection':versions,'excluded':blocked,'buildings':{},'nativeFiles':[],'authorFiles':[]}
kind='htWoodcutters'
for current in versions[:-1]:
    data['buildings'][current]=prior['buildings'][current]
    for dest in ('nativeFiles','authorFiles'):
        for entry in prior[dest]:
            if current in Path(entry['path']).parts or Path(entry['path']).name.startswith(current):
                assert sha256((ROOT/entry['path']).read_bytes()).hexdigest()==entry['sha256']
                data[dest].append(entry)
manifest=json.loads((HERE/(kind+'-interface.json')).read_text())
assert manifest['sourcePrefab']=='interiors-v1/buildings/htWoodcutters/Prefab.xml'
src=manifest['originalNodes'];patch=manifest['replacementMeshes'];old=manifest['hideOrReplaceSourceNodes']
assert set(old)=={'Roof','RoofPorch'}
assert 'RoofFlue' in manifest['retainedSourceNodes']
for spec in src.values():assert sha256((ASSETS/spec['model']).read_bytes()).hexdigest()==spec['sha256']
prefab=ET.parse(OUT/kind/'RoofPatch.xml').getroot()
assert [field(n,'Name') for n in prefab.findall('node')]==[r['node'] for r in patch]
for spec in patch:
    m=Mesh(ASSETS/spec['model']);assert len(m.groups)==len(spec['materials'])
    assert sum(len(t) for t in m.groups)==spec['triangles']
    assert np.isfinite(m.vertices[:,:24].copy().view('<f4')).all()
    for t,r in zip(m.groups,spec['materials']):
        assert (ASSETS/r).is_file() and t.min()>=0 and t.max()<len(m.xyz)
        pt=m.xyz[t];area=np.cross(pt[:,1]-pt[:,0],pt[:,2]-pt[:,0])
        assert (np.linalg.norm(area,axis=1)>1e-9).all()
        assert ((area*m.vertices[:,12:24].copy().view('<f4')[t[:,0]]).sum(1)>=-.0001).all()
    if 'sourceNode' in spec:
        initial=Mesh(ASSETS/src[spec['sourceNode']]['model'])
        assert [len(t) for t in m.groups]==[72,12,416]
        for g,idx,t in zip(initial.groups,spec['retainedRangesHalfOpen'],m.groups):
            assert np.array_equal(packed(initial,np.concatenate([g[a:b] for a,b in idx])),packed(m,t))
    else:
        seg=manifest['constructionSegmentsByReplacementNode'][spec['node']]
        assert sum(e['count'] for e in seg)==spec['triangles']
        assert [e['first'] for e in seg]==list(np.cumsum([0]+[e['count'] for e in seg[:-1]]))
audit=json.loads((HERE/'woodcutters-clearance.json').read_text())
assert not any(audit['triangleIntersections'].values())
assert all(v['newMin']>=2.10 for k,v in audit['clearance'].items() if k.startswith(('nav layer','stair link','route ')))
assert len([k for k in audit['clearance'] if k.startswith('log stock ')])==6
data['buildings'][kind]={'sourcePrefab':manifest['sourcePrefab'],'changedNodes':old,'oldRoofTriangles':sum(sum(src[n]['groupTriangles']) for n in old),
    'newRoofTriangles':sum(r['triangles'] for r in patch),'finishedMeshCount':len(patch),'modelBytes':sum(r['bytes'] for r in patch),
    'temporaryConstructionModels':[],'support':{'upperRoofX':[-2.30,.80],'upperRoofY':[4.59,5.14],'lowerRoofX':[.49,2.30],'lowerRoofY':[3.99,3.44],
    'bearing':'Original wall heads at 3.215 m support uprights and three log plates. High west bay clears the 2.42 m upper platform. East vent opens above the low plane. Both terminate on the original timber shell.',
    'trussContactsXZ':[[x,z] for x in [-1.96,.52,1.96] for z in [-.44,2.47]],'protectedFlueXZ':[1.42,.5375],
    'sourceCutawayWindow':'RoofWindow follows Roof; glass, shutters and iron hardware retained byte-for-byte in original material groups.'}}
data['nativeFiles'] += [record(f) for f in sorted((OUT/kind).iterdir()) if f.suffix in ('.mdl','.xml')]
names=('htWoodcutters.blend','htWoodcutters-interface.json','woodcutters-clearance.json','woodcutters_source.py','woodcutters_build.py','woodcutters_craft.py','woodcutters_clearance.py','freeze_v2.py','contact_sheets_v2.py','HANDOFF-v2.md','craft.py','source_meshes.py','freeze.py','motion-clearance.json')
data['authorFiles'] += [record(HERE/n) for n in names]
data['clearance']={'previousThree':'motion-clearance.json','htWoodcutters':'woodcutters-clearance.json'}
(HERE/'candidate-freeze-v2.json').write_text(json.dumps(data,ensure_ascii=False,indent=2))
print('frozen',[(k,v['oldRoofTriangles'],v['newRoofTriangles']) for k,v in data['buildings'].items()])
