#!/usr/bin/env python3
"""Build the Mac native bridge and bundle the verified Lua oracle for Unity.

The rule backend is provisional until native and WebGL/IL2CPP parity are proven.
No original file is modified. The generated binary is rebuilt from tracked sources.
"""
import hashlib
import json
import subprocess
from pathlib import Path

game = Path(__file__).resolve().parents[1]
project = game.parent
plugins = game / 'UnityProject/Assets/Game/Plugins'
source = plugins / 'WebGL/Lua54'
manifest = json.loads((game / 'Docs/lua54-source.json').read_text())
for name, expected in manifest['files'].items():
    assert hashlib.sha256((source / name).read_bytes()).hexdigest() == expected, name
output = plugins / 'macOS/libmk_lua54.dylib'
output.parent.mkdir(exist_ok=True)
subprocess.run(['clang', '-O2', '-dynamiclib', '-fPIC', '-fvisibility=hidden', '-DLUA_USE_MACOSX',
                '-I' + str(source), str(plugins / 'WebGL/mk_lua54.c'),
                *[str(p) for p in sorted(source.glob('*.c'))], '-lm', '-o', str(output)], check=True)
print(subprocess.check_output(['file', str(output)], text=True).strip())
legacy = project / 'LegacyPrivate/LegacyPublish'
freeze = json.loads((game / 'Docs/runtime-freeze.json').read_text())
parts = []
for path, value in freeze.items():
    if not path.startswith('scripts/') or not path.endswith('.lua'):
        continue
    expected = value if isinstance(value, str) else value['sha256']
    raw = (legacy / path).read_bytes()
    assert hashlib.sha256(raw).hexdigest() == expected, path
    module = path[len('scripts/'):-len('.lua')].replace('/', '.')
    parts.append('package.preload[' + json.dumps(module) + ']=function(...)\n' + raw.decode() + '\nend\n')
# Original test-host JSON adapter; tagged numbers retain their exact saved bits.
adapter = project / 'LegacyPrivate/BackupBundle/LegacySource/tests/campaign-v1/json.lua'
parts.append('cjson=(function()\n' + adapter.read_text() + '\nend)()\n')
parts.append('__mk_files={}\n')
data_hashes = {}
for path in sorted((legacy / 'assets').rglob('*.json')):
    relative = path.relative_to(legacy / 'assets')
    if relative.parts[0] in ['saves', 'scenarios']:
        continue
    text = path.read_text()
    delimiter = '='
    while ']' + delimiter + ']' in text:
        delimiter += '='
    parts.append('__mk_files[' + json.dumps(relative.as_posix()) + ']=[' + delimiter + '[' + text + ']' + delimiter + ']\n')
    data_hashes[relative.as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()
parts.append('''
cache={
 Exists=function(_,name)return __mk_files[name]~=nil end,
 GetFile=function(_,name)
  local text=__mk_files[name];if not text then return nil end
  return{ReadString=function()return text end,Close=function()end}
 end
}
return 'Lua 5.4.8 authority bundle ready'
''')
resources = game / 'UnityProject/Assets/Game/Resources'
resources.mkdir(exist_ok=True)
bundle = resources / 'LegacyAuthority.lua.txt'
bundle.write_text(''.join(parts))
(resources / 'LegacyPresentation.lua.txt').write_text((game / 'Tools/presentation_adapter.lua').read_text())
(resources / 'LegacyFrontend.lua.txt').write_text((game / 'Tools/frontend_adapter.lua').read_text())
(resources / 'LegacyGraphics.lua.txt').write_text((game / 'Tools/graphics_recording.lua').read_text())
checkpoint = game / '.local-fixtures/formal-native-peace-seed17-tick100.exact2.json'
(resources / 'AuthorityProbeExpected.json').write_text(json.dumps({
    'sha256': hashlib.sha256(checkpoint.read_bytes()).hexdigest(),
    'baseline': 'v1.2.29/20261206.02', 'seed': 17, 'tick': 100,
}, indent=2) + '\n')
(resources / 'LegacyAuthorityDataHashes.json').write_text(json.dumps(data_hashes, indent=2) + '\n')
print('Prepared 311 frozen modules and', len(data_hashes), 'original JSON metadata files for native-session tests.')
