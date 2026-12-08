"""Local static refinement: six actual motion hulls vs original wood components."""
import gameplay_swine_convex as C
from delivery_swine_geometry import ASSETS,mdl,components,attrs
from pathlib import Path
import json,math,xml.etree.ElementTree as ET
np=C.np;OUT=C.OUT;WOOD_MARGIN=.002 # .012 pig + .002 wood = original guaranteed .014m, with analytic sweep.
cache=OUT/'leg-hulls.json'
if cache.exists():saved=json.load(open(cache))
else:
 saved={'schema':'source-leg-gait-containing-hulls-1','parts':{}}
 for name,at in [('LegFrontL',(-.162,.375,.252)),('LegFrontR',(.162,.375,.252)),('LegHindL',(-.162,.375,-.298)),('LegHindR',(.162,.375,-.298))]:
  m=mdl(ASSETS/f'tripo-animals-v1/pig/90612849f4c9d3/Meshes/{name}.mdl');pts=np.unique(np.array([p for _,t in m['triangles']for p in t]),axis=0);cloud=[]
  for deg in range(-24,25):
   theta=math.radians(deg);p=pts.copy();p[:,1]=pts[:,1]*math.cos(theta)-pts[:,2]*math.sin(theta);p[:,2]=pts[:,1]*math.sin(theta)+pts[:,2]*math.cos(theta);p+=np.array(at)
   for age in range(4):q=p*(.93+.085*age);q[:,1]+=.05+.014*abs(deg/24);cloud.append(q)
  p=np.concatenate(cloud);h=C.ConvexHull(p);error=2*float(np.linalg.norm(pts,axis=1).max())*1.185*math.sin(math.radians(1)/4)+.014/48
  saved['parts'][name]={'vertices':p[h.vertices].tolist(),'sourceSha256':m['sha256'],'sourceAllVertexSamples':len(p),'samplePitchDegrees':[-24,24],'sampleStepDegrees':1,'continuousSampleDisplacementBoundM':error,'actualRootBobCorrelatedWithAbsoluteStride':True}
 cache.write_text(json.dumps(saved,separators=(',',':'))+'\n')
# Retain the already independently verified full Body/Head envelopes.
points={n:p for n,p in C.POINTS.items()};extras=C.EXTRA.copy()
for n,p in saved['parts'].items():points[n]=np.array(p['vertices']);extras[n]=C.MARGIN+p['continuousSampleDisplacementBoundM']
cache=OUT/'wood-components.json'
if cache.exists():wood=json.load(open(cache))
else:
 node=next(n for n in ET.parse(ASSETS/'scheme1-v5/buildings/htSwine/Prefab.xml').getroot().findall('node')if attrs(n).get('Name')=='Structure');a=attrs(node);path=attrs(node.find('component'))['Model'].split(';')[1];off=list(map(float,a['Position'].split()));model=mdl(ASSETS/path);cs=components(model,off);wood=[]
 # No low-wood omission. Reject only components whose complete bounds cannot
 # meet any candidate pig in the original court/body height.
 for index,c in enumerate(cs):
  b=c['bounds']
  if b[0]>1.4 or b[3]<-3.2 or b[2]>2.2 or b[5]<-4.2 or b[1]>1.35 or b[4]<-.1:continue
  keys={tuple(round(v,5)for v in p)for p in c['points']};tri=[]
  for mat,t in model['triangles']:
   q=[tuple(v[i]+off[i]for i in range(3))for v in t]
   if all(tuple(round(v,5)for v in p)in keys for p in q):tri.append(q)
  pts=np.unique(np.array([p for t in tri for p in t]),axis=0);assert len(pts)>0
  try:h=C.ConvexHull(pts);verts=pts[h.vertices];convex=True
  except Exception:verts=pts;convex=False
  # A convex hull contains every original component vertex; a positive result
  # on an unverified concave component remains conservative/inconclusive.
  wood.append({'component':index,'bounds':b,'vertices':verts.tolist(),'originalTriangles':len(tri),'hullVertices':len(verts),'convexHullConstructed':convex,'materials':c['materials']})
 (OUT/'wood-source.json').write_text(json.dumps({'model':path,'sha256':model['sha256'],'prefabOffset':off,'componentCount':len(cs)},indent=2)+'\n');cache.write_text(json.dumps(wood,separators=(',',':'))+'\n')
