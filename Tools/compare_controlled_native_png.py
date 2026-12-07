#!/usr/bin/env python3
"""Read exact native/Unity PNGs, compare masks and stored/linear pixel values."""
import hashlib,json,struct,zlib
from pathlib import Path
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
def decode(path):
 raw=path.read_bytes();assert raw[:8]==b'\x89PNG\r\n\x1a\n';at=8;data=b''
 while at<len(raw):
  n=struct.unpack_from('>I',raw,at)[0];tag=raw[at+4:at+8];body=raw[at+8:at+8+n];at+=n+12
  if tag==b'IHDR':w,h,bits,kind,_,_,interlace=struct.unpack('>2I5B',body);assert bits==8 and kind in(2,6)and not interlace
  elif tag==b'IDAT':data+=body
 channels=3 if kind==2 else 4;stride=w*channels;data=zlib.decompress(data);old=bytearray(stride);out=bytearray();at=0
 for y in range(h):
  mode=data[at];row=bytearray(data[at+1:at+1+stride]);at+=stride+1
  for i in range(stride):
   a=row[i-channels]if i>=channels else 0;b=old[i];c=old[i-channels]if i>=channels else 0
   if mode==0:p=0
   elif mode==1:p=a
   elif mode==2:p=b
   elif mode==3:p=(a+b)//2
   else:
    assert mode==4;t=a+b-c;errors=(abs(t-a),abs(t-b),abs(t-c));p=(a,b,c)[errors.index(min(errors))]
   row[i]=(row[i]+p)&255
  out.extend(row);old=row
 return np.frombuffer(out,np.uint8).reshape(h,w,channels)[:,:,:3]
def linear(x):return np.where(x<=.04045,x/12.92,((x+.055)/1.055)**2.4)
def main():
 npath=ROOT/'.local-evidence/legacy-rt-reference-butcher-4zxs7u1k/capture/native-rt-reference.png';upath=ROOT/'.local-evidence/unity-native-controlled/unity-native-controlled.png';n,u=decode(npath),decode(upath);assert n.shape==u.shape;nm=np.any(n!=n[0,0],axis=2);um=np.any(u!=u[0,0],axis=2);mask=nm&um;n0=n[mask].astype(float);u0=u[mask].astype(float);diff=u0-n0;nl,ul=linear(n0/255),linear(u0/255);positive=np.all(n0>8,axis=1);samples=[]
 for x,y in [(320,170),(320,210),(300,240),(320,285),(330,320),(310,360)]:samples.append({'pixel':[x,y],'native':n[y,x].tolist(),'unity':u[y,x].tolist()})
 report={'schema':'controlled-native-unity-pixel-difference-1','nativePNG':str(npath.relative_to(ROOT)),'unityPNG':str(upath.relative_to(ROOT)),'nativeSHA256':hashlib.sha256(npath.read_bytes()).hexdigest(),'unitySHA256':hashlib.sha256(upath.read_bytes()).hexdigest(),'width':n.shape[1],'height':n.shape[0],'nativeCoverage':int(nm.sum()),'unityCoverage':int(um.sum()),'maskXorPixels':int(np.logical_xor(nm,um).sum()),'storedBackgroundNative':n[0,0].tolist(),'storedBackgroundUnity':u[0,0].tolist(),'bodyMeanStoredDifferenceRGB':diff.mean(axis=0).tolist(),'bodyMeanAbsoluteStoredDifferenceRGB':np.abs(diff).mean(axis=0).tolist(),'bodyMaxAbsoluteStoredDifferenceRGB':np.abs(diff).max(axis=0).tolist(),'bodyMeanNativeLinearRGB':nl.mean(axis=0).tolist(),'bodyMeanUnityLinearRGB':ul.mean(axis=0).tolist(),'bodyMeanLinearRatio':(ul.mean(axis=0)/nl.mean(axis=0)).tolist(),'bodyMedianPerChannelLinearRatioAboveByte8':np.median(ul[positive]/nl[positive],axis=0).tolist(),'samples':samples,'gammaDecodedUsing':'IEC sRGB for both only where native formula equals exact high branch; source RGBA8 pre-presentation quantization remains boundary','pixelEquivalencePassed':False,'GPUExecuted':False};(ROOT/'Docs/validation/controlled-native-unity-pixel-difference.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report,indent=2))
if __name__=='__main__':main()
