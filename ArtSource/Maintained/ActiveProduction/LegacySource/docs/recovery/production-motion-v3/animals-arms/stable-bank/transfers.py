from pathlib import Path
BANK=Path(__file__).resolve().parent;P=BANK
src=(BANK.parent/'author.py').read_text().split('def stage(')[0].replace('TASK=Path(__file__).resolve().parent','TASK=BANK.parent').replace("HOUSE=sys.argv[sys.argv.index('--')+1]","HOUSE='htStables'")
exec(compile(src,'original rig','exec'))
from scipy.spatial.transform import Slerp
official=OUT;OUT=ASSETS/'production-motion-v3/candidates/stable-bank/htStables'
_,grtr=animation(official/'groom_horse_pen1_age4.ani');ref=sample(r,grtr,0);wref=r.world(ref);grips={s:wref[ix[s+'Hand'],:3,:3].T@(wref[ix['ToolSocket'+s[0]],:3,3]-wref[ix[s+'Hand'],:3,3]) for s in SIDES}
g=(BANK.parent/'stable-sample/author.py').read_text();exec(g[g.index('def align('):g.index('# Actual right glove')])
wd,walk=animation(ASSETS/D['clips']['walk']['file']);_,idle=animation(ASSETS/D['clips']['idle']['file'])
t=dict(profile['recipes'][0]['toolStations'][0],feet=[-6.2556,.085,.12]);rack=localpoint(t['grip'],t);rackQ=R.from_euler('y',-t['yawDeg'],degrees=True)*orientation(t['rotation'])
carry=np.array([.275,.695,.235]);free=np.array([.276,.63,.165]);clipdata={};audit={};neutral=sample(r,walk,0)
def mix(u):
 return u*u*(3-2*u)
def orient_mix(a,b,u):
 return a*R.from_rotvec((a.inv()*b).as_rotvec()*u)
def arms(mode,u):
 loc=sample(r,walk,u*wd) if mode=='carry' else neutral.copy()
 phase=u if mode=='take' else 1-u; swing=np.sin(2*np.pi*u) if mode=='carry' else 0.
 for side in SIDES:
  for j,n in enumerate(r.names):
   if side+'Hand' in n and n.split(':')[-1]!=side+'Hand':loc[j]=ref[j].copy()
 # Compact rack reach and a low tool hand while using the shipped walking gait.
 if mode=='carry':goal=carry+np.array([.012*swing,.009*swing,-.035*swing]);load=0
 else:
  q=mix(np.clip(phase*2,0,1)) if phase<=.5 else mix((phase-.5)*2)
  goal=(1-q)*free+q*rack if phase<=.5 else (1-q)*rack+q*carry
  goal=goal+np.array([.035*np.sin(np.pi*q),.01*np.sin(np.pi*q),.015*np.sin(np.pi*q)]);load=np.sin(np.pi*phase)**2
 set_world_rotation(loc,'Spine',R.from_euler('xyz',[4*load,-6*load,0],degrees=True))
 for side,sign in [('Right',1),('Left',-1)]:
  h=ix[side+'Hand'];loc[h,:3,:3]=r.base[h,:3,:3]@R.from_euler('xyz',[3+9*load,-4+7*load,-3-2*swing] if sign==1 else [0,2,2],degrees=True).as_matrix()
  goalSide=goal if sign==1 else np.array([-.274,.615+.014*load,.16+.052*swing+.035*load])
  chest=r.world(loc)[ix['Spine2'],:3,:3]@wref[ix['Spine2'],:3,:3].T;limb(loc,side,'Arm','ForeArm','Hand',goalSide,chest@np.array([sign*.42,-.83,.19+.1*load]),grips[side])
 return loc
