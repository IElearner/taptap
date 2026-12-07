"""Photograph the frozen .blend without rebuilding or resaving it."""
import bpy
from pathlib import Path
from mathutils import Vector

here=Path(__file__).resolve().parent
kind=Path(bpy.data.filepath).stem
scene=bpy.context.scene
cam=scene.camera
aim=Vector((.62,-1.28,.80)).normalized()
focus={'htBakery':(2.00,2.68,3.57),'htStables':(-2.82,1.16,4.47),'htMill':(-3.73,1.87,8.50),'htInn':(-6.59,1.07,4.66)}
scale={'htBakery':9.45,'htStables':10.3,'htMill':8.8,'htInn':10.1}
for label in ('after','before','detail'):
    old=bpy.data.collections['Original roof • before']
    old.hide_render=old.hide_viewport=(label!='before')
    new=bpy.data.collections['Replacement • authored meshes']
    new.hide_render=new.hide_viewport=(label=='before')
    if label=='detail':
        x,s,h=focus[kind]
        cam.location=Vector((x,-s,h))+aim*28
        cam.data.ortho_scale=scale[kind]
    scene.render.filepath=str(here/(kind+'-'+label+'.png'))
    bpy.ops.render.render(write_still=True)
