"""Compare reopened Blender poses and UANI roundtrip using original native helper.

Run in the pinned existing numeric-oracle environment. No original file writes.
The basis transform and 181-point checks follow original verify_release.py.
"""
import hashlib
import json
from pathlib import Path
import sys
if sys.flags.optimize:raise RuntimeError("Do not disable integrity assertions with Python optimization.")
import numpy as np
import scipy
from scipy.spatial.transform import Rotation
root=Path(sys.argv[1]).resolve();sys.path.insert(0,str(root/'docs/recovery/early-playtest-v1/actor-motion'))
from native_rig import Model,animation,sample,write_animation
config=json.loads((root/'selected-clip.json').read_text());model=Model(root/'assets/tripo-cast-v1/utSerf/utSerf.mdl')
original=root/'assets'/config['file'];duration,tracks=animation(original)
assert hashlib.sha256(original.read_bytes()).hexdigest()==config['animationSHA256']
data=np.load(root/'reopened-poses.npz');names=data['names'].tolist()
order=[names.index(n) for n in model.names];pose=data['poses'][:,order];rest=data['rest'][order]
C=np.eye(4);C[:3,:3]=[[-1,0,0],[0,0,-1],[0,1,0]]
to_native=np.linalg.inv(rest)@C@np.linalg.inv(model.invbind)
world=C.T@pose@to_native
before=[model.world(sample(model,tracks,t)) for t in np.linspace(0,6,181)]
before=np.asarray(before)
def compare(a,b):
 return dict(maxJointPositionMM=float(np.linalg.norm(a[:,:,:3,3]-b[:,:,:3,3],axis=-1).max()*1000),
             maxJointAngleDegrees=float(np.rad2deg((Rotation.from_matrix(a[:,:,:3,:3].reshape(-1,3,3)).inv()*Rotation.from_matrix(b[:,:,:3,:3].reshape(-1,3,3))).magnitude()).max()))
reopened=compare(world,before)
local=np.linalg.inv(world[:,model.parents])@world;local[:,0]=world[:,0]
output=root/'exported/dine.ani';output.parent.mkdir(exist_ok=True)
write_animation(output,6,np.linspace(0,6,181),{name:(3,local[:,i]) for i,name in enumerate(model.names)})
length,roundtrip=animation(output)
after=np.asarray([model.world(sample(model,roundtrip,t)) for t in np.linspace(0,6,181)])
roundtrip_error=compare(after,before);export_error=compare(after,world)
passed=all(x['maxJointPositionMM']<.1 and x['maxJointAngleDegrees']<.01 for x in (reopened,roundtrip_error,export_error))
rows=dict(schema='merchant-knights-serf-maintenance-roundtrip-1',samples=181,bones=len(model.names),duration=length,
          numpyVersion=np.__version__,scipyVersion=scipy.__version__,originalAnimationSHA256=hashlib.sha256(original.read_bytes()).hexdigest(),
          exportedAnimationSHA256=hashlib.sha256(output.read_bytes()).hexdigest(),
          bytesIdentical=output.read_bytes()==original.read_bytes(),reopenedVsAdopted=reopened,exportedVsAdopted=roundtrip_error,
          exportedVsReopened=export_error,passed=passed,unityImportVerified=False,
          method='Original native_rig reader/sampler/writer, original verify_release basis transform; no scene reconstruction or author.py execution.')
(root/'roundtrip-result.json').write_text(json.dumps(rows,indent=2)+'\n');print(json.dumps(rows));raise SystemExit(0 if passed else 1)
