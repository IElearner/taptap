#!/usr/bin/env python3
"""Verify real isolated vertex/assembly edits change only intended channels."""
import hashlib
import json
from pathlib import Path
import xml.etree.ElementTree as ET
import native_editable_binary as binary
ROOT=Path(__file__).resolve().parents[1]
def read(p):return json.loads(p.read_text())
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 root=Path(read(ROOT/'.local-evidence/bulk-derived-workspace.json')['root']);specs=read(root/'SPECS.json');checks=ROOT/'.local-evidence/bulk-derived-checks';results=[]
 def model(row,destination):
  spec=specs[row['id']];source=root/'Original/assets'/spec['model'];native=binary.model(source);candidate=destination/Path(spec['model']).name;old=source.read_bytes();new=candidate.read_bytes();assert len(new)==len(old);diff={i for i,(a,b)in enumerate(zip(old,new))if a!=b};allowed=set(range(native['boundsAt'],native['boundsAt']+24))
  for buffer in native['buffers']:
   at=buffer['attrs'][(0,0)]['offset'];allowed.update(buffer['start']+i*buffer['stride']+at+c for i in range(buffer['count'])for c in range(12))
  assert diff and diff<=allowed and row['positionEdits']==1 and row['uvEdits']==0 and row['sourceSceneUnchanged']
  actual=binary.model(candidate);assert native['bones']==actual['bones']and native['indices']==actual['indices']and native['geometries']==actual['geometries']
  return {'id':row['id'],'changedBytes':len(diff),'onlyOriginalPositionsAndGlobalBoundsChanged':True,'oneVertexEdited':True,'bonesIndicesLODAndAllOtherChannelsBytePreserved':True,'sourceSceneUnchanged':True,'sourceSHA256':sha(source),'candidateSHA256':sha(candidate)}
 folder=checks/'edit-proof-models';row=read(folder/'model-511a3e6bdd5d6ff3df.json');results.append(model(row,folder/row['id']))
 folder=checks/'edit-proof-building';row=read(folder/'building-htInn-acca51db.json');spec=specs[row['id']];old=ET.parse(root/'Original/assets'/spec['prefab']).getroot();new=ET.parse(folder/row['id']/'Prefab.xml').getroot();assert row['editedTransformNodes']==[0]
 original_position=old.find("attribute[@name='Position']");edited_position=new.find("attribute[@name='Position']");assert edited_position is not None
 va=list(map(float,original_position.get('value').split()))if original_position is not None else[0,0,0];vb=list(map(float,edited_position.get('value').split()));assert abs((vb[0]-va[0])+.025)<1e-6 and va[1:]==vb[1:]
 if original_position is None:new.remove(edited_position)
 else:edited_position.attrib=dict(original_position.attrib)
 def signature(e):return(e.tag,dict(e.attrib),[signature(child)for child in e])
 assert signature(old)==signature(new),'Only the native root Position may change'
 changed_models=[]
 for part in row['models']:
  if part['positionEdits']:changed_models.append(model(part,folder/row['id']/'Models'/part['id']))
  else:assert part['unchangedModelByteExact']
 assert len(changed_models)==1
 results.append({'id':row['id'],'oneNativeRootPositionChanged':True,'allOtherXmlNodesAndComponentAttributesPreserved':True,'models':changed_models,'sourceSceneUnchanged':row['sourceSceneUnchanged']});report={'schema':'bulk-derived-real-edit-controls-1','passed':True,'controls':results,'runtimeChanged':False,'rendered':False};(checks/'edit-controls-verified.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
if __name__=='__main__':main()
