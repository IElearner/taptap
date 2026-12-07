"""Lossless offsets into ORIGINAL Urho UMD2/UANI, without Unity data.

Unknown layouts/morphs/palettes fail explicitly. The editable writer patches
allowed fields into the original byte array; untouched channels stay identical.
"""
import struct
from pathlib import Path
SIZES=(4,4,8,12,16,4,4)
class Reader:
 def __init__(self,raw):self.raw=raw;self.at=0
 def take(self,fmt):
  n=struct.calcsize('<'+fmt);v=struct.unpack_from('<'+fmt,self.raw,self.at);self.at+=n;return v[0]if len(v)==1 else list(v)
 def name(self):
  end=self.raw.index(0,self.at);s=self.raw[self.at:end].decode();self.at=end+1;return s
def model(path):
 raw=Path(path).read_bytes();assert raw[:4]==b'UMD2','Only original UMD2 supported; never guess/drop another layout';r=Reader(raw);r.at=4;buffers=[]
 for i in range(r.take('I')):
  count,ne=r.take('2I');elements=[r.take('I')for _ in range(ne)];morph=r.take('2I');attrs={};stride=0
  for element in elements:
   typ=element&255;semantic=(element>>8)&255;index=element>>16;assert typ<len(SIZES);attrs[(semantic,index)]={'offset':stride,'type':typ};stride+=SIZES[typ]
  buffers.append({'count':count,'elements':elements,'attrs':attrs,'stride':stride,'start':r.at,'morph':morph});r.at+=count*stride
 indices=[]
 for _ in range(r.take('I')):
  count,width=r.take('2I');assert width in(2,4);values=list(struct.unpack_from('<'+str(count)+('H'if width==2 else'I'),raw,r.at));indices.append({'start':r.at,'width':width,'values':values});r.at+=count*width
 geometries=[]
 for _ in range(r.take('I')):
  bones=[r.take('I')for _ in range(r.take('I'))];assert not bones,'Geometry-local bone palette needs explicit future adapter; refusing to silently remap'
  lods=[]
  for _ in range(r.take('I')):
   distance,primitive,vb,ib,start,count=r.take('f5I');assert primitive==0 and count%3==0
   assert vb<len(buffers)and ib<len(indices)and start+count<=len(indices[ib]['values']);lods.append({'distance':distance,'vb':vb,'ib':ib,'start':start,'count':count})
  geometries.append({'bones':bones,'lods':lods})
 assert r.take('I')==0,'Morphs are not discarded: explicit adapter required'
 bones=[]
 for _ in range(r.take('I')):
  name=r.name();parent=r.take('I');position=r.take('3f');rotation=r.take('4f');scale=r.take('3f');inv=r.take('12f');mask=r.take('B');radius=r.take('f')if mask&1 else None;bounds=r.take('6f')if mask&2 else None
  bones.append({'name':name,'parent':parent,'position':position,'rotation':rotation,'scale':scale,'inverseBind':inv,'collisionMask':mask,'radius':radius,'bounds':bounds})
 bounds_at=r.at;bounds=r.take('6f');return {'raw':raw,'buffers':buffers,'indices':indices,'geometries':geometries,'bones':bones,'bounds':bounds,'boundsAt':bounds_at,'tail':raw[r.at:]}
def attribute(m,buffer,semantic,components,index=0):
 attr=buffer['attrs'].get((semantic,index));assert attr,'Missing original attribute '+str((semantic,index))
 assert attr['type']in(0,1,2,3,4,5,6)
 typ=attr['type'];fmt=('B'if typ in(5,6)else'f')*components;at=buffer['start']+attr['offset']
 return [list(struct.unpack_from('<'+fmt,m['raw'],at+i*buffer['stride']))for i in range(buffer['count'])]
def animation(path):
 raw=Path(path).read_bytes();assert raw[:4]==b'UANI';r=Reader(raw);r.at=4;name=r.name();duration=r.take('f');tracks=[]
 for _ in range(r.take('I')):
  bone=r.name();mask=r.take('B');assert mask&~7==0;n=r.take('I');cols=1+3*bool(mask&1)+4*bool(mask&2)+3*bool(mask&4);keys=[r.take(str(cols)+'f')for _ in range(n)];tracks.append({'bone':bone,'mask':mask,'keys':keys})
 assert r.at==len(raw);return {'raw':raw,'name':name,'duration':duration,'tracks':tracks}
