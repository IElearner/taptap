"""Open the shipped editable stage and verify it reproduces the delivered UANI."""
from pathlib import Path
import hashlib,json,sys
import bpy
import numpy as np
from scipy.spatial.transform import Rotation

here=Path(__file__).resolve().parent
root=here.parents[3]
sys.path.insert(0,str(root/'docs/recovery/early-playtest-v1/actor-motion'))
from native_rig import ASSETS,Model,animation,sample

model=Model(ASSETS/'tripo-cast-v1/utSerf/utSerf.mdl')
index=json.loads((ASSETS/'tripo-cast-v1/serf-dining-grip-v1/actions.json').read_text())['utSerf']['dine']
path=ASSETS/index['file']
sha=hashlib.sha256(path.read_bytes()).hexdigest()
assert sha==index['animationSHA256']
length,tracks=animation(path)
rig=bpy.data.objects['utSerf | editable dining rig']
scene=bpy.context.scene
C=np.eye(4);C[:3,:3]=[[-1,0,0],[0,0,-1],[0,1,0]]
B=np.stack([np.array(rig.data.bones[n].matrix_local) for n in model.names])
to_native=np.linalg.inv(B)@C@np.linalg.inv(model.invbind)
merr=qerr=0
for t in np.linspace(0,6,181):
    frame=1+scene.render.fps*t
    scene.frame_set(int(frame),subframe=frame%1)
    deps=bpy.context.evaluated_depsgraph_get();obj=rig.evaluated_get(deps)
    world=C.T@np.stack([np.array(obj.pose.bones[n].matrix) for n in model.names])@to_native
    game=model.world(sample(model,tracks,t))
    merr=max(merr,np.linalg.norm(game[:,:3,3]-world[:,:3,3],axis=1).max())
    qerr=max(qerr,np.rad2deg((Rotation.from_matrix(world[:,:3,:3]).inv()*Rotation.from_matrix(game[:,:3,:3])).magnitude()).max())
missing=[im.name for im in bpy.data.images if im.filepath and not im.packed_file and not Path(bpy.path.abspath(im.filepath)).is_file()]
assert not missing,missing
assert merr<.0001 and qerr<.01,(merr,qerr)
assert all((ASSETS/f['model']).is_file() for f in index['frames'])
rows={'blend':Path(bpy.data.filepath).name,'sha256':sha,'sampleCount':181,'originalBones':len(tracks),'duration':length,
      'maxGameVsReopenedJointMM':float(merr)*1000,'maxGameVsReopenedJointDegrees':float(qerr),
      'texturePathsResolved':sum(1 for i in bpy.data.images if i.filepath),'farPhases':len(index['frames'])}
(here/'reopened-final.json').write_text(json.dumps(rows,indent=2)+'\n')
print(rows)
