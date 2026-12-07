#!/usr/bin/env python3
"""Prepare (never run) a source-V5 original GPU comparison sandbox.
Uses exact recovered official IBL. Native decoder/GPU compatibility is untested.
"""
import argparse,json,hashlib,subprocess,tempfile,shutil
from pathlib import Path
from legacy_reference_capture import ROOT,sha

def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--variant',choices=('default','windows'),default='default');p.add_argument('--output',type=Path);a=p.parse_args()
 root=a.output or Path(tempfile.mkdtemp(prefix='legacy-reference-v5-'+a.variant+'-',dir=ROOT/'.local-evidence'));root.mkdir(parents=True,exist_ok=True);assert not(root/'scripts').exists(),'Fresh sandbox required'
 subprocess.run(['python3',str(ROOT/'Tools/delivery_prepare_visual_ibl.py')],check=True)
 staged=ROOT/'.local-evidence/visual-ibl-staging';proof=json.loads((staged/'provenance.json').read_text());row=next(r for r in proof['resources']if r['platform']==a.variant)
 scripts=root/'scripts';scripts.mkdir();source=ROOT.parent/'LegacyPrivate/LegacyPublish';(scripts/'scheme1').symlink_to(source/'scripts/scheme1',target_is_directory=True)
 assets=root/'assets';assets.mkdir()
 for child in(source/'assets').iterdir():
  assert child.name!='Cube','Unexpected project Cube override';(assets/child.name).symlink_to(child,target_is_directory=child.is_dir())
 day=assets/'Cube/Day';day.mkdir(parents=True);shutil.copyfile(staged/('OriginalDaySpecular.'+a.variant+'.ktx.bytes'),day/'DaySpecularHDR_QualityLow.dds');assert sha(day/'DaySpecularHDR_QualityLow.dds')==row['sha256']
 xml=staged/'DaySpecularHDR_QualityLow.xml';assert sha(xml)=='a2ca1c5a3b02827696bc4c730a65934568e50ff0f25fdf195b2bb1bbba4d92fd';shutil.copyfile(xml,day/'DaySpecularHDR_QualityLow.xml')
 catalog=json.loads((ROOT/'.local-fixtures/runtime-catalog.json').read_text());actor=catalog['actors']['byBuilding']['htButchers'];clip=catalog['production']['htButchers']['clips']['portion_meat'];script=(ROOT/'Tools/legacy_reference_scene.lua').read_text()
 start=script.index(" local zone=scene:CreateChild('ReferenceZone'");end=script.index(" local body=scene:CreateChild",start)
 script=script[:start]+" local zone,sun=require('scheme1.VisualQuality').Create(scene)\n print('LEGACY_V5_IBL_EXPLICIT',cache:GetResource('TextureCube','Cube/Day/DaySpecularHDR_QualityLow.dds')~=nil)\n"+script[end:]
 script=script.replace('__MODEL__',json.dumps(actor['model'])).replace('__MATERIALS__','{'+','.join(map(json.dumps,actor['materials']))+'}').replace('__ANIMATION__',json.dumps(clip['file'])).replace('__SOURCE_TIME__',str(clip['duration']*.5));(scripts/'main.lua').write_text(script);(root/'capture').mkdir()
 report={'schema':'legacy-v5-reference-sandbox-1','sourceQualityCreateReused':True,'iblVariant':a.variant,'iblSHA256':row['sha256'],'sandbox':str(root.relative_to(ROOT)),'gpuLaunched':False,'nativeTextureDecodeVerified':False,'pngVerified':False,'directFramebuffer':True,'sceneSurfaceGammaNotIncluded':True,'startRuntimeRequiresRootGPUWindow':True};(root/'preparation.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
if __name__=='__main__':main()
