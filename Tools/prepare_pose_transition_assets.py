#!/usr/bin/env python3
"""Verify archived MIT controller references; opt-in stage the independent tracker."""
import argparse,hashlib,json,shutil
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('--stage',action='store_true');a=p.parse_args()
reference=ROOT/'ArtSource/EngineBuiltins/Urho3D-1.7.1/AnimationReference';provenance=json.loads((reference/'provenance.json').read_text())
for row in provenance['files']:
 raw=(reference/Path(row['path']).name).read_bytes()
 def git_sha(value):return hashlib.sha1(b'blob '+str(len(value)).encode()+b'\0'+value).hexdigest()
 # Reference source is stored as LF; original fixed-tag files use CRLF.
 assert row['gitBlobSha']in(git_sha(raw),git_sha(raw.replace(b'\n',b'\r\n'))),'Original reference text changed '+row['path']
if a.stage:
 shutil.copyfile(ROOT/'Tools/original_pose_transition.lua',ROOT/'UnityProject/Assets/Game/Resources/LegacyPoseTransitions.lua.txt')
print('Original controller MIT references verified:',len(provenance['files']),'staged:',a.stage)
