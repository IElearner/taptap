"""Batch the full current building prefabs, preserving structural pieces and door hinges.

The closed exterior has one opaque draw plus the original transparent finishes.
Moving leaves occupy the tail of the opaque range, so a shell can share the
closed building's buffers while the tiny hinged pieces rotate independently.
"""
from collections import defaultdict
from functools import lru_cache
from pathlib import Path
import json
import math
import struct
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / 'assets'
PREFIX = 'building-exteriors-v3'
OUT = ASSETS / PREFIX
RECORDS = ROOT / 'art-source/scheme1-3d-v5/architecture/records'
CELL = 128
BORDER = 4
NEUTRAL = 176


class Mesh:
    def __init__(self, path):
        raw = path.read_bytes()
        assert raw[:4] == b'UMD2' and struct.unpack_from('<I', raw, 4) == (1,)
        count, elements = struct.unpack_from('<II', raw, 8)
        descriptors = struct.unpack_from(f'<{elements}I', raw, 16)
        assert descriptors == (3, 259, 1286, 1026, 772, 2050), (path, descriptors)
        self.header = raw[:24 + elements * 4]
        stride = 60
        self.vertices = np.ndarray((count, stride), 'u1', raw, len(self.header))
        self.xyz = self.vertices[:, :12].copy().view('<f4')
        self.uv = self.vertices[:, 28:36].copy().view('<f4')
        at = len(self.header) + count * stride
        buffers, indices, width = struct.unpack_from('<3I', raw, at)
        assert buffers == 1 and width in (2, 4)
        index = np.frombuffer(raw, '<u2' if width == 2 else '<u4', indices, at + 12)
        at += 12 + indices * width
        n, = struct.unpack_from('<I', raw, at)
        self.groups = []
        at += 4
        for _ in range(n):
            bones, levels = struct.unpack_from('<2I', raw, at)
            assert bones == 0 and levels >= 1, path
            at += 8
            distance, primitive, vb, ib, start, length = struct.unpack_from('<f5I', raw, at)
            assert (distance, primitive, vb, ib) == (0, 0, 0, 0)
            self.groups.append(index[start:start+length].reshape(-1, 3))
            at += levels * 24

    @staticmethod
    def save(path, header, rows, groups):
        # Static UMD2 from the Blender exporter's model layout. All attributes
        # except atlas coordinates, neutral color and local pivot are retained.
        # ExteriorBatch copies this 60-byte record verbatim. The native material
        # also needs the authored final two floats (descriptor 2050, semantic 8).
        # Omitting or zeroing them renders the building solid black in GLES.
        data = bytearray(header)
        packed = np.ascontiguousarray(rows)
        assert packed.shape[1] == 60
        unique, remap = np.unique(packed.view('V60').ravel(), return_inverse=True)
        rows = unique.view('u1').reshape(-1,60)
        groups = [remap[g] for g in groups]
        struct.pack_into('<I', data, 8, len(rows))
        data.extend(rows.tobytes())
        ids = np.concatenate(groups).astype('<u2' if len(rows) <= 65536 else '<u4')
        data.extend(struct.pack('<3I', 1, ids.size, ids.itemsize))
        data.extend(ids.tobytes())
        data.extend(struct.pack('<I', len(groups)))
        at = 0
        for tri in groups:
            data.extend(struct.pack('<IIf5I', 0, 1, 0, 0, 0, 0, at, tri.size))
            at += tri.size
        xyz = rows[:, :12].copy().view('<f4')
        data.extend(struct.pack('<II6f', 0, 0, *xyz.min(0), *xyz.max(0)))
        for tri in groups:
            data.extend(struct.pack('<3f', *xyz[tri].mean((0, 1))))
        data.extend(bytes(10))
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)


@lru_cache(None)
def material(ref):
    root = ET.parse(ASSETS/ref)
    params = {p.get('name'): p.get('value') for p in root.findall('parameter')}
    textures = {t.get('unit'): t.get('name') for t in root.findall('texture')}
    tech = root.find('technique').get('name')
    alpha = float(params['MatDiffColor'].split()[-1]) < 1
    batch = ref.split('/')[0]+'-'+Path(ref).stem if alpha else 'Opaque'
    return batch, 'VCol' in tech, textures, params


def tiles(mesh, refs):
    for group, ref in zip(mesh.groups, refs, strict=True):
        cells = np.floor(mesh.uv[group] * 8).astype(int)
        assert ((cells >= 0) & (cells < 8)).all() and (cells == cells[:, :1]).all()
        cell = cells[:, 0, 0] + 8*cells[:, 0, 1]
        for idx in np.unique(cell):
            yield (ref, int(idx)), group[cell == idx]


