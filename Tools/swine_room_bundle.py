#!/usr/bin/env python3
"""Package validated display-only contact modules without host file access in Lua."""
from pathlib import Path,PurePosixPath
import hashlib,json,re
MODULES=('swine_navigation_data','swine_navigation_base','swine_navigation_factory','swine_cooperative_data','swine_navigation','swine_contact','swine_worker_contact_factory','swine_worker_contact')

def validated_manifest(root):
 root=Path(root);manifest=json.loads((root/'Tools/swine_navigation_manifest.json').read_text())
 assets=root.parent/'LegacyPrivate/LegacyPublish/assets'
 for relative,expected in manifest['sourceSHA256'].items():
  name=PurePosixPath(relative)
  if name.is_absolute()or '..'in name.parts or '\\'in relative:raise ValueError('Unsafe swine source geometry path')
  if not isinstance(expected,str)or not re.fullmatch('[0-9a-f]{64}',expected):raise ValueError('Invalid swine geometry SHA: '+relative)
  if hashlib.sha256((assets/relative).read_bytes()).hexdigest()!=expected:raise ValueError('Swine source geometry changed: '+relative)
 data=root/'Tools/swine_navigation_data.lua'
 if hashlib.sha256(data.read_bytes()).hexdigest()!=manifest['dataSHA256']:raise ValueError('Swine navigation data differs from validated manifest')
 # The independent low mesh has its own continuous envelope proof. Pin its
 # actual bytes, not only active.json's reference to an unverified file.
 active=json.loads((assets/'tripo-animals-v1/active.json').read_text())['pens']['pig']
 if manifest['sourceSHA256'].get(active['lodModel'])!=active['farModelSHA256']:raise ValueError('Swine far model is not explicitly pinned by validated manifest')
 if manifest.get('schema')=='swine-cooperative-display-adoption-2':
  for group in ('moduleSHA256','producerCodeSHA256','rebuildInputSHA256'):
   for name,expected in manifest[group].items():
    relative=PurePosixPath(name)
    if relative.is_absolute()or '..'in relative.parts or '\\'in name:raise ValueError('Unsafe swine maintained input path')
    if hashlib.sha256((root/name).read_bytes()).hexdigest()!=expected:raise ValueError('Swine '+group+' changed: '+name)
  floor=json.loads((root/manifest['supportSurface']['classificationFile']).read_text())
  if floor.get('component')!=322 or floor.get('sourceStructureSha256')not in manifest['sourceSHA256'].values():raise ValueError('Swine support-surface classification differs from original geometry')
 return manifest

def compose(root):
 root=Path(root);validated_manifest(root);parts=[]
 for name in MODULES:
  source=(root/'Tools'/(name+'.lua')).read_text()
  parts.append("package.preload['Tools."+name+"']=function(...)\n"+source+"\nend\n")
 parts.append((root/'Tools/room_recording.lua').read_text());return ''.join(parts)
