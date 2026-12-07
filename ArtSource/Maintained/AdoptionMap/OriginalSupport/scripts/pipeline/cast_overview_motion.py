"""Pose the installed 800-triangle overview mesh; preserve its topology and vertex attributes."""
import argparse
import json
import struct

import numpy as np
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation

from cast_body_motion import Actor,ASSETS,CAST,JOBS,OUT,REPORT,ROOT,original_path
from tripo_sawmill_native import C,unit
from tripo_cast_work_posture import decode


def view(data,start,count,length):
    return np.ndarray((count,length),'<f4',data,start,strides=(60,4))


class Overview:
    def __init__(self,r,d,source_lod):
        self.r=r
        data=bytearray((ASSETS/source_lod).read_bytes())
        self.original=data
        buffers,self.count,elements=struct.unpack_from('<3I',data,4)
        assert (buffers,elements)==(1,6) and data[:4]==b'UMD2'
        assert struct.unpack_from('<6I',data,16)==(3,259,1286,1026,772,2050)
        self.xyz=view(data,48,self.count,3).copy()
        self.normals=view(data,60,self.count,3).copy()
        self.tangents=view(data,84,self.count,3).copy()
        i=48+self.count*60;ib,nidx,size=struct.unpack_from('<3I',data,i)
        assert (ib,size)==(1,2)
        self.bounds=i+12+nidx*size+36+8
        assert np.allclose(np.frombuffer(data,'<f4',count=3,offset=self.bounds),self.xyz.min(0),atol=.001)
        g=r.g
        skin=g.g['skins'][0];orig=skin['joints']
        inv=g.accessor(skin['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
        # Match to the Blender frame used to bake this historical LOD; find the
        # best fit among its original standing pose and the installed sidecar poses.
        clip='ride_idle' if d.get('mounted') else 'idle'
        act=next(a for a in g.g['animations'] if a['name']==clip)
        raw=g.sample(act,0)
        raw=np.stack([C@raw[j]@C for j in r.joints])
        _,_,effective=r.streams(original_path(d,clip,d['clips'][clip]),[0])
        skinids={j:i for i,j in enumerate(r.joints)}
        choices=[]
        prims=[p for n in g.nodes if 'skin' in n for p in g.g['meshes'][n['mesh']]['primitives']]
        pv=[];pj=[];pw=[];pm=[]
        for p in prims:
            attr=p['attributes'];v=g.accessor(attr['POSITION'])
            joints=g.accessor(attr['JOINTS_0']).astype(int);weights=g.accessor(attr['WEIGHTS_0'])
            world_ids=np.array([skinids.get(j,0) for j in orig])[joints]
            invbind=(C@inv)[joints]
            pv.append(np.c_[v,np.ones(len(v))]);pj.append(world_ids);pw.append(weights);pm.append(invbind)
        pv,pj,pw,pm=map(np.concatenate,(pv,pj,pw,pm))
        for world in (raw,effective[:,0]):
            per_vertex=((world[pj]@pm)*pw[...,None,None]).sum(1)
            xyz=(per_vertex@pv[...,None])[:,:3,0]
            bottom=xyz[:,1].min()
            scale=np.ptp(self.xyz[:,1])/np.ptp(xyz[:,1])
            shift=self.xyz[:,1].min()-bottom*scale
            normalized=xyz*scale+[0,shift,0]
            distances,inds=cKDTree(normalized).query(self.xyz,k=4)
            choices.append((np.percentile(distances[:,0],90),world,scale,shift,inds,distances))
        self.registration,base,scale,shift,inds,dist=min(choices,key=lambda x:x[0])
        self.base_inv=np.linalg.inv(base)
        # Blend weights across nearest surface vertices; coincident UV seam
        # vertices get identical transforms. Preserve each low vertex's own offset.
        weights=(1/np.maximum(.0015,dist)**2);weights/=weights.sum(1)[:,None]
        self.weights=np.zeros((self.count,len(r.joints)))
        row=np.arange(self.count)
        for k in range(4):
            js=pj[inds[:,k]]
            for j in range(4):
                np.add.at(self.weights,(row,js[:,j]),weights[:,k]*pw[inds[:,k],j])
        self.weights/=self.weights.sum(1)[:,None]
        self.points=np.c_[(self.xyz-[0,shift,0])/scale,np.ones(self.count)]

    def save(self,world,target):
        deforms=world@self.base_inv
        affine=(self.weights@deforms.reshape(len(deforms),16)).reshape(-1,4,4)
        data=self.original.copy()
        xyz=view(data,48,self.count,3)
        xyz[:]=(affine@self.points[...,None])[:,:3,0]
        rotation=affine[:,:3,:3]
        view(data,60,self.count,3)[:]=unit((rotation@self.normals[...,None])[:,:,0])
        view(data,84,self.count,3)[:]=unit((rotation@self.tangents[...,None])[:,:,0])
        bounds=np.frombuffer(data,'<f4',count=9,offset=self.bounds).reshape(3,3)
        bounds[0],bounds[1]=xyz.min(0),xyz.max(0);bounds[2]=bounds[:2].mean(0)
        target.write_bytes(data)


def apply(r,clip_local,file,clock):
    _,tracks=decode(file)
    t,overlay,_=r.streams(file,clock)
    for name,(mask,_) in tracks.items():
        j=r.names.index(name)
        if mask&2:clip_local[j,:,:3,:3]=overlay[j,:,:3,:3]
        if mask&1:clip_local[j,:,:3,3]=overlay[j,:,:3,3]


def build(uid,d,source,mounted):
    r=Actor(d,source)
    model=Overview(r,d,mounted.get('lodModel',d['lodModel']))
    spec=json.loads((OUT/'windows.json').read_text())[uid]
    files={};known=[];phase=[0.,.25,.5,.75]
    clips=dict(d['clips'])
    if uid=='utBuilder':
        road='tripo-cast-v1/service/construction/road_lay.ani'
        clips['road_lay']={'mode':'work','file':road,'duration':3.3,'events':{'contact':2.2}}
    for name,c in clips.items():
        if name.startswith('stairs_'):continue
        mode=c.get('mode',name)
        if d.get('mounted'):
            if name not in ('ride_walk','ride_patrol','ride_train','ride_attack'):continue
        elif uid=='utCrossbowman' and name=='idle':pass
        elif name not in ('walk','patrol','carry','carry_generic','train','attack') and mode not in ('work','carry_tool','rest','dine'):continue
        q=[0.] if name=='idle' else phase
        if mode=='work':
            hit=c.get('events',{}).get('contact',c['duration']*.5)/c['duration']
            q=[0.,hit*.55,hit,(1+hit)*.5]
        if mode in ('rest','dine'):
            q=[0.,.18,.5,.82] if 'cot_' not in name else [0.,.33,.66,.995]
        ts=np.array(q)*c['duration']
        _,local,_=r.streams(original_path(d,name,c),ts)
        apply(r,local,OUT/(uid+'-arms.ani'),spec['arms'][name]+ts)
        if not d.get('mounted') and mode in ('walk','patrol','carry_tool','carry_generic','carry'):
            apply(r,local,OUT/(uid+'-gait.ani'),q)
        segments=[]
        for i,pose in enumerate(local.transpose(1,0,2,3)):
            w=r.world(pose)
            path=OUT/'overview'/uid/(name+'-'+str(i)+'.mdl')
            path.parent.mkdir(parents=True,exist_ok=True)
            if uid=='utSerf' and name in ('carry_generic','walk'):
                from cast_posed_lod import write_pose
                write_pose(r,w,path)
            else:
                model.save(w,path)
                xyz=view(path.read_bytes(),48,model.count,3).copy()
                for old_path,old_xyz in known:
                    delta=np.linalg.norm(xyz-old_xyz,axis=1)
                    if delta.max()<.047 and np.quantile(delta,.95)<.019:
                        if path!=old_path:path.unlink()
                        path=old_path
                        break
                else:
                    known.append((path,xyz))
            sockets={key:{'position':w[j,:3,3].round(5).tolist(),'rotationXYZW':Rotation.from_matrix(w[j,:3,:3]).as_quat().round(6).tolist()} for key,j in r.index.items() if 'Socket' in key}
            segments.append({'model':str(path.relative_to(ASSETS)),'sockets':sockets})
        files[name]={'frames':segments,'phases':q}
    print(uid,round(model.registration,4),len(files),flush=True)
    return files,model.registration


def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('roles',nargs='*');args=ap.parse_args()
    c=json.loads((ASSETS/'tripo-cast-v1/actors.json').read_text())
    o=json.loads((ASSETS/'occupation-characters-v1/actors.json').read_text())
    a={k:(d,CAST/k/(k+'.glb')) for k,d in c['roles'].items()}
    a.update({k:(v['definition'],JOBS/k/(k+'.glb')) for k,v in o['roles'].items()})
    a['sawmill']=(c['sawmill'],ROOT/'art-source/tripo-sawmill-v2/processed/utCarpenter.glb')
    riders=json.loads((ASSETS/'tripo-animals-v1/active.json').read_text())['riderProxies']
    path=OUT/'overview.json';result=json.loads(path.read_text()) if args.roles and path.exists() else {}
    audit={}
    for k in args.roles or a:
        result[k],audit[k]=build(k,*a[k],riders.get(k,{}))
        path.write_text(json.dumps(result,separators=(',',':'))+'\n')
    (REPORT/'overview-registration.json').write_text(json.dumps(audit,indent=2)+'\n')


if __name__=='__main__':
    main()
