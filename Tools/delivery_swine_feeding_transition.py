#!/usr/bin/env python3
"""Sample only the coupled display feeding entry/exit, original triangles."""
import json,math,hashlib
from delivery_swine_geometry import ROOT,ASSETS
from delivery_swine_collision_probe import pose
from delivery_swine_feeding_search import Scene,FEED_SOLUTIONS

def rear_height(scene,age,pitch,hind,bias):
 size=.93+.085*age;values=[]
 for name,(triangles,at)in scene.parts.items():
  if name.startswith('LegHind'):values.extend(v[1]for tri in pose(triangles,(0,0,0),size,-90,pitch,at,hind)for v in tri)
 return bias-min(values)

def samples(scene,age,air_head,extra):
 x,y,pitch,head,front,hind=FEED_SOLUTIONS[age];values=[]
 # Every phase is sampled at21points. Exit is the exact reversed geometric path.
 for phase in range(4):
  for i in range(21):
   u=i/20
   if phase==0:
    p,f,h,hd=pitch*u,front*u,hind*u,air_head*u;rx=-1.1;ry=rear_height(scene,age,p,h,.05+.007*u)+extra*u
   elif phase==1:p,f,h,hd=pitch,front,hind,air_head;rx=-1.1+(x+1.1)*u;ry=y+extra
   elif phase==2:p,f,h,hd=pitch,front,hind,air_head+(head-air_head)*u;rx=x;ry=y+extra
   else:p,f,h,hd=pitch,front,hind,head;rx=x;ry=y+extra*(1-u)
   r=scene.evaluate(age,x=rx,height=ry,pitch=p,front=f,hind=h,head=hd)
   row={'phase':phase,'u':u,'settings':r['settings'],'woodIntersections':r['intersectingTriangles'],'rearFootMinimumY':{n:v['bounds'][1]for n,v in r['parts'].items()if n.startswith('LegHind')},'mouth':r['snoutOriginalFrontFaceVertex']}
   values.append(row)
   if r['intersectingTriangles']or min(row['rearFootMinimumY'].values())<.05-1e-6:return None,row
 return values,None

def support_formula(scene):
 points=sorted(set((v[1],v[2])for name,(triangles,at)in scene.parts.items()if name.startswith('LegHind')for _,tri in triangles for v in tri))
 candidates=[(-.375,-.046030282974243164),(-.37465792894363403,-.07817801833152771),(-.3732946217060089,-.08632126450538635)]
 assert all(v in points for v in candidates)
 lo=-math.tan(math.radians(30));cuts=[lo,0.]
 for a in candidates:
  for b in candidates:
   if abs(a[1]-b[1])>1e-12:
    t=(a[0]-b[0])/(a[1]-b[1])
    if lo<=t<=0:cuts.append(t)
 for t in cuts:assert abs(min(y-z*t for y,z in points)-min(y-z*t for y,z in candidates))<1e-12
 return {'validCombinedPitchDegrees':[-30,0],'localYZSupportPoints':candidates,'sourceYZPointCount':len(points),'supportEnvelopeVerifiedAtAllCandidateLineBreakpoints':True,'proof':'Divide by positivecos(theta): support is min(y-z*tan(theta)); candidate envelope is affine between pairwise crossings. Every source vertex lies above it at every crossing and endpoint, hence throughout.','rootY':'floorBias-size*(.375*cos(rootPitch)+.298*sin(rootPitch)+min(y*cos(rootPitch+hindPitch)-z*sin(rootPitch+hindPitch) for the3points))','floorBiasRaise':'.05+.007*u'}

def main():
 scene=Scene();scene.margin=.005;results=[];attempts=[]
 for age in range(4):
  found=None
  for extra in [0,.005,.01,.02,.03]:
   for air in [-35,-25,-15,-45,-55,0,15,30]:
    rows,failure=samples(scene,age,air,extra);attempts.append({'age':age,'airHead':air,'extraHeight':extra,'passed':rows is not None,'firstFailure':failure})
    if rows is not None:found={'age':age,'raisedHeadPitch':air,'extraRaiseHeight':extra,'phaseNames':['raise-at-preFeed','translate-raised','lower-head','settle-height'],'entrySamples':rows,'exitSamples':list(reversed(rows)),'entryAndExitSamePathReversed':True};break
   if found:break
  results.append(found or{'age':age,'noSampledSolutionFound':True});print('FEED_TRANSITION',age,'found',bool(found),'extra',found and found['extraRaiseHeight'],'head',found and found['raisedHeadPitch'],flush=True)
 report={'schema':'swine-feeding-transition-samples-1','allAgesHaveSampledPath':all('noSampledSolutionFound'not in r for r in results),'samplesPerPhase':21,'ages':results,'attempts':attempts,'woodClearanceTest':'.005m outward-offset actual convex wooden component planes, original triangles; ground excluded only from added margin; hind-footY>=.05 checked separately.','rearFootContactBoundary':'Small optional extra raise may lift hind feet above the floor during transition; minY never penetratesfloor. Final endpoints retain original unscaled body and rear foot minima~.057m.','legalAgeEvidence':{'initial':'scheme1/NativeSession initializes animal slots age=0','increment':'sim/economy/Production.lua47 uses age=age+1','display':'PenAnimals.Update caps size at age3','fractionalAgeAcceptance':False},'intermediateAgePolicy':'Natural initial+increment paths are integer. Edited/legacy saves with noninteger age are not asserted covered; do not silently interpolate these poses and claim verified. Ages>=3share capped size.','continuousTimeCollisionProof':False,'wholeNavigationOrEllipseProof':False,'actualPlayerVisualAcceptance':False,'frozenCodeOrAssetsModified':False,'UnityOrGPUUsed':False,'exactRearFootSupportFormula':support_formula(scene),'sourceHash':hashlib.sha256((ROOT/'Tools/delivery_swine_feeding_search.py').read_bytes()).hexdigest()}
 (ROOT/'Docs/validation/delivery-swine-feeding-transition.json').write_text(json.dumps(report,indent=2)+'\n');print('SAMPLED_TRANSITION_REPORT_READY')
if __name__=='__main__':main()
