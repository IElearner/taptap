"""Blender bake for dressed stone cargo, the lowered bench and tool-to-work boundaries."""
from pathlib import Path
P=Path(__file__).resolve().parent
old=P.parent/'woodcraft'/'author.py'
src=old.read_text().split('def author(')[0].replace('TASK=Path(__file__).resolve().parent','TASK=old.parent').replace("OUT.mkdir(parents=True,exist_ok=True)","")
exec(compile(src,str(old),'exec'),globals())
from scipy.spatial import cKDTree
from mathutils.bvhtree import BVHTree
import shutil
v2=P.parent/'stone-strike-candidate-v2';dest=ASSETS/'production-motion-amplitude-v1/htStoneWorks/v4';dest.mkdir(exist_ok=True);PROPS.update(json.loads((P.parent/'naturalness-review/effective-runtime-props.json').read_text())['props'])
m=json.loads((OUT/'manifest.json').read_text());h=BANK['recipes'][0]['castRecipe'];material=json.loads((P/'materials.json').read_text());marks={};audit={};new={};anims=[];solves=[]
worldfeet=np.array([2.4,.09,1.38]);props={};animations={}
sys.path.insert(0,str(P));from static_model import load,blender_prop
for name in ('rawStone','stone','roughCutStone'):
 ob=blender_prop(name,PROPS[name],ASSETS,bpy,C,rgba);props[name]=ob;ob.hide_render=True;ob.hide_viewport=True
for side in SIDES:
 iks[side+'arm'].mute=True
 for c in bone(side+'Hand').constraints:c.mute=True
def clip(name):return animation(ASSETS/m['clips'][name]['file'])
def source(actorclip):return animation(ASSETS/D['clips'][actorclip].get('file',str(Path(D['model']).parent/(actorclip+'.ani'))))
def begin(name):
 act=bpy.data.actions.new(name);act.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=act;anims.append(act);return act
def bake(name,act,duration,kind,extras):
 normalize_curves(act);samples=np.linspace(0,duration,round(duration*60)+1);world=[];local=[]
 for t in samples:
  f=1+t*24;fi=int(f);scene.frame_set(fi,subframe=f-fi);ww=evaluated();world.append(ww);local.append(np.stack([ww[j]if j==p else np.linalg.inv(ww[p])@ww[j]for j,p in enumerate(r.parents)]))
 local=np.array(local);out=dest/(name+'.ani');write_animation(out,duration,samples,{nm:(3,local[:,j])for j,nm in enumerate(r.names)});normalize_file(out)
 ids=np.unique(np.round(np.linspace(0,len(samples)-1,13)).astype(int));new[name]=dict(file=str(out.relative_to(ASSETS)),duration=duration,mode=kind,fullBody=True,frames=[overview.write(dest/(name+'-%02d.mdl'%i),world[i])for i in ids],phases=[float(samples[i]/duration) for i in ids],**extras)
 return np.array(world)
def swing(a,b):
 ax=np.cross(unit(a),unit(b));return Rot.from_rotvec(unit(ax)*math.atan2(np.linalg.norm(ax),unit(a)@unit(b)))
def bend(local,reference,side,goal,rotation,pole,leg=False):
 names=('UpLeg','Leg','Foot') if leg else ('Arm','ForeArm','Hand')
 a,b,c=[ix[side+n]for n in names];w=r.world(local);sh=point(w[a]);ray=unit(goal-sh);ab,bc=[np.linalg.norm(point(local[k]))for k in (b,c)];length=np.linalg.norm(goal-sh);dist=np.clip(length,abs(ab-bc)+.0001,ab+bc-.0001)
 if not leg:solves.append(float(abs(dist-length)))
 along=(dist**2+ab**2-bc**2)/(2*dist);el=sh+along*ray+unit(pole-ray*(ray@pole))*math.sqrt(max(0,ab**2-along**2))
 for k,child,off in [(a,b,el-sh),(b,c,sh+dist*ray-el)]:
  q=swing(reference[k,:3,:3]@point(local[child]),off)*Rot.from_matrix(reference[k,:3,:3]);local[k,:3,:3]=r.world(local)[r.parents[k],:3,:3].T@q.as_matrix()
 local[c,:3,:3]=r.world(local)[b,:3,:3].T@rotation.as_matrix()
