"""Distinct one-hand crescent stir and two-hand rod tension cycles on the installed occupations."""
from pathlib import Path
import sys,json,math
ST=Path(__file__).resolve().parent;FOOD=ST.parent
base=(FOOD/'mill-vineyard-v2/author.py').read_text()
setup=base[base.index("source=(FOOD"):base.index("mill=HOUSE")]
exec(compile(setup,'occupation rig factory','exec'),globals())
brew=HOUSE=='htBrewery';root=ST/HOUSE;root.mkdir(exist_ok=True);out=ASSETS/'production-motion-v3/candidates'/HOUSE/'v2';out.mkdir(parents=True,exist_ok=True)
rec=project['recipes'][0];cr=rec['castRecipe'];site=cr if brew else cr['field'];press=json.load(open(FOOD/'brewery-station-repair-proposal.json'))
binding=press['stationBindings']['wtWine'] if brew else {'feet':site['feet'],'yawDeg':site['yawDeg']}
feet=np.asarray(binding['feet']);yaw=RR.from_euler('y',binding['yawDeg'],degrees=True);old='stir_at_press_screw' if brew else site['clip'];name='turn_marc_at_press_v2' if brew else 'tend_float_v2'
phase='work' if brew else (sys.argv[-1] if sys.argv[-1] in ('prepare','outside','post') else 'outside')
if not brew:name={'prepare':'set_rod_at_bank_v2','outside':'watch_float_v2','post':'retrieve_line_v2'}[phase]
duration=1.6 if brew else {'prepare':1.3,'outside':5.0,'post':1.5}[phase];count=round(duration*30)+1;times=np.linspace(0,duration,count)
knots=np.array([0,.18,.4,.5,.66,.80,1]);installed=json.load(open(ASSETS/'production-motion-v3'/HOUSE/'manifest.json'));c=installed['clips'][old];du,tr=animation(ASSETS/c['file']);ref=sample(r,tr,du*.5);rw=r.world(ref)
grips={s:surface_grip(ref,rw,s,'ToolSocket'+s[0]) for s in SIDES};tools={t['side']:t for t in site['tools']};tips=np.array(tools['R']['tip']) if brew else np.array([0,.0788,.8468]);contact=yaw.inv().apply(np.array(press['contact'])-feet) if brew else np.array(site['contact'])
exec(base[base.index('def align('):base.index('if mill:\n # Lowered')],globals())
if brew:
 # Bring the long ladle down onto the mark, pull a crescent across the press and lift over the fruit on return.
 right=track([[.086,.102,-.062],[.107,.057,.012],[.049,.011,.052],[0,0,0],[-.093,.109,-.037],[-.11,.122,-.065],[.086,.102,-.062]])
 angles=track([[-28,-95,38],[-29,-95,42],[-23,-92,48],[-20,-90,50],[-23,-98,45],[-38,-98,42],[-28,-95,38]])
 left=track([[-.24,.985,.34],[-.22,.962,.36],[-.224,.958,.36],[-.224,.958,.36],[-.224,.958,.36],[-.22,.967,.36],[-.24,.985,.34]])
else:
 # A calm presentation of a float already on the water. The only retrieval is in the simulation's post phase.
 if phase=='outside':
  rs=[[.12,.82,.21],[.125,.815,.222],[.133,.802,.244],[.135,.801,.248],[.129,.81,.237],[.125,.817,.22],[.12,.82,.21]]
  ang=[[-11,-20,0],[-10,-19,0],[-6,-17.5,-1],[-6,-17.5,-1],[-8,-18,0],[-10,-19,0],[-11,-20,0]]
 elif phase=='prepare':
  rs=[[.20,.75,.14],[.19,.77,.17],[.16,.81,.23],[.14,.82,.255],[.12,.81,.25],[.115,.816,.232],[.12,.82,.21]]
  ang=[[-37,-27,2],[-32,-26,2],[-21,-23,0],[-9,-20,0],[-6,-19,0],[-8,-20,0],[-11,-20,0]]
 else:
  rs=[[.12,.82,.21],[.13,.813,.23],[.145,.79,.26],[.14,.81,.235],[.12,.87,.17],[.126,.885,.15],[.17,.83,.15]]
  ang=[[-11,-20,0],[-7,-18,0],[0,-15,0],[-10,-17,0],[-32,-23,0],[-42,-27,2],[-36,-26,2]]
 right=track(rs);angles=track(ang)
