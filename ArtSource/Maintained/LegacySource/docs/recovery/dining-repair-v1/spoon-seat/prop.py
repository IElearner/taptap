"""Place the original spoon exactly as the actor socket or the table parking point."""
import numpy as np
from mathutils import Matrix
from scipy.spatial.transform import Rotation

def native_pose(w,entry,grip,park,u,approach,c):
    if u+1e-8<2/3:
        m=np.eye(4);m[:3,3]=np.asarray(park)-approach*max(0,1-u/(2/3))
    else:
        rot=Rotation.from_matrix(w[:3,:3])*Rotation.from_euler('x',90,degrees=True)
        m=np.eye(4);m[:3,:3]=rot.as_matrix();m[:3,3]=w[:3,3]-rot.apply(grip)
    return m

def preview(scene,times,worlds,r,event,approach,c):
    ob=scene.objects['Original table spoon']
    ob.animation_data_clear();ob.parent=None
    for con in list(ob.constraints):ob.constraints.remove(con)
    ob.hide_render=False;ob.rotation_mode='QUATERNION';old=None
    for t,w in zip(times,worlds):
        m=native_pose(w[r.ix[event['socket']]],event,event['propGrip'],event['parkOrigin'],t/1.2,approach,c)
        ob.matrix_basis=Matrix(c@m@c.T);q=ob.rotation_quaternion.copy()
        if old is not None:q.make_compatible(old)
        old=q.copy();ob.rotation_quaternion=q
        f=1+t*30
        ob.keyframe_insert('location',frame=f);ob.keyframe_insert('rotation_quaternion',frame=f)
    for fc in ob.animation_data.action.fcurves:
        for k in fc.keyframe_points:k.interpolation='LINEAR'
