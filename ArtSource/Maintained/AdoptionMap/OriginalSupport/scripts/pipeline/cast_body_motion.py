"""Bake sparse body-only corrections on the installed, Blender-authored cast skeletons."""
import argparse
import json
from pathlib import Path

import numpy as np
from scipy.spatial.transform import Rotation

from tripo_cast_field_stairs import Actor, ASSETS, CAST, JOBS
from tripo_cast_work_posture import decode, unit
from tripo_sawmill_native import Writer

ROOT = ASSETS.parent
OUT = ASSETS/'tripo-cast-v1/body-motion'
REPORT = ROOT/'research/motion-v3'
SIDES = ('Left', 'Right')

REST_HAND_POSES = {
    ('utAnimalBreeder','rest_sit_tea'), ('utBrewer','rest_smell_cup'),
    ('utCarpenter','rest_lean_balcony'), ('utMiller','rest_lean_window'),
    ('utMiner','rest_sit_rock'), ('utMoneyChanger','rest_read'),
    ('utSaltWorker','rest_sit'), ('utSmith','rest_drink_water'),
    ('utTanner','rest_check_hide'), ('utTownOfficer','rest_lean_balcony'),
    ('utVintner','rest_check_basket'), ('utWoodcutter','rest_recline'),
}


def turn(source, target):
    a, b = unit(source), unit(target)
    axis = np.cross(a, b)
    theta = np.arctan2(np.linalg.norm(axis, axis=-1), (a*b).sum(-1))
    return Rotation.from_rotvec(unit(axis)*theta[:, None])


def mix_direction(a, b, fraction):
    delta = turn(a,b)
    return Rotation.from_rotvec(delta.as_rotvec()*np.asarray(fraction).reshape(-1,1)).apply(a)


def point(world, index):
    return world[index, :, :3, 3]


def orient(q, old):
    return q.as_matrix() @ old


def limb(a,b,c,goal,pole):
    length1=np.linalg.norm(b-a,axis=1)
    length2=np.linalg.norm(c-b,axis=1)
    ray=unit(goal-a)
    length=np.clip(np.linalg.norm(goal-a,axis=1),abs(length1-length2)+.0001,length1+length2-.0001)
    along=(length**2+length1**2-length2**2)/(2*length)
    radius=np.sqrt(np.maximum(0.,length1**2-along**2))
    elbow=a+ray*along[:,None]+unit(pole-ray*(pole*ray).sum(1)[:,None])*radius[:,None]
    return elbow,a+ray*length[:,None]


def smoother(x):
    x=np.clip(x,0,1)
    return x*x*(3-2*x)


def column(x):
    return np.asarray(x)[:,None]


def original_path(d,name,spec):
    return ASSETS/spec.get('file',str(Path(d.get('animationRoot') or Path(d['model']).parent)/(name+'.ani')))


def grip_motion(name,mode,u,contact,old,head,sign,work_kind,primary):
    # Displacements are zero at the authored tool/surface contact and at both transitions.
    delta=np.zeros_like(old)
    if name=='rest_drink_water' and sign==1:
        lift=smoother((u-.14)/.28)*(1-smoother((u-.61)/.27))
        waist=old.copy()
        waist[:,0]=.19
        waist[:,1]=head[:,1]-.49
        waist[:,2]=.195
        lip=head+np.array([.05,.015,.155])
        return waist+(lip-waist)*column(lift)-old
    if mode=='walk':
        delta[:,2]-=sign*.063*np.sin(2*np.pi*u)
        delta[:,1]+=.012*np.sin(2*np.pi*u)**2
    if mode=='work' and primary:
        at=max(.12,min(.88,contact))
        wind=smoother(u/(at*.6))*(1-smoother((u-at*.6)/(at*.4)))
        release=smoother((u-at)/((1-at)*.5))*(1-smoother((u-(1+at)*.5)/((1-at)*.5)))
        if work_kind in ('hammer','chisel','chop','pick','quarry','cut','dig'):
            delta[:,1]=.085*wind+.035*release
            delta[:,2]=-.065*wind
        elif work_kind in ('plane','saw','scrape','knead','brush','press'):
            delta[:,2]=-.085*wind-.045*release
        elif work_kind in ('stir','boil','crank','pump','pour'):
            delta[:,0]=.047*wind-.035*release
            delta[:,1]=.032*wind
    return delta


