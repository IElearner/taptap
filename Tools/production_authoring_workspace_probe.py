"""CPU-only reopen of relocated Editable workspaces; no backup or GPU calls."""
import bpy
import hashlib
import json
import sys
from pathlib import Path
args=sys.argv[sys.argv.index('--')+1:];base=Path(args[0]).resolve();output=Path(args[1]);expected=int(args[2])if len(args)>2 else 6;rows=[]
for folder in sorted(base.iterdir()):
 if not folder.is_dir():continue
 paths=list((folder/'Editable').glob('*.blend'));assert len(paths)==1
 path=paths[0];before=hashlib.sha256(path.read_bytes()).hexdigest();bpy.ops.wm.open_mainfile(filepath=str(path),load_ui=False,use_scripts=False)
 assert not bpy.context.preferences.filepaths.use_scripts_auto_execute and not bpy.data.libraries
 images=[]
 for image in bpy.data.images:
  if not image.filepath:continue
  resolved=Path(bpy.path.abspath(image.filepath)).resolve();inside=resolved.is_relative_to(folder)
  assert image.filepath.startswith('//') and inside and resolved.is_file(),image.filepath
  images.append({'name':image.name,'relativePath':image.filepath,'insideRelocatedWorkspace':True,'exists':True})
 assert hashlib.sha256(path.read_bytes()).hexdigest()==before
 rows.append({'sourceWorkspace':folder.name,'editableSHA256':before,'images':images,'linkedLibraries':0,'originalUnchanged':True})
assert len(rows)==expected
output.write_text(json.dumps({'schema':'production-editable-relocation-1','workspaces':rows,'sceneCount':expected,'allImagesRelativeAndInternal':True,'rendered':False,'saved':False},indent=2)+'\n')
print('PRODUCTION_EDITABLE_RELOCATION_PASS',len(rows))
