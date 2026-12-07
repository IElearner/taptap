"""Editable task-specific work actions using actual role skeletons and fitted workpieces."""
from pathlib import Path
P=Path(__file__).resolve().parent
old=P.parent/'woodcraft'/'author.py'
src=old.read_text().split('def author(')[0].replace('TASK=Path(__file__).resolve().parent','TASK=old.parent')
exec(compile(src,str(old),'exec'),globals())
from mathutils.bvhtree import BVHTree
import os
sys.path.insert(0,str(P.parent/'stone-station-v4'))
from static_model import load as staticModel,blender_prop
PROPS.update(json.loads((P.parent/'naturalness-review/effective-runtime-props.json').read_text())['props'])
def tool(name):return blender_prop(name,PROPS[name],ASSETS,bpy,C,rgba)
baseBank=json.loads((OUT/'manifest.json').read_text());assets=ASSETS/'production-motion-amplitude-v1'/HOUSE/'wood-v5';assets.mkdir(parents=True,exist_ok=True)
folder=P/HOUSE;folder.mkdir(exist_ok=True);records={};reports={};effects=[];thread=[];station={};poses={};actions=[]
for side in SIDES:
 iks[side+'arm'].mute=True
 for con in bone(side+'Hand').constraints:con.mute=True
def swing(a,b):
 cross=np.cross(unit(a),unit(b));return Rot.from_rotvec(unit(cross)*math.atan2(np.linalg.norm(cross),unit(a)@unit(b)))
def aim(local,ref,ids,goal,q,pole):
 a,b,c=ids;w=r.world(local);sh=point(w[a]);d=goal-sh;ray=unit(d);la,lb=[np.linalg.norm(point(local[j]))for j in (b,c)];reach=np.linalg.norm(d);dist=np.clip(reach,abs(la-lb)+.0001,la+lb-.0001)
 along=(dist**2+la**2-lb**2)/(2*dist);el=sh+along*ray+unit(pole-ray*(pole@ray))*math.sqrt(max(0,la**2-along**2))
 for j,k,direction in [(a,b,el-sh),(b,c,sh+dist*ray-el)]:
  rot=swing(ref[j,:3,:3]@point(local[k]),direction)*Rot.from_matrix(ref[j,:3,:3]);local[j,:3,:3]=r.world(local)[r.parents[j],:3,:3].T@rot.as_matrix()
 local[c,:3,:3]=r.world(local)[b,:3,:3].T@q.as_matrix()
 if os.getenv('WOOD_DEBUG') and a==ix['RightArm'] and f==0:
  print('EL DEBUG',r.names[r.parents[b]],sh,goal,el,point(r.world(local)[b]),'WR',point(r.world(local)[c]),'LEN',la,lb,flush=True)
 return float(abs(dist-reach))
def worldTwist(local,short,rot):
 j=ix[short];w=r.world(local);p=w[r.parents[j],:3,:3];local[j,:3,:3]=p.T@rot.as_matrix()@p@local[j,:3,:3]
def propmesh(prop):
 vertices,_,_,indices,_=staticModel(ASSETS/PROPS[prop]['model']);return vertices,indices
def closestCut(prop,q,origin,stock,marker):
 vertices,faces=propmesh(prop);xyz=q.apply(vertices)+origin
 crossings=[]
 edges=np.unique(np.sort(faces[:,[0,1,1,2,2,0]].reshape(-1,2),axis=1),axis=0)
 for a,b in edges:
  v=xyz[b]-xyz[a];length=np.linalg.norm(v)
  if length<1e-7:continue
  hit=stock.ray_cast(Vector(xyz[a]),Vector(v/length),length)[0]
  if hit is not None:crossings.append(np.array(hit))
 assert crossings
 return min(crossings,key=lambda p:np.linalg.norm(p-marker))
def propsurface(piece):
 vertices,indices=propmesh(piece['prop'])
 xyz=euler(piece['rotation']).apply(vertices*np.array(piece['scale']))+piece['origin']
 return BVHTree.FromPolygons([Vector(x) for x in xyz],indices.tolist(),all_triangles=True)
