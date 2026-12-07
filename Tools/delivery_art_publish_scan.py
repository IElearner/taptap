"""Blender-side publication heuristic: emit file/type only, never values."""
import bpy,json,re,sys
from pathlib import Path
root=Path(sys.argv[sys.argv.index('--')+1]).resolve();output=Path(sys.argv[-1]);manifest=json.loads((root/'MAINTENANCE_MANIFEST.json').read_text());results=[]
patterns={'private-key':re.compile(r'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),'credential-token':re.compile(r'(?:gh[pousr]_[A-Za-z0-9]{30,}|(?<![A-Za-z])sk-(?:proj-)?[A-Za-z0-9_-]{30,})'),'signed-url':re.compile(r'https?://\S+[?&](?:token|signature|api_key|X-Amz-Signature)=',re.I),'marked-private-chapter':re.compile(r'私密设计章节|不可公开章节|CONFIDENTIAL DESIGN CHAPTER',re.I)}
for row in manifest['sources']:
 bpy.ops.wm.open_mainfile(filepath=str(root/row['source']),load_ui=False,use_scripts=False);findings=set();strings=0
 def inspect(value,depth=0):
  global strings
  if depth>8:return
  if isinstance(value,str):
   strings+=1
   for kind,pattern in patterns.items():
    if pattern.search(value):findings.add(kind)
  elif hasattr(value,'items'):
   for k,v in value.items():inspect(k,depth+1);inspect(v,depth+1)
  elif isinstance(value,(list,tuple)):
   for v in value:inspect(v,depth+1)
 for group in ('objects','scenes','meshes','armatures','materials','actions','images','worlds'):
  for block in getattr(bpy.data,group):
   for key in block.keys():inspect(key);inspect(block[key])
 for text in bpy.data.texts:inspect(text.as_string())
 for obj in bpy.data.objects:
  if obj.type=='FONT':inspect(obj.data.body)
  if obj.type=='ARMATURE':
   for bone in obj.data.bones:
    for key in bone.keys():inspect(key);inspect(bone[key])
 results.append({'file':row['source'],'types':sorted(findings),'stringsInspected':strings})
output.write_text(json.dumps({'schema':'delivery-art-blend-publication-scan-1','files':results,'passed':all(not r['types']for r in results),'limits':'Heuristic text blocks, ID properties and FONT text; not a license assignment or exhaustive steganographic scan','rendered':False,'saved':False},indent=2)+'\n')
print('PUBLICATION_BLEND_SCAN',len(results),sum(bool(r['types'])for r in results))
