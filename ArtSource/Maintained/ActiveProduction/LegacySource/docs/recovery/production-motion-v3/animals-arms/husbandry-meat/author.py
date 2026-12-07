from pathlib import Path
import sys,json,numpy as np
P=Path(__file__).resolve().parent;house=sys.argv[sys.argv.index('--')+1];pig=house=='htSwine';BANK=P
src=(P.parent/'author.py').read_text().split('def stage(')[0].replace('TASK=Path(__file__).resolve().parent','TASK=P.parent')
exec(compile(src,'native character and original skin','exec'))
official=OUT;OUT=ASSETS/'production-motion-v3/candidates/husbandry-meat'/house;OUT.mkdir(parents=True,exist_ok=True);rec=profile['recipes'][0];c=rec['castRecipe'];work=c['clip'];tools=rec['toolStations'];feet=np.array([-1.73,.05,-1.43] if pig else [-1.61,.075,.29]);yaw=-90 if pig else 0;turn=R.from_euler('y',yaw,degrees=True);mark=np.array([-2.26,.865,-1.23] if pig else c['tools'][0]['workTarget']);markA=turn.inv().apply(mark-feet)
_,source=animation(official/(work+'.ani'));grasp=sample(r,source,0);old=r.world(grasp);grips={s:old[ix[s+'Hand'],:3,:3].T@(old[ix['ToolSocket'+s[0]],:3,3]-old[ix[s+'Hand'],:3,3])for s in SIDES}
wd,walk=animation(ASSETS/D['clips']['walk']['file']);ref=sample(r,walk,0)
for j,n in enumerate(r.names):
 if 'Hand' in n and n.split(':')[-1] not in ['LeftHand','RightHand']:ref[j]=grasp[j]
wref=r.world(ref);g=(P.parent/'stable-sample/author.py').read_text();exec(g[g.index('def align('):g.index('# Actual right glove')])
helper=(P.parent/'stable-bank/transfers.py').read_text();exec(helper[helper.index('def mix('):helper.index('def arms(')]);exec(helper[helper.index('def blend('):helper.index('stand=sockets')])
clipdata={};audit={};neutral=ref.copy();workdur=1.42 if pig else 1.16
def key(ph,val):return PchipInterpolator(ph,np.array(val),axis=0)
if pig:
 ph=[0,.12,.28,.43,.56,.70,.82,1];force=key(ph,[.12,.43,.91,1,.63,.26,.08,.12])
 offset=key(ph,[[.02,.135,-.085],[-.034,.065,-.042],[-.065,.005,-.015],[-.03,-.012,.05],[0,0,0],[.07,.088,-.03],[.075,.13,-.075],[.02,.135,-.085]])
 angles=key(ph,[[18,-13,-7],[18,-7,-8],[26,1,-13],[33,8,-26],[39,18,-48],[30,15,-33],[14,-2,-10],[18,-13,-7]])
else:
 ph=[0,.16,.31,.48,.58,.72,.86,1];force=key(ph,[.18,.10,.32,.9,1,.73,.34,.18])
 offset=key(ph,[[.045,.09,-.035],[.085,.095,-.032],[.065,.080,-.010],[.017,.019,.031],[0,0,0],[-.005,-.007,-.023],[.026,.047,-.048],[.045,.09,-.035]])
 angles=key(ph,[[-6,-10,5],[-12,-20,-8],[-9,-16,-6],[4,-7,1],[9,-5,0],[13,-3,-1],[1,-6,4],[-6,-10,5]])
def sockets(loc,rots):
 w=r.world(loc)
 for side in SIDES:
  h=ix[side+'Hand'];j=ix['ToolSocket'+side[0]];rot=rots.get(side,R.from_matrix(w[h,:3,:3]));mt=np.eye(4);mt[:3,:3]=(rot*FIX.inv()).as_matrix();mt[:3,3]=w[h,:3,3]+w[h,:3,:3]@grips[side];loc[j]=np.linalg.inv(w[r.parents[j]])@mt
 return loc
