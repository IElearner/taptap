#!/usr/bin/env python3
"""Explicit fresh CPU graph regeneration in isolation; default only validates inputs.
No Assets writes, GPU, downloads or adopted-file overwrite. Can take minutes.
"""
import argparse,hashlib,json,os,shutil,subprocess,sys,tempfile
from pathlib import Path
from swine_room_bundle import validated_manifest
ROOT=Path(__file__).resolve().parents[1]
STEPS=('gameplay_swine_curved_edges.py','gameplay_swine_convex.py','gameplay_swine_static_convex.py','gameplay_swine_local_refine.py','gameplay_swine_worker_hull.py','gameplay_swine_worker_patch_hull.py','gameplay_swine_worker_graph.py','gameplay_swine_worker_contact_plan.py')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--prepare',action='store_true');p.add_argument('--output',type=Path,default=ROOT/'.local-fixtures/swine-cooperative-rebuild');a=p.parse_args();m=validated_manifest(ROOT)
 if not a.prepare:print(json.dumps({'validated':True,'steps':list(STEPS),'graphSHA256':m['dataSHA256'],'cooperativeSHA256':m['moduleSHA256']['Tools/swine_cooperative_data.lua'],'preparationPerformed':False}));return
 import numpy,scipy
 if [numpy.__version__,scipy.__version__]!=m['producerEnvironment']['numpyScipy']:raise ValueError('Use the pinned project numeric environment; package versions differ')
 destination=a.output.resolve()
 if destination.is_relative_to(ROOT/'Tools')or destination.is_relative_to(ROOT/'UnityProject'):raise ValueError('Only separate review output is allowed')
 if destination.exists()and any(destination.iterdir()):raise ValueError('Use a new empty review output directory')
 destination.mkdir(parents=True,exist_ok=True)
 with tempfile.TemporaryDirectory(prefix='swine-rebuild-',dir=ROOT/'.local-evidence')as temp:
  parent=Path(temp);game=parent/'Game';(game/'Tools').mkdir(parents=True);(game/'.local-fixtures').mkdir();(game/'Docs/validation').mkdir(parents=True)
  (parent/'LegacyPrivate').symlink_to(ROOT.parent/'LegacyPrivate',target_is_directory=True)
  for name in m['producerCodeSHA256']:
   target=game/name;target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(ROOT/name,target)
  shutil.copyfile(ROOT/'Tools/swine_navigation_original_data.lua',game/'Tools/swine_navigation_data.lua')
  shutil.copyfile(ROOT/'Tools/swine_navigation_manifest.json',game/'Tools/swine_navigation_manifest.json')
  native=game/'.local-fixtures/swine-convex-staging';native.mkdir()
  subprocess.run(['clang','-O3','-std=c++17','-dynamiclib','-fPIC',str(game/'Tools/gameplay_swine_gjk.cpp'),'-o',str(native/'libswine_gjk.dylib')],check=True)
  env=os.environ.copy();env['PYTHONHASHSEED']='0'
  env['PYTHONPATH']=str(game/'ArtSource/Maintained/DerivedEditable/maintenance-tools')
  for i,name in enumerate(STEPS):
   with(destination/(str(i+1)+'-'+Path(name).stem+'.log')).open('w')as log:subprocess.run([sys.executable,str(game/'Tools'/name)],cwd=game,env=env,stdout=log,stderr=subprocess.STDOUT,check=True)
  produced={'swine_navigation_data.lua':game/'.local-fixtures/swine-worker-staging/worker-safe-data.lua','swine_cooperative_data.lua':game/'.local-fixtures/swine-worker-contact-cooperative-staging/cooperative-data.lua'}
  for name,source in produced.items():
   shutil.copyfile(source,destination/name)
   if sha(source)!=m['moduleSHA256']['Tools/'+name]:raise ValueError('Fresh graph differs; inspect isolated review output, do not promote: '+name)
  (destination/'reproduction.json').write_text(json.dumps({'passed':True,'adoptedSourceChanged':False,'freshGeometryCaches':True,'outputs':{n:sha(p)for n,p in produced.items()}},indent=2)+'\n')
 print('SWINE_COOPERATIVE_REPRODUCED',destination)
if __name__=='__main__':main()
