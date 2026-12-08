#!/usr/bin/env python3
"""CPU-only frozen MDL/prefab pen measurement. Never edits source or Assets."""
import collections,hashlib,itertools,json,math,struct,xml.etree.ElementTree as ET
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1];ASSETS=ROOT.parent/'LegacyPrivate/LegacyPublish/assets'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def bounds(points):return [min(p[i]for p in points)for i in range(3)]+[max(p[i]for p in points)for i in range(3)]
def mdl(path):
 raw=path.read_bytes();at=4;assert raw[:4]==b'UMD2'
 def take(fmt):
  nonlocal at
  v=struct.unpack_from('<'+fmt,raw,at);at+=struct.calcsize('<'+fmt);return v[0]if len(v)==1 else v
 vb=[]
 for _ in range(take('I')):
  count,elements=take('2I');desc=[take('I')for i in range(elements)];offset=0;pos=None
  for element in desc:
   typ=element&255;semantic=(element>>8)&255
   if semantic==0:assert typ==3;pos=offset
   offset+=(4,4,8,12,16,4,4)[typ]
  assert pos is not None;take('2I');vb.append([struct.unpack_from('<fff',raw,at+i*offset+pos)for i in range(count)]);at+=count*offset
 ib=[]
 for _ in range(take('I')):
  count,width=take('2I');ib.append(struct.unpack_from('<'+('H'if width==2 else'I')*count,raw,at));at+=count*width
 triangles=[]
 for material in range(take('I')):
  mapping=take('I');at+=mapping*4
  for lod in range(take('I')):
   distance=take('f');primitive,v,i,start,count=take('5I');assert primitive==0
   if lod==0:
    for n in range(start,start+count,3):triangles.append((material,[vb[v][j]for j in ib[i][n:n+3]]))
 assert take('I')==0 and take('I')==0
 box=take('6f');return {'sha256':sha(path),'bounds':list(box),'triangles':triangles}
def components(model,offset):
 # Weld coincident position vertices across exported normal/UV seams only.
 ids={};points=[];parent=[];triangle_ids=[]
 def vertex(p):
  p=tuple(p[i]+offset[i]for i in range(3));k=tuple(round(x,5)for x in p)
  if k not in ids:ids[k]=len(points);parent.append(len(points));points.append(p)
  return ids[k]
 def find(i):
  while parent[i]!=i:parent[i]=parent[parent[i]];i=parent[i]
  return i
 def union(a,b):parent[find(a)]=find(b)
 for mat,tri in model['triangles']:
  t=[vertex(p)for p in tri];union(t[0],t[1]);union(t[1],t[2]);triangle_ids.append((mat,t))
 groups=collections.defaultdict(set);mats=collections.defaultdict(set);counts=collections.Counter()
 for mat,t in triangle_ids:
  k=find(t[0]);groups[k].update(t);mats[k].add(mat);counts[k]+=1
 result=[]
 for key,indices in groups.items():
  p=[points[i]for i in indices];box=bounds(p);result.append({'bounds':box,'size':[box[i+3]-box[i]for i in range(3)],'triangles':counts[key],'vertices':len(p),'materials':sorted(mats[key]),'points':p})
 return sorted(result,key=lambda x:tuple(round(v,5)for v in x['bounds']))
def attrs(node):return{a.get('name'):a.get('value')for a in node.findall('attribute')}
def rotate_x(p,d):
 r=math.radians(d);c,s=math.cos(r),math.sin(r);x,y,z=p;return x,c*y-s*z,s*y+c*z
def rotate_y(p,d):
 r=math.radians(d);c,s=math.cos(r),math.sin(r);x,y,z=p;return c*x+s*z,y,-s*x+c*z
