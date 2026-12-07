from pathlib import Path
import hashlib,json,sys,numpy as np
p=Path(__file__).resolve().parent;s=p.parents[3];a=s/'assets';sys.path.insert(0,str(s/'docs/recovery/early-playtest-v1/actor-motion'))
from native_rig import Model,animation
sha=lambda path:hashlib.sha256(path.read_bytes()).hexdigest()
for h,version,authorVersion in [('htSawmill','close-v9','wood-actions-v4'),('htArmorWorkshop','close-v9','wood-actions-v5'),('htWeaponWorkshop','cabinet-refine-v8','wood-actions-v5')]:
 base=a/'production-motion-v3/candidates'/h;old=base/version/'manifest.json';m=json.loads(old.read_bytes());allRoles=json.loads((a/'tripo-cast-v1/actors.json').read_bytes());catalog=allRoles['sawmill'] if h=='htSawmill' else allRoles['roles']['utCarpenter'];author=p.parent/authorVersion/h/'work.blend';record=json.loads((p.parent/'effective-profiles.json').read_bytes())['buildings'][h]['actor']
 assert sha(author)==m['sourceSHA256'] and record['model']==m['model']==catalog['model'] and sha(a/m['model'])==m['modelSHA256'] and record['sourceSHA256']==catalog['sourceSHA256']
 rig=Model(a/m['model']);clips={}
 for key,clip in m['clips'].items():
  duration,tracks=animation(a/clip['file']);assert set(tracks).issubset(rig.names);clips[key]=dict(tracks=len(tracks),file=clip['file'],sha256=sha(a/clip['file']))
 assert all(c['tracks']==len(rig.names) for c in clips.values())
 m['authoringSourceSHA256']=m['sourceSHA256'];m['sourceSHA256']=catalog['sourceSHA256'];new=base/'close-v10/manifest.json';new.parent.mkdir(exist_ok=True);new.write_text(json.dumps(m,separators=(',',':')))
 assert {k for k in m if m[k]!=json.loads(old.read_bytes()).get(k)}=={'authoringSourceSHA256','sourceSHA256'}
 report=dict(model=m['model'],actualModelSHA256=sha(a/m['model']),skeletonBones=len(rig.names),bindMatricesSHA256=hashlib.sha256(rig.invbind.tobytes()).hexdigest(),restMatricesSHA256=hashlib.sha256(rig.base.tobytes()).hexdigest(),authoringBlend=str(author.relative_to(s)),authoringSourceSHA256=sha(author),catalogSourceSHA256=catalog['sourceSHA256'],clips=clips,wrapperSHA256=sha(new),interactionSHA256=sha(a/m['interactionBank']) if 'interactionBank' in m else None)
 (p/(h+'-identity.json')).write_text(json.dumps(report,indent=2));print(h,report["wrapperSHA256"],len(clips),len(rig.names))