rackHand=R.from_matrix(r.world(arms('take',.5))[ix['RightHand'],:3,:3]);rel=rackHand.inv()*rackQ
def sockets(local):
 w=r.world(local)
 for side in SIDES:
  h=ix[side+'Hand'];j=ix['ToolSocket'+side[0]];p=r.parents[j];rot=R.from_matrix(w[h,:3,:3])*(rel if side=='Right' else R.identity());mt=np.eye(4);mt[:3,:3]=(rot*FIX.inv()).as_matrix();mt[:3,3]=w[h,:3,3]+w[h,:3,:3]@grips[side];local[j]=np.linalg.inv(w[p])@mt
 return local
def blend(a,b,u):
 loc=a.copy();loc[:,:3,3]=(1-u)*a[:,:3,3]+u*b[:,:3,3]
 qa=R.from_matrix(a[:,:3,:3]);qb=R.from_matrix(b[:,:3,:3]);loc[:,:3,:3]=(qa*R.from_rotvec((qa.inv()*qb).as_rotvec()*u)).as_matrix()
 return loc
def bake(name,dur,pose,one,contact=None):
 act=bpy.data.actions.new(name);act.use_fake_user=True;rig.animation_data.action=act;N=max(24,round(dur*36));ts=np.unique(np.r_[np.linspace(0,1,N+1),.5]);expected=[]
 for u in ts:
  f=1+u*dur*48;scene.frame_set(int(f),subframe=f-int(f));loc=pose(u);expected.append(r.world(loc));set_fk(loc,f)
 write_keys(act);world=[]
 for u in ts:
  f=1+u*dur*48;scene.frame_set(int(f),subframe=f-int(f));world.append(evaluated())
 world=np.array(world);local=np.stack([world[:,j] if p==j else np.linalg.inv(world[:,p])@world[:,j] for j,p in enumerate(r.parents)],axis=1);fout=OUT/(name+'.ani');write_animation(fout,dur,ts*dur,{n:(3,local[:,j])for j,n in enumerate(r.names)})
 ids=sorted(set([0,len(ts)//4,np.argmin(abs(ts-.5)),3*len(ts)//4,len(ts)-1]));entry=dict(file=str(fout.relative_to(ASSETS)),duration=dur,fullBody=True,mode='transfer' if one else 'carry',phases=ts[ids].tolist(),frames=[overview.write(OUT/(name+'-%03d.mdl'%j),world[j])for j in ids])
 if one:entry['oneShot']=True
 if contact:entry['contact']=contact*dur;act.pose_markers.new('Grip brush on peg').frame=round(1+dur*.5*48)
 clipdata[name]=entry;j=ix['ToolSocketR'];audit[name]={'maxBakedSocketPositionErrorM':float(np.linalg.norm(world[:,j,:3,3]-np.array(expected)[:,j,:3,3],axis=1).max())}
 if contact:audit[name]['atRackM']=float(np.linalg.norm(world[np.argmin(abs(ts-.5)),j,:3,3]-rack))
stand=sockets(arms('carry',0))
for mode,clip,dur in [('take',t['takeClip'],1.18),('return',t['returnClip'],1.12),('carry',t['carryClip'],wd)]:
 bake(clip,dur,lambda u:sockets(arms(mode,u)),mode!='carry',.5 if mode!='carry' else None)
bake(t['carryClip']+'_idle',1.,lambda u:stand.copy(),False)
for age in range(5):
 path=(BANK.parent/'stable-sample' if age==4 else BANK/f'pen1-age{age}');doc=json.load(open(ASSETS/'production-motion-v3/candidates/htStables/candidate.json' if age==4 else path/'candidate.json'));groomfile=next(iter(doc['clips'].values()))['file'];_,tracks=animation(ASSETS/groomfile);work=sample(r,tracks,0)
 for label in ['enter','leave']:
  dur=.42+.052*(4-age);bake(f'{label}_groom_age{age}',dur,lambda u:blend(stand,work,mix(u if label=='enter' else 1-u)),True)
(BANK/'transfer-clips.json').write_text(json.dumps(clipdata,indent=2));(BANK/'transfer-author-audit.json').write_text(json.dumps(audit,indent=2));scene.render.fps=48;scene.frame_set(1);bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(BANK/'brush-handoffs.blend'),compress=True)