def setworld(local,j,q):
 w=r.world(local);local[j,:3,:3]=w[r.parents[j],:3,:3].T@q.as_matrix()@w[j,:3,:3]
def cargo_pose(name,q,origin,w,f):
 so='CargoSocket';corr=Rot.from_quat(D['sockets'][so]['nativeCorrectionXYZW']);socket_key(so,transform(q*corr.inv(),origin),w,f)
 control('Log',C@transform(q,origin)@CI,f)
def sample_props(prop,q,scale):
 vertices,_,_,inds,_=load(ASSETS/PROPS[prop]['model']);xyz=q.apply(vertices*scale);return BVHTree.FromPolygons([Vector(v)for v in xyz],inds.tolist(),all_triangles=True),xyz
def grips(prop,q,scale):
 tree,xyz=sample_props(prop,q,scale);lo,hi=xyz.min(0),xyz.max(0);center=(lo+hi)*.5
 # Grip the two side faces toward the worker-side front corners, above the stone bottom.
 pts={}
 for side,sign in [('Right',1),('Left',-1)]:
  p=center+np.array([sign*(hi[0]-lo[0])*.7,.19*(hi[1]-lo[1]),-.32*(hi[2]-lo[2])]);loc,_,_,_=tree.find_nearest(Vector(p));pts[side]=np.array(loc)
 return pts
rack=D['rackBank'];_,racktr=animation(ASSETS/rack['animation']);_,walktr=animation(ASSETS/rack['carryAnimation'])
refs={p:sample(r,walktr,t)for p,t in [('rawStone',0),('stone',4)]}
idle=sample(r,racktr,6.0)
# Existing model defines the hand orientation and its grasp offset, using its actual bent fingers.
palms={}
for prop,ref in refs.items():
 w=r.world(ref);palms[prop]={}
 for side in SIDES:
  j=ix[side+'Hand'];p=point(w[ix['ToolSocket'+side[0]]]);palms[prop][side]=w[j,:3,:3].T@(p-point(w[j]))
def benchrow(name,item,mode,ware):
 q=euler(item['rotation']);gr=grips(item['prop'],q,item['scale']);row=dict(clip=name,prop=item['prop'],rotation=item['rotation'],scale=item['scale'],origin=item['origin'],feet=worldfeet.tolist(),yawDeg=0,ware=ware,ordinal=1)
 for side in SIDES:row['hand'+side[0]]=(np.array(row['origin'])+gr[side]).tolist()
 return row
raw=benchrow('stone_place_raw',material[0],'put','wtRawStone');fin=benchrow('stone_collect_finished',material[2],'take','wtStone');benches={'placeMaterial':[raw],'collectOutput':[fin]}
rows=[]
for grp,slots in h['slots'].items():
 for slot in slots:
  tr=slot['transfer'];row={k:slot[k]for k in ['origin','ware','rotation','prop','scale','index']if k in slot};row['scale']=row.get('scale',1);row.update({k:tr[k]for k in ['feet','yawDeg','handL','handR']});row['clip']='stone_'+grp+'_'+str(slot['index']);row['group']=grp
  # Project original shelf contact anchors onto the actual displayed resource at that shelf.
  heading=Rot.from_euler('y',row['yawDeg'],degrees=True);sideGrips=grips(row['prop'],heading.inv()*euler(row['rotation']),row['scale'])
  for side in SIDES:row['hand'+side[0]]=(heading.apply(sideGrips[side])+row['origin']).tolist()
  rows.append((row,'take' if grp=='input'else'put'))
