#!/usr/bin/env python3
"""Create reviewable native-float32 Lua adapters in staging; never edits Assets."""
import argparse,hashlib,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
MODULES=['spatial_math.lua','deposit_recording.lua','graphics_recording.lua','money_house_recording.lua','original_pose_transition.lua','production_object_recording.lua']
def transformed(name,source):
 pre="local nativeFloat32=rawget(_G,'__mk_float32');if type(nativeFloat32)~='function'then nativeFloat32=nil end\n"
 if name not in MODULES:raise ValueError('Unknown audited float32 module '+name)
 if name in ['graphics_recording.lua','production_object_recording.lua']:
  pre+="local colorFloat32=nativeFloat32 or function(n)return(string.unpack('<f',string.pack('<f',n)))end\n"
 # Already adopted sources are valid inputs. Reverse just this audited edit and
 # require an exact round trip before returning their bytes unchanged.
 if 'local nativeFloat32' in source:
  first=source.find('\n')+1
  if source.count('local nativeFloat32')!=1 or source[first:first+len(pre)]!=pre:
   raise ValueError('Duplicate or partial native float32 adapter '+name)
  original=source[:first]+source[first+len(pre):]
  for var in ['v','n']:
   for default in [' or 0','']:
    override='\nif nativeFloat32 then '+('f=function('+var+')return nativeFloat32('+var+default+')end'if default else'f=nativeFloat32')+' end'
    original=original.replace(override,'')
  original=original.replace('\nif nativeFloat32 then f32=function(v)return nativeFloat32(v or 0)end end','')
  for value in ['channel','value*255','math.max(0,math.min(255,math.floor(value)))/255','byte/255']:
   original=original.replace('colorFloat32('+value+')',"string.unpack('<f',string.pack('<f',"+value+"))")
  if 'nativeFloat32' in original or transformed(name,original)!=source:
   raise ValueError('Noncanonical native float32 adapter '+name)
  return source
 s=source
 for var in ['v','n']:
  for default in [' or 0','']:
   old="local function f("+var+")return(string.unpack('<f',string.pack('<f',"+var+default+")))end"
   if old in s:
    replacement=old+'\nif nativeFloat32 then '+('f=function('+var+')return nativeFloat32('+var+default+')end'if default else'f=nativeFloat32')+' end'
    assert s.count(old)==1;s=s.replace(old,replacement)
 old="local f32=function(v)return(string.unpack('<f',string.pack('<f',v or 0)))end"
 if old in s:
  assert s.count(old)==1;s=s.replace(old,old+'\nif nativeFloat32 then f32=function(v)return nativeFloat32(v or 0)end end')
 if name in ['graphics_recording.lua','production_object_recording.lua']:
  for value in ['channel','value*255','math.max(0,math.min(255,math.floor(value)))/255','byte/255']:
   old="string.unpack('<f',string.pack('<f',"+value+"))"
   if old in s:s=s.replace(old,'colorFloat32('+value+')')
 assert s!=source,'Unknown audited float32 helper '+name
 first=s.find('\n')+1;s=s[:first]+pre+s[first:]
 return s
def main():
 p=argparse.ArgumentParser();p.add_argument('--out',type=Path,default=ROOT/'.local-evidence/float32-staging/Tools');a=p.parse_args();a.out.mkdir(parents=True,exist_ok=True)
 rows=[]
 for name in MODULES:
  data=(ROOT/'Tools'/name).read_text();out=transformed(name,data);(a.out/name).write_text(out);rows.append(dict(name=name,sourceSHA256=hashlib.sha256(data.encode()).hexdigest(),stagedSHA256=hashlib.sha256(out.encode()).hexdigest()))
 (a.out.parent/'manifest.json').write_text(json.dumps(dict(modules=rows,AssetsModified=False,productionToolsModified=False),indent=2)+'\n');print('FLOAT32_ADAPTERS_STAGED',len(rows))
if __name__=='__main__':main()
