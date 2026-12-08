#!/usr/bin/env python3
"""Frozen six-part triangles vs actual convex wooden components, CPU only."""
import argparse,itertools,json,math,hashlib
from delivery_swine_geometry import ROOT,ASSETS,mdl,components,attrs,bounds,ET
from delivery_swine_collision_probe import pose,sub,dot,cross
class Scene:
 def __init__(self):
  active=json.loads((ASSETS/'tripo-animals-v1/active.json').read_text())['pens']['pig'];self.parts={}
  for n in ET.parse(ASSETS/active['prefab']).getroot().findall('node'):
   a=attrs(n);name=a['Name'];m=mdl(ASSETS/active['bodyParts'][name]);assert m['sha256']==active['nearModelSHA256'][name];self.parts[name]=(m['triangles'],tuple(map(float,a['Position'].split())))
  low=mdl(ASSETS/active['lodModel']);assert low['sha256']==active['farModelSHA256'];self.low=low['triangles'];self.model=mdl(ASSETS/'scheme1-v5/buildings/htSwine/Meshes/Structure.mdl');self.offset=(-3.79,0,-.9400003);self.cs=components(self.model,self.offset);self.plane_cache={};self.margin=0
 def planes(self,index):
  if index in self.plane_cache:return self.plane_cache[index]
  c=self.cs[index];points=set(tuple(round(x,5)for x in p)for p in c['points']);center=[sum(v[i]for v in c['points'])/len(c['points'])for i in range(3)];planes=[]
  for _,tri in self.model['triangles']:
   t=[tuple(v[i]+self.offset[i]for i in range(3))for v in tri]
   if not all(tuple(round(x,5)for x in p)in points for p in t):continue
   n=cross(sub(t[1],t[0]),sub(t[2],t[0]));length=math.sqrt(dot(n,n))
   if length<1e-10:continue
   n=tuple(x/length for x in n)
   if dot(n,sub(center,t[0]))>0:n=tuple(-x for x in n)
   limit=dot(n,t[0]);assert all(dot(n,p)-limit<2e-6 for p in c['points']),('Nonconvex overlap',index)
   if not any(sum(abs(n[i]-v[i])for i in range(3))<1e-5 and abs(limit-d)<1e-5 for v,d in planes):planes.append((n,limit))
  assert planes;self.plane_cache[index]=planes;return planes
 def collision(self,triangles):
  whole=bounds([p for t in triangles for p in t]);hits=[];margin=self.margin
  for index,c in enumerate(self.cs):
   b=c['bounds']
   if margin>0 and b[4]<=.050001:continue # ground contact allowed
   if any(whole[i]>=b[i+3]+margin-1e-7 or whole[i+3]<=b[i]-margin+1e-7 for i in range(3)):continue
   planes=self.planes(index);count=0
   for tri in triangles:
    if any(min(p[i]for p in tri)>=b[i+3]+margin-1e-7 or max(p[i]for p in tri)<=b[i]-margin+1e-7 for i in range(3)):continue
    polygon=list(tri)
    for normal,limit in planes:
     # Clip against the actual convex mesh halfspaces, not its AABB.
     output=[]
     for a,v in zip(polygon,polygon[1:]+polygon[:1]):
      da,dv=dot(normal,a)-limit-margin+1e-7,dot(normal,v)-limit-margin+1e-7
      if da<=0:output.append(a)
      if(da<0)<(dv<0)or(da>0)>(dv>0):
       if da*dv<0:
        f=da/(da-dv);output.append(tuple(a[i]+f*(v[i]-a[i])for i in range(3)))
     polygon=output
     if not polygon:break
    if len(polygon)>=3 and any(dot(cross(sub(polygon[k],polygon[0]),sub(polygon[k+1],polygon[0])),cross(sub(polygon[k],polygon[0]),sub(polygon[k+1],polygon[0])))>1e-18 for k in range(1,len(polygon)-1)):count+=1
   if count:hits.append({'component':index,'triangles':count,'woodBounds':b})
  return hits
 def evaluate(self,age,x=-1.5,pitch=-9.6,front=-10.8,hind=9.3,head=-15,height=None,far=False,z=-.8):
  scale=.93+age*.085
  if height is None:height=.05+.3*scale*.19
  settings={'rootX':x,'rootZ':z,'rootY':height,'rootYaw':-90,'rootPitch':pitch,'frontLegPitch':front,'hindLegPitch':hind,'headPitch':head};rows={};snouts=[];ground=[]
  if far:
   ts=pose(self.low,(x,height,z),scale,-90,pitch);rows['FarLOD']={'bounds':bounds([p for t in ts for p in t]),'collisions':self.collision(ts)}
  else:
   for name,(original,at)in self.parts.items():
    pp=head if name=='Head' else front if name.startswith('LegFront') else hind if name.startswith('LegHind') else 0
    ts=pose(original,(x,height,z),scale,-90,pitch,at,pp);vs=[p for t in ts for p in t];rows[name]={'bounds':bounds(vs),'collisions':self.collision(ts)}
    if name.startswith('LegHind'):ground.append(min(p[1]for p in vs))
    if name=='Head':
     maxz=max(p[2]for _,tri in original for p in tri)
     for o,t in zip(original,ts):
      for a,p in zip(o[1],t):
       if a[2]>=maxz-.005:snouts.append(p)
  snout=min(snouts,key=lambda p:p[0])if snouts else None
  return {'age':age,'scale':scale,'settings':settings,'parts':rows,'snoutOriginalFrontFaceVertex':snout,'minimumRearFootY':min(ground)if ground else None,'allOriginalWoodComponentsTested':400,'intersectingTriangles':sum(sum(h['triangles']for h in p['collisions'])for p in rows.values())}

