#!/usr/bin/env python3
"""Package the authorized display-only contact modules without host file access."""
from pathlib import Path
import hashlib,json
MODULES=('swine_navigation_data','swine_navigation','swine_contact')
def compose(root):
 root=Path(root);parts=[]
 manifest=json.loads((root/'Tools/swine_navigation_manifest.json').read_text())
 assets=root.parent/'LegacyPrivate/LegacyPublish/assets'
 for relative,expected in manifest['sourceSHA256'].items():
  assert hashlib.sha256((assets/relative).read_bytes()).hexdigest()==expected, 'Swine source geometry changed: '+relative
 assert hashlib.sha256((root/'Tools/swine_navigation_data.lua').read_bytes()).hexdigest()==manifest['dataSHA256'], 'Swine navigation data differs from validated manifest'
 for name in MODULES:
  source=(root/'Tools'/(name+'.lua')).read_text()
  parts.append("package.preload['Tools."+name+"']=function(...)\n"+source+"\nend\n")
 parts.append((root/'Tools/room_recording.lua').read_text());return ''.join(parts)
