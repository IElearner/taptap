"""CPU-only inspection/sample of the six hash-adopted production scenes.

No render, scene rebuild, saving, or execution of embedded Python. A conversion
selects the actual writer-named Action; it never assumes the last active Action
in a multi-action work/cargo scene is the selected native clip.
"""
import bpy
import hashlib
import json
import os
import sys
from pathlib import Path

args=sys.argv[sys.argv.index('--')+1:];root=Path(args[0]).resolve();output=Path(args[1]);selected=args[2] if len(args)>2 else None
manifest=json.loads((root/'MAINTENANCE_MANIFEST.json').read_text());profiles=json.loads((root/'export-profiles.json').read_text());mapping=json.loads((root/'relative-image-map.json').read_text());rows=[]
for source in manifest['sources']:
 name=source['source']
 if selected and selected!=name:continue
 path=root/name;before=hashlib.sha256(path.read_bytes()).hexdigest();assert before==source['sha256']
 bpy.ops.wm.open_mainfile(filepath=str(path),load_ui=False,use_scripts=False)
 images=[]
 for image in bpy.data.images:
  if not image.filepath:continue
  packed=bool(image.packed_file);value=image.filepath.replace('\\','/');mapped=None
  mapped=mapping.get(name,{}).get(image.name)
  for marker in ('/assets/','//assets/'):
   if mapped:break
   if marker in value:mapped='LegacySource/assets/'+value.split(marker,1)[1];break
  inside=bool(mapped and (root/mapped).is_file())
  if inside:image.filepath='//'+os.path.relpath(root/mapped,path.parent)
  images.append({'name':image.name,'packed':packed,'declaredPath':value,'exactAssetMapping':mapped,'insideArchive':inside,'relativePath':image.filepath if inside else None})
 row={'source':name,'sourceSHA256':before,'objects':len(bpy.data.objects),'armatures':sum(o.type=='ARMATURE' for o in bpy.data.objects),
  'actions':[{'name':a.name,'frames':list(a.frame_range)}for a in bpy.data.actions], 'sceneFPS':bpy.context.scene.render.fps,'sceneFPSBase':bpy.context.scene.render.fps_base,'images':images,
  'unresolvedImages':[i['name'] for i in images if not i['packed'] and not i['insideArchive']],
  'linkedLibraries':[lib.filepath for lib in bpy.data.libraries],'autoexec':bpy.context.preferences.filepaths.use_scripts_auto_execute,'rendered':False,'saved':False}
 if mapping:assert not row['unresolvedImages'] and not row['linkedLibraries'],name
 if selected and len(args)>3 and args[3]=='save':
  import numpy as np
  def fingerprint():
   h=hashlib.sha256()
   for mesh in sorted(bpy.data.meshes,key=lambda x:x.name):
    values=np.empty(len(mesh.vertices)*3,dtype=np.float32);mesh.vertices.foreach_get('co',values);h.update(mesh.name.encode());h.update(values.tobytes());h.update(str([tuple(p.vertices)for p in mesh.polygons]).encode())
   for armature in sorted(bpy.data.armatures,key=lambda x:x.name):
    for b in armature.bones:h.update(b.name.encode());h.update(np.asarray(b.matrix_local,dtype=np.float32).tobytes())
   for action in sorted(bpy.data.actions,key=lambda x:x.name):
    h.update(action.name.encode())
    for layer in action.layers:
     for strip in layer.strips:
      for bag in getattr(strip,'channelbags',[]):
       for curve in bag.fcurves:
        h.update(curve.data_path.encode());h.update(str(curve.array_index).encode());h.update(str([(tuple(k.co),k.interpolation,tuple(k.handle_left),tuple(k.handle_right))for k in curve.keyframe_points]).encode())
   return h.hexdigest()
  signature=fingerprint();dest=Path(args[4]).resolve();assert not dest.is_relative_to(root) and not dest.exists();dest.parent.mkdir(parents=True,exist_ok=True)
  for image in bpy.data.images:
   mapped=mapping.get(name,{}).get(image.name)
   if mapped:image.filepath='//'+os.path.relpath(root/mapped,dest.parent)
  bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(dest),copy=True,relative_remap=False);bpy.ops.wm.open_mainfile(filepath=str(dest),load_ui=False,use_scripts=False)
  assert fingerprint()==signature,'Geometry/rig/action changed in editable copy'
  assert all(image.packed_file or not image.filepath or (image.filepath.startswith('//') and Path(bpy.path.abspath(image.filepath)).is_file())for image in bpy.data.images)
  row.update(editableCopy=str(dest),reopenedGeometryRigActionSHA256=signature,editableCopyReopened=True)
 if selected and len(args)>3 and args[3]=='sample':
  import numpy as np
  import struct
  profile=profiles[name];clip=profile['clip'];rigs=[o for o in bpy.data.objects if o.type=='ARMATURE'];assert len(rigs)==1
  rig=rigs[0];actions=[a for a in bpy.data.actions if a.name==clip or a.name.startswith(clip+' |')];assert len(actions)==1,(clip,[a.name for a in actions])
  rig.animation_data_create();rig.animation_data.action=actions[0]
  # Action slot assignment is explicit for Blender 5's multi-slot Actions.
  slots=[s for s in actions[0].slots if s.target_id_type=='OBJECT']
  if len(slots)==1:rig.animation_data.action_slot=slots[0]
  raw=(root/profile['animation']).read_bytes();assert hashlib.sha256(raw).hexdigest()==profile['animationSHA256'];assert raw[:4]==b'UANI'
  at=raw.index(b'\0',4)+1;duration,tracks=struct.unpack_from('<fI',raw,at);at+=8;times={0.0,float(duration)}
  for _ in range(tracks):
   at=raw.index(b'\0',at)+1;mask,count=struct.unpack_from('<BI',raw,at);at+=5;columns=1+3*bool(mask&1)+4*bool(mask&2)+3*bool(mask&4)
   for index in range(count):times.add(struct.unpack_from('<f',raw,at+index*columns*4)[0])
   at+=count*columns*4
  times=np.array(sorted(times));poses=[];names=[b.name for b in rig.data.bones]
  for t in times:
   frame=1+profile['fps']*t;bpy.context.scene.frame_set(int(frame),subframe=frame%1);ev=rig.evaluated_get(bpy.context.evaluated_depsgraph_get());poses.append(np.stack([np.asarray(ev.pose.bones[n].matrix)for n in names]))
  np.savez(output.parent/'poses.npz',poses=np.asarray(poses),rest=np.stack([np.asarray(rig.data.bones[n].matrix_local)for n in names]),names=np.asarray(names),time=times)
  row.update(selectedAction=actions[0].name,sampledFrames=len(times),fps=profile['fps'])
 assert hashlib.sha256(path.read_bytes()).hexdigest()==before
 row['sourceUnchanged']=True;rows.append(row);print('PRODUCTION_SOURCE_OPEN',name,flush=True)
 output.parent.mkdir(parents=True,exist_ok=True);output.write_text(json.dumps({'schema':'production-source-open-1','blender':bpy.app.version_string,'files':rows,'complete':False},indent=2)+'\n')
assert rows
output.write_text(json.dumps({'schema':'production-source-open-1','blender':bpy.app.version_string,'files':rows,'complete':True,'rendered':False,'originalsSaved':False},indent=2)+'\n')