# Component322 is the source horizontal support slab, independently classified
# in gameplay-swine-floor-classification.json. Preserve its geometry and original
# foot contact; never misclassify the original grounded foot as a wall collision.
SUPPORT_COMPONENT=322
woodShapes=[]
for row in wood:
 if row['component']==SUPPORT_COMPONENT:continue
 q=np.array(row['vertices']);r=WOOD_MARGIN;woodShapes.append((row,(q,r,np.min(q,axis=0)-r,np.max(q,axis=0)+r,np.zeros(3))))
rotations={}
def shapes(p):
 x,z,yaw=p;key=round(yaw,12)
 if key not in rotations:
  c,s=math.cos(yaw),math.sin(yaw);result=[]
  for n,v in points.items():q=v.copy();q[:,0]=c*v[:,0]+s*v[:,2];q[:,2]=-s*v[:,0]+c*v[:,2];r=extras[n];result.append((n,q,r,np.min(q,axis=0)-r,np.max(q,axis=0)+r))
  rotations[key]=result
 off=np.array([x,0,z]);return[(n,(q,r,lo+off,hi+off,off))for n,q,r,lo,hi in rotations[key]]
def boundary(shapes):
 for n,s in shapes:
  lo,hi=s[2],s[3]
  if lo[0]<-2.85+WOOD_MARGIN or hi[0]>1.06-WOOD_MARGIN or lo[2]<-3.5+WOOD_MARGIN or hi[2]>1.75-WOOD_MARGIN:return n
 return None
def blockers(p):
 ss=shapes(p);hits=[]
 if p[0]>-.995 and p[1]<-1.535:hits.append({'kind':'preserved outside-L topology'})
 b=boundary(ss)
 if b:hits.append({'kind':'true sixpart containing hull outside original court envelope','part':b})
 for name,shape in ss:
  for row,w in woodShapes:
   if C.gjk(shape,w):hits.append({'kind':'motion hull vs original wood convex component','part':name,'component':row['component'],'woodHeightM':[row['bounds'][1],row['bounds'][4]],'woodBounds':row['bounds']})
 return hits

def swept(a,b):
 # Root translations are exact convex endpoint unions. Root rotations split
 # into <=.002m arc sagitta envelopes; original internal gait hulls retained.
 dh=(b[2]-a[2]+math.pi)%math.tau-math.pi;rootRadius=max(float(np.hypot(p[:,0],p[:,2]).max())+extras[n]for n,p in points.items());limit=2*math.acos(max(-1,1-.002/rootRadius));count=max(1,math.ceil(abs(dh)/limit))
 for i in range(count):
  t0,t1=i/count,(i+1)/count;p0=(a[0]+(b[0]-a[0])*t0,a[1]+(b[1]-a[1])*t0,a[2]+dh*t0);p1=(a[0]+(b[0]-a[0])*t1,a[1]+(b[1]-a[1])*t1,a[2]+dh*t1);s0,s1=shapes(p0),shapes(p1);ss=[];arc=rootRadius*(1-math.cos(abs(dh)/(2*count)))
  for(n,aa),(_,bb)in zip(s0,s1):
   q=np.concatenate([aa[0]+aa[4],bb[0]+bb[4]]);r=aa[1]+arc;ss.append((n,(q,r,np.min(q,axis=0)-r,np.max(q,axis=0)+r,np.zeros(3))))
  if boundary(ss):return False
  for n,s in ss:
   for row,w in woodShapes:
    if C.gjk(s,w):return False
 return True
if __name__=='__main__':
 rows=[]
 for x in[-2.4,-2.3,.5,.6]:
  for z in[.8,1.0]:
   for yaw in[0,math.pi]:
    p=(x,z,yaw);h=blockers(p);rows.append({'pose':p,'safe':not h,'hits':h});print('TRUE_STATIC',p,'SAFE',not h,[(q.get('part'),q.get('component'),q.get('woodHeightM'),q['kind'])for q in h],flush=True)
 out={'schema':'swine-six-part-local-static-refinement-diagnostic-1','candidatePoses':16,'allOriginalBodyHeadPreserved':True,'sourceWoodComponentsCheckedIncludingLowWood':len(woodShapes),'supportComponent322ClassifiedSeparately':True,'allOtherLowWoodRetained':True,'floorClearanceClaimed':False,'minimumTrueContinuousClearanceM':C.MARGIN+WOOD_MARGIN,'legs':{n:{k:v for k,v in p.items()if k!='vertices'}for n,p in saved['parts'].items()},'rows':rows,'AssetsSourceOrModelDimensionsModified':False,'GPUUsed':False};(C.G/'Docs/validation/gameplay-swine-static-convex-diagnostic.json').write_text(json.dumps(out,indent=2)+'\n')