def main():
 active=json.loads((ASSETS/'tripo-animals-v1/active.json').read_text())['pens']['pig'];prefab=ET.parse(ASSETS/active['prefab']).getroot();parts={}
 for n in prefab.findall('node'):
  a=attrs(n);comp=n.find('component');modelname=attrs(comp)['Model'].split(';')[1];model=mdl(ASSETS/modelname);assert model['sha256']==active['nearModelSHA256'][a['Name']];position=list(map(float,a['Position'].split()));pts=[p for _,tri in model['triangles']for p in tri];parts[a['Name']]={'model':modelname,'sha256':model['sha256'],'mdlBounds':model['bounds'],'prefabPosition':position,'positions':pts}
 poses=[]
 for age in range(4):
  scale=.93+age*.085
  for eat in [0,1]:
   for yaw in [0,90,-90]:
    sets={}
    for name,part in parts.items():
     pitch=0 if name=='Body'else (18 if name=='Head'and eat else(-36 if name.startswith('LegFront')and eat else 31 if name.startswith('LegHind')and eat else 0))
     p=[]
     for v in part['positions']:
      v=rotate_x(v,pitch);v=tuple(v[i]+part['prefabPosition'][i]for i in range(3));v=rotate_y(rotate_x(v,-32*eat),yaw);p.append(tuple(scale*x for x in v))
     sets[name]=bounds(p)
    body=[v for n,v in sets.items()if n!='Head'];bodybox=[min(v[i]for v in body)for i in range(3)]+[max(v[i]for v in body)for i in range(3,6)]
    poses.append({'age':age,'scale':scale,'eat':eat,'yaw':yaw,'bodyAndLegsBoundsRelativeRoot':bodybox,'allPartsBoundsRelativeRoot':sets})
 structures={}
 for family in ['scheme1-v5','interiors-v1']:
  xml=f'{family}/buildings/htSwine/Prefab.xml';n=next(n for n in ET.parse(ASSETS/xml).getroot().findall('node')if attrs(n).get('Name')=='Structure');at=attrs(n);offset=list(map(float,at['Position'].split()));name=attrs(n.find('component'))['Model'].split(';')[1];model=mdl(ASSETS/name);cs=components(model,offset)
  selected=[c for c in cs if c['bounds'][0]>-3.5 and c['bounds'][3]<1.8 and c['bounds'][1]<1.3 and c['bounds'][4]>.15 and c['bounds'][2]>-4.2 and c['bounds'][5]<1.8]
  structures[family]={'prefab':xml,'prefabSHA256':sha(ASSETS/xml),'model':name,'modelSHA256':model['sha256'],'structurePosition':offset,'componentCount':len(cs),'penRegionComponents':[dict(index=cs.index(c),**{k:v for k,v in c.items()if k!='points'})for c in selected]}
 report={'schema':'source-swine-geometry-measurement-1','activePigPrefab':active['prefab'],'activePigPrefabSHA256':sha(ASSETS/active['prefab']),'parts':{n:{k:v for k,v in p.items()if k!='positions'}for n,p in parts.items()},'agePoses':poses,'structures':structures,'poseLimits':['Neutral leg pose and full-eat leg pose measured; walking leg extrema are not covered by the neutral bounds.','Feeding Head nod18 is a representative original curve value; source nod spans9..27.','MDL source values are float32; transforms evaluated in double for measurement. Retain positive clearance, not equality-to-wall rounding.'],'coordinateFrame':'Pig root and building local metres; Structure prefab translation applied exactly. Original scale preserved.','GCOrGPUUsed':False,'AssetsOrSourceModified':False}
 (ROOT/'Docs/validation/delivery-swine-geometry.json').write_text(json.dumps(report,indent=2)+'\n')
 print('PIG_PARTS',json.dumps(report['parts']))
 print('BODY_AGE_BOUNDS',json.dumps([{k:v for k,v in row.items()if k!='allPartsBoundsRelativeRoot'}for row in poses if row['yaw']==0]))
 for family,v in structures.items():print('STRUCTURE',family,'COMPONENTS',v['componentCount'],'PEN',json.dumps(v['penRegionComponents']))
 return report,parts,structures
if __name__=='__main__':main()