pulse=track([0,.22,.90,1,.65,.15,0]) if brew or phase!='outside' else track([0,.08,.22,.23,.17,.05,0])
core=base[base.index("body=bpy.data.actions.new"):base.index("for s in SIDES:\n if s[0] not in tools")]
core=core.replace('(-.025 if mill else .018)*p,-(.025+.013*p if mill else .020+.045*p),(.002+.020*p if mill else .008+.023*p)','(-.027 if brew else .012)*p,-(.024+.019*p if brew else .015+.022*p),(.015+.045*p if brew else .010+.024*p)').replace('(2 if mill else -2)*p,2+(2 if mill else 3)*p','(4 if brew else -3)*p,2+(3 if brew else 1)*p')
a=core.index("  if s=='Right':");b=core.index('  # The forearm',a)
core=core[:a]+'''  pitch,heading,roll=angles(u);orientation=euler([pitch,heading,roll])
  if s=='Right':
   toolq=orientation;mark=contact+right(u)-toolq.apply(tips) if brew else right(u)
  elif brew:
   toolq=RR.identity();mark=left(u)
  else:
   toolq=orientation;mark=right(u)+toolq.apply(tools['R']['secondaryGrip'])
'''+core[b:]
if brew:
 core=core.replace('el=cand[cost.argmin()]','el=should+along*v+radius*side')
 core=core.replace('-.65,.20','-.78,.65')
core=core.replace('6 if mill else -5','5 if brew else 0').replace("m=dict(buildingKind=HOUSE","m=dict(buildingKind=HOUSE")
core=core.replace("ids=list(range(0,count,4))","ids=list(range(0,count,4 if brew or phase!='outside' else 10))")
exec(compile(core,'staged arm-leg and native bake','exec'),globals())
if brew:
 m['stationBindings']={'wtWine':binding};m['recipeBindings']={'stir_grape_press':name,'stir_at_press_screw':name}
 tmid=count//2;p,q=paths['Right'][tmid];cfg=dict(press['workTool']);cfg.update(workOrigin=(feet+yaw.apply(p)).tolist(),workGrip=(feet+yaw.apply(p)).tolist(),workRotation=[-20,90,50])
 m['stationRepairs']={'wtWine':dict(**binding,contact=press['contact'],workpiece=press['workpiece'],phaseStates=press['phaseStates'],workTool=cfg)}
else:
 mfile=out/'manifest.json';other=json.load(open(root/'stage-clips.json')) if (root/'stage-clips.json').exists() else {}
 other.update(m['clips']);(root/'stage-clips.json').write_text(json.dumps(other));m['clips']=other;m['recipeBindings']={'cast_float':'watch_float_v2'}
 m['fieldStageBindings']={'gsFisherCatch':{'prepare':{'clip':'set_rod_at_bank_v2','oneShot':True,'duration':1.3},'outside':{'clip':'watch_float_v2','loop':True},'post':{'clip':'retrieve_line_v2','oneShot':True,'duration':1.5}}}
 m['fieldBindings']={'fish':dict(clip='watch_float_v2',space='actorAtBank',**binding,rodEye=[0,.0788,.8468],lineEnd='actualFishCell',plan=site['runtimePlan'])}
(out/'manifest.json').write_text(json.dumps(m,indent=2))
def rigged_prop(label,path):
 sys.path.insert(0,str(FOOD.parent/'fishing-line'));from rod_source import read
 buffers,geo=read(ASSETS/path);i,faces=geo[0][0];rows=buffers[i];pts=rows[:,:12].copy().view('<f4');me=bpy.data.meshes.new(label);me.from_pydata((pts@C[:3,:3].T).tolist(),[],faces.tolist());obj=bpy.data.objects.new(label,me);scene.collection.objects.link(obj)
 material=PROPS['fishingrod'].get('materials') or [PROPS['fishingrod']['material']];me.materials.append(rgba(material[0]));uv=me.uv_layers.new(name='Original UV');coords=rows[:,28:36].copy().view('<f4');coords[:,1]=1-coords[:,1];uv.data.foreach_set('uv',coords[faces].astype('f4').ravel());return obj
