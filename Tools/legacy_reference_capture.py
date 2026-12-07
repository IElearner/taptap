#!/usr/bin/env python3
"""Prepare an isolated original-engine reference; GPU execution is explicit.
No Maker/cloud build, account config, Unity launch or frozen-source mutation.
"""
import argparse,hashlib,json,struct,subprocess,tempfile,time,zlib
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def png_pixels(path):
 raw=path.read_bytes();assert raw[:8]==b'\x89PNG\r\n\x1a\n';at=8;payload=b'';width=height=bits=kind=None
 while at<len(raw):
  n=struct.unpack_from('>I',raw,at)[0];tag=raw[at+4:at+8];body=raw[at+8:at+8+n];at+=12+n
  if tag==b'IHDR':width,height,bits,kind,comp,filtering,interlace=struct.unpack('>2I5B',body);assert not interlace
  if tag==b'IDAT':payload+=body
 assert width and height and bits==8 and kind in(2,6),'Unsupported PNG pixel verification format'
 channels=3 if kind==2 else 4;stride=width*channels;image=zlib.decompress(payload);offset=0;previous=bytearray(stride);first=None;different=0
 for y in range(height):
  mode=image[offset];offset+=1;row=bytearray(image[offset:offset+stride]);offset+=stride
  for i in range(stride):
   left=row[i-channels]if i>=channels else 0;up=previous[i];corner=previous[i-channels]if i>=channels else 0
   if mode==1:predict=left
   elif mode==2:predict=up
   elif mode==3:predict=(left+up)//2
   elif mode==4:
    p=left+up-corner;values=(abs(p-left),abs(p-up),abs(p-corner));predict=(left,up,corner)[values.index(min(values))]
   else:assert mode==0;predict=0
   row[i]=(row[i]+predict)&255
  for i in range(0,stride,channels):
   pixel=bytes(row[i:i+3]);first=first or pixel;different+=pixel!=first
  previous=row
 assert different>16,'PNG is uniform; no visible reference geometry verified'
 return{'width':width,'height':height,'nonuniformPixels':different,'sha256':sha(path),'bytes':len(raw)}
def main():
 p=argparse.ArgumentParser();p.add_argument('--sample',choices=('butcher','farmer','dine'),default='butcher');p.add_argument('--run',action='store_true');p.add_argument('--runtime',type=Path,default=Path.home()/'.taptap-maker/runtime/runtime-86a0ccb4-9484-40dc-981f-28218dd82eee/UrhoXRuntime');a=p.parse_args()
 source=ROOT.parent/'LegacyPrivate/LegacyPublish/assets';catalog=json.loads((ROOT/'.local-fixtures/runtime-catalog.json').read_text());freeze=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
 if a.sample=='dine':
  actor=catalog['actors']['mobile']['utSerf'];clip=actor['clips'][actor.get('diningLoops',{}).get('dine','dine')];model=actor.get('seatedModel',{}).get('model',actor['model'])
 else:
  kind='htButchers'if a.sample=='butcher'else'htFarm';actor=catalog['actors']['byBuilding'][kind];bank=catalog['production'][kind];clip=bank['clips']['portion_meat'if a.sample=='butcher'else'reap_wheat'];model=actor['model']
 animation=clip['file'];materials=actor['materials'];inputs={}
 for name in [model,animation,*materials]:assert sha(source/name)==freeze['LegacyPublish/assets/'+name]['sha256'];inputs[name]=sha(source/name)
 root=Path(tempfile.mkdtemp(prefix='legacy-reference-'+a.sample+'-',dir=ROOT/'.local-evidence'));(root/'scripts').mkdir();(root/'capture').mkdir();(root/'assets').symlink_to(source,target_is_directory=True)
 script=(ROOT/'Tools/legacy_reference_scene.lua').read_text().replace('__MODEL__',json.dumps(model)).replace('__MATERIALS__','{'+','.join(json.dumps(x)for x in materials)+'}').replace('__ANIMATION__',json.dumps(animation)).replace('__SOURCE_TIME__',str(clip['duration']*.5));(root/'scripts/main.lua').write_text(script)
 report={'schema':'legacy-reference-capture-1','sample':a.sample,'job':str(root.relative_to(ROOT)),'sourceFiles':inputs,'sourceTime':clip['duration']*.5,'controlledScene':True,'fullOriginalGameplayScene':False,'IBLIntensity':0,'toneMapping':'none','ambientRGB':[.25,.25,.25],'directionalRGB':[1,1,1],'originalEndRenderingCapturePattern':True,'gpuLaunched':False,'capturePassed':False}
 if a.run:
  processes=subprocess.check_output(['ps','-axo','comm='],text=True)
  assert not any(line.strip().endswith('/Unity')or line.strip()=='Unity'for line in processes.splitlines()),'Unity is active: original GPU reference run refused'
  command=[str(a.runtime),'scripts/main.lua','-tapcode_dir='+str(root),'-skip_login','-p=Res','-log=info','-w','-width=640','-height=480','-nosound','-validate','-validate-frames=150','-validate-timeout=8','-validate-output='+str(root/'validate.json')];report['command']=command;report['gpuLaunched']=True;start=time.monotonic()
  with (root/'runtime.log').open('w')as log:
   try:report['exitCode']=subprocess.run(command,cwd=root,stdout=log,stderr=subprocess.STDOUT,timeout=10).returncode
   except subprocess.TimeoutExpired:report['exitCode']='timeout-killed'
  report['seconds']=time.monotonic()-start;image=root/'capture/native-reference.png'
  if image.is_file():report['pixels']=png_pixels(image);report['capturePassed']=True
  else:report['failure']='No actual PNG in sandbox; log statements do not count as capture evidence'
 report['sourceFilesUnchanged']=all(sha(source/name)==value for name,value in inputs.items());(root/'report.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report));return 0 if not a.run or report['capturePassed']else 1
if __name__=='__main__':raise SystemExit(main())
