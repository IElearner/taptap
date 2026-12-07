"""CPU open every relocated editable scene; no LegacyPrivate/Unity dependency."""
import bpy
import hashlib
import json
import sys
import traceback
from pathlib import Path
args=sys.argv[sys.argv.index('--')+1:];root=Path(args[0]).resolve();report=Path(args[1]).resolve();specs=json.loads((root/'SPECS.json').read_text());rows=[]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
for identity,spec in sorted(specs.items()):
 folder='Buildings'if spec['kind']=='complete-original-prefab-assembly'else'Models';path=root/'Editable'/folder/(identity+'.blend');before=sha(path)
 try:
  bpy.ops.wm.open_mainfile(filepath=str(path),load_ui=False,use_scripts=False);assert bpy.context.scene['spec_id']==identity;assert not list(bpy.data.libraries),'Linked outside libraries are forbidden in independent package';images=[]
  for image in bpy.data.images:
   if image.source not in('FILE','TILED'):continue
   assert image.filepath.startswith('//'),'Absolute image path is not independently relocatable';resolved=Path(bpy.path.abspath(image.filepath)).resolve();assert resolved.is_relative_to(root)and resolved.is_file();images.append({'relative':resolved.relative_to(root).as_posix(),'sha256':sha(resolved)})
  assert sha(path)==before
  row={'id':identity,'passed':True,'images':len(images),'sceneSHA256':before,'origin':bpy.context.scene['origin'],'imagesAllInternal':True,'rendered':False}
 except Exception as error:row={'id':identity,'passed':False,'error':str(error),'traceback':traceback.format_exc()}
 rows.append(row);report.write_text(json.dumps({'passed':all(r['passed']for r in rows),'scenes':len(rows),'models':sum(specs[r['id']]['kind']!='complete-original-prefab-assembly'for r in rows),'buildings':sum(specs[r['id']]['kind']=='complete-original-prefab-assembly'for r in rows),'root':str(root),'rows':rows},indent=2)+'\n');print('DERIVED_RELOCATION',len(rows),identity,row['passed'],flush=True)
assert all(r['passed']for r in rows),'At least one relocated original-derived scene failed'