def poseWork(u):
 loc=ref.copy();f=float(force(u));raw=angles(u);q=R.from_euler('xyz',raw,degrees=True);tip=np.array(tools[0]['tip']);goal=markA+offset(u)-q.apply(tip)
 loc[ix['Hips'],:3,3]+=np.array([-.018+.032*f,(-.038 if pig else -.024)-.018*f,-.036+.045*f])
 for s,step in [('Right',.052),('Left',-.047)]:
  h=ix[s+'Foot'];limb(loc,s,'UpLeg','Leg','Foot',wref[h,:3,3]+[0,0,step],[.04 if s=='Right' else -.04,0,1],np.zeros(3));w=r.world(loc);loc[h,:3,:3]=w[r.parents[h],:3,:3].T@wref[h,:3,:3]
 set_world_rotation(loc,'Spine',R.from_euler('xyz',[8+5*f if pig else 3+4*f,-5+8*f,-2+2*f],degrees=True));set_world_rotation(loc,'Neck',R.from_euler('xyz',[8 if pig else 6,2,0],degrees=True));set_world_rotation(loc,'RightShoulder',R.from_euler('y',-8*f,degrees=True))
 for side,sg in [('Right',1),('Left',-1)]:
  h=ix[side+'Hand'];loc[h,:3,:3]=r.base[h,:3,:3]@R.from_euler('xyz',[5+7*f,-5+9*f,-7+8*f] if sg==1 else [-4+4*f,2+3*f,4],degrees=True).as_matrix()
  other=np.array([-.295-.020*f,.64+.052*f,.105+.028*f]) if pig else np.array([-.31-.02*f,.76+.026*f,.12+.025*f])
  w=r.world(loc);chest=w[ix['Spine2'],:3,:3]@wref[ix['Spine2'],:3,:3].T;limb(loc,side,'Arm','ForeArm','Hand',goal if sg==1 else other,chest@np.array([sg*(.47+.07*f),-.84,.09+.08*f]),grips[side])
 return sockets(loc,{'Right':q,'Left':R.from_euler('xyz',[-8+4*f,-16,-12],degrees=True)})
bake(work,workdur,poseWork,False);hit=.56 if pig else .58;clipdata[work].update(mode='work',contact=hit*workdur)
# Racks are approached squarely with the working hand on its own side.
rackFeet=np.array([-5.40,.09,-.46] if pig else [-3.40,.075,.12])
for t in tools:t['feet']=rackFeet.tolist()
carrypos={'Right':np.array([.283,.695,.135]),'Left':np.array([-.274,.65,.19])}
def arms(mode,u,t):
 loc=sample(r,walk,u*wd) if mode=='carry' else ref.copy()
 for j,n in enumerate(r.names):
  if 'Hand' in n and n.split(':')[-1] not in ['LeftHand','RightHand']:loc[j]=ref[j]
 phase=u if mode=='take' else 1-u;load=0 if mode=='carry' else np.sin(np.pi*phase)**2;swing=np.sin(2*np.pi*u) if mode=='carry' else 0
 set_world_rotation(loc,'Spine',R.from_euler('xyz',[3*load,(-4 if t['side']=='R' else 4)*load,0],degrees=True))
 for s,sg in [('Right',1),('Left',-1)]:
  cp=carrypos[s];goal=cp+[.01*sg*swing,.008*swing,-.035*sg*swing];h=ix[s+'Hand']
  if mode!='carry' and t['side']==s[0]:
   rack=localpoint(t['grip'],t);free=cp+[0,-.055,-.06];a=mix(np.clip(phase*2,0,1)) if phase<=.5 else mix((phase-.5)*2);goal=(1-a)*free+a*rack if phase<=.5 else (1-a)*rack+a*cp;goal=goal+[.03*sg*np.sin(np.pi*a),.008*np.sin(np.pi*a),.03*np.sin(np.pi*a)]
  loc[h,:3,:3]=r.base[h,:3,:3]@R.from_euler('xyz',[3+7*load,sg*(-3+5*load),-3*swing],degrees=True).as_matrix()
  limb(loc,s,'Arm','ForeArm','Hand',goal,np.array([sg*.50,-.82,.12+.12*load]),grips[s])
 return loc
