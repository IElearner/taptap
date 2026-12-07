#!/usr/bin/env python3
"""Recover exact manifest-mapped original IBL variants into ignored staging.
Raw engine resources remain local pending asset redistribution rights review.
No Unity/GPU, credentials, package mutation, invented pixels or runtime fallback.
"""
import argparse,hashlib,json,struct,zlib,shutil,urllib.request
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
RESOURCE='Cube/Day/DaySpecularHDR_QualityLow.dds';UUID='FPvUaaCNLvNLkedNVoQ1sPhw'
VARIANTS={'default':{'hash':'4df910e3','bytes':16841,'sha256':'c4c278ce51d5b1aec45e6a329ff98fb97ea4e21ee80585e698d776079f5c8472','format':0x93b4,'block':6},'windows':{'hash':'64caabe5','bytes':33161,'sha256':'fc99f570b9a6c28cf9d91a367f6a69f4de898a119375a69d23740ec785266526','format':0x8e8e,'block':4}}
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def layout(data,row):
 assert data[:12]==b'\xabKTX 11\xbb\r\n\x1a\n';f=struct.unpack_from('<13I',data,12)
 assert f[:5]==(0x04030201,0,1,0,row['format'])and f[6:]==(64,64,1,1,6,7,141),'Different original cubemap layout'
 at=64+f[-1];mips=[]
 for i in range(7):
  n=struct.unpack_from('<I',data,at)[0];at+=4;extent=max(1,64>>i);face=((extent+row['block']-1)//row['block'])**2*16;assert n==face*6
  mips.append({'mip':i,'width':extent,'height':extent,'offset':at,'faceBytes':face,'faceSHA256':[hashlib.sha256(data[at+j*face:at+(j+1)*face]).hexdigest()for j in range(6)]});at+=n
 assert at==len(data);return mips
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--download',action='store_true',help='Fetch missing exact public official manifest resource over verified TLS');p.add_argument('--stage-shaders',action='store_true',help='Copy the two canonical project-owned source PBR includes into this project Assets; no Editor C# overwrite');p.add_argument('--staging',type=Path,default=ROOT/'.local-evidence/visual-ibl-staging');a=p.parse_args();manifests=list((Path.home()/'.taptap-maker/preview').glob('*/storage/runtime-cache/*/src/engine-res/1.36.12/manifest-1a8c3aed.json'));
 if not manifests:
  assert a.download,'Original manifest absent; explicit --download required'
  manifest=ROOT/'.local-evidence/legacy-render-source/manifest-1a8c3aed.json';manifest.parent.mkdir(parents=True,exist_ok=True)
  url='https://tapcode-sce.spark.xd.com/src/engine-res/1.36.12/manifest-1a8c3aed.json'
  with urllib.request.urlopen(url,timeout=20)as response:payload=response.read(8388608)
  assert format(zlib.crc32(payload),'08x')=='1a8c3aed','Different official manifest CRC'
  manifest.write_bytes(payload)
 else:manifest=manifests[0]
 m=json.loads(manifest.read_text());record=next(r for r in m['files']if r.get('fs_path')==RESOURCE);assert record['uuid']==UUID
 a.staging.mkdir(parents=True,exist_ok=True);rows=[]
 for platform,row in VARIANTS.items():
  h=record['hash'if platform=='default'else'hash@windows'];size=record['size'if platform=='default'else'size@windows'];assert h==row['hash']and size==row['bytes']
  name=UUID+'-'+h+'.dds';cached=manifest.parents[1]/'assets'/name;downloaded=ROOT/'.local-evidence/legacy-render-source/DaySpecular-default.download';url='https://tapcode-sce.spark.xd.com/src/engine-res/assets/'+name
  target=a.staging/('OriginalDaySpecular.'+platform+'.ktx.bytes')
  if not target.exists():
   if cached.is_file():data=cached.read_bytes()
   elif platform=='default'and downloaded.is_file():data=downloaded.read_bytes()
   elif a.download:
    with urllib.request.urlopen(url,timeout=20)as response:data=response.read(1048576)
   else:raise FileNotFoundError('Exact platform original absent; explicit --download may recover public source: '+platform)
   assert len(data)==size and format(zlib.crc32(data),'08x')==h and hashlib.sha256(data).hexdigest()==row['sha256'],'Official original differs'
   target.write_bytes(data)
  data=target.read_bytes();assert len(data)==size and sha(target)==row['sha256']
  rows.append({'resource':RESOURCE,'platform':platform,'publicOfficialURL':url,'manifestCRC32':h,'bytes':len(data),'sha256':sha(target),'container':'engine KTX1 with combined-face mip payloads','compression':'ASTC_6x6_UNorm'if platform=='default'else'BC7_UNorm','sRGB':False,'faces':['+X','-X','+Y','-Y','+Z','-Z'],'mips':layout(data,row),'nativeMacCompatibilityTested':False})
 xmlName='FIx9GVAQijMjRKEg1BYwFJau-f3781b33.xml';xmlSource=manifest.parents[1]/'assets'/xmlName;xmlTarget=a.staging/'DaySpecularHDR_QualityLow.xml'
 if not xmlTarget.exists():
  if xmlSource.is_file():xmlData=xmlSource.read_bytes()
  else:
   assert a.download,'Missing original cube XML; explicit --download required'
   with urllib.request.urlopen('https://tapcode-sce.spark.xd.com/src/engine-res/assets/'+xmlName,timeout=20)as response:xmlData=response.read(1048576)
  assert len(xmlData)==309 and hashlib.sha256(xmlData).hexdigest()=='a2ca1c5a3b02827696bc4c730a65934568e50ff0f25fdf195b2bb1bbba4d92fd'
  xmlTarget.write_bytes(xmlData)
 assert sha(xmlTarget)=='a2ca1c5a3b02827696bc4c730a65934568e50ff0f25fdf195b2bb1bbba4d92fd'
 stagedHelpers=[]
 for sourceName,destination in [('delivery_visual_ibl_importer.cs','Editor/PrepareLegacyVisualIbl.cs'),('delivery_visual_ibl_hook.cginc','Runtime/LegacyVisualIbl.cginc'),('native_pbr_direct_lighting.cginc','Runtime/LegacyNativePbrDirect.cginc'),('delivery_visual_ibl_binding.cs','Runtime/LegacyVisualEnvironment.cs')]:
  source=ROOT/'Tools'/sourceName;dest=a.staging/destination;dest.parent.mkdir(exist_ok=True)
  if dest.exists()and sourceName=='delivery_visual_ibl_hook.cginc'and sha(dest)=='ca1ee45441cbdde1b8e09a08007fa95949cb7778ccd32130609b8d216d602f79':shutil.copyfile(source,dest) # Upgrade only the proven old generated canonical hook.
  if dest.exists():assert sha(dest)==sha(source),'Project-owned helper staging differs; select a new directory'
  else:shutil.copyfile(source,dest)
  stagedHelpers.append({'source':'Tools/'+sourceName,'destination':destination,'sha256':sha(dest)})
 report={'schema':'legacy-visual-ibl-recovery-1','officialManifestVersion':'engine-res 1.36.12','officialManifestSHA256':sha(manifest),'originalSceneDeclaredResource':'Cube/Day/DaySpecularHDR.dds','runtimeRequestedResource':RESOURCE,'nativeAutoloadPakContainsResource':False,'nativeStandaloneLogsResourceMissing':True,'resources':rows,'originalParameters':{'diffuseIntensityInherited':.3,'specularIntensityOverride':.45,'cubeAngleInherited':290,'followAngleInherited':63.9666,'followAngleSource':'fixed Daytime.xml serialized field; original gameplay Lua has no writes; native Batch reads sum, not camera direction','ambientRGB':[.13,.16,.19]},'samplingContracts':{'rotation':'Batch::Prepare uploads angle+followAngle for V5 ambientSource2; GI.sh rotates reflection.zx about Y, no axis swap','mobileDecode':'sample.rgb * sample.a * 6.0 * specIntensity + ambient','desktopDecode':'sample.rgb * specIntensity + ambient','diffuse':'V5 AMBIENT_COLOR=2: native Batch zeros SH and supplies raw ambient; inherited .3 intensity is inactive'},'confirmedUnityDestination':'Assets/Game/Imported/Resources/VisualEnvironment/DaySpecularHDR.asset','confirmedUnityResourceName':'VisualEnvironment/DaySpecularHDR','runtimeBindingRequiresConfirmedNativePlatform':True,'rawAssetsRedistributionAuthorized':False,'rawResourcesLocation':'ignored local staging only','nativeMacCompatibilityTested':False,'unityImportVerified':False,'noGPU':True}
 if a.stage_shaders:
  for sourceName,destination in [('delivery_visual_ibl_hook.cginc','LegacyVisualIbl.cginc'),('native_pbr_direct_lighting.cginc','LegacyNativePbrDirect.cginc')]:
   target=ROOT/'UnityProject/Assets/Game/Runtime'/destination;target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(ROOT/'Tools'/sourceName,target)
 report['stagedHelpers']=stagedHelpers;report['nativeDirectBRDF']='Original Lambert diffuse and native GGX visibility/distribution/Fresnel, no Unity legacy pi multiplier';report['nativeDirectCPUReference']='Docs/validation/native-pbr-direct-numeric.json';report['nativeDirectPixelClosureVerified']=False;report['projectOwnedShaderIncludesStaged']=bool(a.stage_shaders);report['actualAssetsWritten']=bool(a.stage_shaders)
 (a.staging/'provenance.json').write_text(json.dumps(report,indent=2)+'\n');(ROOT/'Docs/validation/delivery-visual-ibl.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps({'passed':True,'platforms':list(VARIANTS),'staging':str(a.staging),'actualAssetsWritten':bool(a.stage_shaders),'gpu':False}))
if __name__=='__main__':main()
