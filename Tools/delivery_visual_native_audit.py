#!/usr/bin/env python3
"""Read-only fixed native macOS binary evidence; never executes engine code.
Stores hashes/decoded facts, not redistributed SDK machine code or source.
"""
import argparse,hashlib,json,struct
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
EXPECTED='470e7e6b9e1c9d0afc42f3509195e54ccfec2be9be8131e36a42cd1718cf5e31'
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--runtime',type=Path,default=Path.home()/'.taptap-maker/runtime/runtime-86a0ccb4-9484-40dc-981f-28218dd82eee/UrhoXRuntime');a=p.parse_args();raw=a.runtime.read_bytes();assert hashlib.sha256(raw).hexdigest()==EXPECTED,'Native engine differs; re-audit addresses and code before reuse'
 assert raw[:4]==b'\xca\xfe\xba\xbe';slices=[]
 for i in range(struct.unpack_from('>I',raw,4)[0]):
  cpu,sub,offset,size,align=struct.unpack_from('>5I',raw,8+20*i);slices.append((cpu,offset,size))
 cpu,offset,size=next(x for x in slices if x[0]==0x100000c);data=raw[offset:offset+size];assert data[:4]==b'\xcf\xfa\xed\xfe';at=32;segments=[];platform=None
 for i in range(struct.unpack_from('<I',data,16)[0]):
  command,size=struct.unpack_from('<II',data,at)
  if command==0x19:
   name,va,virtual,ofs,bytes_=struct.unpack_from('<16s4Q',data,at+8);segments.append((va,ofs,bytes_))
  elif command==0x32:platform=struct.unpack_from('<I',data,at+8)[0]
  at+=size
 def read(address,count):
  for va,ofs,size in segments:
   if va<=address and address+count<=va+size:return data[ofs+address-va:ofs+address-va+count]
  raise AssertionError('Address outside file-backed native segment')
 # Hand-reviewed ARM64 instructions are pinned here; any changed binary fails.
 for address,expected in [(0x1003092a8,'29008052'),(0x1003092ac,'e9231e29'),(0x1002f9910,'34544029'),(0x100d31ed0,'0010601e'),(0x1002d4b5c,'3f090071'),(0x1002d4b60,'02018a9a'),(0x1002e71a4,'e10302aa'),(0x1002e71ac,'77d86514')]:assert read(address,4).hex()==expected,'Different pinned instruction at '+hex(address)
 mobile=read(0x102120e38,8)+read(0x102120e40,4)+b'E';desktop=read(0x102120d00,16)+read(0x102120e30,4)+b'DE';assert mobile==b'URHO3D_MOBILE'and desktop==b'DESKTOP_SHADOW_CASCADE'
 assert platform==1 and struct.unpack('<4f',read(0x10214bdc0,16))==(0,0,0,0)
 spans={'ShaderVariation.Create.runtimeCompileTarget':(0x1003092a0,40),'ShaderCompileTask.Compile.platformDefines':(0x1002f9910,1400),'Batch.Prepare.AmbientColor':(0x1002d4b3c,48),'Batch.Prepare.environmentAngle':(0x1002d5094,88),'Batch.Prepare.AmbientColorZerosSH':(0x1002d6210,148),'Graphics.SetShaderParameter.Color':(0x1002e7158,92),'View.ApplyBloomHDRParameters':(0x100729eac,244)}
 report={'schema':'legacy-visual-native-binary-audit-1','runtimeSHA256':EXPECTED,'engineCommit':'4dc7f17581cef61568fa35b0c4733f16fb2a3d18','architecture':'arm64','LC_BUILD_VERSION_platform':platform,'platformMeaning':'macOS','sourceSpans':{name:{'virtualAddress':hex(start),'bytes':count,'sha256':hashlib.sha256(read(start,count)).hexdigest()}for name,(start,count)in spans.items()},'facts':{'runtimeCompileTargetPlatform':1,'mobileDefineOnlyPlatformValues':[2,3],'desktopCascadeDefinePlatformValues':[1,5],'nativeMacURHO3D_MOBILE':False,'nativeMacRgbmMultiplyAlpha6':False,'V5_AMBIENT_COLOR_enum':2,'V5AmbientGpuUpload':'raw Zone Color floats -> bgfx setUniform, no gamma conversion','V5SHConstants':[0]*28,'V5InheritedEnvDiffIntensityActive':False,'environmentRotation':'sin/cos(Zone.envCubeAngle + Zone.envCubeFollowAngle) replicated xy/zw','followAngle':'Daytime.xml fixed serialized value; gameplay Lua no writes; native upload does not read camera','bloomMix':'(1,Zone.bloomWeight)','bloomThreshold':'Zone.bloomThreshold'},'engineExecuted':False,'GPUExecuted':False,'nativePixelReadbackVerified':False,'hfloatInjectedPrecisionConfirmed':False,'passed':True}
 (ROOT/'Docs/validation/delivery-visual-native-binary.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps({'passed':True,'nativeMacRgbm':False,'gpu':False,'spans':len(spans)}))
if __name__=='__main__':main()
