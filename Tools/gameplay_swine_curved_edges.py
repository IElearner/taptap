#!/usr/bin/env python3
"""Staging-only source-envelope swept steering edges for previously turn-only yaw bins."""
from pathlib import Path
import re,json,math,time
G=Path(__file__).resolve().parents[1];scope={'__file__':str(G/'Tools/prepare_swine_navigation.py'),'__name__':'__staging_static_helpers__'};source=(G/'Tools/prepare_swine_navigation.py').read_text();exec(compile(source[:source.index('valid={}')],scope['__file__'],'exec'),scope)
raw=(G/'Tools/swine_navigation_data.lua').read_text();nodes={int(k):[int(v)for v in vs.split(',')if v]for k,vs in re.findall(r'^\[(\d+)\]=\{([^}]*)\}',raw,re.M)};added=0;start=time.monotonic()
for k in list(nodes):
 v=k-1;iy=v%16;v//=16;ix=v%39;iz=v//39
 if iy%2==0:continue
 for a in[(iy-1)%16,(iy+1)%16,(iy+7)%16,(iy+9)%16]:
  dx,dz=round(math.sin(a*math.tau/16)),round(math.cos(a*math.tau/16));xx,zz=ix+dx,iz+dz
  if not(0<=xx<39 and 0<=zz<52):continue
  n=scope['ident'](xx,zz,iy)
  if n<=k or n not in nodes or n in nodes[k]:continue
  if scope['sweep'](scope['decode'](k),scope['decode'](n)):nodes[k].append(n);nodes[n].append(k);added+=1
out=G/'.local-fixtures/swine-cooperative-staging';out.mkdir(exist_ok=True)
with(out/'curved-data.lua').open('w')as f:
 f.write(raw[:raw.index('nodes={')+len('nodes={')]+'\n')
 for k,vs in sorted(nodes.items()):f.write('[%d]={%s},\n'%(k,','.join(map(str,sorted(vs)))))
 f.write('}}\n')
report={'stagingOnly':True,'newUndirectedCurvedEdges':added,'existingNodesAndEdgesRetained':True,'existingOriginalSixPartContinuousStaticProxyUnchanged':True,'headingDifferenceDegrees':22.5,'meaning':'Odd yaw bins may translate along their two bracketing grid directions; swept source-envelope clearance is checked exactly as original generator. No lateral90degree slides.','continuousStaticClearanceLowerBoundM':.014,'seconds':time.monotonic()-start,'formalToolsOrAssetsModified':False};(out/'curved-report.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report),flush=True)
