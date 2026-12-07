"""Blender-side read-only 181-pose extraction from reopened adopted scene."""
import bpy
import numpy as np
from pathlib import Path
import sys
args=sys.argv[sys.argv.index('--')+1:];root=Path(args[0]);scene=bpy.context.scene
rig=bpy.data.objects['utSerf | editable dining rig']
names=[b.name for b in rig.data.bones]
poses=[]
for t in np.linspace(0,6,181):
    frame=1+scene.render.fps*t;scene.frame_set(int(frame),subframe=frame%1)
    obj=rig.evaluated_get(bpy.context.evaluated_depsgraph_get())
    poses.append(np.stack([np.array(obj.pose.bones[n].matrix) for n in names]))
np.savez(root/'reopened-poses.npz',poses=np.asarray(poses),rest=np.stack([np.array(rig.data.bones[n].matrix_local) for n in names]),names=np.asarray(names))
print('EXTRACTED_REOPENED_SERF_POSES',len(poses),len(names))
