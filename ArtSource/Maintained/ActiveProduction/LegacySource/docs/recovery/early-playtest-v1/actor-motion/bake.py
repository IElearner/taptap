"""Bake physical grips and elbow poles on the shipped skeleton; write sparse overlays and overview poses."""
import argparse
import json
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation as R
from native_rig import ASSETS, Model, animation, sample, write_animation

HERE=Path(__file__).resolve().parent
OLD=ASSETS/'tripo-cast-v1/body-motion'
OUT=ASSETS/'tripo-cast-v1/playtest-motion'
FIX=R.from_euler('x',90,degrees=True)
Z=np.array([0.,0.,1.])
X=np.array([1.,0.,0.])


def unit(v):
    return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1.e-10)


def turn(a,b):
    a,b=unit(a),unit(b)
    c=np.cross(a,b)
    return R.from_rotvec(unit(c)*np.arctan2(np.linalg.norm(c),np.clip(a@b,-1,1)))


def smooth(x):
    x=np.clip(x,0.,1.)
    return x*x*(3-2*x)


def limb(a,b,c,goal,pole):
    u,l=np.linalg.norm(a-b),np.linalg.norm(b-c)
    f=unit(goal-a)
    length=np.clip(np.linalg.norm(goal-a),abs(u-l)+.0001,u+l-.0001)
    along=(u*u-l*l+length*length)/(2*length)
    elbow=a+f*along+unit(pole-(pole@f)*f)*np.sqrt(max(0.,u*u-along*along))
    return elbow,a+f*length


