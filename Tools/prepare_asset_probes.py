#!/usr/bin/env python3
"""Create private, unmodified probes and independent binary-layout expectations."""
import hashlib
import json
import shutil
import struct
from pathlib import Path

game = Path(__file__).resolve().parents[1]
assets = game.parent / 'LegacyPrivate/LegacyPublish/assets'
dest = game / '.local-fixtures/assets'
dest.mkdir(exist_ok=True)

class Reader:
    def __init__(self, data): self.data, self.at = data, 4
    def take(self, fmt):
        value = struct.unpack_from('<' + fmt, self.data, self.at)
        self.at += struct.calcsize('<' + fmt)
        return value[0] if len(value) == 1 else value
    def name(self):
        end = self.data.index(0, self.at)
        value = self.data[self.at:end].decode()
        self.at = end + 1
        return value

models = [
    'interiors-v1/buildings/htMill/Meshes/Structure.mdl',
    'tripo-cast-v1/utBaker/utBaker.mdl',
    'production-motion-v3/htBakery/fold_dough-000.mdl',
]
records = []
for index, relative in enumerate(models):
    raw = (assets / relative).read_bytes()
    assert raw[:4] == b'UMD2'
    r = Reader(raw)
    buffers = []
    for _ in range(r.take('I')):
        count, ne = r.take('2I')
        elements = [r.take('I') for _ in range(ne)]
        r.take('2I')
        stride = sum((4, 4, 8, 12, 16, 4, 4)[e & 255] for e in elements)
        payload = raw[r.at:r.at + count * stride]
        buffers.append({'count': count, 'stride': stride, 'elements': elements,
                        'sha256': hashlib.sha256(payload).hexdigest()})
        r.at += count * stride
    indices = []
    for _ in range(r.take('I')):
        count, width = r.take('2I')
        indices.append(count)
        r.at += count * width
    geometries = []
    for _ in range(r.take('I')):
        mapping = [r.take('I') for _ in range(r.take('I'))]
        lods = []
        for _ in range(r.take('I')):
            values = r.take('f5I')
            lods.append({'distance': values[0], 'primitive': values[1], 'vb': values[2],
                         'ib': values[3], 'first': values[4], 'count': values[5]})
        geometries.append({'boneMapping': mapping, 'lods': lods})
    assert r.take('I') == 0
    bones = []
    for _ in range(r.take('I')):
        name, parent = r.name(), r.take('I')
        start = r.at
        r.take('22f')  # P3 + Q4 + S3 + inverse bind 12
        matrix_bits = [f'{struct.unpack_from("<I", raw, start + i*4)[0]:08x}' for i in range(22)]
        mask = r.take('B')
        r.at += (4 if mask & 1 else 0) + (24 if mask & 2 else 0)
        bones.append({'name': name, 'parent': parent, 'transformBits': matrix_bits})
    bounds = list(r.take('6f'))
    name = f'model-{index}.mdl'
    shutil.copyfile(assets / relative, dest / name)
    records.append({'file': name, 'legacyPath': relative, 'sha256': hashlib.sha256(raw).hexdigest(),
                    'buffers': buffers, 'indexCounts': indices, 'geometries': geometries, 'bones': bones, 'bounds': bounds})

animation = 'production-motion-v3/htBakery/fold_dough.ani'
raw = (assets / animation).read_bytes()
r = Reader(raw)
assert raw[:4] == b'UANI'
name, duration, tracks = r.name(), r.take('f'), []
for _ in range(r.take('I')):
    bone, mask, count = r.name(), r.take('B'), r.take('I')
    columns = 1 + (3 if mask & 1 else 0) + (4 if mask & 2 else 0) + (3 if mask & 4 else 0)
    keys = []
    for _ in range(count): keys.append([f'{r.take("I"):08x}' for _ in range(columns)])
    tracks.append({'bone': bone, 'channels': mask, 'keysBits': keys})
assert r.at == len(raw)
shutil.copyfile(assets / animation, dest / 'baker.ani')
(dest / 'expectations.json').write_text(json.dumps({'models': records, 'animation': {
    'file': 'baker.ani', 'legacyPath': animation, 'name': name, 'duration': duration, 'tracks': tracks,
    'sha256': hashlib.sha256(raw).hexdigest(),
}}, indent=2) + '\n')
print('Prepared three actual model probes and one original animation; source files unchanged.')