def arm_rows(r,name,mode,times,loc,world,action):
    ix=r.index;out={};counts={}
    duration,contact,kind,primary,two_handed=action
    u=times/duration
    head=point(world,ix['Head'])
    chest=ix['Spine2'];origin=point(world,chest)
    lean=np.zeros(len(times));yaw=lean.copy();look=lean.copy()
    if mode=='work':
        wind=smoother(u/max(.05,contact*.57))*(1-smoother((u-contact*.57)/max(.05,contact*.43)))
        lean=-7*wind
        yaw=(-8 if primary=='Right' else 8)*wind
    elif mode=='idle':
        lean=.9*np.sin(2*np.pi*u)
        look=4*np.sin(2*np.pi*u)
    elif mode=='walk':
        yaw=4*np.sin(2*np.pi*u)
    chest_turn=Rotation.from_euler('yx',np.c_[yaw,lean],degrees=True)
    chest_world=orient(chest_turn,world[chest,:,:3,:3])
    out[r.names[chest]]=('q',Rotation.from_matrix(np.linalg.solve(world[r.parents[chest],:,:3,:3],chest_world)).as_quat())
    h=ix['Head'];head_world=orient(Rotation.from_euler('y',column(look-yaw*.35),degrees=True),world[h,:,:3,:3])
    out[r.names[h]]=('q',Rotation.from_matrix(np.linalg.solve(orient(chest_turn,world[r.parents[h],:,:3,:3]),head_world)).as_quat())
    for side,sign in zip(SIDES,(-1,1)):
        arm,fore,hand=[ix[side+s] for s in ('Arm','ForeArm','Hand')]
        old_a,old_b,c=[point(world,i) for i in (arm,fore,hand)]
        shift=origin+chest_turn.apply(old_a-origin)-old_a
        a,b,reference_c=old_a+shift,old_b+shift,c+shift
        # Native grip sockets are independent of the arm chain; honor their contact frame.
        socket='ToolSocket'+side[0]
        digits=[point(world,ix[side+'Hand'+d+'3']) for d in ('Index','Middle','Ring','Pinky')]
        palm=point(world,ix[socket]) if socket in ix else (digits[1]+point(world,ix[side+'HandThumb3']))*.5
        # Some banks park an unused socket. In these cases the hand itself supplies its pivot.
        valid=np.linalg.norm(palm-c,axis=1)<.22
        pivot=np.where(column(valid),palm,(digits[1]+point(world,ix[side+'HandThumb3']))*.5)
        delta=grip_motion(name,mode,u,contact,pivot,head,sign,kind,two_handed or primary==side)
        pivot=pivot+delta
        fingers=point(world,ix[side+'HandMiddle1'])-c
        pole=np.broadcast_to([sign*.48,-1.,-.42],a.shape)
        # Retain an already relaxed elbow. Only redirect the elbow when the authored
        # wrist is held in front of the torso and the upper arm is raised or flared.
        held=smoother((c[:,2]-a[:,2]-.035)/.09)
        high=smoother((b[:,1]-a[:,1]+.16)/.12)
        strength=held*high
        if mode in ('carry','carry_generic','carry_tool','rack_carry') or name=='rest_drink_water':
            strength=np.maximum(strength,held*.94)
        # A short forearm should not fold backwards into the upper arm on a raised grip.
        # Keep the two opposing pad landmarks as the hinge axis for the hand rotation.
        thumb=point(world,ix[side+'HandThumb3'])
        axis=unit((digits[0]+digits[1])*.5-thumb)
        old_hand=world[hand,:,:3,:3]
        goal=c+delta
        hand_turn=Rotation.identity(len(times))
        for _ in range(4):
            low,_=limb(a,b,reference_c,goal,pole)
            raw=unit(b-a)
            hint=unit(low-a)
            elbow_dir=mix_direction(raw,hint,strength)
            # Project the interpolated bend plane back onto the two-bone circle.
            elbow,end=limb(a,b,reference_c,goal,elbow_dir)
            desired=unit(end-elbow)
            current=unit(fingers)
            front=unit(current-axis*(current*axis).sum(1)[:,None])
            wanted=unit(desired-axis*(desired*axis).sum(1)[:,None])
            radians=np.arctan2((axis*np.cross(front,wanted)).sum(1),(front*wanted).sum(1))
            angle=np.clip(radians,-1.18,1.18)*strength
            hand_turn=Rotation.from_rotvec(axis*column(angle))
            # Rotate about the pinch line through the pads, preserving opposing contacts.
            hinge=(thumb+(digits[0]+digits[1])*.5)*.5
            goal=hinge+delta+hand_turn.apply(c-hinge)
        if name=='rest_drink_water' and side=='Right':
            # The cup is held from the side. The wrist stays below and outside
            # the handle as the cup approaches the mouth.
            palm_ray=palm-c
            sip=smoother((u-.12)/.28)*(1-smoother((u-.61)/.27))
            direction=unit(np.c_[np.full(len(u),-.55),.62+.36*sip,np.full(len(u),.36)])
            hand_turn=turn(palm_ray,direction)
            goal=pivot-hand_turn.apply(palm_ray)
            hinge=palm
            elbow_dir=pole
        leisure = (r.d['role'], name) in REST_HAND_POSES
        crossbow = r.d['role']=='utCrossbowman' and name=='idle' and side=='Right'
        if leisure or crossbow:
            # Orient the hand about its existing grip point. Re-solve the elbow
            # after each rotation, since the grip and wrist have distinct pivots.
            hinge=pivot-delta
            elbow_dir=np.where(column(held>.5),pole,b-a)
            index=point(world,ix[side+'HandIndex1'])
            pinky=point(world,ix[side+'HandPinky1'])
            normal=sign*unit(np.cross(fingers,index-pinky))
            inward=np.broadcast_to([-sign,0.,0.],normal.shape)
            for _ in range(8):
                elbow,end=limb(a,b,reference_c,goal,elbow_dir)
                along=unit(end-elbow)
                straight=turn(fingers,along)
                current=straight.apply(normal)
                wanted=unit(inward-along*column((inward*along).sum(1)))
                roll=np.arctan2((along*np.cross(current,wanted)).sum(1),(current*wanted).sum(1))
                hand_turn=Rotation.from_rotvec(along*column(roll))*straight
                goal=pivot+hand_turn.apply(c-hinge)
        # A short arm may reach the grip with its fingers while the proposed
        # wrist lies outside its reach. Roll around the same rigid hand pivot
        # until the wrist is reachable, keeping that contact point stationary.
        center=hinge+delta
        radial=goal-center
        inward=unit(a-center)*np.linalg.norm(radial,axis=1)[:,None]
        maximum=np.linalg.norm(b-a,axis=1)+np.linalg.norm(reference_c-b,axis=1)-.0002
        over=np.linalg.norm(goal-a,axis=1)>maximum
        if np.any(over):
            rotation=turn(radial,inward).as_rotvec()
            lo=np.zeros(len(times));hi=over.astype(float)
            for _ in range(10):
                mid=(lo+hi)*.5
                shifted=center+Rotation.from_rotvec(rotation*column(mid)).apply(radial)
                outside=np.linalg.norm(shifted-a,axis=1)>maximum
                lo=np.where(outside,mid,lo);hi=np.where(outside,hi,mid)
            correction=Rotation.from_rotvec(rotation*column(hi))
            goal=center+correction.apply(radial)
            hand_turn=correction*hand_turn
        elbow,end=limb(a,b,reference_c,goal,elbow_dir)
        # Preserve roll at the shoulder while distributing axial twist below the elbow.
        old_arm=world[arm,:,:3,:3]
        old_fore=world[fore,:,:3,:3]
        upper=orient(turn(b-a,elbow-a),old_arm)
        lower=orient(turn(reference_c-b,end-elbow),old_fore)
        wrist=orient(hand_turn,old_hand)
        # Restore axial roll through the forearm instead of accumulating it at the wrist.
        relative=Rotation.from_matrix(wrist @ np.linalg.inv(lower @ np.linalg.inv(old_fore) @ old_hand)).as_quat()
        fore_axis=unit(end-elbow)
        twist=2*np.arctan2((relative[:,:3]*fore_axis).sum(1),relative[:,3])
        twist=(twist+np.pi)%(2*np.pi)-np.pi
        lower=orient(Rotation.from_rotvec(fore_axis*column(twist*.65)),lower)
        for j,oq,parent in [(arm,upper,orient(chest_turn,world[r.parents[arm],:,:3,:3])),(fore,lower,upper),(hand,wrist,lower)]:
            out[r.names[j]]=('q',Rotation.from_matrix(np.linalg.solve(parent,oq)).as_quat())
        if socket in ix:
            j=ix[socket];par=world[r.parents[j]]
            # Prop trajectory stays in its established coordinate frame, including the two-hand grip.
            out[socket]=('p',loc[j,:,:3,3]+np.linalg.solve(par[:,:3,:3],delta[...,None])[:,:,0])
        counts[side]={
            'elbowAboveShoulderBeforeM':float(np.max(b[:,1]-a[:,1])),
            'elbowAboveShoulderAfterM':float(np.max(elbow[:,1]-a[:,1])),
            'wristReachResidualM':float(np.max(np.linalg.norm(end-goal,axis=1))),
            'medianElbowDropM':float(np.median(b[:,1]-elbow[:,1])),
        }
    if 'SawSocket' in ix:
        # The sawmill has one rigid two-handed saw socket. Keep the original cycle.
        out['SawSocket']=('p',loc[ix['SawSocket'],:,:3,3])
    return out,counts