class Poses:
    def __init__(self,d,name):
        self.r=r=Model(ASSETS/d['model'])
        self.name=name
        self.d=d
        self.c=c=d['clips'][name]
        self.duration, self.track=animation(ASSETS/c.get('file',str(Path(d['model']).parent/(name+'.ani'))))
        self.contact=c.get('events',{}).get('contact',self.duration*.5)/self.duration
        self.walk=name.startswith('carry_tool_')
        self.tool='shovel' if d['role']=='utBuilder' and name!='house_hammer' else 'axe' if d['role']=='utWoodcutter' else 'hammer'
        self.gap=.264 if self.tool=='shovel' else .21
        self.reference=r.world(sample(r,self.track,self.contact*self.duration))
        self.gait=animation(OLD/(d['role']+'-gait.ani'))[1] if self.walk else None
        self.changed=[r.ix[n] for side in ('Right','Left') for n in (side+'Arm',side+'ForeArm',side+'Hand','ToolSocket'+side[0])]
        self.changed.append(r.ix['Spine2'])
        if name=='dig_foundation':
            self.changed.extend(j for k,j in r.ix.items() if k=='Hips' or k.endswith(('Leg','Foot','ToeBase')))
        self.previous={}
        self.first={}
        self.metrics=[]

    def frame(self,u):
        r=self.r;ix=r.ix;n=self.name
        local=sample(r,self.track,u*self.duration)
        if self.walk:
            sample(r,self.gait,u%1,local)
        orig=r.world(local)
        ref=orig if n=='dine' or self.walk else self.reference
        weight=1.
        if n=='dine':
            weight=smooth(u/.18)*smooth((1-u)/.18)
        # The last portion of each backswing is slow, then accelerate into the existing contact mark.
        hit=self.contact
        if u<hit:
            lift=1-smooth((u-hit*.66)/(hit*.34)) if u>hit*.66 else .40+.60*smooth(u/(hit*.66))
        else:
            lift=.40*smooth((u-hit)/(1-hit))
        if n=='dig_foundation':
            # Use the source's standing-to-lunge leg keys. The blade reaches
            # the soil by leaning at the trunk instead of sitting on the heels.
            stance=sample(r,self.track,(.15-.10*lift)*self.duration)
            for j in self.changed:
                k=r.names[j]
                if k.endswith(('Hips','Leg','Foot','ToeBase')):local[j]=stance[j]
            orig=r.world(local)
        chest=ix['Spine2']
        chest_delta=R.identity()
        if n=='dig_foundation':
            chest_delta=R.from_euler('yx',[-9*lift,25*(1-lift)],degrees=True)
        elif n in ('house_hammer','fell_tree'):
            chest_delta=R.from_euler('yx',[(-28 if n=='fell_tree' else -16)*lift,-8*lift],degrees=True)
        local[chest,:3,:3]=orig[r.parents[chest],:3,:3].T@chest_delta.as_matrix()@orig[chest,:3,:3]
        w=r.world(local)
        main=ix['ToolSocketR']
        q0=R.from_matrix(ref[main,:3,:3])*FIX
        palm0=ref[main,:3,3]
        if self.walk:
            # A diagonal shaft crosses the right shoulder. The head trails behind the worker.
            a=w[ix['RightArm'],:3,3]
            palm=a+[.035,-.105,.20]
            ray=unit(np.array([-.02,.52,-.85]))
        elif n=='dig_foundation':
            palm=palm0+np.array([-.05,.32,-.08])*lift
            ray=unit((1-lift)*q0.apply(Z)+lift*np.array([-.61,-.70,.37]))
        elif n=='fell_tree':
            palm=palm0+np.array([-.105,.145,-.17])*lift
            ray=R.from_rotvec(turn(q0.apply(Z),unit(np.array([-.32,.93,-.16]))).as_rotvec()*lift).apply(q0.apply(Z))
        elif n=='house_hammer':
            palm=palm0+np.array([.16,.31,-.18])*lift
            ray=R.from_rotvec(X*(-1.96*lift)).apply(q0.apply(Z))
        else:
            palm=palm0.copy();ray=q0.apply(Z)
        q=turn(q0.apply(Z),ray)*q0
        errors=[];angles=[]
        for side,sgn in [('Right',1),('Left',-1)]:
            arm,fore,hand=[ix[side+k] for k in ('Arm','ForeArm','Hand')]
            socket=ix['ToolSocket'+side[0]]
            shoulder=w[arm,:3,3]
            a,b,c=[ref[j,:3,3] for j in (arm,fore,hand)]
            source=ref[socket,:3,3]
            axis=ray
            empty=side=='Left' and (self.walk or n=='house_hammer')
            if empty:
                # Swing the free hand by the thigh, with relaxed elbow flexion.
                target=shoulder+[sgn*.035,-.365,.07+(.11*np.sin(u*2*np.pi) if self.walk else .04*lift)]
                axis=unit(np.array([0.,-1.,.1]))
                base=turn(unit(ref[ix[side+'HandMiddle1'],:3,3]-c),axis)
            elif n=='dine':
                target=source.copy()
                base=R.identity()
                if side=='Left':
                    axis=unit(np.array([0.,-.45,1.]))
            else:
                target=palm if side=='Right' else palm+self.gap*ray
                base=q*q0.inv()
            # Rotate around the shaft through the grip. A neutral wrist extends
            # the forearm toward the first knuckle. Choose a reachable palm/roll
            # while keeping the fingers and their original joint angles intact.
            socket_target=target.copy()
            grasped=not empty and (n!='dine' or side=='Right')
            pinch_axis=None
            if grasped:
                thumb=ref[ix[side+'HandThumb3'],:3,3]
                fingertips=(ref[ix[side+'HandIndex3'],:3,3]+ref[ix[side+'HandMiddle3'],:3,3])*.5
                pinch=(thumb+fingertips)*.5
                pinch_axis=unit(fingertips-thumb)
                target=target+axis*((pinch-source)@q0.apply(Z))
                source=pinch
            offset=c-source
            finger=ref[ix[side+'HandMiddle1'],:3,3]-c
            pole=np.array([sgn*.72,-.83,-.46])
            if n=='dine': pole=np.array([sgn*.72,-1.,-.24])
            def solve(angle):
                wrist=R.from_rotvec(axis*angle)*base
                desired=target+wrist.apply(offset)
                elbow,end=limb(shoulder,shoulder+b-a,shoulder+c-a,desired,pole)
                bend=np.arccos(np.clip(unit(end-elbow)@unit(wrist.apply(finger)),-1,1))
                err=np.linalg.norm(end-desired)
                return bend*bend+err*55+.035*angle*angle,wrist,elbow,end,bend,err
            # A deterministic 1D bounded search keeps consecutive output keys smooth.
            from scipy.optimize import minimize_scalar
            low,high=-2.55,2.55
            angle=minimize_scalar(lambda angle:solve(angle)[0],bounds=(low,high),method='bounded',
                                  options={'xatol':.002}).x
            _,wrist,elbow,end,bend,err=solve(angle)
            # Share the remaining hand flexion about the grip centre. A small
            # correction leaves the clasp around the tool and permits a lower elbow.
            freedom=1.25
            for _ in range(4):
                desired=target+wrist.apply(offset)
                elbow,end=limb(shoulder,shoulder+b-a,shoulder+c-a,desired,pole)
                palm_direction=wrist.apply(finger)
                damp=turn(palm_direction,end-elbow).as_rotvec()
                if pinch_axis is not None:
                    # Twist about the line between the two opposing pads. Both
                    # landmarks remain fixed on opposite sides of the handle.
                    hinge=wrist.apply(pinch_axis)
                    start=unit(palm_direction-hinge*(hinge@palm_direction))
                    follow=unit((end-elbow)-hinge*(hinge@(end-elbow)))
                    damp=hinge*np.arctan2(hinge@np.cross(start,follow),start@follow)
                wrist=R.from_rotvec(damp*min(.50,freedom/max(.001,np.linalg.norm(damp))))*wrist
                freedom*=.54
            if pinch_axis is not None:
                # Use the last axial degree of freedom at the forearm: straighten
                # the wrist while retaining the signed inclination of the pinch
                # line to the shaft. The centre of the opposing pads stays fixed.
                inclination=pinch_axis@q0.apply(Z)
                for _ in range(6):
                    desired=target+wrist.apply(offset)
                    elbow,end=limb(shoulder,shoulder+b-a,shoulder+c-a,desired,pole)
                    along=unit(end-elbow)
                    wrist=R.from_rotvec(turn(wrist.apply(finger),along).as_rotvec()*.67)*wrist
                    v=wrist.apply(pinch_axis)
                    radial=v-along*(v@along)
                    co=radial@axis;si=np.cross(along,radial)@axis
                    radius=np.hypot(co,si)
                    if radius>.0001:
                        gamma=np.arctan2(si,co)
                        delta=np.arccos(np.clip((inclination-(v@along)*(along@axis))/radius,-1,1))
                        turns=(np.array([gamma-delta,gamma+delta])+np.pi)%(2*np.pi)-np.pi
                        roll=turns[np.argmin(np.abs(turns))]
                        wrist=R.from_rotvec(along*roll*.67)*wrist
            desired=target+wrist.apply(offset)
            elbow,end=limb(shoulder,shoulder+b-a,shoulder+c-a,desired,pole)
            err=np.linalg.norm(end-desired)
            bend=np.arccos(np.clip(unit(end-elbow)@unit(wrist.apply(finger)),-1,1))
            if grasped:
                from scipy.optimize import least_squares
                preceding=self.previous.get(side)
                start=wrist
                max_turn=np.pi
                if preceding and u>preceding['phase']:
                    # The same pinch admits two axial solutions. Warm-start with
                    # the preceding physical wrist and permit only a continuous
                    # angular change as the tool moves between the two samples.
                    advance=turn(preceding['axis'],axis)
                    start=advance*preceding['world']*R.from_matrix(ref[hand,:3,:3]).inv()
                    max_turn=max(.003,(13.5 if n=='dine' else 8.3)*(u-preceding['phase']))
                def candidate(parameters):
                    trial=R.from_rotvec(parameters[:3])*start
                    desired=target+trial.apply(offset)
                    ray_to_wrist=unit(desired-shoulder)
                    hint=R.from_rotvec(ray_to_wrist*parameters[3]).apply(pole)
                    elbow,end=limb(shoulder,shoulder+b-a,shoulder+c-a,desired,hint)
                    return trial,elbow,end,desired
                def residual(parameters):
                    trial,elbow,end,desired=candidate(parameters)
                    return np.r_[unit(trial.apply(finger))-unit(end-elbow),
                                 .37*((trial.apply(pinch_axis)@axis)-inclination),
                                 65*(end-desired),.060*parameters[3],.055*parameters[:3]]
                v=least_squares(residual,[0.]*4,bounds=([-max_turn]*3+[-.72],[max_turn]*3+[.72]),
                                max_nfev=35).x
                wrist,elbow,end,desired=candidate(v)
                err=np.linalg.norm(end-desired)
                bend=np.arccos(np.clip(unit(end-elbow)@unit(wrist.apply(finger)),-1,1))
            if n!='dine':
                if side not in self.first:
                    self.first[side]=(wrist*R.from_matrix(ref[hand,:3,:3]),axis,elbow-shoulder)
                if u>.74:
                    first_world,first_axis,first_elbow=self.first[side]
                    blend=smooth((u-.74)/.26)
                    finish=turn(first_axis,axis)*first_world*R.from_matrix(ref[hand,:3,:3]).inv()
                    wrist=wrist*R.from_rotvec((wrist.inv()*finish).as_rotvec()*blend)
                    hint=(1-blend)*(elbow-shoulder)+blend*first_elbow
                    desired=target+wrist.apply(offset)
                    elbow,end=limb(shoulder,shoulder+b-a,shoulder+c-a,desired,hint)
                    err=np.linalg.norm(end-desired)
                    bend=np.arccos(np.clip(unit(end-elbow)@unit(wrist.apply(finger)),-1,1))
            if grasped:
                self.previous[side]={'world':wrist*R.from_matrix(ref[hand,:3,:3]),'axis':axis,'phase':u}
            errors.append(err);angles.append(np.degrees(bend))
            upper=turn(b-a,elbow-shoulder)*R.from_matrix(ref[arm,:3,:3])
            lower=turn(c-b,end-elbow)*R.from_matrix(ref[fore,:3,:3])
            hand_q=wrist*R.from_matrix(ref[hand,:3,:3])
            old_rel=R.from_matrix(ref[fore,:3,:3]).inv()*R.from_matrix(ref[hand,:3,:3])
            twist=(hand_q*(lower*old_rel).inv()).as_quat()
            hinge=unit(end-elbow)
            ang=(2*np.arctan2(twist[:3]@hinge,twist[3])+np.pi)%(2*np.pi)-np.pi
            lower=R.from_rotvec(hinge*ang*.67)*lower
            for j,worldq in [(arm,upper),(fore,lower),(hand,hand_q)]:
                parent=R.from_matrix(w[r.parents[j],:3,:3])
                desired_local=parent.inv()*worldq
                previous=R.from_matrix(local[j,:3,:3])
                local[j,:3,:3]=(previous*R.from_rotvec((previous.inv()*desired_local).as_rotvec()*weight)).as_matrix()
                w[j]=w[r.parents[j]]@local[j]
            parent=w[r.parents[socket]]
            socketq=q*FIX.inv() if n!='dine' and not empty else R.from_matrix(orig[socket,:3,:3])
            local[socket,:3,3]=parent[:3,:3].T@(socket_target-parent[:3,3])
            local[socket,:3,:3]=parent[:3,:3].T@socketq.as_matrix()
        result=r.world(local)
        tip={'axe':[0,-.145,.433],'shovel':[0,-.095,.706],'hammer':[0,-.069,.215]}[self.tool]
        tip=palm+q.apply(tip)
        self.metrics.append([float(u),max(errors),max(angles),*tip,*ray,*palm])
        return local,result


