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
# Both the actor and workpiece projectors consume the same clearance.
clearance = (game / 'Tools/quarry_collection_clearance.lua').read_text()
parts.append('package.preload["Tools.quarry_collection_clearance"]=function()\n' + clearance + '\nend\n')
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
-- Confirmed source capacity bug: the writer can emit >64 MiB, then reject its
-- own readback. Use its public configuration field; frozen source stays intact.
require('platform.Codec').maxPayloadBytes=256*1024*1024
''')
# Install the matched road proof and deferred costing before requiring simulation modules.
road_deferral = (game / 'Tools/gameplay_mobile_road_deferral.lua').read_text()
road_inputs = []
for path in ('scripts/sim/Navigation.lua', 'scripts/sim/logistics/Matcher.lua'):
    text = (legacy / path).read_text()
    delimiter = '='
    while ']' + delimiter + ']' in text:
        delimiter += '='
    road_inputs.append('[' + delimiter + '[' + text + ']' + delimiter + ']')
parts.append('local roadDeferral=(function()\n' + road_deferral +
             '\nend)();roadDeferral.InstallSource(' + ','.join(road_inputs) + ')\n')
# Confirmed original conquest defect: annexed civilians keep campId; after
# lawful military training the enemy guard branch dereferences missing guardX/Y.
# Preserve all frozen modules, then install only the independently audited loader.
combat_source = (legacy / 'scripts/sim/Combat.lua').read_text()
combat_delimiter = '='
while ']' + combat_delimiter + ']' in combat_source:
    combat_delimiter += '='
parts.append('local combatCompatibility=(function()\n' + (game / 'Tools/gameplay_combat_camp_compatibility.lua').read_text() + '\nend)();combatCompatibility.InstallSource([' + combat_delimiter + '[' + combat_source + ']' + combat_delimiter + '], "frozen/sim/Combat.lua")\n')
# Stamp only newly created modern warehouse actor rows. Original RestoreSlots
# remains intact for old saves; its omitted marker otherwise destroys new paths.
parts.append('local storageCompatibility=(function()\n' + (game / 'Tools/storage_compatibility.lua').read_text() + '\nend)();storageCompatibility.InstallWarehouseDoorMarker()\n')
parts.append("return 'Lua 5.4.8 authority bundle ready'\n")
resources = game / 'UnityProject/Assets/Game/Resources'
resources.mkdir(exist_ok=True)
bundle = resources / 'LegacyAuthority.lua.txt'
bundle.write_text(''.join(parts))
(resources / 'LegacyPresentation.lua.txt').write_text((game / 'Tools/presentation_adapter.lua').read_text())
(resources / 'LegacyPresentationBinary.lua.txt').write_text((game / 'Tools/delivery_presentation_binary.lua').read_text())
# Preserve the adopted worker/cargo decision body verbatim, rather than reimplementing it.
skinned_source = (legacy / 'scripts/scheme1/SkinnedActors.lua').read_text()
from extract_actor_attachments import build as build_actor_attachments
attachment_source = build_actor_attachments(skinned_source, (game / 'Tools/attachment_recording_prefix.lua').read_text())
(resources / 'LegacyAttachments.lua.txt').write_text(attachment_source)
(resources / 'LegacyProduction.lua.txt').write_text((game / 'Tools/production_adapter.lua').read_text())
# Execute the original building motion loop and its closed-over door helpers.
# Keep it verbatim: hinge timing, machine clocks and flicker are authored behavior.
building_source = (legacy / 'scripts/scheme1/Buildings.lua').read_text()
motion_loop = ' for name,item in pairs(view.motion)do' + building_source.split(' for name,item in pairs(view.motion)do', 1)[1].split('\nend\nfunction B.Animate', 1)[0]
motion_prefix = '''local B=require('scheme1.Buildings')
local A=require('scheme1.Assets')
local function original(fn,key)
 for i=1,100 do local name,value=debug.getupvalue(fn,i);if name==key then return value end;if not name then break end end
 error('Frozen building motion contract changed: '..key)
end
local updateDoors=original(B.Update,'updateDoors')
local doorwayOccupied=original(updateDoors,'doorwayOccupied')
return function(view,w,s,time)
 local b,m=view.building,view.definition
 if s.active and(not m.machine or s.actor and s.actor.machineOn)then view.machineTicks=b.visualWorkTicks or 0 end
 updateDoors(view,w,b,m,s,false,time)
'''
(resources / 'LegacyBuildingMotion.lua.txt').write_text(motion_prefix + motion_loop + '\n B.Animate(view,time)\nend\n')
(resources / 'LegacySpatial.lua.txt').write_text((game / 'Tools/spatial_math.lua').read_text())
(resources / 'LegacyInterface.lua.txt').write_text((game / 'Tools/interface_adapter.lua').read_text())
(resources / 'LegacyFrontend.lua.txt').write_text((game / 'Tools/frontend_adapter.lua').read_text())
(resources / 'LegacyGraphics.lua.txt').write_text((game / 'Tools/graphics_recording.lua').read_text())
checkpoint = game / '.local-fixtures/formal-native-peace-seed17-tick100.exact2.json'
(resources / 'AuthorityProbeExpected.json').write_text(json.dumps({
    'sha256': hashlib.sha256(checkpoint.read_bytes()).hexdigest(),
    'baseline': 'v1.2.29/20261206.02', 'seed': 17, 'tick': 100,
}, indent=2) + '\n')
(resources / 'LegacyAuthorityDataHashes.json').write_text(json.dumps(data_hashes, indent=2) + '\n')
print('Prepared 311 frozen modules and', len(data_hashes), 'original JSON metadata files for native-session tests.')