def gait(r):
    ts=np.linspace(0,1,49)
    d=r.d;clip=d['clips']['walk']
    _,loc,w=r.streams(original_path(d,'walk',clip),ts*clip['duration'])
    ix=r.index;hips=ix['Hips'];home=point(w,hips)[0]
    leg=min(sum(np.linalg.norm(point(w,ix[side+y])[0]-point(w,ix[side+x])[0])
                for x,y in [('UpLeg','Leg'),('Leg','Foot')]) for side in SIDES)
    stride=min(1.02,leg*1.48)
    stance=.56
    out={}
    # Center stance at phase 0. Each plant advances at exactly -stride metres
    # per cycle in actor space. Swing returns the boot with continuous velocity.
    hip=np.broadcast_to(home,(len(ts),3)).copy()
    hip[:,1]-=.058+.024*np.cos(4*np.pi*ts)
    hip[:,0]+=.017*np.cos(2*np.pi*ts)
    shift=hip-point(w,hips)
    for side,phase in [('Left',0.),('Right',.5)]:
        ids=[ix[side+s] for s in ('UpLeg','Leg','Foot')]
        a,b,c=[point(w,i)+shift for i in ids]
        t=(ts+phase+stance*.5)%1
        f=np.clip((t-stance)/(1-stance),0,1)
        travel=stride*(stance*.5-t+smoother(f))
        lift=.105*np.sin(np.pi*f)**2
        goal=np.broadcast_to(point(w,ids[2])[0],c.shape).copy()
        goal[:,2]+=travel
        goal[:,1]+=lift
        knee,end=limb(a,b,c,goal,np.broadcast_to([0,0,1],c.shape))
        thigh=orient(turn(b-a,knee-a),w[ids[0],:,:3,:3])
        shin=orient(turn(c-b,end-knee),w[ids[1],:,:3,:3])
        foot=np.broadcast_to(w[ids[2],0,:3,:3],shin.shape)
        for j,q,parent in [(ids[0],thigh,w[r.parents[ids[0]],:,:3,:3]),(ids[1],shin,thigh),(ids[2],foot,shin)]:
            out[r.names[j]]=('q',Rotation.from_matrix(np.linalg.solve(parent,q)).as_quat())
    out[r.names[hips]]=('p',loc[hips,:,:3,3]+shift)
    return ts,out,stride


