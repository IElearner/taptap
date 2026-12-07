#!/usr/bin/env python3
"""Validate the actual engine Box resource and transcode its vertex declaration.
The installed UrhoX resource is byte-identical to the archived MIT upstream file.
No vertices, indices, UVs, normals, tangents, bounds or geometry are generated.
"""
import argparse,hashlib,json,struct
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT/'ArtSource/EngineBuiltins/Urho3D-1.7.1'
BOX_SHA='03f75411a1d890c9ade21ebe46206cefca556674c40f0e599bcaae1c7418eba6'
LICENSE_SHA='97b83738c758e0870aa1c006eff920381464f564d205bf21163762490b2bdcca'
def digest(raw):return hashlib.sha256(raw).hexdigest()
def convert_box(raw):
 assert digest(raw)==BOX_SHA,'Original Box source hash mismatch'
 assert raw[:4]==b'UMDL'and struct.unpack_from('<I',raw,4)[0]==1
 count,mask,start,morph=struct.unpack_from('<4I',raw,8)
 assert(count,mask,start,morph)==(24,0x8f,0,0),'Pinned original Box vertex declaration changed'
 # UMDL bitmask order: position, normal, packed colour, texcoord, tangent.
 # UMD2 descriptors: type | semantic<<8 | semanticIndex<<16.
 descriptors=(3,3|(1<<8),6|(5<<8),2|(4<<8),4|(3<<8))
 header=b'UMD2'+struct.pack('<3I',1,count,len(descriptors))+struct.pack('<5I',*descriptors)+struct.pack('<2I',start,morph)
 converted=header+raw[24:]
 assert converted[len(header):]==raw[24:],'Vertex/index/geometry bytes must remain exact'
 vertex=raw[24:24+count*52];positions=[struct.unpack_from('<3f',vertex,i*52)for i in range(count)]
 assert struct.unpack_from('<3I',raw,1272)==(1,36,2)
 indices=raw[1284:1356];assert len(indices)==72 and max(struct.unpack('<36H',indices))==23
 info={'vertices':count,'stride':52,'indices':36,'indexWidth':2,'geometries':1,'meshLods':1,'skeletonBones':0,'boundsMin':[min(v[j]for v in positions)for j in range(3)],'boundsMax':[max(v[j]for v in positions)for j in range(3)],'vertexPayloadSha256':digest(vertex),'indexPayloadSha256':digest(indices),'entireVertexIndexGeometryTailByteIdentical':True,'sourceSHA256':digest(raw),'convertedSHA256':digest(converted),'sourceFormat':'UMDL','convertedFormat':'UMD2','convertedBytes':len(converted)}
 assert info['boundsMin']==[-.5,-.5,-.5]and info['boundsMax']==[.5,.5,.5]
 return converted,info
def prepare_box():
 raw=(BASE/'Models/Box.mdl').read_bytes();license=(BASE/'LICENSE').read_bytes()
 assert digest(license)==LICENSE_SHA,'Pinned upstream MIT license changed'
 provenance=json.loads((BASE.parent/'provenance.json').read_text())
 assert provenance['installedRuntime']['resourceSHA256']==BOX_SHA and provenance['installedRuntime']['byteIdenticalToUpstream171']
 converted,info=convert_box(raw)
 output=ROOT/'.local-fixtures/engine-builtins/Models/Box.mdl';output.parent.mkdir(parents=True,exist_ok=True);output.write_bytes(converted)
 report={'schema':'delivery-engine-box-1','sourceArchive':'ArtSource/EngineBuiltins/Urho3D-1.7.1/Models/Box.mdl','sourceIsActualInstalledEngineResource':True,'installedRuntime':provenance['installedRuntime'],'upstreamVersions':provenance['upstreamVersions'],'license':'MIT','licenseSHA256':LICENSE_SHA,'conversion':info,'unityVerified':False,'passed':True}
 (ROOT/'Docs/validation/delivery-engine-box.json').write_text(json.dumps(report,indent=2)+'\n')
 return output,dict(sha256=digest(converted),size=len(converted),sourceSHA256=BOX_SHA,sourceArchive=report['sourceArchive'],sourceFormat='UMDL',conversion='delivery_engine_builtin.convert_box: UMDL vertex declaration to UMD2; payload unchanged',license='MIT')
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--check',action='store_true');p.parse_args();path,row=prepare_box();print(json.dumps({'file':str(path.relative_to(ROOT)),**row}))
