#!/usr/bin/env python3
"""Exact original near meadow forms, material shaders and texture closure.
No Unity/GPU. Default emits local fixtures; --stage writes generated inputs only.
"""
import argparse,json,shutil
from pathlib import Path
import xml.etree.ElementTree as ET
from delivery_audit import ROOT,sha
p=argparse.ArgumentParser();p.add_argument('--stage',action='store_true');p.add_argument('--staging',type=Path);a=p.parse_args()
source=ROOT.parent/'LegacyPrivate/LegacyPublish/assets';frozen=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files'];forms=json.loads((source/'river-meadow-v2/forms.json').read_text());pending=['river-meadow-v2/forms.json','scheme1/environment/MeadowTufts.xml','river-meadow-v2/MeadowPlants.xml',*forms['materials']];files={};materials={};texts={}
while pending:
 name=pending.pop()
 if name in files:continue
 path=source/name;expected=frozen['LegacyPublish/assets/'+name];assert path.is_file()and sha(path)==expected['sha256'],'Missing/different original meadow input '+name;files[name]=dict(expected)
 if path.suffix=='.shader':files[name]['stagedPath']=name+'.source.txt'
 if path.suffix in('.json','.xml','.shader'):texts[name]=path.read_text()
 if path.suffix=='.xml':
  xml=ET.parse(path).getroot();files[name]['xmlTag']=xml.tag
  if xml.tag=='material':materials[name]=True
  for node in xml.iter():
   if node.tag=='texture'and node.get('name'):pending.append(node.get('name'))
   if node.tag=='surfacetexture'and node.get('texture'):pending.append(node.get('texture'))
   if node.tag=='surfaceshader'and node.get('name'):pending.append(node.get('name'))
 elif path.suffix.lower()in('.png','.jpg','.tga')and path.with_suffix('.xml').is_file():pending.append(path.with_suffix('.xml').relative_to(source).as_posix())
data={'files':files,'materials':materials,'textFiles':texts};manifest={'schema':'merchant-knights-near-meadow-1','files':files,'forms':len(forms['forms']),'materials':list(materials),'sourceModules':['scheme1.MeadowTufts','scheme1.RiverMeadow','scheme1.RiverMeadowPlan'],'customShaders':{'scheme1/environment/MeadowTufts.xml':'MerchantKnights/OriginalMeadowTufts','river-meadow-v2/MeadowPlants.xml':'MerchantKnights/OriginalMeadowPlants'}}
fixture=ROOT/'.local-fixtures';fixture.mkdir(exist_ok=True);(fixture/'meadow-data.json').write_text(json.dumps(data,separators=(',',':'))+'\n');(fixture/'meadow-assets.json').write_text(json.dumps(manifest,indent=2)+'\n')
target=ROOT/'UnityProject/Assets/Game'if a.stage else a.staging
if target:
 for name,row in files.items():
  stagedName=row.get('stagedPath',name)
  if stagedName!=name:assert not(target/'Imported/Legacy'/name).exists(),'Unsafe original shader still has Unity shader extension; move to '+stagedName
  dest=target/'Imported/Legacy'/stagedName;dest.parent.mkdir(parents=True,exist_ok=True)
  if dest.exists():assert sha(dest)==row['sha256'],'Staged original meadow differs '+name
  else:shutil.copyfile(source/name,dest)
 (target/'Resources').mkdir(parents=True,exist_ok=True);(target/'Imported').mkdir(exist_ok=True);shutil.copyfile(fixture/'meadow-assets.json',target/'Imported/meadow-assets.json');shutil.copyfile(fixture/'meadow-data.json',target/'Resources/LegacyMeadowData.json');shutil.copyfile(ROOT/'Tools/meadow_recording.lua',target/'Resources/LegacyMeadow.lua.txt')
print('Original meadow:',len(forms['forms']),'authored forms,',len(materials),'materials,',len(files),'verified inputs; stage',a.stage,'staging',str(a.staging)if a.staging else None)
