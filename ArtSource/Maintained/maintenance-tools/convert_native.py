"""Original native_rig basis and UANI writer; outputs only into explicit workspace."""
import sys,json,hashlib
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation
root=Path(sys.argv[1]).resolve();source=sys.argv[2];output=Path(sys.argv[3]).resolve();sys.path.insert(0,str(root/'LegacySource/docs/recovery/early-playtest-v1/actor-motion'))
from native_rig import Model,animation,sample,write_animation
profile=json.loads((root/'export-profiles.json').read_text())[source];model=Model(root/profile['model']);original=root/profile['animation'];duration,tracks=animation(original)
assert hashlib.sha256(original.read_bytes()).hexdigest()==profile['animationSHA256']
data=np.load(output/'poses.npz');names=data['names'].tolist();order=[names.index(n)for n in model.names];pose=data['poses'][:,order];rest=data['rest'][order];times=data['time']
C=np.eye(4);C[:3,:3]=[[-1,0,0],[0,0,-1],[0,1,0]];world=C.T@pose@np.linalg.inv(rest)@C@np.linalg.inv(model.invbind)
local=np.linalg.inv(world[:,model.parents])@world;local[:,0]=world[:,0];dest=output/'candidate.ani';write_animation(dest,duration,times,{name:(3,local[:,i])for i,name in enumerate(model.names)})
_,back=animation(dest);reference=np.asarray([model.world(sample(model,tracks,t))for t in times]);actual=np.asarray([model.world(sample(model,back,t))for t in times])
position=float(np.linalg.norm(actual[:,:,:3,3]-reference[:,:,:3,3],axis=-1).max()*1000);angle=float(np.rad2deg((Rotation.from_matrix(actual[:,:,:3,:3].reshape(-1,3,3)).inv()*Rotation.from_matrix(reference[:,:,:3,:3].reshape(-1,3,3))).magnitude()).max());passed=position<.1 and angle<.01
result={'schema':'maintained-native-conversion-1','source':source,'samples':len(times),'bones':len(model.names),'duration':duration,'maxJointPositionMM':position,'maxJointAngleDegrees':angle,'originalAnimationSHA256':profile['animationSHA256'],'exportedSHA256':hashlib.sha256(dest.read_bytes()).hexdigest(),'runtimeReplaced':False,'sourceSceneRebuilt':False,'passed':passed,'unityReimportVerified':False};(output/'conversion.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result));raise SystemExit(0 if passed else 1)