for s in SIDES:
 if s[0] not in tools:continue
 if brew:ob=tool('ladle')
 else:
  mat=PROPS['fishingrod'].get('materials') or [PROPS['fishingrod']['material']];ob=rigged_prop('Working rod eye','fishing-line-v1/Rod.mdl')
 ob.rotation_mode='QUATERNION'
 for f,(pt,rot) in enumerate(paths[s],1):
  ob.location=vec(pt);ob.rotation_quaternion=Matrix(C[:3,:3]@rot.as_matrix()@C[:3,:3].T).to_quaternion();ob.keyframe_insert('location',frame=f);ob.keyframe_insert('rotation_quaternion',frame=f)
def install(label,path,mats,pos,scale=1,orientation=None):
 ob=mesh(label,path,mats);ob.location=vec(yaw.inv().apply(np.asarray(pos)-feet));sc=np.broadcast_to(scale,(3,));ob.scale=sc[[0,2,1]];rotation=yaw.inv()*(orientation or RR.identity());ob.rotation_mode='QUATERNION';ob.rotation_quaternion=Matrix(C[:3,:3]@rotation.as_matrix()@C[:3,:3].T).to_quaternion();return ob
if brew:
 for node in ET.parse(ASSETS/rec['prefab']).getroot().findall('node'):
  at={a.get('name'):a.get('value') for a in node.findall('attribute')}
  if at['Name'] not in ('PressScrew','Lever','UpperLanding'):continue
  co=node.find("component[@type='StaticModel']");install(at['Name'],co.find("attribute[@name='Model']").get('value').split(';')[1],co.find("attribute[@name='Material']").get('value').split(';')[1:],np.fromstring(at['Position'],sep=' '))
 spec=PROPS['pressGrapes'];install('Fruit beneath press',spec['model'],spec.get('materials') or [spec['material']],press['workpiece']['origin'])
else:
 # Diagnostic bank coordinates. Runtime continues selecting actual water surface and fish cell.
 bank=json.load(open(root/'seed4-bank.json'));origin=np.asarray(bank['worldFeet'],float);origin[1]=bank['groundAtFeet'];turn=RR.from_euler('y',-{'E':90,'S':0,'W':-90,'N':180}[bank['facing']],degrees=True)
 def bank_mesh(label,vs,fs,color):
  me=bpy.data.meshes.new(label);me.from_pydata((turn.apply(np.array(vs)-origin)@C[:3,:3].T).tolist(),[],fs);obj=bpy.data.objects.new(label,me);scene.collection.objects.link(obj);mtr=bpy.data.materials.new(label);mtr.diffuse_color=color;me.materials.append(mtr)
 terrain=np.asarray(bank['triangles']);bank_mesh('Seed 4 bank triangles',terrain.reshape(-1,3),np.arange(terrain.shape[0]*3).reshape(-1,3).tolist(),(.44,.34,.19,1))
 water=bank['riverLevel'];bx,_,bz=origin;bank_mesh('River surface',[[bx-5,water,bz-5],[bx+5,water,bz-5],[bx+5,water,bz+5],[bx-5,water,bz+5]],[[0,1,2],[0,2,3]],(.135,.39,.43,1))
 floatpos=turn.apply(np.asarray(bank['worldContact'])-origin);ob=rigged_prop('Working cork','fishing-line-v1/Float.mdl');ob.location=vec(floatpos);ob.scale=(8.5,2.5,2.5)
 curve=bpy.data.curves.new('Line from rod eye to surface float','CURVE');curve.dimensions='3D';curve.bevel_depth=.006;line=bpy.data.objects.new('Fishing line',curve);scene.collection.objects.link(line);spline=curve.splines.new('POLY');spline.points.add(1)
 for f,eye in enumerate(marks,1):
  for point,pos in zip(spline.points,(eye,floatpos+[0,.031,0])):
   point.co=(*vec(pos),1);point.keyframe_insert('co',frame=f)
for ob in scene.objects:
 if ob.animation_data and ob.animation_data.action:
  for fc in ob.animation_data.action.fcurves:
   fc.modifiers.new('CYCLES')
if not brew:
 for fc in curve.animation_data.action.fcurves:fc.modifiers.new('CYCLES')
if not brew:(root/'pose.json').rename(root/(phase+'-pose.json'))
bpy.ops.file.pack_all();scene.frame_start=1;scene.frame_end=(count-1)*3;scene.frame_set(1);bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(root/((HOUSE if brew else phase)+'.blend')),compress=True)
