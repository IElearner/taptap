"""Assemble review-only work banks with geometric stations and per-material bindings."""
import copy,hashlib,json,sys
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation as R
P=Path(__file__).resolve().parent;root=P.parents[3];A=root/'assets';sys.path.insert(0,str(root/'docs/recovery/early-playtest-v1/actor-motion'));from native_rig import Model,animation,sample
read=lambda p:json.loads(p.read_bytes());sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def shift(parts,delta):
 if isinstance(parts,list):
  for v in parts:shift(v,delta)
 elif isinstance(parts,dict):
  for k,v in parts.items():
   if k=='origin':parts[k]=(np.asarray(v)+delta).tolist()
   else:shift(v,delta)
for house in sys.argv[1:]:
 folder=P/house;stage=folder/'stages';old=read(A/'production-motion-v3'/house/'manifest.json');src=read(folder/'source.json');extra=read(stage/'source.json');pf=read(P.parent/'effective-profiles.json')['buildings'][house];actor=pf['actor'];rig=Model(A/actor['model'])
 target={k:old[k] for k in ('buildingKind','model','modelSHA256')};target.update(src);target.update(sourceSHA256=sha(folder/'work.blend'),stageSourceSHA256=sha(stage/'work.blend'),stationRepairs={},bindings={},workClipByMaterial={})
 for k in ['effects','processContacts']:target[k]+=extra[k]
 target['clips'].update(extra['clips'])
 delta=np.array([-.05,0,1.41] if house=='htWeaponWorkshop'else [0,0,-.054])
 for r in pf['recipes']:
  h=r['castRecipe'];key=next(iter(h['outputs']));base=h['clip'];binding=target['stationBindings'][key];yaw=R.from_euler('y',binding['yawDeg'],degrees=True);feet=np.array(binding['feet']);target['bindings'][key]={'work':base};target['workClipByMaterial'][key]={}
  for states in h['phaseStates']['byStage'].values():
   prop=states[0]['parts'][0]['prop'];name=base if prop==h['workpiece']['prop']else base+'_'+prop
   assert name in target['clips'],name
   target['workClipByMaterial'][key][prop]=name
  windows=target.setdefault('stageWorkBindings',{}).setdefault(key,[])
  for idx,nativeStage in enumerate(r['definition']['houseStages'],1):
   states=sorted(h['phaseStates']['byStage'].get('#'+str(idx),h['phaseStates']['byStage'].get(nativeStage['action'],[])),key=lambda p:p['from'])
   assert states
   for j,state in enumerate(states):
    prop=state['parts'][0]['prop'];slot=2 if base=='bind_shield' and prop=='sawnBlank' else 1
    part=state['parts'][slot-1];name=target['workClipByMaterial'][key][prop];points=[e.get('stationLocalPosition',e.get('holeBuilding'))for e in target['effects']+target['processContacts']if e['clip']==name]
    pos=np.array(part['origin'])+delta
    if prop=='roughHaft':pos[2]+=.115 if base=='plane_haft' else -.072
    windows.append({'recipeKey':key,'stageIndex':idx,'action':nativeStage['action'],'from':state['from'],'to':states[j+1]['from'] if j+1<len(states)else 1,'clip':name,'partIndex':slot,'prop':prop,'origin':pos.tolist(),'scale':part['scale'],'rotation':part['rotation'],'surfaceContactY':[v[1]+(.00015 if house=='htWeaponWorkshop' else 0) for v in points]})
  ev=next(e for e in target['effects']+target['processContacts']if e['clip']==base);time,tr=animation(A/target['clips'][base]['file']);w=rig.world(sample(rig,tr,time*ev['phase']));tools={}
  for t in h['tools']:
   sm=w[rig.ix[t['socket']]];q=yaw*R.from_matrix(sm[:3,:3])*R.from_quat(actor['sockets'][t['socket']]['nativeCorrectionXYZW']);origin=feet+yaw.apply(sm[:3,3]);rotation=(yaw.inv()*q).as_euler('YXZ',degrees=True)
   tip=ev['tip'] if ev['socket']==t['socket'] else t['tip']
   tool=dict(tip=tip,workOrigin=origin.tolist(),workRotation=rotation[[1,0,2]].tolist(),workTarget=(origin+q.apply(tip)).tolist(),workGrip=(origin+q.apply(t.get('primaryGrip',[0,0,0]))).tolist())
   if 'secondaryGrip' in t:tool['workSecondaryGrip']=(origin+q.apply(t['secondaryGrip'])).tolist()
   tools[t['id']]=tool
  wp=copy.deepcopy(h['workpiece']);phase=copy.deepcopy(h['phaseStates']);phase.pop('byStage');shift(phase,delta)
  if base in ('plane_haft','plane_shaft'):
   def alignHaft(v):
    if isinstance(v,list):
     for i in v:alignHaft(i)
    if isinstance(v,dict):
     if v.get('prop')=='roughHaft'and 'origin' in v:v['origin'][2]+=.115 if base=='plane_haft' else -.072
     for i in v.values():alignHaft(i)
   alignHaft(phase)
  if base=='bind_shield':wp.update(copy.deepcopy(h['phaseStates']['byStage']['#5'][0]['parts'][0]));wp['topY']=.970;wp['bottomY']=.929
  shift(wp,delta)
  if wp.get('mark'):wp['mark']=(np.asarray(wp['mark'])+delta).tolist()
  target['stationRepairs'][key]=dict(**binding,contact=ev.get('holeBuilding',ev.get('stationLocalPosition')),tools=tools,workpiece=wp,phaseStates=phase)
 dest=A/'production-motion-v3/candidates'/house/'wood-v4';dest.mkdir(parents=True,exist_ok=True);manifest=dest/'manifest.json';manifest.write_text(json.dumps(target,separators=(',',':')))
 files=[manifest,folder/'work.blend',stage/'work.blend',folder/'geometry.json',stage/'geometry.json',*sorted((folder/'preview').glob('*.mp4'))]
 for clip in target['clips'].values():files.extend([A/clip['file'],*[A/f['model'] for f in clip['frames']]])
 (folder/'freeze.json').write_text(json.dumps({str(p.relative_to(root)):sha(p) for p in files},indent=2));print(house,sha(manifest))
