#!/usr/bin/env python3
"""Compare Unity samples against original UMD2/UANI data, independently of C# sampling."""
import importlib.util
import json
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation, Slerp

game = Path(__file__).resolve().parents[1]
root = game.parent
helper = root / 'Handoff/reference/authoring-support/docs/recovery/early-playtest-v1/actor-motion/native_rig.py'
spec = importlib.util.spec_from_file_location('original_native_rig', helper)
native = importlib.util.module_from_spec(spec)
spec.loader.exec_module(native)
assets = root / 'LegacyPrivate/LegacyPublish/assets'
inputs = json.loads((game / '.local-fixtures/walk-probes.json').read_text())
actual = json.loads((root / 'Captures/WalkProbes/matrices.json').read_text())
results = []
for case, output in zip(inputs, actual):
    rig = native.Model(assets / case['samples'][0]['animation']['model'])
    maximum_position, maximum_angle = 0., 0.
    details = []
    for sample, frame in zip(case['samples'], output['frames']):
        positions = rig.base[:, :3, 3].copy()
        scales = np.linalg.norm(rig.base[:, :3, :3], axis=1)
        rotations = [Rotation.from_matrix(m / size) for m, size in zip(rig.base[:, :3, :3], scales)]
        for layer in sample['animation']['layers']:
            _, tracks = native.animation(assets / layer['file'])
            excluded = layer['excluded']
            for name, (mask, keys) in tracks.items():
                if name in excluded:
                    continue
                j = rig.ix.get(name.split(':')[-1].removeprefix('mixamorig'))
                if j is None:
                    raise ValueError('Unmapped original bone: ' + name)
                right = min(len(keys)-1, int(np.searchsorted(keys[:, 0], layer['time'])))
                a, b = keys[max(0, right-1)], keys[right]
                alpha = float(np.clip((layer['time']-a[0])/max(1e-12, float(b[0]-a[0])), 0, 1))
                offset = 1
                if mask & 1:
                    positions[j] = (1-alpha)*a[offset:offset+3] + alpha*b[offset:offset+3]
                    offset += 3
                if mask & 2:
                    # Native Urho AnimationState uses quaternion Slerp. The supplied
                    # historical helper's reader is reused; its nlerp approximation is not.
                    qa, qb = a[offset:offset+4], b[offset:offset+4]
                    rotations[j] = Slerp([0, 1], Rotation.from_quat(np.roll(np.array([qa, qb]), -1, axis=1)))(alpha)
                    offset += 4
                if mask & 4:
                    scales[j] = (1-alpha)*a[offset:offset+3] + alpha*b[offset:offset+3]
        local = np.repeat(np.eye(4)[None, :, :], len(rig.names), axis=0)
        for j in range(len(rig.names)):
            local[j, :3, :3] = rotations[j].as_matrix() * scales[j]
            local[j, :3, 3] = positions[j]
        world = rig.world(local)
        for name, bone in frame['bones'].items():
            j = rig.names.index(name)
            pos_error = float(np.linalg.norm(world[j, :3, 3] - bone['worldPosition']))
            angle_error = float((rotations[j].inv()*Rotation.from_quat(bone['localRotationXYZW'])).magnitude()*180/np.pi)
            maximum_position = max(maximum_position, pos_error)
            maximum_angle = max(maximum_angle, angle_error)
            details.append(dict(phase=frame['phase'], bone=name, positionErrorM=pos_error, angleErrorDeg=angle_error))
    results.append(dict(case=case['label'], maxWorldPositionErrorM=maximum_position, maxLocalAngleErrorDeg=maximum_angle,
                        passed=maximum_position <= 2e-5 and maximum_angle <= .005, samples=details))
report = dict(schema='original-to-unity-walk-matrices-1', positionToleranceM=2e-5, angleToleranceDeg=.005,
              originalReader=str(helper.relative_to(root)), comparison='Original UMD2 rest hierarchy and original UANI tracks; native Slerp; original selected layers and masks.',
              cases=results, passed=all(x['passed'] for x in results), visualAcceptance=False)
(root / 'Reports/walk-matrix-comparison.json').write_text(json.dumps(report, indent=2)+'\n')
for row in results:
    print(row['case'], 'PASS' if row['passed'] else 'FAIL', 'position(m)', row['maxWorldPositionErrorM'], 'rotation(deg)', row['maxLocalAngleErrorDeg'])
raise SystemExit(0 if report['passed'] else 1)