def atlases(keys):
    cols = 2**math.ceil(math.log2(math.sqrt(len(keys))))
    pad, size = BORDER, CELL-2*BORDER
    order = {key: (i % cols, i // cols) for i, key in enumerate(sorted(keys))}
    sheet = {unit: Image.new('RGB', (cols*CELL, cols*CELL)) for unit in ('diffuse', 'normal')}
    spec = Image.new('RGB', (cols*8, cols*8))
    for unit, image in sheet.items():
        sources = defaultdict(list)
        for key, slot in order.items():
            ref, swatch = key
            sources[material(ref)[2][unit]].append((swatch, slot))
        for source, entries in sources.items():
            with Image.open(ASSETS/source) as img:
                span = img.width//8
                for swatch, (sx, sy) in entries:
                    x, y = swatch % 8*span, swatch // 8*span
                    sample = img.crop((x, y, x+span, y+span)).convert('RGB').resize((size, size), Image.Resampling.LANCZOS)
                    image.paste(Image.fromarray(np.pad(np.array(sample), ((pad,pad),(pad,pad),(0,0)), mode='edge')), (sx*CELL, sy*CELL))
    for (ref, _), (sx, sy) in order.items():
        params = material(ref)[3]
        value = (round(255*float(params['Roughness'])), round(255*float(params['Metallic'])), 255)
        spec.paste(value, (sx*8, sy*8, (sx+1)*8, (sy+1)*8))
    for name, img in dict(sheet, specular=spec).items():
        img.save(OUT/(name+'.png'))
        (OUT/(name+'.xml')).write_text('<texture><srgb enable="'+('true' if name=='diffuse' else 'false')+'"/><filter mode="anisotropic"/><mipmap enable="true"/><address coord="u" mode="clamp"/><address coord="v" mode="clamp"/></texture>\n')
    return order, cols


def write_materials(refs):
    for ref in sorted(refs):
        batch, _, _, _ = material(ref)
        root = ET.parse(ASSETS/ref).getroot()
        if batch == 'Opaque':
            root = ET.Element('material')
            ET.SubElement(root, 'technique', name='Techniques/PBR/PBRMetallicRoughDiffNormalSpecVCol.xml')
            for unit in ('diffuse', 'normal', 'specular'):
                ET.SubElement(root, 'texture', unit=unit, name=f'{PREFIX}/{unit}.png')
            for name, value in [('MatDiffColor', '1.448863636 1.448863636 1.448863636 1'), ('TextureMetallicFactor','1'), ('TextureRoughnessFactor','1')]:
                ET.SubElement(root, 'parameter', name=name, value=value)
        else:
            for t in root.findall('texture'):
                t.set('name', f"{PREFIX}/{t.get('unit')}.png")
        ET.indent(root)
        (OUT/(batch+'.xml')).write_bytes(ET.tostring(root, encoding='utf-8', xml_declaration=True))


def prefab(path, motions, reserved_tiles):
    # All exported prefab nodes are direct children with translation only.
    # Fail explicitly if a future export changes the transform convention.
    parts, groups, refs, owners, counts = [], [], [], [], {}
    excluded = {}
    root = ET.parse(path).getroot()
    assert len(root.findall('.//node')) == len(root.findall('node')), path
    offset = 0
    for node in root.findall('node'):
        attrs = {a.get('name'): a.get('value') for a in node.findall('attribute')}
        assert attrs['Rotation'] == '1 0 0 0' and attrs['Scale'] == '1 1 1'
        name = attrs['Name']
        pivot = np.fromstring(attrs['Position'], sep=' ')
        component = node.find("component[@type='StaticModel']")
        fields = {a.get('name'):a.get('value') for a in component.findall('attribute')}
        mesh = Mesh(ASSETS/fields['Model'].split(';')[1])
        if name in ('Workpiece', 'Embers'):
            # Workpieces and fire are enabled by simulation state. The empty
            # receiving surfaces and the furnace masonry belong to Structure.
            # Keep atlas coordinates stable when a state-dependent mesh is omitted.
            reserved_tiles.update(key for key,_ in tiles(mesh,fields['Material'].split(';')[1:]))
            excluded[name] = sum(len(g) for g in mesh.groups)
            continue
        rows = mesh.vertices.copy()
        rows[:,:12] = (mesh.xyz + pivot).astype('<f4').view('u1')
        parts.append(rows)
        materials = fields['Material'].split(';')[1:]
        first_group = len(groups)
        for g, ref in zip(mesh.groups, materials, strict=True):
            if len(g):
                # Roof shingles overlap at millimetre spacing. Preserve source
                # topology and deduplicate only identical complete vertex records.
                groups.append(g.astype('i4') + offset)
                refs.append(ref)
                owners.extend([name if name in motions else ''] * len(g))
        count = sum(len(g) for g in mesh.groups)
        retained = sum(len(g) for g in groups[first_group:])
        assert name not in counts and retained == count, (path,name)
        counts[name] = dict(source=count, exterior=retained, materialGroups=len(materials))
        if name in motions:
            assert np.allclose(motions[name]['pivot'],pivot,atol=1e-4), (path,name,pivot)
        offset += len(rows)
    mesh.vertices = np.concatenate(parts)
    mesh.uv = mesh.vertices[:,28:36].copy().view('<f4')
    mesh.groups = groups
    assert all(n in counts for n in motions)
    return mesh, refs, motions, owners, counts, excluded


def batch(kind, mesh, refs, motions, owners, counts_by_node, excluded, order, cols):
    names = [''] + sorted(motions)
    owner = np.array([names.index(name) for name in owners])
    alltri = np.concatenate(mesh.groups)
    rows, indices = [], defaultdict(lambda: defaultdict(list))
    start = 0
    for group, ref in zip(mesh.groups, refs, strict=True):
        batchname, vcol, _, _ = material(ref)
        cell = np.floor(mesh.uv[group[:,0]]*8).astype(int)
        swatches = cell[:,0] + cell[:,1]*8
        for sw in np.unique(swatches):
            which = np.flatnonzero(swatches==sw)
            old, remap = np.unique(group[which], return_inverse=True)
            vertices = mesh.vertices[old].copy()
            if batchname == 'Opaque' and not vcol:
                vertices[:,24:27] = NEUTRAL
            uv = mesh.uv[old]*8 - [sw%8, sw//8]
            tile = order[(ref,int(sw))]
            uv = (np.array(tile)+(BORDER+uv*(CELL-2*BORDER))/CELL)/cols
            vertices[:,28:36] = uv.astype('<f4').view('u1').reshape(-1,8)
            mapped = remap.reshape(-1,3)+sum(len(r) for r in rows)
            rows.append(vertices)
            parts = owner[start+which]
            for part in np.unique(parts):
                indices[batchname][names[part]].append(mapped[parts==part])
        start += len(group)

    vertices = np.concatenate(rows)
    batches = sorted(indices, key=lambda b:(b!='Opaque',b))
    grouped = {b:{p:np.concatenate(tris) for p,tris in pieces.items()} for b,pieces in indices.items()}
    for b in batches[1:]:
        assert set(grouped[b]) == {''}, 'transparent hinge requires its own retained pass'
    folder = OUT/kind
    full = [np.concatenate([parts[p] for p in names if p in parts]) for parts in (grouped[b] for b in batches)]
    Mesh.save(folder/'Exterior.mdl',mesh.header,vertices,full)
    data = dict(model=f'{PREFIX}/{kind}/Exterior.mdl',
                doorModels={name:f'{PREFIX}/{kind}/{name}.mdl' for name in names[1:]},
                materials=[f'{PREFIX}/{b}.xml' for b in batches])
    counts = {}
    if motions:
        data['shellIndices'] = grouped['Opaque'][''].size
    for name in names[1:]:
        tri = grouped['Opaque'][name]
        unique, ids = np.unique(tri, return_inverse=True)
        local = vertices[unique].copy()
        positions = local[:,:12].copy().view('<f4')-motions[name]['pivot']
        local[:,:12] = positions.astype('<f4').view('u1')
        Mesh.save(folder/(name+'.mdl'),mesh.header,local,[ids.reshape(-1,3)])
        counts[name] = len(tri)
        # The workshop has two symmetric shutters flanking one public entry.
        # The smithy's only leaf is a separate door in the east wall.
        if name == 'SideDoor' and 'Door' not in motions:
            absolute = vertices[unique,:12].copy().view('<f4')
            center = (absolute.min(0)+absolute.max(0))*.5
            data['sideTrigger'] = [round(float(center[0]),4),motions[name]['pivot'][1],round(float(center[2]),4)]
    return data, dict(originalBatches=sum(n['materialGroups'] for n in counts_by_node.values()), closedBatches=len(batches), triangles=len(alltri), hingeTriangles=counts, nodes=counts_by_node, runtimeOwned=excluded)


def lua(v):
    if isinstance(v,dict):
        return '{'+','.join(k+'='+lua(value) for k,value in v.items())+'}'
    if isinstance(v,list):
        return '{'+','.join(lua(value) for value in v)+'}'
    return json.dumps(v)


def main():
    OUT.mkdir(exist_ok=True)
    sources = {}
    reserved_tiles = set()
    for f in sorted(RECORDS.glob('ht*.json')):
        m = json.loads(f.read_text())['model']
        doors = {key:d for key,d in m['motions'].items() if d['drive']=='door'}
        path = ASSETS/'interiors-v1/buildings'/f.stem/'Prefab.xml'
        sources[f.stem] = prefab(path if path.exists() else ASSETS/m['prefab'], doors, reserved_tiles)
    for f in sorted((ASSETS/'deposits-v1').glob('*/BuildingShell.xml')):
        sources[f.parent.name+'Bound'] = prefab(f,{},reserved_tiles)
    keys = {key for mesh,refs,*_ in sources.values() for key,_ in tiles(mesh,refs)}
    keys.update(reserved_tiles)
    order, cols = atlases(keys)
    write_materials({r for r,_ in keys})
    profiles, report = {}, {}
    for kind, source in sources.items():
        profiles[kind], report[kind] = batch(kind,*source,order,cols)
    (ROOT/'scripts/data/BuildingExteriorsV3.lua').write_text('-- Generated from current full building prefabs by building_exterior_lod.py.\nreturn {\n'+''.join(f' {k}={lua(row)},\n' for k,row in profiles.items())+'}\n')
    (ROOT/'research/doors-lod-v3/full-models.json').write_text(json.dumps(report,indent=2)+'\n')


if __name__ == '__main__':
    main()
