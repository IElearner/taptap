"""Distribute arm travel across the empty reach and the fully seated loaded lift."""
import math
import numpy as np
from mathutils import Quaternion

def distribute(h):
    frame=h['frame'];r=h['r'];rig=h['rig'];logs=[]
    for lo,hi in [(1,25),(25,37)]:
        ts=np.arange(lo,hi+.001,.25)
        paths=[('both',list(r.names))] if lo==25 else [(sid,[n for n in r.names if any(sid+z in n for z in ('Shoulder','Arm','ForeArm','Hand'))])for sid in ('Right','Left')]
        for sid,names in paths:
            bs=[rig.pose.bones[n]for n in names]
            monitored=[i for i,b in enumerate(bs)if b.name.split(':')[-1] in [s+t for s in ('Right','Left') for t in ('Arm','ForeArm','Hand','Shoulder')]]
            points=[]
            for t in ts:
                frame(t);points.append(np.asarray([tuple(bs[i].matrix_basis.to_quaternion())for i in monitored]))
            q=np.asarray(points)
            velocities=np.degrees(2*np.arccos(np.clip(np.abs(np.sum(q[1:]*q[:-1],axis=2)),0,1))).max(1)
            old=float(np.max(np.convolve(velocities,np.ones(4),'valid')))
            if old<24 and (h['os'].environ.get('SEAT_FORCE_TIMING')!='1' or float(velocities.max())<3.2):continue
            arc=np.cumsum(np.r_[0,np.maximum(.35,velocities)]);arc/=arc[-1]
            corrected=np.interp((ts-lo)/(hi-lo),arc,ts)
            poses=[]
            for before in corrected:
                frame(before)
                poses.append([b.matrix_basis.copy()for b in bs])
            for tt,ms in zip(ts,poses):
                for b,m in zip(bs,ms):h['key'](b,m,tt)
            h['curves']()
            logs.append([sid,lo,hi,round(old,3),round(float(np.mean(velocities))*4,3)])
    (h['st']/'timing.json').write_text(h['json'].dumps(logs,indent=2)+'\n')
