#!/usr/bin/env python3
"""Read original static MDL LODs and quantify the source 300-person far projection.
CPU only. --census runs the original Lua pipeline; no Unity, native engine or GPU.
"""
import argparse,collections,hashlib,itertools,json,math,struct,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
EVIDENCE=ROOT/'.local-evidence/mesh-lod-audit'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def model(p):
 raw=p.read_bytes();at=4;assert raw[:4]==b'UMD2'
 def take(fmt):
  nonlocal at
  v=struct.unpack_from('<'+fmt,raw,at);at+=struct.calcsize('<'+fmt);return v[0]if len(v)==1 else list(v)
 vertices=[]
 for _ in range(take('I')):
  n,e=take('2I');stride=sum((4,4,8,12,16,4,4)[take('I')&255]for _ in range(e));take('2I');at+=n*stride;vertices.append(n)
 for _ in range(take('I')):
  n,w=take('2I');at+=n*w
 geometries=[]
 for _ in range(take('I')):
  mapping=take('I');at+=mapping*4;levels=[]
  for _ in range(take('I')):
   d=take('f');primitive,vb,ib,start,n=take('5I');assert primitive==0 and n%3==0 and math.isfinite(d)
   levels.append(dict(distance=d,triangles=n//3,vertexBufferVertices=vertices[vb],indexCount=n))
  geometries.append(levels)
 assert take('I')==0 and take('I')==0,'Selected distant model must remain original static geometry'
 bounds=take('6f');return dict(sha256=hashlib.sha256(raw).hexdigest(),geometries=geometries,bounds=bounds)
def transformed_bounds(bounds,pose):
 x,y,z,w=pose['rotationXYZW'];s=pose['scale'];t=pose['position']
 r=[[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]
 corners=[[t[i]+sum(r[i][j]*s[j]*v[j]for j in range(3))for i in range(3)]for v in itertools.product(*zip(bounds[:3],bounds[3:]))]
 return [min(p[i]for p in corners)for i in range(3)]+[max(p[i]for p in corners)for i in range(3)]
def native_facts():
 path=Path.home()/'.taptap-maker/runtime/runtime-86a0ccb4-9484-40dc-981f-28218dd82eee/UrhoXRuntime'
 raw=path.read_bytes();expected='470e7e6b9e1c9d0afc42f3509195e54ccfec2be9be8131e36a42cd1718cf5e31';assert hashlib.sha256(raw).hexdigest()==expected,'Re-audit changed native engine'
 assert raw[:4]==b'\xca\xfe\xba\xbe'
 for i in range(struct.unpack_from('>I',raw,4)[0]):
  cpu,sub,off,size,align=struct.unpack_from('>5I',raw,8+20*i)
  if cpu==0x100000c:data=raw[off:off+size];break
 at=32;segments=[]
 for _ in range(struct.unpack_from('<I',data,16)[0]):
  cmd,size=struct.unpack_from('<II',data,at)
  if cmd==25:
   _,va,virtual,off,n=struct.unpack_from('<16s4Q',data,at+8);segments.append((va,off,n))
  at+=size
 def read(va,n):
  for start,off,size in segments:
   if start<=va and va+n<=start+size:return data[off+va-start:off+va-start+n]
  raise AssertionError('Native span not file-backed')
 # DOT_SCALE has BSS storage; inspect its initializer rather than reading zero bytes.
 for va,code in [(0x10039bbd8,'6855955248d5a772000d040e'),(0x100532764,'01008012'),(0x10052db2c,'cd050051'),(0x10052da50,'08ffff54')]:assert read(va,len(bytes.fromhex(code))).hex()==code,hex(va)
 spans={'DOT_SCALE_initializer':(0x10039bbd8,28),'Camera.GetLodDistance':(0x100336348,64),'StaticModelGroup.UpdateBatches':(0x100532210,1412),'StaticModelGroup.OnWorldBoundingBoxUpdate':(0x10053333c,364),'StaticModel.CalculateLodLevels':(0x10052d9bc,424)}
 return dict(runtimeSHA256=expected,engineCommit='4dc7f17581cef61568fa35b0c4733f16fb2a3d18',architecture='arm64',dotScaleFloatBits='0x3eaaaaab',dotScale=[struct.unpack('<f',struct.pack('<I',0x3eaaaaab))[0]]*3,spans={name:dict(virtualAddress=hex(va),bytes=n,sha256=hashlib.sha256(read(va,n)).hexdigest())for name,(va,n)in spans.items()},engineExecuted=False)
def main():
 a=argparse.ArgumentParser(description=__doc__);a.add_argument('--census',action='store_true');args=a.parse_args();EVIDENCE.mkdir(parents=True,exist_ok=True)
 source=ROOT.parent/'LegacyPrivate/LegacyPublish/assets'
 paths=sorted({r['file']for r in json.loads((ROOT/'Docs/validation/delivery-distant-static-geometry.json').read_text())['exceptions']})
 data={path:model(source/path)for path in paths};assert len(data)==83
 transfer=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
 for path,m in data.items():assert m['sha256']==transfer['LegacyPublish/assets/'+path]['sha256'],'Frozen source hash mismatch '+path
 if args.census:
  script=(ROOT/'Tools/check_distant_actor_recording.lua').read_text().replace("'Docs/validation/delivery-distant-actor-recording.json'","'.local-evidence/mesh-lod-audit/review-check.json'")
  script+="\nlocal f=assert(io.open('.local-evidence/mesh-lod-audit/review-frame.json','wb'));f:write(cjson.encode(frame.groups));f:close()\n"
  harness=EVIDENCE/'census.lua';harness.write_text(script)
  with (EVIDENCE/'census.log').open('w')as log:subprocess.run([str(ROOT.parent/'Toolchain/bin/lua'),str(harness)],cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 groups=json.loads((EVIDENCE/'review-frame.json').read_text());census=[]
 for key,row in groups.items():
  path=row['model'];m=data.get(path)or model(source/path)
  if path not in data:continue
  poses=[p for p in row['instances'].values()if p.get('enabled',True)]
  if not poses:continue
  boxes=[transformed_bounds(m['bounds'],p)for p in poses]
  b=[min(v[i]for v in boxes)for i in range(3)]+[max(v[i]for v in boxes)for i in range(3,6)]
  scale=sum(b[i+3]-b[i]for i in range(3))/3
  count=sum(any(v!=0 for v in p['scale'])for p in poses)
  census.append(dict(key=key,model=path,enabledInstances=len(poses),drawnInstances=count,zeroScaleInstances=len(poses)-count,worldBounds=b,groupMeanExtent=scale,switchFullOrthoSpan=75*max(scale,1e-6)))
 totals=[]
 for span in [5.5,6,14,28,48,72,96,160,250]:
  affected=[];before=after=0
  for g in census:
   m=data[g['model']];distance=span/max(g['groupMeanExtent'],1e-6)
   selected=[]
   for levels in m['geometries']:
    level=0
    while level+1<len(levels)and distance>levels[level+1]['distance']:level+=1
    before+=levels[0]['triangles']*g['drawnInstances'];after+=levels[level]['triangles']*g['drawnInstances'];selected.append(level)
   if any(selected):affected.append(dict(model=g['model'],group=g['key'],instances=g['drawnInstances'],levels=selected))
  totals.append(dict(fullOrthoSpan=span,lod1Groups=len(affected),lod1DrawnInstances=sum(g['instances']for g in affected),trianglesLod0=before,trianglesSelected=after,saved=before-after,affected=affected))
 tri=[sum(g[i]['triangles']for m in data.values()for g in m['geometries'])for i in [0,1]]
 report=dict(nativeBinary=native_facts(),schema='delivery-original-mesh-lod-audit-1',source='Frozen original UMD2 MDL geometry + source DistantActors.Update/StaticModelGroup',nativeRuntimeSHA256='470e7e6b9e1c9d0afc42f3509195e54ccfec2be9be8131e36a42cd1718cf5e31',models=83,geometries=sum(len(m['geometries'])for m in data.values()),thresholds=sorted({g[1]['distance']for m in data.values()for g in m['geometries']}),uniqueGeometryTriangles=dict(lod0=tri[0],lod1=tri[1],reduction=1-tri[1]/tri[0]),formula=dict(scale='whole enabled original group transformed MDL global bbox union Size dot (1/3,1/3,1/3)',distance='orthographic: fullOrthoSpan / max(cameraLodBias * drawableBias * scale * cameraZoom,1e-6); perspective: camera.GetDistance(groupCenter) / same divisor',threshold='distance <= next.Distance retains previous level',nativeSelectionArgument=-1,nativeSelectionMeaning='default geometry threshold selection, not a -1 LOD bias',zeroScale='include enabled zero-scale instances in bbox, omit zero-scale triangles',sourceCameraZoom=1,sourceCameraLodBias=1,sourceGroupLodBias=1),review300=dict(allActorsForcedFarForCoverage=True,qualitySelectionNotSimulated=True,groups=len(groups),multiLodGroups=len(census),multiLodInstances=sum(g['drawnInstances']for g in census),groupsDetails=census,spans=totals),originalModels=[dict(path=p,**m)for p,m in sorted(data.items())],evidence={'reviewFrameSHA256':sha(EVIDENCE/'review-frame.json'),'sourceHarnessSHA256':sha(ROOT/'Tools/check_distant_actor_recording.lua')},unityVerified=False,gpuExecuted=False,passed=True)
 out=ROOT/'Docs/validation/delivery-mesh-lod-audit.json';out.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print(json.dumps(dict(models=83,geometries=report['geometries'],triangles=tri,reviewMultiLodGroups=len(census),spans=[{k:v for k,v in t.items()if k!='affected'}for t in totals])))
if __name__=='__main__':main()