class Overview:
    def __init__(self,p,d):
        self.r=r=p.r
        self.low=low=Model(ASSETS/d['lodModel'])
        # The original low mesh is the approved standing skin, fitted by its height.
        idle=d['clips']['idle']
        src=ASSETS/idle.get('file',str(Path(d['model']).parent/'idle.ani'))
        base=r.world(sample(r,animation(src)[1],0))
        skinned=(base@r.invbind)[r.joints]
        xyz=np.einsum('nkij,nk,nj->ni',skinned,r.weights,np.c_[r.xyz,np.ones(r.n)])[:,:3]
        scale=np.ptp(low.xyz[:,1])/np.ptp(xyz[:,1])
        shift=low.xyz[:,1].min()-scale*xyz[:,1].min()
        dist,near=cKDTree(xyz*scale+[0,shift,0]).query(low.xyz,k=4)
        self.registration=float(np.quantile(dist[:,0],.90))
        wt=1/np.maximum(.0015,dist)**2;wt/=wt.sum(1,keepdims=True)
        self.weights=np.zeros((low.n,len(r.names)))
        for k in range(4):
            for j in range(4):
                np.add.at(self.weights,(np.arange(low.n),r.joints[near[:,k],j]),wt[:,k]*r.weights[near[:,k],j])
        self.points=np.c_[(low.xyz-[0,shift,0])/scale,np.ones(low.n)]
        self.inv=np.linalg.inv(base)

    def write(self,path,world):
        low=self.low
        aff=(self.weights@(world@self.inv).reshape(len(world),16)).reshape(-1,4,4)
        raw=bytearray(low.raw)
        xyz=low.field(0,3,raw)
        xyz[:]=(aff@self.points[...,None])[:,:3,0]
        for off in (12,36):
            low.field(off,3,raw)[:]=unit((aff[:,:3,:3]@low.field(off,3)[...,None])[:,:,0])
        b=np.frombuffer(raw,'<f4',9,low.bounds).reshape(3,3)
        b[0],b[1]=xyz.min(0),xyz.max(0);b[2]=b[:2].mean(0)
        path.write_bytes(raw)
        return {'model':str(path.relative_to(ASSETS)),'sockets':{
            name:{'position':world[j,:3,3].round(6).tolist(),
                  'rotationXYZW':R.from_matrix(world[j,:3,:3]).as_quat().round(6).tolist()}
            for name,j in self.r.ix.items() if 'Socket' in name}}


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('roles',nargs='*')
    args=parser.parse_args()
    cast=json.loads((ASSETS/'tripo-cast-v1/actors.json').read_text())['roles']
    cast.update({k:v['definition'] for k,v in json.loads((ASSETS/'occupation-characters-v1/actors.json').read_text())['roles'].items()})
    OUT.mkdir(exist_ok=True)
    path=OUT/'poses.json';metrics=HERE/'measurements.json'
    bank=json.loads(path.read_text()) if path.exists() else {}
    audit=json.loads(metrics.read_text()) if metrics.exists() else {}
    for role,d in cast.items():
        if args.roles and role not in args.roles:continue
        entries=[n for n in d['clips'] if n=='dine' or (role in ('utBuilder','utWoodcutter') and
                 (n in ('dig_foundation','house_hammer','fell_tree') or n.startswith('carry_tool_')))]
        if not entries:continue
        dest=OUT/role;dest.mkdir(exist_ok=True)
        bank[role]={};audit[role]={};overview=None
        for name in entries:
            p=Poses(d,name)
            if overview is None:overview=Overview(p,d)
            phases=([0,.18,.34,.5,.66,.82] if name=='dine' else list(np.arange(8)/8) if p.walk
                    else [0,.33*p.contact,.66*p.contact,.83*p.contact,p.contact,(1+p.contact)*.5])
            t=sorted(set([float(v) for v in np.linspace(0,1,25)]+list(phases)))
            poses=[p.frame(v) for v in t]
            locals_=np.stack([l for l,_ in poses])
            file=dest/(name+'.ani')
            changes={p.r.names[j]:(3 if 'Socket' in p.r.names[j] or p.r.names[j].endswith('Hips') else 2,locals_[:,j]) for j in p.changed}
            write_animation(file,p.duration,np.array(t)*p.duration,changes)
            frames=[overview.write(dest/(name+'-'+str(i)+'.mdl'),poses[t.index(v)][1]) for i,v in enumerate(phases)]
            bank[role][name]={'file':str(file.relative_to(ASSETS)), 'phases':phases,'frames':frames}
            measured=np.array(p.metrics)
            audit[role][name]={'keys':len(t),'registration90M':round(overview.registration,5),
              'maxGripReachErrorM':round(float(measured[:,1].max()),5),
              'maxWristAngleDeg':round(float(measured[:,2].max()),1),
              'tipTravelFromContactM':round(float(np.linalg.norm(measured[:,3:6]-measured[t.index(p.contact) if p.contact in t else len(t)//2,3:6],axis=1).max()),4),
              'frames':[{'phase':round(float(v),4),'tip':row[3:6].round(4).tolist(),'axis':row[6:9].round(4).tolist(),
                         'grip':row[9:12].round(4).tolist()} for v,row in zip(t,p.metrics and measured) if v in phases]}
            if name=='dine':
                # The dining clip has bowl and mouth positions but no impact point.
                audit[role][name].pop('tipTravelFromContactM')
                for f in audit[role][name]['frames']:f.pop('tip')
            print(role,name,audit[role][name]['maxGripReachErrorM'],audit[role][name]['maxWristAngleDeg'],flush=True)
        path.write_text(json.dumps(bank,separators=(',',':'))+'\n')
        metrics.write_text(json.dumps(audit,indent=2)+'\n')


if __name__=='__main__':main()
