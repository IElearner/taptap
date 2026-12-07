#!/usr/bin/env python3
"""Blender-side packaging; only dependency paths and packing change, never geometry."""
import array
import hashlib
import json
import sys
from pathlib import Path
import bpy

config = json.loads(Path(sys.argv[sys.argv.index('--') + 1]).read_text())
original_root, source_root, output_root = (Path(config[key]) for key in ('originalRoot', 'sourceRoot', 'outputRoot'))
records = []

def fingerprint():
    h = hashlib.sha256()
    for mesh in sorted(bpy.data.meshes, key=lambda x: x.name):
        h.update(mesh.name.encode())
        for collection, property_name, count, kind in [
            (mesh.vertices, 'co', 3, 'f'), (mesh.loops, 'vertex_index', 1, 'i'),
            (mesh.polygons, 'material_index', 1, 'i')]:
            values = array.array(kind, [0]) * (len(collection) * count)
            collection.foreach_get(property_name, values); h.update(values.tobytes())
    for armature in sorted(bpy.data.armatures, key=lambda x: x.name):
        for bone in armature.bones:
            h.update(bone.name.encode()); h.update(array.array('f', [v for row in bone.matrix_local for v in row]).tobytes())
    return h.hexdigest()

for row in config['sources']:
    source = original_root / row['path']
    bpy.ops.wm.open_mainfile(filepath=str(source), load_ui=False)
    before = fingerprint()
    if bpy.data.libraries:
        raise RuntimeError(f'Linked Blender libraries require explicit packaging: {source}')
    dependencies = []
    for image in bpy.data.images:
        if image.source in ('GENERATED', 'VIEWER'):
            continue
        if image.packed_file:
            continue
        relative = image.filepath.replace('\\', '/')
        if '/assets/' not in relative:
            raise RuntimeError(f'Unmapped external image: {relative}')
        legacy = 'assets/' + relative.split('/assets/', 1)[1]
        dependency = source_root / legacy
        if not dependency.is_file():
            # Return the dependency request; the host verifies its transfer hash before copying.
            dependencies.append(legacy)
        else:
            image.filepath = str(dependency)
    missing = [p for p in dependencies if not (source_root / p).is_file()]
    if missing:
        records.append(dict(id=row['id'], dependencies=sorted(set(missing)), status='needs-dependencies'))
        continue
    bpy.ops.file.pack_all()
    destination = output_root / (row['id'] + '.blend')
    destination.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(destination), compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(destination), load_ui=False)
    after = fingerprint()
    assert before == after, f'Geometry or bind-pose changed while packing {row["id"]}'
    for image in bpy.data.images:
        if image.source not in ('GENERATED', 'VIEWER'):
            assert image.packed_file, f'Unpacked image: {image.name}'
            assert image.size[0] > 0 and image.size[1] > 0, f'Image could not decode: {image.name}'
    records.append(dict(id=row['id'], status='packed-and-reopened', geometryBindFingerprint=after,
                        objects=len(bpy.data.objects), meshes=len(bpy.data.meshes), images=len(bpy.data.images),
                        packedPath=str(destination), sha256=hashlib.sha256(destination.read_bytes()).hexdigest()))
Path(config['report']).write_text(json.dumps(records, indent=2) + '\n')
