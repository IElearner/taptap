"""Blender CPU-only open/repath/sample worker. Never renders or changes originals."""
import bpy,json,hashlib,sys,os
from pathlib import Path
args=sys.argv[sys.argv.index('--')+1:];root=Path(args[0]).resolve();output=Path(args[1]);selected=args[2]if len(args)>2 else None
manifest=json.loads((root/'MAINTENANCE_MANIFEST.json').read_text());mapping=json.loads((root/'relative-image-map.json').read_text());profiles=json.loads((root/'export-profiles.json').read_text())if(root/'export-profiles.json').exists()else{}
rows=[]
for source in manifest['sources']:
 name=source['source']
 if selected and name!=selected:continue
 path=root/name;before=hashlib.sha256(path.read_bytes()).hexdigest();bpy.ops.wm.open_mainfile(filepath=str(path),load_ui=False,use_scripts=False)
 original_counts=(len(bpy.data.objects),len(bpy.data.meshes),len(bpy.data.armatures),len(bpy.data.actions))
 images=[]
 for image in bpy.data.images:
  if not image.filepath:continue
  mapped=mapping.get(name,{}).get(image.name)
  if mapped:image.filepath='//'+os.path.relpath(root/mapped,path.parent)
  resolved=Path(bpy.path.abspath(image.filepath,library=image.library)).resolve()
  images.append({'name':image.name,'packed':bool(image.packed_file),'relative':image.filepath.startswith('//'),'insideArchive':resolved.is_relative_to(root),'exists':resolved.is_file()})
 libraries=[lib.name for lib in bpy.data.libraries]
 unresolved=[x['name']for x in images if not x['packed']and(not x['insideArchive']or not x['exists'])]
 assert not libraries and not unresolved,(name,libraries,unresolved)
 assert original_counts==(len(bpy.data.objects),len(bpy.data.meshes),len(bpy.data.armatures),len(bpy.data.actions))
 row={'source':name,'category':source['category'],'images':images,'unresolvedImages':unresolved,'libraries':libraries,'objects':original_counts[0],'meshes':original_counts[1],'armatures':original_counts[2],'actions':original_counts[3],'relativeImageMappingApplied':True,'autoexec':bpy.context.preferences.filepaths.use_scripts_auto_execute,'sourceUnchanged':hashlib.sha256(path.read_bytes()).hexdigest()==before,'saved':False,'rendered':False}
 if selected and len(args)>3 and args[3]=='save':
  import numpy as np
  def fingerprint():
   h=hashlib.sha256()
   for mesh in sorted(bpy.data.meshes,key=lambda x:x.name):
    values=np.empty(len(mesh.vertices)*3,dtype=np.float32);mesh.vertices.foreach_get('co',values);h.update(mesh.name.encode());h.update(values.tobytes());h.update(str([(e.vertices[:])for e in mesh.edges]).encode())
   for armature in sorted(bpy.data.armatures,key=lambda x:x.name):
    for bone in armature.bones:h.update(bone.name.encode());h.update(np.asarray(bone.matrix_local,dtype=np.float32).tobytes())
   for action in sorted(bpy.data.actions,key=lambda x:x.name):
    h.update(action.name.encode())
    for layer in action.layers:
     for strip in layer.strips:
      for bag in getattr(strip,'channelbags',[]):
       for curve in bag.fcurves:
        h.update(curve.data_path.encode());h.update(str(curve.array_index).encode());h.update(str([(tuple(k.co),k.interpolation,tuple(k.handle_left),tuple(k.handle_right))for k in curve.keyframe_points]).encode())
   return h.hexdigest()
  signature=fingerprint();destination=Path(args[4]).resolve();assert not destination.is_relative_to(root)and not destination.exists(),'Refusing overwrite of original/archive/work copy';destination.parent.mkdir(parents=True,exist_ok=True)
  for image in bpy.data.images:
   mapped=mapping.get(name,{}).get(image.name)
   if mapped:image.filepath='//'+os.path.relpath(root/mapped,destination.parent)
  bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(destination),copy=True,relative_remap=False);bpy.ops.wm.open_mainfile(filepath=str(destination),load_ui=False,use_scripts=False)
  assert fingerprint()==signature,'Geometry/rig/action data changed during relative-path workspace save'
  for image in bpy.data.images:
   if image.filepath and not image.packed_file:assert Path(bpy.path.abspath(image.filepath)).is_file(),'Workspace image did not relocate'
  row['editableCopy']=destination.name;row['reopenedEditableGeometryRigActionHash']=signature;row['editableSourceReopened']=True
 # Optional original-basis animation sampling for a separately selected profile.
 if selected and len(args)>3 and args[3]=='sample':
  import numpy as np
  profile=profiles[name];rigs=[o for o in bpy.data.objects if o.type=='ARMATURE'];assert len(rigs)==1
  rig=rigs[0];names=[b.name for b in rig.data.bones];duration=profile['duration']
  # Preserve the actual adopted UANI key-time grid, including denser sampling
  # than Blender's display FPS. Never decimate a 30 Hz bank to a 15 FPS scene.
  import struct
  raw=(root/profile['animation']).read_bytes();assert raw[:4]==b'UANI';at=raw.index(b'\0',4)+1;native_duration,tracks=struct.unpack_from('<fI',raw,at);at+=8;key_times={0.0,float(native_duration)}
  for _ in range(tracks):
   at=raw.index(b'\0',at)+1;mask,count=struct.unpack_from('<BI',raw,at);at+=5;columns=1+3*bool(mask&1)+4*bool(mask&2)+3*bool(mask&4)
   for index in range(count):key_times.add(struct.unpack_from('<f',raw,at+index*columns*4)[0])
   at+=count*columns*4
  times=np.array(sorted(key_times));poses=[]
  for t in times:
   frame=bpy.context.scene.frame_start+bpy.context.scene.render.fps*t;bpy.context.scene.frame_set(int(frame),subframe=frame%1);evaluated=rig.evaluated_get(bpy.context.evaluated_depsgraph_get());poses.append(np.stack([np.asarray(evaluated.pose.bones[n].matrix)for n in names]))
  np.savez(output.parent/'poses.npz',poses=np.asarray(poses),rest=np.stack([np.asarray(rig.data.bones[n].matrix_local)for n in names]),names=np.asarray(names),time=times)
  row['sampledSourceFrames']=len(times)
 rows.append(row);output.write_text(json.dumps({'schema':'maintained-art-relative-open-1','blender':bpy.app.version_string,'files':rows,'complete':False},ensure_ascii=False,indent=2)+'\n');print('MAINTAINED_SOURCE_OPEN',name,flush=True)
assert rows,'Requested source not in adopted manifest'
output.write_text(json.dumps({'schema':'maintained-art-relative-open-1','blender':bpy.app.version_string,'files':rows,'complete':True,'originalsSaved':False,'rendered':False},ensure_ascii=False,indent=2)+'\n')