rels={}
for t in tools:
 s='Right' if t['side']=='R' else 'Left';rackq=R.from_euler('y',-t['yawDeg'],degrees=True)*orientation(t['rotation'])*orientation(t.get('parkRotation',[0,0,0]));rels[s]=R.from_matrix(r.world(arms('take',.5,t))[ix[s+'Hand'],:3,:3]).inv()*rackq
def held(loc):
 w=r.world(loc);return sockets(loc,{s:R.from_matrix(w[ix[s+'Hand'],:3,:3])*rel for s,rel in rels.items()})
for t in tools:
 rack=localpoint(t['grip'],t)
 for mode,dur in [('take',1.12),('return',1.07)]:
  name=t['takeClip' if mode=='take' else 'returnClip'];bake(name,dur,lambda u:held(arms(mode,u,t)),True,.5)
  j=ix[t['socket']];du,tr=animation(ASSETS/clipdata[name]['file']);audit[name]['atRackM']=float(np.linalg.norm(r.world(sample(r,tr,du*.5))[j,:3,3]-rack))
t=tools[0];carry=t['carryClip'];bake(carry,wd,lambda u:held(arms('carry',u,t)),False);stand=held(arms('carry',0,t));bake(carry+'_idle',1,lambda u:stand.copy(),False)
# Lift clear of the trough rim or block before advancing the tool towards the work.
def moveIn(u):
 e=mix(u);loc=blend(stand,poseWork(0),e);w=r.world(loc);a=r.world(stand);b=r.world(poseWork(0));rots={}
 for side,sg in [('Right',1),('Left',-1)]:
  j=ix['ToolSocket'+side[0]];start=a[j,:3,3];end=b[j,:3,3]
  if sg==1:
   mid=np.array([max(start[0],end[0])+(.095 if pig else .04),max(start[1],end[1])+.022,.13])
   k=mix(min(2*u,1)) if u<=.50 else mix(2*u-1)
   goal=(1-k)*start+k*mid if u<=.50 else (1-k)*mid+k*end
   # The elbow planes at either end are read from the actual two adjacent poses.
   sh=ix['RightArm'];el=ix['RightForeArm'];pole=(1-e)*(a[el,:3,3]-a[sh,:3,3])+e*(b[el,:3,3]-b[sh,:3,3])
   limb(loc,side,'Arm','ForeArm','Hand',goal,pole,grips[side])
  rots[side]=orient_mix(R.from_matrix(a[j,:3,:3])*FIX,R.from_matrix(b[j,:3,:3])*FIX,mix(min(u/.72,1)))
 if u<=1.e-8:return stand.copy()
 if u>=1-1.e-8:return poseWork(0)
 return sockets(loc,rots)
for label in ['enter','leave']:bake(label+'_'+work,.65 if pig else .55,lambda u:moveIn(u if label=='enter' else 1-u),True)
rig.animation_data.action=bpy.data.actions[work];scene.frame_set(1);scene.frame_end=round(1+workdur*48);scene.render.fps=48;bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(P/(house+'.blend')),compress=True)
(P/(house+'-clips.json')).write_text(json.dumps(clipdata,indent=2));(P/(house+'-author.json')).write_text(json.dumps(audit,indent=2));(P/(house+'-station.json')).write_text(json.dumps(dict(feet=feet.tolist(),yawDeg=yaw,contact=mark.tolist(),contactPhase=hit,toolFeet=rackFeet.tolist(),enterClip='enter_'+work,leaveClip='leave_'+work),indent=2))