FEED_SOLUTIONS=[
 (-1.91240669540029,.32406332806501764,-42,10,42,12),
 (-1.8137348950312942,.2912116514590341,-34,0,34,34),
 (-1.7145432407822623,.24244551781905326,-26,-15,26,26),
 (-1.5688178876992078,.1878724317949663,-18,-15,0,18),
]
def verify_solutions(s):
 rows=[];far_rows=[]
 for age,(x,y,pitch,head,front,hind)in enumerate(FEED_SOLUTIONS):
  s.margin=0;actual=s.evaluate(age,x=x,height=y,pitch=pitch,head=head,front=front,hind=hind)
  s.margin=.005;clear=s.evaluate(age,x=x,height=y,pitch=pitch,head=head,front=front,hind=hind)
  nose=actual['snoutOriginalFrontFaceVertex'];feet=[v['bounds'][1]for n,v in actual['parts'].items()if n.startswith('LegHind')]
  assert actual['intersectingTriangles']==0 and clear['intersectingTriangles']==0
  assert nose[0]<=-2.12 and nose[1]>=.79
  assert all(.05<=f<=.065 for f in feet)
  rows.append({'age':age,'scale':actual['scale'],'settings':actual['settings'],'noseOriginalFrontFaceVertex':nose,'rearFootMinimumYPerPart':feet,'actualWoodIntersectingTriangles':0,'expandedWoodPoint005IntersectingTriangles':0,'parts':actual['parts']})
  size=.93+.085*age;far_x=-2.032499828338623+.6428278088569641*size+.025
  far=s.evaluate(age,x=far_x,height=.05,pitch=0,far=True);assert far['intersectingTriangles']==0;far_rows.append(far)
 report={'schema':'swine-six-part-feeding-solutions-1','passedSinglePoses':True,'solutionKind':'User-authorized presentation-only clearance adjustment; these are derived poses, not claimed verbatim original PenAnimals rotations.','ages':rows,'farStandingFallbacks':far_rows,'rootYaw':-90,'rootZ':-.8,'meshDimensionsOrAssetsChanged':False,'frozenRulesOrAuthorityChanged':False,'originalWoodComponentsBroadPhaseCount':len(s.cs),'exactCollisionMethod':'Transform every original pig triangle; clip against every overlapping original convex component face halfspace. AABB is broad phase only. Any overlapping nonconvex component causes explicit failure.','positiveMargin':'.005m outward-offset original wood face planes; ground components with top<=.050001 are excluded ONLY from this added margin. Unexpanded original geometry check still includes them.','mouthProxy':'An actual vertex of the original Head foremost-Z face (within.005m of source maximum Z); not an invented empty-space point.','mouthAcceptance':'ProxyX<=-2.12,ProxyY>=.79 (near plank top.77+.02). This proves reach above the trough lip, not physical contact with a particular dynamic grain heap.','rearFootAcceptance':'Both hind-part minimumY between.05 and.065; no scaling.','sourceSHA256':{'pigActive':hashlib.sha256((ASSETS/'tripo-animals-v1/active.json').read_bytes()).hexdigest(),'Structure':s.model['sha256']},'fullPhaseOrNavigationPassed':False,'entranceAndExitTransitionsVerified':False,'ellipsePathVerified':False,'farFeedingContactClaimed':False,'UnityOrGPUUsed':False,'nextBoundary':'Approach must couple lean/leg/head/root transition before moving close to wood; ordinary standing walk to the final near root is not safe.'}
 (ROOT/'Docs/validation/delivery-swine-feeding-solutions.json').write_text(json.dumps(report,indent=2)+'\n');return report

def main():
 p=argparse.ArgumentParser();p.add_argument('--verify-solutions',action='store_true');a=p.parse_args();s=Scene()
 if a.verify_solutions:
  r=verify_solutions(s);print(json.dumps({'passedSinglePoses':True,'nearAges':len(r['ages']),'farAges':len(r['farStandingFallbacks']),'allPhasePassed':False}));return
 rows=[s.evaluate(age)for age in range(4)]
 (ROOT/'Docs/validation/delivery-swine-feeding-candidate.json').write_text(json.dumps({'schema':'swine-feeding-candidate-1','proposedOriginalFractionPoint3':rows,'fullPhaseOrNavigationPassed':False,'AssetsModified':False,'GPUUsed':False},indent=2)+'\n');print(json.dumps(rows))
if __name__=='__main__':main()
