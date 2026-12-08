#!/usr/bin/env python3
"""Read-only stables display-source binding; independent Lua TextAssets, not preload."""
from pathlib import Path,PurePosixPath
import hashlib,json,re,shutil
RESOURCES=(('stables_lead_contact','LegacyStablesLeadContact'),('stables_lead_paths','LegacyStablesLeadPaths'),('stables_contact_context','LegacyStablesContactContext'))
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def safe(base,name):
 p=PurePosixPath(name)
 if p.is_absolute()or '..'in p.parts or '\\'in name:raise ValueError('Unsafe stables input path')
 return base/name

def validate(root,verify_modules=True):
 root=Path(root);m=json.loads((root/'Tools/stables_contact_manifest.json').read_text());assets=root.parent/'LegacyPrivate/LegacyPublish/assets'
 if m.get('schema')!='stables-contact-display-binding-1':raise ValueError('Unsupported stables display binding')
 for group,base in [('sourceSHA256',assets),('producerCodeSHA256',root)]+([('moduleSHA256',root)]if verify_modules else[]):
  for name,expected in m[group].items():
   if not isinstance(expected,str)or not re.fullmatch('[0-9a-f]{64}',expected):raise ValueError('Invalid stables SHA: '+name)
   if digest(safe(base,name))!=expected:raise ValueError('Stables '+group+' changed: '+name)
 if set(m['moduleSHA256'])!={'Tools/'+n+'.lua'for n,_ in RESOURCES}:raise ValueError('Stables three-module declaration differs')
 active=json.loads((assets/'tripo-animals-v1/active.json').read_text())['led']['horse']
 for path,key in [('model','modelSHA256'),('gait','gaitSHA256'),('lodModel','farModelSHA256')]:
  if m['sourceSHA256'].get(active[path])!=active[key]:raise ValueError('Selected stables horse geometry/animation is not pinned: '+path)
 if m['stablePrefab']not in m['sourceSHA256']:raise ValueError('Stable prefab is not pinned')
 return m

def stage_resources(root,destination):
 root=Path(root);validate(root);destination=Path(destination)
 for source,target in RESOURCES:shutil.copyfile(root/'Tools'/(source+'.lua'),destination/(target+'.lua.txt'))