class Bank:
    def __init__(self):
        self.end=-.1
        self.tracks={}

    def add(self,t,rows):
        start=round(self.end+.1,4)
        for name,(kind,values) in rows.items():
            if kind=='q':
                values=values.copy()
                signs=np.where(np.sum(values[1:]*values[:-1],axis=1)<0,-1.,1.)
                values[1:]*=np.cumprod(signs)[:,None]
                values=values[:,[3,0,1,2]]
            # Keep the original times when the curve bends. Straight intervals
            # need only endpoint keys. Bound component error in native units.
            keep=[0];stack=[(0,len(t)-1)];tol=.0015 if kind=='p' else .003
            while stack:
                lo,hi=stack.pop()
                if hi-lo<=1:continue
                alpha=(t[lo+1:hi]-t[lo])/(t[hi]-t[lo])
                interp=values[lo]+(values[hi]-values[lo])*column(alpha)
                err=np.linalg.norm(values[lo+1:hi]-interp,axis=1);k=int(np.argmax(err))
                if err[k]>tol:
                    k+=lo+1;keep.append(k);stack.extend([(lo,k),(k,hi)])
            idx=sorted(set(keep+[len(t)-1]))
            self.tracks.setdefault((name,kind),[]).append(np.c_[start+t[idx],values[idx]])
        self.end=start+t[-1]
        return start

    def save(self,path):
        w=Writer();w.b.extend(b'UANI');w.string(path.stem);w.pack('fI',self.end,len(self.tracks))
        for (name,kind),parts in self.tracks.items():
            keys=np.concatenate(parts)
            w.string(name);w.pack('BI',1 if kind=='p' else 2,len(keys));w.floats(keys)
        w.save(path)


