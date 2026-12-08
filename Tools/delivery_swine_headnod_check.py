#!/usr/bin/env python3
"""Bound a tiny head-only eating loop at the verified fixed feeding endpoints."""
import json,math
from delivery_swine_geometry import ROOT
from delivery_swine_feeding_search import Scene,FEED_SOLUTIONS

def main():
 scene=Scene();scene.margin=.005;report=[]
 radius=max(math.sqrt(sum(x*x for x in p))for _,tri in scene.parts['Head'][0]for p in tri)
 for age,(x,y,pitch,base,front,hind)in enumerate(FEED_SOLUTIONS):
  rows=[]
  for j in range(-20,21):
   angle=base+j*.5;r=scene.evaluate(age,x=x,height=y,pitch=pitch,head=angle,front=front,hind=hind);nose=r['snoutOriginalFrontFaceVertex'];good=r['intersectingTriangles']==0 and nose[0]<=-2.123 and nose[1]>=.793
   rows.append({'angle':angle,'expandedWoodTriangles':r['intersectingTriangles'],'mouth':nose,'passesGuard':good})
  center=20;assert rows[center]['passesGuard'];lo=hi=center
  while lo>0 and rows[lo-1]['passesGuard']:lo-=1
  while hi+1<len(rows)and rows[hi+1]['passesGuard']:hi+=1
  displacement=2*radius*(.93+.085*age)*math.sin(math.radians(.5)/4)
  assert displacement<.003
  report.append({'age':age,'baseHeadPitch':base,'safeSampledPitchInterval':[rows[lo]['angle'],rows[hi]['angle']],'samples':rows,'headLocalVertexRadius':radius,'maximumNearestSampleVertexDisplacement':displacement,'continuousHeadOnlyWoodClearanceLowerBound':.005-displacement,'continuousMouthGuardRemaining':.003-displacement})
 j={'schema':'swine-feeding-small-head-loop-1','verifiedFixedRootAndLegEndpoints':True,'angleStepDegrees':.5,'ages':report,'geometryBound':'Only Head rotates about its original prefab pivot; nearest half-degree sample differs by<=.25deg. Any original Head vertex moves<=2*radius*scale*sin(.5deg/4). Each accepted sample clears the5mm outward-offset wood and has3mm nose proxy guards. Thus the entire contiguous tested interval retains positive wood clearance and at least one original nose-face vertex beyondX=-2.12/aboveY=.79.','wholeBodyApproachOrEllipseContinuousProof':False,'dynamicFoodMeshContactClaimed':False,'dimensionsOrAssetsChanged':False,'GPUUsed':False}
 (ROOT/'Docs/validation/delivery-swine-headnod.json').write_text(json.dumps(j,indent=2)+'\n');print(json.dumps([{'age':r['age'],'safe':r['safeSampledPitchInterval'],'minimumWoodClearanceBound':r['continuousHeadOnlyWoodClearanceLowerBound']}for r in report]))
if __name__=='__main__':main()
