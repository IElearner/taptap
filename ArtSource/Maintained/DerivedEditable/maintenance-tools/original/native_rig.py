"""Read the installed Urho skeleton and sample animation keys in the game's native space."""
import struct
from pathlib import Path

import numpy as np
from scipy.spatial.transform import Rotation as R

ROOT = Path(__file__).resolve().parents[4]
ASSETS = ROOT / 'assets'


class Reader:
    def __init__(self, path):
        self.buf = path.read_bytes()
        self.i = 4

    def take(self, fmt):
        fmt = '<' + fmt
        v = struct.unpack_from(fmt, self.buf, self.i)
        self.i += struct.calcsize(fmt)
        return v[0] if len(v) == 1 else v

    def name(self):
        j = self.buf.index(0, self.i)
        name = self.buf[self.i:j].decode()
        self.i = j + 1
        return name


def quaternion(wxyz):
    return R.from_quat(np.roll(wxyz, -1, axis=-1))


class Model:
    def __init__(self, path):
        f = Reader(path)
        self.raw = f.buf
        assert f.buf[:4] == b'UMD2' and f.take('I') == 1
        self.n, ne = f.take('2I')
        elems = f.take(str(ne) + 'I')
        f.take('2I')
        self.start = f.i
        self.stride = sum((4, 4, 8, 12, 16, 4, 4)[v & 255] for v in elems)
        self.xyz = self.field(0, 3)
        if 1540 in elems:
            self.weights = self.field(52, 4)
            self.joints = np.ndarray((self.n,4), 'B', self.raw, self.start+68, (self.stride,1)).astype(int)
        f.i += self.n*self.stride
        for _ in range(f.take('I')):
            n, size = f.take('2I')
            f.i += n*size
        for _ in range(f.take('I')):
            bones = f.take('I')
            assert bones == 0
            count = f.take('I')
            f.i += 24*count
        assert f.take('I') == 0
        self.names, self.parents, local, inv = [], [], [], []
        for j in range(f.take('I')):
            name = f.name()
            self.names.append(name)
            self.parents.append(f.take('I'))
            matrix = np.eye(4)
            matrix[:3,3] = f.take('3f')
            matrix[:3,:3] = quaternion(f.take('4f')).as_matrix()*np.array(f.take('3f'))
            local.append(matrix)
            offset = np.eye(4)
            offset[:3] = np.array(f.take('12f')).reshape(3,4)
            inv.append(offset)
            mask = f.take('B')
            f.i += (4 if mask&1 else 0)+(24 if mask&2 else 0)
        self.bounds = f.i
        self.base = np.array(local)
        self.invbind = np.array(inv)
        self.ix = {n.split(':')[-1].removeprefix('mixamorig'):i for i,n in enumerate(self.names)}

    def field(self, offset, size, raw=None):
        return np.ndarray((self.n,size),'<f4',self.raw if raw is None else raw,self.start+offset,(self.stride,4))

    def world(self, local):
        result = local.copy()
        for j,parent in enumerate(self.parents):
            if parent!=j:
                assert parent<j
                result[j]=result[parent]@local[j]
        return result


def animation(path):
    f=Reader(path)
    assert f.buf[:4]==b'UANI'
    f.name()
    duration=f.take('f')
    tracks={}
    for _ in range(f.take('I')):
        name=f.name()
        mask,n=f.take('BI')
        cols=1+3*bool(mask&1)+4*bool(mask&2)+3*bool(mask&4)
        tracks[name]=(mask,np.frombuffer(f.buf,'<f4',n*cols,f.i).reshape(n,cols))
        f.i+=4*n*cols
    return duration,tracks


def sample(rig, tracks, time, local=None):
    local=rig.base.copy() if local is None else local
    for name,(mask,keys) in tracks.items():
        j=rig.ix.get(name.split(':')[-1].removeprefix('mixamorig'))
        if j is None:
            continue
        i=min(len(keys)-1,int(np.searchsorted(keys[:,0],time)))
        a,b=keys[max(0,i-1)],keys[i]
        k=np.clip((time-a[0])/max(1.e-12,float(b[0]-a[0])),0,1)
        start=1
        if mask&1:
            local[j,:3,3]=(1-k)*a[1:4]+k*b[1:4]
            start+=3
        if mask&2:
            qa,qb=a[start:start+4],b[start:start+4]
            q=(1-k)*qa+k*qb*(1 if qa@qb>=0 else -1)
            local[j,:3,:3]=quaternion(q).as_matrix()
        if mask&4:
            local[j,:3,:3]*=(1-k)*a[-3:]+k*b[-3:]
    return local


def write_animation(path, duration, time, changes):
    buf=bytearray(b'UANI'+path.stem.encode()+b'\0'+struct.pack('<fI',duration,len(changes)))
    for name,(mask,frames) in changes.items():
        vals=[]
        for t,matrix in zip(time,frames):
            row=[t]
            if mask&1:
                row.extend(matrix[:3,3])
            if mask&2:
                row.extend(np.roll(R.from_matrix(matrix[:3,:3]).as_quat(),1))
            vals.append(row)
        buf.extend(name.encode()+b'\0'+struct.pack('<BI',mask,len(vals)))
        buf.extend(np.array(vals,'<f4').tobytes())
    path.write_bytes(buf)