def bake(uid,d,source,rec):
    r=Actor(d,source)
    bank=Bank();arms={};audit={}
    def process(name,spec,path):
        mode=spec.get('mode',name)
        duration=spec['duration']
        t=np.unique(np.r_[np.linspace(0,duration,max(3,int(np.ceil(duration*24))+1)),
                             list(spec.get('events',{}).values()) if isinstance(spec.get('events'),dict) else []]).astype(float)
        t=t[(t>=0)&(t<=duration)]
        recipe=rec.get(spec.get('building'),{}).get('recipes',{}).get(spec.get('recipeKey'),{})
        tools=recipe.get('tools',[])
        primary='Left' if tools and tools[0].get('side')=='L' else 'Right'
        two=bool(tools and (tools[0].get('secondaryGrip') or len(tools)==1 and recipe.get('workKind') in ('saw','plane','chop','pick','quarry','scrape')))
        contact=spec.get('events',{}).get('contact',duration*.5)/duration
        kind=recipe.get('workKind')
        if uid=='sawmill':kind=None  # its calibrated long saw stroke is already full sized
        measure=[]
        # Large rack banks contain many disjoint windows. Sample in batches to
        # bound the working set while preserving the original bank time.
        parts={}
        for block in np.array_split(t,max(1,int(np.ceil(len(t)/240)))):
            _,local,world=r.streams(path,block)
            rows,count=arm_rows(r,name,mode,block,local,world,(duration,contact,kind,primary,two))
            measure.append(count)
            for k,(typ,v) in rows.items(): parts.setdefault((k,typ),[]).append(v)
        arms[name]=bank.add(t,{k:(typ,np.concatenate(v)) for (k,typ),v in parts.items()})
        audit[name]={'mode':mode,'samples':len(t),'sides':measure if len(measure)==1 else [
            {s:{k:max(row[s][k] for row in measure) for k in measure[0][s]} for s in SIDES}]}
    for name,spec in d['clips'].items():
        if name.startswith('stairs_'): continue
        process(name,spec,original_path(d,name,spec))
    for name,key in [('rack_transfer','animation'),('rack_carry','carryAnimation')]:
        path=d.get('rackBank',{}).get(key)
        if path:
            duration,_=decode(ASSETS/path)
            process(name,dict(duration=duration,mode=name),ASSETS/path)
    if uid=='utBuilder':
        path=ASSETS/'tripo-cast-v1/service/construction/road_lay.ani'
        duration,_=decode(path)
        process('road_lay',dict(duration=duration,mode='work',events={'contact':2.2}),path)
    if uid=='utAnimalBreeder':
        live=json.loads((ASSETS/'tripo-animals-v1/active.json').read_text())['grooming']
        path=ASSETS/live['animation'];duration,_=decode(path)
        process('groom_horse_bank',dict(duration=duration,mode='groom'),path)
    gb=Bank();ts,rows,stride=gait(r);gb.add(ts,rows)
    for suffix,b in [('arms',bank),('gait',gb)]:b.save(OUT/(uid+'-'+suffix+'.ani'))
    print(uid,len(arms),'clips',round(bank.end,1),'s',flush=True)
    return {'arms':arms,'stride':round(stride,6)},audit


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('roles',nargs='*');args=parser.parse_args()
    cast=json.loads((ASSETS/'tripo-cast-v1/actors.json').read_text())
    jobs=json.loads((ASSETS/'occupation-characters-v1/actors.json').read_text())
    rec=json.loads((ASSETS/'tripo-cast-v1/workstation-profiles.json').read_text())['buildings']
    actors={k:(d,CAST/k/(k+'.glb')) for k,d in cast['roles'].items()}
    actors.update({k:(row['definition'],JOBS/k/(k+'.glb')) for k,row in jobs['roles'].items()})
    actors['sawmill']=(cast['sawmill'],ROOT/'art-source/tripo-sawmill-v2/processed/utCarpenter.glb')
    OUT.mkdir(exist_ok=True);REPORT.mkdir(exist_ok=True)
    table=OUT/'windows.json';report=REPORT/'motion-audit.json'
    data=json.loads(table.read_text()) if args.roles and table.exists() else {}
    audit=json.loads(report.read_text()) if args.roles and report.exists() else {}
    for uid in (args.roles or actors):
        data[uid],audit[uid]=bake(uid,*actors[uid],rec)
        table.write_text(json.dumps(data,sort_keys=True,indent=2)+'\n')
        report.write_text(json.dumps(audit,sort_keys=True,indent=1)+'\n')


if __name__=='__main__':
    main()
