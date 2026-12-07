#!/usr/bin/env python3
"""Isolate current public working files; no .git/config/hooks/credentials copy.

The source repository, ignored assets and running Unity are never modified.
Only explicit runtime source/assets and the JSON test adapter are read by the
existing generators through sibling links to the verified original handoff.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime,timezone
from delivery_audit import ROOT,audit,sha,file_names,git,GENERATED
from delivery_inputs import RESOURCE_NAMES,ignored_probes


def run_isolated(output,prepare,source_package=False):
 preflight=audit()
 if not preflight['preflightPassed']:
  output.parent.mkdir(parents=True,exist_ok=True);output.write_text(json.dumps({'preflight':preflight,'prepared':False},ensure_ascii=False,indent=2)+'\n')
  print('Isolation blocked by preflight: '+', '.join(preflight['blockers']));return 1
 tracked=set(file_names('ls-files','-z'))
 public=sorted(tracked|set(file_names('ls-files','--others','--exclude-standard','-z')))
 generated_resources={'UnityProject/Assets/Game/Resources/'+n for n in RESOURCE_NAMES}
 files=[n for n in public if n not in generated_resources and not any(n.startswith(p) for p in GENERATED) and (ROOT/n).is_file()]
 (ROOT/'.local-evidence').mkdir(exist_ok=True)
 parent=Path(tempfile.mkdtemp(prefix='FrozenInputRebuild-'if source_package else'delivery-isolated-',dir=ROOT.parent if source_package else ROOT/'.local-evidence'));game=parent/'Game';game.mkdir()
 if not source_package:
  private=parent/'LegacyPrivate';private.mkdir();(private/'LegacyPublish').symlink_to(ROOT.parent/'LegacyPrivate/LegacyPublish',target_is_directory=True)
  backup=private/'BackupBundle';backup.mkdir();(backup/'LegacySource').symlink_to(ROOT.parent/'LegacyPrivate/BackupBundle/LegacySource',target_is_directory=True)
  (backup/'TRANSFER_MANIFEST.json').symlink_to(ROOT.parent/'LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json')
 else:assert(ROOT/'RebuildSource/FrozenRuntime/manifest.json').is_file(),'Build reviewed frozen input pack first'
 toolchain=parent/'Toolchain';toolchain.mkdir();(toolchain/'bin').symlink_to(ROOT.parent/'Toolchain/bin',target_is_directory=True)
 hashes={}
 for name in files:
  source=ROOT/name
  if source.is_symlink():raise RuntimeError('Public file symlink requires explicit review: '+name)
  target=game/name;target.parent.mkdir(parents=True,exist_ok=True)
  before=sha(source);shutil.copyfile(source,target)
  if sha(source)!=before or sha(target)!=before:raise RuntimeError('Working file changed while copying: '+name)
  hashes[name]=before
 lfs=ROOT.parent/'Toolchain/bin/git-lfs'
 entries=json.loads(subprocess.check_output([str(lfs),'ls-files','--json'],cwd=ROOT,text=True))['files']
 probes=ignored_probes();ignored=subprocess.run(['git','check-ignore','--stdin'],input='\n'.join(probes)+'\n',cwd=ROOT,text=True,capture_output=True).stdout.splitlines()
 context={'head':git('rev-parse','HEAD').strip(),'tracked':sorted(tracked&set(files)),'files':files,'lfsEntries':entries,'ignoredProbes':ignored,'inputHashes':hashes}
 context_file=game/'.delivery-snapshot-context.json';context_file.write_text(json.dumps(context,ensure_ascii=False,indent=2)+'\n')
 env=os.environ.copy();env['DELIVERY_SNAPSHOT_CONTEXT']=str(context_file)
 command=[sys.executable,'Tools/delivery_prepare.py','--output','Docs/validation/delivery-isolated-preparation.json']+(['--prepare']if prepare else[])
 if source_package:
  profile=parent/'deny-external-originals.sb';profile.write_text('(version 1)\n(allow default)\n'+''.join('(deny file-read* (subpath '+json.dumps(str(path))+'))\n'for path in [ROOT,ROOT.parent/'LegacyPrivate',ROOT.parent/'Handoff']))
  command=['/usr/bin/sandbox-exec','-f',str(profile),*command]
 print('Preparing isolated current working-file snapshot; original Assets and engines untouched.',flush=True)
 result=subprocess.run(command,cwd=game,env=env)
 child=game/'Docs/validation/delivery-isolated-preparation.json'
 report=json.loads(child.read_text()) if child.is_file() else {'prepared':False,'failure':'isolated child produced no preparation report'}
 report['snapshot']={'createdAt':datetime.now(timezone.utc).isoformat(),'directory':os.path.relpath(game,ROOT),'head':context['head'],
                     'workingFiles':len(files),'inputHashes':hashes,'gitMetadataCopied':False,'credentialsCopied':False,
                     'generatedInputsCopied':False,'sourceAssetsModified':False,'currentUncommittedChangesIncluded':True,
                     'restoredOnlyFromBundledFrozenSource':source_package,'OSDeniedExternalOriginals':source_package,'scope':'Current materialized working-file snapshot; not a final committed clean checkout.'}
 report['isolatedExitCode']=result.returncode
 output.parent.mkdir(parents=True,exist_ok=True);output.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
 if prepare and (game/'Docs/validation/delivery-ready-inputs.json').is_file():
  shutil.copyfile(game/'Docs/validation/delivery-ready-inputs.json',ROOT/'Docs/validation/delivery-ready-inputs.json')
 print('Isolated preparation '+('passed.' if result.returncode==0 else 'failed; inspect its local evidence logs.'))
 return result.returncode
