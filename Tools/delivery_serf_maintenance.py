#!/usr/bin/env python3
"""Isolated Blender 5.1 reopen and original UANI reader/writer roundtrip.

Does not modify source scenes, adopted outputs, ArtSource or Unity. No network.
"""
import argparse
import sys
if sys.flags.optimize:raise RuntimeError("Do not disable integrity assertions with Python optimization.")
from datetime import datetime,timezone
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from delivery_audit import ROOT,sha

SOURCE=ROOT.parent/'LegacyPrivate/BackupBundle/LegacySource'
ASSETS=ROOT.parent/'LegacyPrivate/LegacyPublish/assets'
SOURCE_NAME='docs/recovery/serf-dining-grip-v1/authoring/utSerf-dine-final.blend'

def main():
 p=argparse.ArgumentParser(description=__doc__)
 p.add_argument('--blender',type=Path,default=Path.home()/'Applications/Blender 5.1.app/Contents/MacOS/Blender')
 args=p.parse_args();version=subprocess.check_output([str(args.blender),'--version'],text=True).splitlines()[0]
 if version!='Blender 5.1.2':raise SystemExit('Pinned Blender 5.1.2 required; Toolchain/bin currently points to 4.5.')
 evidence=ROOT/'.local-evidence';evidence.mkdir(exist_ok=True)
 sandbox=Path(tempfile.mkdtemp(prefix='delivery-serf-',dir=evidence))
 transfer=json.loads((ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json').read_text())['files']
 records=[]
 def copy(base,name,prefix,target=None):
  original=base/name;expected=transfer[prefix+'/'+name]['sha256'];digest=sha(original)
  if digest!=expected:raise SystemExit('Original differs: '+name)
  dst=sandbox/(target or name);dst.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(original,dst)
  records.append(dict(source=prefix+'/'+name,target=dst.relative_to(sandbox).as_posix(),sha256=digest))
 copy(SOURCE,SOURCE_NAME,'LegacySource')
 catalog=ROOT/'.local-fixtures/runtime-catalog.json';c=json.loads(catalog.read_text());clip=c['actors']['mobile']['utSerf']['clips']['dine_repaired']
 assert clip['authoringBlend']==SOURCE_NAME and clip['fullBody'] and clip['duration']==6
 (sandbox/'selected-clip.json').write_text(json.dumps(clip,indent=2)+'\n')
 inputs={clip['file'],'tripo-cast-v1/utSerf/utSerf.mdl'}|{r['model'] for r in clip['frames']}
 for name in sorted(inputs):copy(ASSETS,name,'LegacyPublish/assets','assets/'+name)
 helper='docs/recovery/early-playtest-v1/actor-motion/native_rig.py'
 support=ROOT.parent/'Handoff/reference/authoring-support'
 handoff=json.loads((ROOT.parent/'Handoff/manifests/handoff-files.json').read_text())['files']
 assert sha(support/helper)==handoff['reference/authoring-support/'+helper]
 dst=sandbox/helper;dst.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(support/helper,dst)
 helper_hash=sha(dst)
 def blender(script,*parameters):
  command=[str(args.blender),'--background','--factory-startup','--disable-autoexec','--python-exit-code','9',str(sandbox/SOURCE_NAME),'--python',str(ROOT/script),'--',*map(str,parameters)]
  with (sandbox/(Path(script).stem+'.log')).open('w') as log:
   subprocess.run(command,cwd=sandbox,env={k:v for k,v in os.environ.items() if not k.startswith(('DINING_','DINER_'))},check=True,stdout=log,stderr=subprocess.STDOUT)
 initial=sandbox/'initial-open.json';blender('Tools/delivery_blend_inspect.py',initial,sandbox)
 initial_data=json.loads(initial.read_text());image_inputs=set()
 for image in initial_data['images']:
  if image['packed']:continue
  path=image['path']
  if not path.startswith('//'):raise SystemExit('Unmapped absolute image dependency: '+image['name'])
  resolved=(sandbox/SOURCE_NAME).parent/path[2:]
  resolved=resolved.resolve()
  if not resolved.is_relative_to(sandbox/'assets'):raise SystemExit('Image dependency escapes isolated assets: '+image['name'])
  relative=resolved.relative_to(sandbox/'assets').as_posix();image_inputs.add(relative)
 for name in sorted(image_inputs):copy(ASSETS,name,'LegacyPublish/assets','assets/'+name)
 final=sandbox/'resolved-open.json';blender('Tools/delivery_blend_inspect.py',final,sandbox)
 opened=json.loads(final.read_text());assert not opened['unresolvedImages'] and not opened['libraries']
 blender('Tools/delivery_serf_pose.py',sandbox)
 numeric=ROOT.parent/'Toolchain/numeric-oracle/bin/python'
 with (sandbox/'roundtrip.log').open('w') as log:
  subprocess.run([str(numeric),str(ROOT/'Tools/delivery_serf_compare.py'),str(sandbox)],check=True,stdout=log,stderr=subprocess.STDOUT)
 result=json.loads((sandbox/'roundtrip-result.json').read_text())
 original_unchanged=all(sha((SOURCE if r['source'].startswith('LegacySource/') else ASSETS)/r['source'].split('/',1 if r['source'].startswith('LegacySource/') else 2)[-1])==r['sha256'] for r in records)
 # Source and isolated scene remain byte-identical after every Blender open.
 assert original_unchanged and sha(sandbox/SOURCE_NAME)==sha(SOURCE/SOURCE_NAME)
 tools=['delivery_blend_inspect.py','delivery_serf_pose.py','delivery_serf_compare.py','delivery_serf_offline.py']
 manifest_files=[]
 for row in records:
  target=sandbox/row['target']
  manifest_files.append(dict(target=row['target'],sha256=sha(target),bytes=target.stat().st_size))
 manifest_files += [dict(target=helper,sha256=helper_hash,bytes=(sandbox/helper).stat().st_size),
                    dict(target='selected-clip.json',sha256=sha(sandbox/'selected-clip.json'),bytes=(sandbox/'selected-clip.json').stat().st_size)]
 for name in tools:
  target=sandbox/'maintenance-tools'/name;target.parent.mkdir(exist_ok=True);shutil.copyfile(ROOT/'Tools'/name,target)
  manifest_files.append(dict(target='maintenance-tools/'+name,sha256=sha(target),bytes=target.stat().st_size))
 (sandbox/'MAINTENANCE_MANIFEST.json').write_text(json.dumps(dict(schema='merchant-knights-serf-maintenance-bundle-1',blend=SOURCE_NAME,files=manifest_files,wholeGameComplete=False),indent=2)+'\n')
 report=dict(schema='merchant-knights-serf-maintenance-1',createdAt=datetime.now(timezone.utc).isoformat(),
             toolHashes={str(p.relative_to(ROOT)):sha(p) for p in [ROOT/'Tools/delivery_serf_maintenance.py',*[ROOT/'Tools'/name for name in tools]]},sandbox=sandbox.relative_to(ROOT).as_posix(),blender=version,
             sourceSHA256=sha(SOURCE/SOURCE_NAME),catalogSHA256=sha(catalog),nativeHelperSHA256=helper_hash,
             originalVerificationScript='docs/recovery/serf-dining-grip-v1/authoring/verify_release.py',
             historicalScriptGaps=['Original verify_release.py requires missing serf actions.json; selected frozen catalog record supplies the same adopted clip and hash.',
                                   'Bundled Blender Python lacks SciPy; reopened pose matrices are evaluated in Blender and compared/exported using the existing isolated numeric-oracle environment.',
                                   'author.py reconstructs a scene and is not used as a reopened-source exporter.'],
             initialMissingImageNames=initial_data['unresolvedImages'],finalOpen=opened,inputs=records,
             originalFilesUnchanged=original_unchanged,sourceSceneUnchanged=True,autoexecEnabled=False,
             maintenanceRoundtrip=result,unityLaunched=False,unityImportVerified=False,wholeGameCoverageComplete=False)
 (ROOT/'Docs/validation/delivery-serf-maintenance.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps(dict(passed=result['passed'],bytesIdentical=result['bytesIdentical'],sourceUnchanged=True,textureDependencies=len(image_inputs),unresolvedImages=opened['unresolvedImages'],sandbox=report['sandbox'])))

if __name__=='__main__':main()
