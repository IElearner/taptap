"""CPU-only Blender inspection of a manifest archive. Never save or render."""
import bpy,json,hashlib,re,sys,os
from pathlib import Path
args=sys.argv[sys.argv.index('--')+1:];root=Path(args[0]).resolve();output=Path(args[1]);manifest=json.loads((root/'MAINTENANCE_MANIFEST.json').read_text());allowed={r['target']:r for r in manifest['files']}
secret={'private-key':re.compile(rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),'credential-token':re.compile(rb'(?:gh[pousr]_[A-Za-z0-9]{30,}|sk-(?:proj-)?[A-Za-z0-9_-]{30,})')}
rows=[]
for record in manifest['files']:
 if not record['target'].endswith('.blend'):continue
 p=root/record['target'];before=hashlib.sha256(p.read_bytes()).hexdigest();bpy.ops.wm.open_mainfile(filepath=str(p),load_ui=False,use_scripts=False)
 images=[]
 for image in bpy.data.images:
  if not image.filepath:continue
  path=Path(bpy.path.abspath(image.filepath,library=image.library));inside=path.resolve().is_relative_to(root);mapped=None
  # Exact original tree suffix mapping only; no filename or appearance guess.
  normalized=image.filepath.replace('\\','/')
  for marker in ('/assets/','//assets/'):
   if marker in normalized:
    candidate='LegacySource/assets/'+normalized.split(marker,1)[1]
    if candidate in allowed:mapped=candidate;break
  if not mapped and normalized.startswith('//'):
   candidate=path.resolve().relative_to(root).as_posix()if inside else None
   if candidate in allowed:mapped=candidate
  packed=bool(image.packed_file)
  images.append({'name':image.name,'basename':Path(normalized).name,'declaredPath':normalized,'packed':packed,'insideArchive':inside,'exists':path.is_file(),'exactArchiveMapping':mapped,'source':image.source})
 libraries=[{'name':lib.name,'basename':Path(lib.filepath).name,'insideArchive':Path(bpy.path.abspath(lib.filepath)).resolve().is_relative_to(root)}for lib in bpy.data.libraries]
 texts=[];restricted=[]
 for text in bpy.data.texts:
  raw=text.as_string().encode();texts.append({'name':text.name,'bytes':len(raw),'sha256':hashlib.sha256(raw).hexdigest()})
  for kind,pattern in secret.items():
   if pattern.search(raw):restricted.append({'file':text.name,'type':kind})
 row={'source':record['target'],'sha256':before,'sourceUnchanged':hashlib.sha256(p.read_bytes()).hexdigest()==before,'objects':len(bpy.data.objects),'meshes':len(bpy.data.meshes),'armatures':sum(o.type=='ARMATURE'for o in bpy.data.objects),'actions':len(bpy.data.actions),'images':images,'libraries':libraries,'textBlocks':texts,'restrictedEvidence':restricted,'autoexec':bpy.context.preferences.filepaths.use_scripts_auto_execute,'saved':False,'rendered':False}
 rows.append(row);output.write_text(json.dumps({'schema':'delivery-art-batch-open-1','blender':bpy.app.version_string,'files':rows,'complete':False},ensure_ascii=False,indent=2)+'\n');print('ART_SOURCE_OPEN',len(rows),record['target'],flush=True)
output.write_text(json.dumps({'schema':'delivery-art-batch-open-1','blender':bpy.app.version_string,'files':rows,'complete':True,'saved':False,'rendered':False},ensure_ascii=False,indent=2)+'\n')
