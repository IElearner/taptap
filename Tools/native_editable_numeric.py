"""Original native_rig reference comparison of derived Blender UANI output."""
import hashlib
import json
import struct
import sys
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation
root=Path(sys.argv[1]).resolve();spec=json.loads((root/'SPECS.json').read_text())[sys.argv[2]];out=Path(sys.argv[3]).resolve();sys.path.insert(0,str(root/'maintenance-tools'));sys.path.insert(0,str(root/'maintenance-tools/original'));import native_editable_binary as binary
from native_rig import Model,animation,sample
mdl=Model(root/'Original/assets'/spec['model'])if spec.get('animations')else None;results=[]
for file in spec.get('animations',[]):
 src=root/'Original/assets'/file;a=binary.animation(src);data=np.load(out/(Path(file).stem+'.npz'));order=[data['names'].tolist().index(n)for n in mdl.names];pose=data['poses'][:,order];rest=data['rest'][order];times=data['time'];C=np.eye(4);C[:3,:3]=[[-1,0,0],[0,0,-1],[0,1,0]]
 world=C.T@pose@np.linalg.inv(rest)@C@np.linalg.inv(mdl.invbind);local=np.linalg.inv(world[:,mdl.parents])@world;local[:,0]=world[:,0];ids={n:i for i,n in enumerate(mdl.names)};time_ids={float(t):i for i,t in enumerate(times)}
 buf=bytearray(b'UANI'+a['name'].encode()+b'\0'+struct.pack('<fI',a['duration'],len(a['tracks'])))
 for track in a['tracks']:
  mask=track['mask'];buf.extend(track['bone'].encode()+b'\0'+struct.pack('<BI',mask,len(track['keys'])))
  if track['bone']not in ids:
   for key in track['keys']:buf.extend(np.asarray(key,dtype='<f4').tobytes())
   continue
  j=ids[track['bone']]
  for key in track['keys']:
   matrix=local[time_ids[float(key[0])],j];values=[key[0]];scale=np.linalg.norm(matrix[:3,:3],axis=0);rot=Rotation.from_matrix(matrix[:3,:3]/scale).as_quat();q=np.roll(rot,1)
   if mask&1:values.extend(matrix[:3,3])
   if mask&2:
    at=1+3*bool(mask&1);q*=1 if q@key[at:at+4]>=0 else -1;values.extend(q)
   if mask&4:values.extend(scale)
   buf.extend(np.asarray(values,dtype='<f4').tobytes())
 dst=out/Path(file).name;dst.write_bytes(buf);_,back=animation(dst);_,original=animation(src);reference=np.asarray([mdl.world(sample(mdl,original,t))for t in times]);actual=np.asarray([mdl.world(sample(mdl,back,t))for t in times]);position=float(np.linalg.norm(actual[:,:,:3,3]-reference[:,:,:3,3],axis=-1).max()*1000);angle=float(np.rad2deg((Rotation.from_matrix(actual[:,:,:3,:3].reshape(-1,3,3)).inv()*Rotation.from_matrix(reference[:,:,:3,:3].reshape(-1,3,3))).magnitude()).max());results.append({'source':file,'sourceSHA256':hashlib.sha256(src.read_bytes()).hexdigest(),'exportedSHA256':hashlib.sha256(dst.read_bytes()).hexdigest(),'samples':len(times),'bones':len(mdl.names),'maxJointPositionMM':position,'maxJointAngleDegrees':angle,'nativeTrackChannelsAndKeyTimesPreserved':True,'passed':position<.1 and angle<.01})
report={'schema':'derived-editable-native-reference-1','id':spec['id'],'animations':results,'passed':all(r['passed']for r in results),'runtimeChanged':False};(out/'animation-validation.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report));raise SystemExit(0 if report['passed']else 1)
