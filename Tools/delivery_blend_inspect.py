"""Executed by Blender with --factory-startup --disable-autoexec on a copy."""
import bpy
import hashlib
import json
from pathlib import Path
import sys
args=sys.argv[sys.argv.index('--')+1:]
output=Path(args[0]);base=Path(args[1]).resolve()
images=[]
for image in bpy.data.images:
    if not image.filepath:continue
    resolved=Path(bpy.path.abspath(image.filepath,library=image.library))
    images.append(dict(name=image.name,path=image.filepath,resolvedExists=resolved.is_file(),
                       packed=bool(image.packed_file),insideIsolatedRoot=resolved.resolve().is_relative_to(base),
                       source=image.source))
libraries=[dict(name=x.name,path=x.filepath,exists=Path(bpy.path.abspath(x.filepath)).is_file()) for x in bpy.data.libraries]
rigs=[]
for obj in bpy.data.objects:
    if obj.type=='ARMATURE':
        rigs.append(dict(name=obj.name,bones=len(obj.data.bones),poseBones=len(obj.pose.bones),
                         action=obj.animation_data.action.name if obj.animation_data and obj.animation_data.action else None,
                         constraints=sum(len(p.constraints) for p in obj.pose.bones)))
actions=[dict(name=x.name,frameRange=list(x.frame_range),slots=len(x.slots)) for x in bpy.data.actions]
rows=dict(schema='merchant-knights-independent-blend-open-1',blenderVersion=bpy.app.version_string,
          file=Path(bpy.data.filepath).name,objects=len(bpy.data.objects),meshes=len(bpy.data.meshes),
          armatures=rigs,actions=actions,images=images,libraries=libraries,
          unresolvedImages=[x['name'] for x in images if not x['packed'] and not x['resolvedExists']],
          originalSaved=False,autoexecEnabled=bpy.context.preferences.filepaths.use_scripts_auto_execute)
output.write_text(json.dumps(rows,ensure_ascii=False,indent=2)+'\n')
print('DELIVERY_BLEND_INSPECTION',json.dumps({k:v for k,v in rows.items() if k not in ('images','actions','armatures')},ensure_ascii=False))