rows.extend([(raw,'put'),(fin,'take')])
def cargo(name,row,typ):
 ey,ez,wristYaw=json.loads((P/'slot-angles.json').read_text()).get(name,[-.55,-.41,0]);prop=row['prop'];ref=refs[prop];loaded=r.world(ref);act=begin(name);duration=1.0 if typ=='carry' else 1.5;count=round(duration*24)+1
 yaw=Rot.from_euler('y',-row['yawDeg'],degrees=True);contactQ=yaw*euler(row['rotation']);sourceOrientation=Rot.from_euler('y',180,degrees=True)
 pos=yaw.apply(np.asarray(row['origin'])-row['feet']);carryGr=grips(prop,sourceOrientation,row['scale']);cn=(carryGr['Left']+carryGr['Right'])*.5;carryPos=np.array([0,.81,.35])-cn
 cg={s:yaw.apply(np.array(row['hand'+s[0]])-row['feet'])-pos for s in SIDES};isBench='group' not in row
 if isBench:targetTorso=None
 else:
  window=json.loads((ASSETS/rack['manifest']).read_text())['slots'][HOUSE]['wtStone'][row['group']][str(row['index'])]
  targetTorso=sample(r,racktr,window['contact'])
 errors=[];sample_rows=[];solves.clear()
 for f in range(count):
  u=f/(count-1);scene.frame_set(f+1);v=u if typ!='put' else 1-u;approach=ease(min(2*v,2-2*v));held=v>=.5
  if typ=='carry':
   local=sample(r,walktr,(0 if prop=='rawStone'else 4)+u);approach=0;held=True
  elif isBench:
   local=blend_local(idle,ref,ease(2*v-1));pel=ix['Hips'];local[pel,:3,3]+=np.array([0,-.078,.048])*approach
   setworld(local,ix['Spine'],Rot.from_euler('x',34*approach,degrees=True));setworld(local,ix['Spine1'],Rot.from_euler('x',18*approach,degrees=True))
   for side in SIDES:
    rest=r.world(idle);jj=ix[side+'Foot'];bend(local,rest,side,point(rest[jj]),Rot.from_matrix(rest[jj,:3,:3]),np.array([.04 if side=='Right'else -.04,0,1.]),True)
  else:local=blend_local(idle if not held else ref,targetTorso,approach)
  if not isBench and row['group']=='output' and row['index'] in (2,3,4):
   p=ix['Hips'];local[p,:3,3]+=[0,0,-(.045 if row['index']==3 else .077)*approach]
   setworld(local,ix['Spine1'],Rot.from_euler('x',-11*approach,degrees=True))
   orig=r.world(blend_local(idle if not held else ref,targetTorso,approach))
   for side in SIDES:
    j=ix[side+'Foot'];bend(local,orig,side,point(orig[j]),Rot.from_matrix(orig[j,:3,:3]),np.array([.05 if side=='Right'else -.05,0,1]),True)
  # The skinned hands keep the real source digit rotations; shoulders and wrists are solved on their native axes.
  if typ=='carry':
   for j,nm in enumerate(r.names):
    if any(k in nm for k in ('Spine','Neck','Head','Shoulder','Arm','Hand')):local[j]=ref[j]
  for side in SIDES:
   for j,nm in enumerate(r.names):
    if side+'Hand' in nm and j!=ix[side+'Hand']:local[j]=ref[j]
  lift=np.array([0,.075,.065] if not isBench else [0,.11,.01])*math.sin(math.pi*approach) if held else np.zeros(3)
  if row.get('group')=='output' and row['index']==1:lift[2]+=.028*math.sin(math.pi*approach)
  cp=between(carryPos,pos,approach)+lift if held else pos; cq=rotmix(sourceOrientation,contactQ,approach)if held else contactQ
  if typ=='carry':cp=carryPos
  for side in SIDES:
   j=ix[side+'Hand'];refQ=Rot.from_matrix(loaded[j,:3,:3]);targetQ=Rot.from_euler('y',(-22 if side=='Right'else 22),degrees=True)*refQ if row.get('group')=='output' and row.get('index')==4 else refQ;targetQ=Rot.from_euler('y',(-1 if side=='Right' else 1)*wristYaw,degrees=True)*targetQ;handQ=rotmix(refQ,targetQ,approach)
   if not isBench and typ!='carry':handQ=Rot.from_euler('y',(-28 if side=='Right' else 28)*math.sin(math.pi*approach),degrees=True)*handQ
   if held:
    # Source and destination may present different flat facets. Compute the actual nearest
    # face at the sampled orientation while keeping the grasp on the worker's side.
    if not isBench and typ!='carry' and approach>0 and approach<1:
     gr=between(carryGr[side],cg[side],approach);bt,_=sample_props(prop,cq,row['scale']);g=np.array(bt.find_nearest(Vector(gr))[0])
    else:g=between(carryGr[side],cg[side],approach)
    goal=cp+g-handQ.apply(palms[prop][side])
   else:
    empty=r.world(idle);handQ=rotmix(Rot.from_matrix(empty[j,:3,:3]),targetQ,approach);goal=between(point(empty[j]),pos+cg[side]-targetQ.apply(palms[prop][side]),approach)
    if isBench:goal+=np.array([0,.13,0])*math.sin(math.pi*approach)
   reference=loaded if held else r.world(blend_local(idle,ref,approach));pole=np.array([1 if side=='Right' else -1,ey,ez])if not isBench else np.array([.72 if side=='Right' else -.72,-.95,-.28]);bend(local,reference,side,goal,handQ,pole)
  if name in ('stone_output_2','stone_output_4') and abs(f-10)<4:
   # Give the right cuff room as the long block turns, pivoting at the palm.
   degrees,pole=json.loads((P/'palm-fit.json').read_text())[name];weight=(1+math.cos((f-10)*math.pi/4))*.5
   refworld=r.world(local);j=ix['RightHand'];graspQ=Rot.from_matrix(refworld[j,:3,:3]);palmat=point(refworld[j])+graspQ.apply(palms[prop]['Right'])
   graspQ=Rot.from_rotvec(np.asarray(degrees)*weight*np.pi/180)*graspQ
   bend(local,refworld,'Right',palmat-graspQ.apply(palms[prop]['Right']),graspQ,np.asarray(pole))
  w=set_fk(local,f+1);cargo_pose(prop,cq,cp,w,f+1)
  if abs(u-.5)<1e-8 and typ!='carry':
   for side in SIDES:
    j=ix[side+'Hand'];errors.append(np.linalg.norm(point(w[j])+w[j,:3,:3]@palms[prop][side]-(pos+cg[side])))
  sample_rows.append({'phase':u,'cargoOrigin':cp.tolist()})
 extras=dict(cargoSocketOrigin='mesh')
 if typ!='carry':extras.update(oneShot=True,contact=duration*.5,events={('attach'if typ=='take'else'detach'):duration*.5})
 ww=bake(name,act,duration,'walk'if typ=='carry'else'transfer',extras)
 audit[name]=dict(maxReachError=float(max(solves)),contactPalmError=float(max(errors or [0])),cargoPath=sample_rows);print(name,audit[name]['maxReachError'],audit[name]['contactPalmError'],flush=True)
for row,typ in rows:cargo(row['clip'],row,typ)
for row in (raw,fin):cargo('stone_carry_'+row['prop'],row,'carry')
(P/'new-clips.json').write_text(json.dumps(new,separators=(',',':')));(P/'cargo-audit.json').write_text(json.dumps(audit,indent=2));(P/'rows.json').write_text(json.dumps({'benchBindings':benches,'slots':rows},indent=2))
bpy.context.preferences.filepaths.save_version=0;rig.animation_data.action=anims[-4];bpy.ops.wm.save_as_mainfile(filepath=str(P/'cargo.blend'),compress=True)
