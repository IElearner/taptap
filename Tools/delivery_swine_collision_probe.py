#!/usr/bin/env python3
"""Exact frozen pig triangles vs measured rail inner boxes; CPU presentation QA."""
import hashlib,itertools,json,math,subprocess
from delivery_swine_geometry import ROOT,ASSETS,mdl,components,rotate_x,rotate_y

def sub(a,b):return tuple(a[i]-b[i]for i in range(3))
def dot(a,b):return sum(a[i]*b[i]for i in range(3))
def cross(a,b):return(a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def tri_box(tri,box):
 c=[(box[i]+box[i+3])*.5 for i in range(3)];h=[(box[i+3]-box[i])*.5 for i in range(3)];v=[sub(p,c)for p in tri];edges=[sub(v[(i+1)%3],v[i])for i in range(3)];axes=[(1,0,0),(0,1,0),(0,0,1),cross(edges[0],edges[1])]+[cross(e,a)for e in edges for a in [(1,0,0),(0,1,0),(0,0,1)]]
 for a in axes:
  if dot(a,a)<1e-20:continue
  p=[dot(x,a)for x in v];r=sum(abs(a[i])*h[i]for i in range(3))
  if min(p)>r+1e-10 or max(p)<-r-1e-10:return False
 return True

def pose(tris,position,scale,yaw,pitch=0,partpos=(0,0,0),partpitch=0):
 result=[]
 for mat,tri in tris:
  p=[]
  for v in tri:
   v=rotate_x(v,partpitch);v=tuple(v[i]+partpos[i]for i in range(3));v=rotate_y(rotate_x(v,pitch),yaw);p.append(tuple(position[i]+scale*v[i]for i in range(3)))
  result.append(p)
 return result

def verify_inner_core(model,component,offset,inset=.012):
 box=component['bounds'];core=[box[i]+inset for i in range(3)]+[box[i]-inset for i in range(3,6)]
 center=[sum(p[i]for p in component['points'])/len(component['points'])for i in range(3)];corners=list(itertools.product(*zip(core[:3],core[3:])));faces=0
 for _,tri in model['triangles']:
  t=[tuple(p[i]+offset[i]for i in range(3))for p in tri]
  if not all(all(box[i]-1e-6<=p[i]<=box[i+3]+1e-6 for i in range(3))for p in t):continue
  normal=cross(sub(t[1],t[0]),sub(t[2],t[0]))
  if dot(normal,sub(center,t[0]))>0:normal=tuple(-v for v in normal)
  assert all(dot(normal,sub(p,t[0]))<=1e-6 for p in component['points']),'Nonconvex component'
  assert all(dot(normal,sub(p,t[0]))<=1e-6 for p in corners),'Inner core outside original mesh'
  faces+=1
 assert faces==component['triangles']
 return {'faceTriangles':faces,'allInnerBoxCornersInsideEveryOriginalFacePlane':True}

def minimum_planar_width(triangles):
 points=sorted(set((p[0],p[2])for _,tri in triangles for p in tri))
 def turn(a,b,c):return(b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
 chains=[]
 for sequence in [points,list(reversed(points))]:
  h=[]
  for p in sequence:
   while len(h)>=2 and turn(h[-2],h[-1],p)<=0:h.pop()
   h.append(p)
  chains.append(h[:-1])
 hull=chains[0]+chains[1];width=math.inf
 for a,b in zip(hull,hull[1:]+hull[:1]):
  dx,dz=b[0]-a[0],b[1]-a[1];length=math.hypot(dx,dz);projection=[(-dz*x+dx*z)/length for x,z in hull];width=min(width,max(projection)-min(projection))
 return width

def main():
 body=mdl(ASSETS/'tripo-animals-v1/pig/90612849f4c9d3/Meshes/Body.mdl');structure=mdl(ASSETS/'scheme1-v5/buildings/htSwine/Meshes/Structure.mdl');cs=components(structure,[-3.79,0,-.9400003]);rail=cs[351];box=rail['bounds'];core=[box[i]+.012 for i in range(3)]+[box[i]-.012 for i in range(3,6)]
 lua="local P=assert(loadfile('../LegacyPrivate/LegacyPublish/scripts/sim/economy/Pens.lua'))();local b={};for t=1,70 do P.Tick(b);for i,p in ipairs(b.beasts)do local x=p.pen;print(t,i,string.format('%.17g',x.x),string.format('%.17g',x.z),string.format('%.17g',x.yaw),string.format('%.17g',x.stride or 0),x.mode)end end"
 text=subprocess.check_output([str(ROOT.parent/'Toolchain/bin/lua'),'-e',lua],cwd=ROOT,text=True);rows=[]
 for line in text.splitlines():
  t,i,x,z,yaw,stride,mode=line.split();rows.append(dict(tick=int(t),pig=int(i),x=float(x),z=float(z),yaw=float(yaw),stride=float(stride),mode=mode))
 hits=[]
 for row in rows:
  if row['pig']!=1:continue
  triangles=pose(body['triangles'],(row['x'],.05+.014*abs(math.sin(row['stride'])),row['z']),.93,row['yaw'])
  count=sum(tri_box(t,core)for t in triangles)
  if count:hits.append(dict(**row,intersectingBodyTriangles=count));break
 assert hits,'Original source counterexample must be observed'
 # Full source eating forelegs vs the actual near trough side board.
 trough=cs[341]['bounds'];inner=[trough[i]+.012 for i in range(3)]+[trough[i]-.012 for i in range(3,6)];feeding=[]
 for age in range(4):
  size=.93+.085*age;hit=0
  for name,at in [('LegFrontL',(-.162,.375,.252)),('LegFrontR',(.162,.375,.252))]:
   m=mdl(ASSETS/f'tripo-animals-v1/pig/90612849f4c9d3/Meshes/{name}.mdl');triangles=pose(m['triangles'],(-1.60,.05+size*.19,-.99),size,-90,-32,at,-36);hit+=sum(tri_box(t,inner)for t in triangles)
  feeding.append({'age':age,'scale':size,'nearTroughBoardInnerCoreTriangleIntersections':hit})
 j=json.loads((ROOT/'Docs/validation/delivery-swine-geometry.json').read_text());a=j['structures']['scheme1-v5']['penRegionComponents'];b=j['structures']['interiors-v1']['penRegionComponents'];same=a==b
 report={'schema':'source-swine-collision-counterexample-1','sourcePensSHA256':hashlib.sha256((ASSETS.parent/'scripts/sim/economy/Pens.lua').read_bytes()).hexdigest(),'unmodifiedPensTickCalled':True,'sourceInitialBeastsAge':0,'fixtureIsolatedNoAuthorityWorld':True,'firstObservedPig1BodyCollision':hits[0],'railMeasuredBounds':box,'railInnerCoreBounds':core,'innerCoreVerifiedInsideOriginalConvexMesh':{'rail':verify_inner_core(structure,cs[351],[-3.79,0,-.9400003]),'trough':verify_inner_core(structure,cs[341],[-3.79,0,-.9400003])},'collisionMethod':'All triangle/box SAT axes (box axes, triangle normal,9edge cross axes). Rail inner box inset.012m from the component AABB; this is a conservative deep-core probe, not a full per-triangle fence collision solver.','feedingFullSourcePoseForelegIntersections':feeding,'feedingProbePosition':[-1.60,.05,-.99],'sourceRootPitch':-32,'sourceFrontLegPitch':-36,'formalInteriorsAndV5SelectedPenComponentBoundsEqual':same,'adultBodyMinimumPlanarCaliperWidth':minimum_planar_width(body['triangles'])*1.185,'rootSuggestedRearGapWidth':.54,'cannotPassAdultBodyThroughThatGapWithoutShapeChange':True,'mainConnectedAreaRecommendation':'Use a presentation-only path outside L: left aisle plus south court. Map initially isolated pig2 into that area once; do not interpolate it visibly through the divider. Keep native beasts/pen/age/feed/actors/cargo unchanged.','orientationMatters':'The aisle between trough near face X=-2.0325 and L post west face X=-.995 is~1.0375m wide. An adult can move lengthwise north/south here (neutral Body+legs width~.65476m), but cannot turn east/west using a circular-radius or unconstrained root-clamp assumption. Turn in the south court.','feedingZConservativeAdultRange':[-1.20,-.40],'feedingZRangeMeaning':'Avoid north L-corner/end post and south trough end cap using measured adult source full-eat body+leg XZ support and .02m clearance; this is a candidate stop range requiring actual triangle sweep/visual review.','bodyAndLegsOnlyFullEatRootXMinAtAge3ForPoint02Clearance':trough[3]+.02-next(p for p in j['agePoses']if p['age']==3 and p['eat']==1 and p['yaw']==-90)['bodyAndLegsBoundsRelativeRoot'][0],'headContactBoundary':'Original full-eat front legs protrude farther toward trough than the head. A root translation alone cannot guarantee exact snout/grain contact and leg/board clearance. Test original transitional eat values/feeding stance separately; do not silently claim exact feeding contact from a root AABB clamp.','sourceAssetsModified':False,'worldActorsCargoModified':False,'UnityOrGPUUsed':False}
 (ROOT/'Docs/validation/delivery-swine-collision.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
if __name__=='__main__':main()
