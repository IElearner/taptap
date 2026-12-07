"""Validate the native patch against the exact original node and material contracts; freeze authored inputs."""
from datetime import datetime,timezone
from hashlib import sha256
import json
from pathlib import Path
import struct
import sys
import xml.etree.ElementTree as ET

import numpy as np

sys.dont_write_bytecode=True
from source_meshes import ASSETS,OUT,HERE,ROOT,Mesh,REPLACE,field

supports={
 'htBakery':{'bearing':'Original masonry side-wall heads x=-1.77,4.37; stepped corner piers seat the stone springing ledges. Piers center at plan z=-.55,4.27.','springingY':3.27,'crownY':4.97,'roofWell':'Original glazed south-facing flour-loft window lies in a dedicated well with a low apron. The original oven chimney remains centered around x=5.275,z=2.18.','temporaryCentering':'Seat three removable centering frames between the wall ledgers when reaching the fixed-frame stage (.621176). Build the shell from both springings toward the crown. Remove the centering at the keyed fourth roof band (.88). No reference from the finished RoofPatch.'},
 'htStables':{'bearing':'Original east and west wall plates. Two parallel timber-framed sheds drain towards the exterior. The central hay-hoist porch spans only the loading end.','shedEdgesX':[-7.36,-4.72,-1.97,1.95],'centralOpeningClearWidth':2.75,'eaveY':3.92,'highRailY':5.17,'planZExtent':[-3.72,4.26]},
 'htMill':{'bearing':'Eight-sided curb seats onto original tower crown. The cap cheeks frame a separate opening for the original windshaft.','towerCenterXZ':[-3.75,1.215],'curbY':7.79,'capCrownY':9.86,'shaftPivotXYZ':[-3.75,8.02,5.23735],'rotationAxisXYZ':[0,0,1]},
 'htInn':{'bearing':'Continuous original upper hall wall plates. Four hip rafters bear onto the wall plates. The two projected glazed bays are seated on the upper-floor beams and braced back to the hall. Veranda projects from the original arcade.','eavesY':4.37,'ridgeMonitorY':6.36,'westGlazingCenterXZ':[-8.55,2.65],'eastGlazingCenterXZ':[-3.72,2.42],'counterSource':'inn-counter-v1/Meshes/ServingCounter.mdl'}}
def record(p):
    return {'path':str(p.relative_to(ROOT)),'size':p.stat().st_size,
            'mtimeUTC':datetime.fromtimestamp(p.stat().st_mtime,timezone.utc).isoformat(),'sha256':sha256(p.read_bytes()).hexdigest()}
def packed(mesh,g):
    return mesh.vertices[g].reshape(len(g),180)
def validate():
    freeze={'candidateOnly':True,'publishedBaseline':'v1.2.25 / 20261204.01 / d4177019f905e982bac135028361d2d7607d62f9',
            'coordinates':'Urho-local meters as [X,Y(up),Z]. All node pivots use original asset-local coordinates.',
            'buildings':{},'nativeFiles':[],'authorFiles':[],'clearance':'motion-clearance.json'}
    for kind in REPLACE:
        contract=json.loads((HERE/(kind+'-interface.json')).read_text())
        original=contract['originalNodes'];prepared=contract['replacementMeshes']
        assert set(contract['hideOrReplaceSourceNodes'])==set(REPLACE[kind])
        for name,spec in original.items():
            assert sha256((ASSETS/spec['model']).read_bytes()).hexdigest()==spec['sha256'],(kind,name)
        desc=ET.parse(OUT/kind/'RoofPatch.xml').getroot()
        assert [field(n,'Name') for n in desc.findall('node')]==[a['node'] for a in prepared]
        for spec in prepared+contract.get('constructionOnly',[]):
            mesh=Mesh(ASSETS/spec['model']);xyz=mesh.xyz;n=sum(len(t) for t in mesh.groups)
            assert n==spec['triangles'] and len(mesh.groups)==len(spec['materials'])
            assert np.isfinite(mesh.vertices[:,:24].copy().view('<f4')).all()
            for r,t in zip(spec['materials'],mesh.groups):
                assert (ASSETS/r).exists()
                assert t.min()>=0 and t.max()<len(xyz)
                coords=xyz[t];area=np.cross(coords[:,1]-coords[:,0],coords[:,2]-coords[:,0])
                assert (np.linalg.norm(area,axis=1)>1e-9).all()
                assert ((area*mesh.vertices[:,12:24].copy().view('<f4')[t[:,0]]).sum(1)>=-.0001).all()
            if 'sourceNode' in spec:
                src=Mesh(ASSETS/original[spec['sourceNode']]['model'])
                for originalTriangles,rangeList,newTriangles in zip(src.groups,spec['retainedRangesHalfOpen'],mesh.groups):
                    expect=np.concatenate([originalTriangles[a:b] for a,b in rangeList])
                    assert np.array_equal(packed(src,expect),packed(mesh,newTriangles))
            else:
                seg=contract['constructionSegmentsByReplacementNode'][spec['node']]
                assert sum(k['count'] for k in seg)==n
                assert [k['first'] for k in seg]==list(np.cumsum([0]+[k['count'] for k in seg[:-1]]))
        before=sum(sum(original[n]['groupTriangles']) for n in REPLACE[kind])
        after=sum(p['triangles'] for p in prepared)
        freeze['buildings'][kind]={'sourcePrefab':contract['sourcePrefab'],'oldRoofTriangles':before,'newRoofTriangles':after,
                                   'changedNodes':REPLACE[kind],'finishedMeshCount':len(prepared),
                                   'modelBytes':sum(p['bytes'] for p in prepared),
                                   'temporaryConstructionModels':contract.get('constructionOnly',[]),
                                   'support':supports[kind]}
        freeze['nativeFiles'] += [record(p) for p in sorted((OUT/kind).iterdir()) if p.is_file() and not p.name.endswith('.meta')]
        freeze['authorFiles'] += [record(HERE/(kind+suffix)) for suffix in ('.blend','-interface.json')]
    for p in ['source_meshes.py','craft.py','build.py','check_geometry.py','render_saved.py','motion-clearance.json','freeze.py','contact_sheets.py','HANDOFF.md']:
        freeze['authorFiles'].append(record(HERE/p))
    for checks in json.loads((HERE/'motion-clearance.json').read_text()).values():
        assert not any(c['triangleIntersections'] for c in checks.values())
    (HERE/'candidate-freeze.json').write_text(json.dumps(freeze,ensure_ascii=False,indent=2))
    print('frozen',[(k,v['oldRoofTriangles'],v['newRoofTriangles']) for k,v in freeze['buildings'].items()])
if __name__=='__main__':validate()