def curve(t,points):return np.asarray(PchipInterpolator([x[0]for x in points],[x[1]for x in points],axis=0)(t))
def toolq(t):return Rot.from_quat(D['sockets'][t['socket']]['nativeCorrectionXYZW'])
def attach(t,ref):
 sm=ref[ix[t['socket']]].copy();sm[:3,:3]=sm[:3,:3]@toolq(t).as_matrix();return sm
for row in BANK['recipes']:
 h=row['castRecipe'];name=h['clip'];key=next(iter(h['outputs']));saw=HOUSE=='htSawmill';plane=HOUSE=='htWeaponWorkshop';sew=not(plane or saw)
 baseFeet=np.array(h['feet']);feet=np.array(baseBank.get('stationBindings',{}).get(key,{}).get('feet',baseFeet));yaw=h['yawDeg']
 if saw:feet[0]-=.09
 if plane:feet=np.array([.4,.094,2.815]);yaw=224
 if sew:feet=np.array([-2.035,.08,1.32]);yaw=-12
 station[key]=dict(feet=feet.tolist(),yawDeg=yaw);qy=Rot.from_euler('y',yaw,degrees=True);oldYaw=Rot.from_euler('y',h['yawDeg'],degrees=True)
 wp=h['workpiece']
 if sew and name=='bind_shield':wp.update(h['phaseStates']['byStage']['#5'][0]['parts'][0])
 if plane:wp['origin'][0]-=.05;wp['origin'][2]+=1.41
 if sew:wp['origin'][2]-=.054
 surface=propsurface(wp);tools=h['tools'];t=tools[0];entry=baseBank['clips'][name];du,tr=animation(ASSETS/entry['file'])
 if sew:
  needle,faces=propmesh(t['prop']);used=np.unique(faces);t['tip']=needle[used[np.argmax(needle[used,2])]].tolist()
 refPhase=.375 if sew else .5;localBase=sample(r,tr,du*refPhase);ref=r.world(localBase)
 if not saw:
  # Preserve the specific grasp of the native tool; feet and digit bends do not change.
  _,ctr=animation(ASSETS/baseBank['clips'].get(t['carryClip'],D['clips'][t['carryClip']])['file'])
 clock=24 if saw else {'plane_haft':24,'plane_shaft':30,'plane_stave':27,'stitch_leather':46,'bind_shield':50}[name]
 duration=clock/24;action=bpy.data.actions.new(name+' | work study');action.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=action;actions.append(action)
 targets=[];errors=[];motion=[];events=[];contactSets=[]
 for f in range(clock+1):
  u=f/clock;frame=f+1;scene.frame_set(frame);local=localBase.copy()
  pos=np.array(t['workTarget']);sq=euler(t['workRotation'])
  if saw:
   progress=curve(u,[(0,-.15),(.10,-.14),(.32,.035),(.50,.15),(.55,.148),(.76,-.003),(.94,-.142),(1,-.15)]).item()
   sideShift=progress*.31;lean=progress*31;local[ix['Hips'],:3,3]+=[sideShift,0,0]
   worldTwist(local,'Spine',Rot.from_euler('zy',[-lean,-progress*22],degrees=True))
   tip=qy.inv().apply(pos-feet)+[progress,0,0];primary=transform(sq,tip-sq.apply(t['tip']))
   second=None
  elif plane:
   dist={'plane_haft':.112,'plane_shaft':.125,'plane_stave':.10}[name]
   phase=curve(u,[(0,-1),(.12,-.90),(.37,.25),(.52,.96),(.58,1),(.73,.45),(.91,-.78),(1,-1)]).item();slide=dist*phase
   release=curve(u,[(0,0),(.55,0),(.67,1),(.84,.85),(1,0)]).item()
   pos[0]=.12;pos[2]=2.35-slide;hit=surface.ray_cast(Vector([pos[0],1.5,pos[2]]),Vector([0,-1,0]))[0];assert hit
   pos[1]=hit.y-.00015+.036*release
   travel=qy.inv().apply([0,0,-1]);local[ix['Hips'],:3,3]+=travel*(.019+.026*phase)
   worldTwist(local,'Spine',Rot.from_euler('yx',[5*phase,13+7*phase],degrees=True))
   sq=qy.inv()*Rot.from_euler('y',180,degrees=True)*Rot.from_euler('x',-5*release,degrees=True)
   primary=transform(sq,qy.inv().apply(pos-feet)-sq.apply(t['tip']));second=None
  else:
   oldMarkers=[e for e in baseBank['processContacts']if e['clip']==name];half=int(u>=.5 and u<1);v=(2*u)%1
   holes=[np.array(e['holeBuilding'])-[0,0,.054] for e in oldMarkers];hole=holes[half]
   if name=='bind_shield':
    holes=[np.array(surface.ray_cast(Vector([x,1.6,z]),Vector([0,-1,0]))[0])for x,z in [(-2.22,1.93),(-2.19,1.94)]]
    hole=holes[half]
   # On a vertical shield the needle approaches the face; on leather it descends through the top.
   norm=np.array(surface.find_nearest(Vector(hole))[1]);norm*=1 if (norm[1]>=0 if name=='stitch_leather' else norm[2]<=0)else -1
   pull=np.array([.096,.047,-.063]) if name=='stitch_leather'else np.array([.099,.044,-.073])
   wgt=curve(v,[(0,.60),(.16,.26),(round(clock*.145)/(clock*.5),0),(.36,.002),(.51,.51),(.64,1),(.77,.91),(1,.60)]).item()
   # Advance to the next real perforation during the slack interval.
   hole=between(hole,holes[1-half],ease((v-.77)/.23))
   qtip=hole+pull*wgt
   phase=2*wgt-1;local[ix['Hips'],:3,3]+=[.009*phase,0,0]
   worldTwist(local,'Spine',Rot.from_euler('yx',[3*phase,12+2*wgt],degrees=True))
   sq=euler([29 if name=='stitch_leather'else 49,-47 if name=='stitch_leather'else -47,0])*Rot.from_euler('x',-10*wgt,degrees=True)
   primary=transform(sq,qy.inv().apply(qtip-feet)-sq.apply(t['tip']))
   t2=tools[1];q2=euler([0,66,0]);gr=qy.inv().apply(np.asarray(t2['workGrip'])-feet)
   gr+=np.array([-.016*wgt,-.052+.011*wgt,-.004+.024*math.sin(2*math.pi*v)])
   second=transform(q2,gr)
  for side in SIDES:
   j=ix[side+'Foot'];aim(local,ref,[ix[side+n]for n in ('UpLeg','Leg','Foot')],point(ref[j]),Rot.from_matrix(ref[j,:3,:3]),np.array([.03 if side=='Right'else -.03,0,1]))
  for side in SIDES:
   targetTool=tools[1]if sew and side=='Left'else t;goal=second if sew and side=='Left'else primary
   original=attach(targetTool,ref);hand=ix[side+'Hand'];rel=np.linalg.inv(original)@ref[hand]
   if plane:
    knob=np.asarray(t['secondaryGrip']) if side=='Left' else np.zeros(3)
    vec=point(rel)-knob
    towardShoulder=sq.inv().apply(point(r.world(local)[ix[side+'Arm']])-point(goal)-sq.apply(knob))
    towardShoulder[1]=max(.075,towardShoulder[1]+.12)
    turn=swing(vec,unit(towardShoulder)*np.linalg.norm(vec))
    rel=transform(turn,knob-turn.apply(knob))@rel
   if sew and side=='Right':
    reach=sq.apply(point(rel));desired=unit([.099,.025,-.096] if name=='stitch_leather' else [.090,.042,-.099])*np.linalg.norm(reach)
    rel=transform(sq.inv()*swing(reach,desired)*sq)@rel
   target=goal@rel
   pole=np.array([.65 if side=='Right'else -.7,-1,-.2])
   if plane and side=='Right':pole=np.array([.84,-.72,-.68])
   if sew:pole=np.array([.9 if side=='Right' else -.9,-.85,-.5])
   if sew and side=='Right' and name=='bind_shield':pole=np.array([.80,-1.6,-.45])
   errors.append(aim(local,ref,[ix[side+n]for n in ('Arm','ForeArm','Hand')],point(target),Rot.from_matrix(target[:3,:3]),pole))
   if (sew or plane) and errors[-1]>.002:print('REACH-SIDE',name,side,f,round(errors[-1],4))
  w=set_fk(local,frame)
  for tool,goal in zip(tools,[primary,second]):
   sm=goal.copy();sm[:3,:3]=sm[:3,:3]@toolq(tool).inv().as_matrix();socket_key(tool['socket'],sm,w,frame)
  control('Axe',C@primary@CI,frame);piecepos=qy.inv().apply(np.array(wp['origin'])-feet);control('Log',C@transform(qy.inv()*euler(wp['rotation']),piecepos)@CI,frame)
  ww=evaluated();motion.append({s+n:point(ww[ix[s+n]]).tolist()for s in SIDES for n in ('Arm','ForeArm','Hand')})
  if saw and f==8:
   e=dict(baseBank['effects'][0]);direction=qy.apply([1.,0,0]);hit=surface.ray_cast(Vector(pos-direction),Vector(direction))[0];assert hit
   pos=closestCut(t['prop'],qy*sq,feet+qy.apply(point(primary)),surface,np.array(hit));aimPoint=qy.inv().apply(pos-feet);e.update(phase=u,expectedActor=aimPoint.tolist(),stationLocalPosition=pos.tolist(),tip=sq.inv().apply(aimPoint-point(primary)).tolist());events.append(e)
  if plane and f==round(clock*.37):
   events.append(dict(clip=name,kind='wood_chip',anchor='workTarget',phase=u,socket=t['socket'],tip=t['tip'],expectedActor=qy.inv().apply(pos-feet).tolist(),stationLocalPosition=pos.tolist()))
  if sew and f in [round(clock*.145),round(clock*.645)]:
   a=0 if f<clock/2 else 1;ct=dict(oldMarkers[a]);qt=qy.apply(point(primary)+sq.apply(t['tip']))+feet;near=np.array(surface.find_nearest(Vector(qt))[0]);ct.update(tip=t['tip'],phase=u,pullEndPhase=.32+a*.5,releasePhase=.389+a*.5,holeBuilding=near.tolist(),contactActor=qy.inv().apply(near-feet).tolist(),maxLengthM=.151);contactSets.append(ct)
 normalize_curves(action);times=np.unique(np.r_[np.linspace(0,duration,round(duration*60)+1),[e['phase']*duration for e in events+contactSets]]);ws=[];ls=[]
 for tt in times:
  fr=1+tt*24;i=int(fr);scene.frame_set(i,subframe=fr-i);w=evaluated();ws.append(w);ls.append(np.stack([w[j]if j==par else np.linalg.inv(w[par])@w[j]for j,par in enumerate(r.parents)]))
 ls=np.array(ls);out=assets/(name+'.ani');write_animation(out,duration,times,{nm:(3,ls[:,j])for j,nm in enumerate(r.names)});normalize_file(out)
 ids=np.unique(np.round(np.linspace(0,len(times)-1,15)).astype(int));records[name]=dict(file=str(out.relative_to(ASSETS)),duration=duration,fullBody=True,mode='work',frames=[overview.write(assets/(name+'-%02d.mdl'%k),ws[k])for k in ids],phases=[float(times[k]/duration)for k in ids],events={'contact':(events or contactSets)[0]['phase']*duration});effects+=events;thread+=contactSets
 reports[name]={'maxReachErrorM':max(errors),'poses':motion};print(name,'REACH',max(errors),flush=True)
rig.animation_data.action=actions[0];scene.frame_set(2);bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(folder/'work.blend'),compress=True)
(folder/'source.json').write_text(json.dumps(dict(clips=records,effects=effects,processContacts=thread,stationBindings=station),separators=(',',':')));(folder/'poses.json').write_text(json.dumps(reports,separators=(',',':')))
