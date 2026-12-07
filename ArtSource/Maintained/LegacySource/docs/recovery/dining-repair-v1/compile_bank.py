"""Combine only reviewed artist registries; retain the original release index."""
from pathlib import Path
import argparse,hashlib,json,sys
import numpy as np
from scipy.spatial.transform import Rotation
ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT/'docs/recovery/early-playtest-v1/actor-motion'))
from native_rig import Model,animation,sample
parser=argparse.ArgumentParser()
parser.add_argument('--partial',action='store_true',help='Write a QA candidate, never a release marker')
parser.add_argument('--output',type=Path,required=True)
args=parser.parse_args()
ASSETS=ROOT/'assets';base=json.loads((ASSETS/'tripo-cast-v1/playtest-blender-v2/actions.json').read_text())['roles']
combined={role:dict(model=d['model'],sourceSHA256=d['sourceSHA256'],clips={})for role,d in base.items()}
for family in ['spoon','cup','transfers','spoon-seat','cup-seat']:
    path=ASSETS/'tripo-cast-v1/dining-repair-v1'/family/'actions.json'
    if not path.exists():continue
    for role,clips in json.loads(path.read_text()).items():
        assert role in combined,role
        for name,e in clips.items():
            if e.get('seatTransition'):name=e['forLoop']+'_seat'
            file=ASSETS/e['file']
            assert hashlib.sha256(file.read_bytes()).hexdigest()==e['animationSHA256'],(role,name,'stale artist manifest')
            assert name not in combined[role]['clips'],(role,name,'duplicate')
            combined[role]['clips'][name]=e
loops=['dine','dine_left','dine_drink','dine_drink_left']
required=loops+['dine_course_even','dine_course_odd']+[n+'_seat'for n in loops]
missing={role:[n for n in required if n not in row['clips']]for role,row in combined.items()}
missing={r:v for r,v in missing.items()if v}
if missing and not args.partial:raise RuntimeError(json.dumps(missing))
endpoints=[]
for role,row in combined.items():
    r=Model(ASSETS/row['model'])
    for parity,food,wine in [('even','dine','dine_drink_left'),('odd','dine_left','dine_drink')]:
        clips=row['clips'];name='dine_course_'+parity
        if not all(n in clips for n in [name,food,wine]):continue
        bridge=clips[name]
        assert bridge['foodSHA256']==clips[food]['animationSHA256']and bridge['wineSHA256']==clips[wine]['animationSHA256'],(role,name,'handoff sources changed')
        length,tracks=animation(ASSETS/bridge['file'])
        for t,source in [(0,clips[food]),(length,clips[wine])]:
            _,loop=animation(ASSETS/source['file'])
            a=r.world(sample(r,tracks,t));b=r.world(sample(r,loop,0))
            pos=float(np.linalg.norm(a[:,:3,3]-b[:,:3,3],axis=-1).max())
            relative=Rotation.from_matrix(a[:,:3,:3]).inv()*Rotation.from_matrix(b[:,:3,:3])
            angle=float(np.rad2deg(relative.magnitude()).max())
            assert pos<.0001 and angle<.05,(role,name,'endpoint differs',pos,angle)
            endpoints.append(dict(role=role,clip=name,time=t,positionErrorMM=pos*1000,rotationErrorDeg=angle))
        assert len(bridge.get('bridgeUtensils',[]))==2,(role,name,'utensil events missing')
    for loop in loops:
        clips=row['clips'];name=loop+'_seat'
        if name not in clips:continue
        transition=clips[name];source=clips.get(loop)
        assert source and transition['sourceLoopSHA256']==source['animationSHA256'],(role,name,'seat source changed')
        assert 0<transition['approachEndPhase']<=1,(role,name,'seat approach phase missing')
        assert 0<transition['attachPhase']<transition['detachPhase']<=1,(role,name,'seat utensil interval missing')
        assert transition['socket']==source['socket']and transition['prop']==source['prop'],(role,name,'seat utensil mismatch')
        length,tracks=animation(ASSETS/transition['file']);_,looptracks=animation(ASSETS/source['file'])
        a=r.world(sample(r,tracks,length));b=r.world(sample(r,looptracks,0))
        pos=float(np.linalg.norm(a[:,:3,3]-b[:,:3,3],axis=-1).max())
        relative=Rotation.from_matrix(a[:,:3,:3]).inv()*Rotation.from_matrix(b[:,:3,:3])
        angle=float(np.rad2deg(relative.magnitude()).max())
        assert pos<.0001 and angle<.05,(role,name,'seat endpoint differs',pos,angle)
        endpoints.append(dict(role=role,clip=name,time=length,positionErrorMM=pos*1000,rotationErrorDeg=angle))
bank=dict(version=1,reviewed=False,worldCupParkYaw=90,spoonPark=dict(x=.215,y=.6573,z=.518),roles=combined,
    coverage=dict(roles=len(combined),loops=sum(n in row['clips']for row in combined.values()for n in loops),
        bridges=sum(n in row['clips']for row in combined.values()for n in ['dine_course_even','dine_course_odd']),
        seatTransitions=sum(n+'_seat'in row['clips']for row in combined.values()for n in loops)),missing=missing)
args.output.parent.mkdir(parents=True,exist_ok=True)
args.output.write_text(json.dumps(bank,separators=(',',':'))+'\n')
args.output.with_suffix('.endpoints.json').write_text(json.dumps(endpoints,indent=2)+'\n')
print(json.dumps(dict(coverage=bank['coverage'],missing=missing,checkedEndpoints=len(endpoints))))
