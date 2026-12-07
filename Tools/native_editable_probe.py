"""CPU check of a relocated derived package, or an isolated rejection fixture."""
import bpy
import hashlib
import json
import sys
from pathlib import Path
args=sys.argv[sys.argv.index('--')+1:];mode=args[0];root=Path(args[1]).resolve();output=Path(args[2]);rows=[]
if mode=='topology-negative':
 p=root/'Editable/tool-shears.blend';bpy.ops.wm.open_mainfile(filepath=str(p),load_ui=False,use_scripts=False);ob=next(o for o in bpy.data.objects if'source_vertex_buffer'in o);ob.data.vertices.add(1);ob.data.update();bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(p));output.write_text('isolated topology-change fixture created\n')
else:
 for p in sorted((root/'Editable').glob('*.blend')):
  before=hashlib.sha256(p.read_bytes()).hexdigest();bpy.ops.wm.open_mainfile(filepath=str(p),load_ui=False,use_scripts=False);assert bpy.context.scene['origin'].startswith('DERIVED_EDITABLE_FROM_VERIFIED_ORIGINAL_URHO');assert not bpy.data.libraries and not bpy.context.preferences.filepaths.use_scripts_auto_execute;images=[]
  for image in bpy.data.images:
   if not image.filepath:continue
   resolved=Path(bpy.path.abspath(image.filepath)).resolve();assert image.filepath.startswith('//')and resolved.is_relative_to(root)and resolved.is_file();images.append({'name':image.name,'relativePath':image.filepath,'insideMovedArchive':True,'exists':True})
  assert hashlib.sha256(p.read_bytes()).hexdigest()==before;rows.append({'id':p.stem,'derivedSceneSHA256':before,'originalAuthoringSourceRecovered':False,'images':images,'libraries':0,'sourceUnchanged':True})
 assert len(rows)==3;output.write_text(json.dumps({'schema':'derived-editable-relocation-open-1','scenes':rows,'allRelativeDependenciesResolved':True,'rendered':False,'sourceUnchanged':True},indent=2)+'\n');print('DERIVED_EDITABLE_REOPEN_PASS',len(rows))
