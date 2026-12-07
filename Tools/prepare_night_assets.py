#!/usr/bin/env python3
"""Original rain resource and inn's exact existing index streams. No Unity/GPU."""
import argparse,json,struct,shutil,subprocess
from pathlib import Path
import xml.etree.ElementTree as ET
from delivery_audit import ROOT,sha
p=argparse.ArgumentParser();p.add_argument('--stage',action='store_true');a=p.parse_args()
source=ROOT.parent/'LegacyPrivate/LegacyPublish/assets';freeze=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
path='scheme1-v5/buildings/htInn/Meshes/FlameLantern.mdl';raw=(source/path).read_bytes();assert sha(source/path)==freeze['LegacyPublish/assets/'+path]['sha256'];assert raw[:4]==b'UMD2';at=4

def take(fmt):
 global at
 value=struct.unpack_from('<'+fmt,raw,at);at+=struct.calcsize('<'+fmt);return value[0]if len(value)==1 else value
vertices=[]
for _ in range(take('I')):
 count,n=take('2I');elements=[take('I')for _ in range(n)];stride=sum((4,4,8,12,16,4,4)[x&255]for x in elements);take('2I');vertices.append({'count':count,'stride':stride});at+=count*stride
indices=[];widths=[]
for _ in range(take('I')):
 count,width=take('2I');assert width in(2,4);widths.append(width);indices.append(list(struct.unpack_from('<'+('H'if width==2 else'I')*count,raw,at)));at+=count*width
geometries=[]
for _ in range(take('I')):
 mapping=take('I');at+=mapping*4;lods=[]
 for _ in range(take('I')):
  distance,primitive,vb,ib,first,count=take('f5I');lods.append(dict(distance=distance,primitiveType=primitive,vb=vb,ib=ib,indexStart=first,indexCount=count))
 geometries.append(lods)
assert take('I')==0 and take('I')==0 # no morphs, no skeleton on this static model
bounds=list(take('6f'));remaining=raw[at:];center=[(bounds[i]+bounds[i+3])*.5 for i in range(3)]
# Geometry centers are optional original trailing metadata: count followed by Vec3.
if len(remaining)==16 and struct.unpack_from('<I',remaining)[0]==1:center=list(struct.unpack_from('<3f',remaining,4))
g=geometries[0][0];assert len(geometries)==1 and g['indexCount']==180 and widths[g['ib']]==2
active=indices[g['ib']][g['indexStart']:g['indexStart']+g['indexCount']]
inn={**g,'indices':indices[g['ib']],'indexSize':widths[g['ib']],'vertexStart':min(active),'vertexCount':max(active)-min(active)+1,'numVertexBuffers':1,'bounds':bounds,'center':center,'source':path,'sourceSHA256':sha(source/path),'modelKey':'@OriginalNight/InnLantern'}
exteriors=json.loads((ROOT/'.local-fixtures/runtime-catalog.json').read_text())['exteriors']
records={};materials={};pending=['environment-atmosphere-v1/ValleyRain.xml','environment-atmosphere-v1/ValleyRain.shader',path]
for exterior in exteriors.values():pending.extend(exterior.get('materials',[]))
while pending:
 name=pending.pop()
 if name in records:continue
 expected=freeze['LegacyPublish/assets/'+name];assert sha(source/name)==expected['sha256'];records[name]=dict(expected)
 if name.endswith('.shader'):records[name]['stagedPath']=name+'.source.txt'
 if name.endswith('.xml'):
  xml=ET.parse(source/name).getroot();records[name]['xmlTag']=xml.tag
  if xml.tag=='material':materials[name]=True
  for node in xml.iter('texture'):
   if node.get('name'):pending.append(node.get('name'))
 elif(source/name).suffix.lower()in('.png','.jpg','.tga')and(source/name).with_suffix('.xml').is_file():pending.append((source/name).with_suffix('.xml').relative_to(source).as_posix())
fixture=ROOT/'.local-fixtures';fixture.mkdir(exist_ok=True)
presetFile=fixture/'night-engine-preset.xml'
pak=Path.home()/'.taptap-maker/runtime/runtime-86a0ccb4-9484-40dc-981f-28218dd82eee/Autoload/Res.pak'
extraction=json.loads(subprocess.check_output([str(ROOT.parent/'Toolchain/bin/node'),str(ROOT/'Tools/night_engine_preset.mjs'),str(pak),str(presetFile)],text=True))
presetXML=ET.parse(presetFile).getroot()
zone=presetXML.find("component[@type='Zone']");sun=presetXML.find("node/component[@type='Light']")
preset={'xml':presetFile.read_text(),'zone':{x.get('name'):x.get('value')for x in zone.findall('attribute')},'sun':{x.get('name'):x.get('value')for x in sun.findall('attribute')},'extraction':extraction}

(fixture/'night-data.json').write_text(json.dumps({'inn':inn,'materials':materials,'preset':preset,'exteriors':exteriors},separators=(',',':'))+'\n')
variant=json.loads(subprocess.check_output([str(ROOT.parent/'Toolchain/bin/lua'),str(ROOT/'Tools/export_night_variant.lua')],cwd=ROOT,text=True));inn['recordedVariant']=variant
(fixture/'night-data.json').write_text(json.dumps({'inn':inn,'materials':materials,'preset':preset,'exteriors':exteriors},separators=(',',':'))+'\n')
(fixture/'night-assets.json').write_text(json.dumps({'schema':'merchant-knights-source-night-1','files':records,'inn':inn},indent=2)+'\n')
if a.stage:
 for name,row in records.items():
  stagedName=row.get('stagedPath',name)
  if stagedName!=name:assert not(ROOT/'UnityProject/Assets/Game/Imported/Legacy'/name).exists(),'Unsafe original shader still has Unity shader extension; move to '+stagedName
  dest=ROOT/'UnityProject/Assets/Game/Imported/Legacy'/stagedName;dest.parent.mkdir(parents=True,exist_ok=True)
  if dest.exists():assert sha(dest)==row['sha256']
  else:shutil.copyfile(source/name,dest)
 shutil.copyfile(fixture/'night-assets.json',ROOT/'UnityProject/Assets/Game/Imported/night-assets.json')
 resources=ROOT/'UnityProject/Assets/Game/Resources';shutil.copyfile(fixture/'night-data.json',resources/'LegacyNightData.json')
 for sourceName,targetName in [('night_model_recording.lua','LegacyNightModels.lua.txt'),('night_quality_recording.lua','LegacyNightQuality.lua.txt'),('night_recording.lua','LegacyNight.lua.txt')]:shutil.copyfile(ROOT/'Tools'/sourceName,resources/targetName)
print('Original night resources:',len(records),'frozen files; inn original',inn['indexCount'],'indices, bounds',bounds,'staged',a.stage)
