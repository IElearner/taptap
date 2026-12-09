#!/usr/bin/env python3
"""Stage the frozen interface artwork, mineral icons and licensed font."""
import hashlib
import json
import shutil
import subprocess
from pathlib import Path

game = Path(__file__).resolve().parents[1]
root = game.parent
assets = root / 'LegacyPrivate/LegacyPublish/assets'
lua = root / 'Toolchain/bin/lua'
result = subprocess.check_output([str(lua), '-e', "assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();print(cjson.encode(require('game.Art')))"], cwd=game, text=True)
art = json.loads(result)
paths = set()
def visit(value):
    if isinstance(value, dict):
        for child in value.values():
            visit(child)
    elif isinstance(value, str) and value.endswith('.png'):
        paths.add(value)
visit(art)
# game.ResourceInfo.Resolve selects these from its mineral table, outside game.Art.
paths.update(f'deposit-outcrops-v1/icons/{mineral}.png' for mineral in ('stone', 'coal', 'iron', 'gold'))
paths.add('Fonts/Reborn/FusionPixel-12px-Prop-zh_hans.ttf')
output = game / 'UnityProject/Assets/Game/Imported/Resources/OriginalUI'
output.mkdir(parents=True, exist_ok=True)
rows = []
for relative in sorted(paths):
    source = assets / relative
    raw = source.read_bytes()
    filename = hashlib.sha256(relative.encode()).hexdigest()[:24] + source.suffix
    target = output / filename
    if target.exists():
        assert target.read_bytes() == raw, 'Staged UI asset modified: ' + relative
    else:
        shutil.copyfile(source, target)
    rows.append(dict(legacyPath=relative, resource='OriginalUI/' + Path(filename).stem, assetPath=str(target.relative_to(game / 'UnityProject')), bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest()))
(output / 'catalog.json').write_text(json.dumps(dict(schema='merchant-knights-original-ui-1', art=art, files=rows), indent=2) + '\n')
licenses = sorted((assets / 'Fonts/Reborn').glob('*'))
for p in licenses:
    if p.suffix.lower() in ('.txt', '.md'):
        shutil.copyfile(p, output / p.name)
print('Staged original UI:', len(rows), 'assets,', sum(x['bytes'] for x in rows), 'bytes')
