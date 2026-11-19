"""Measure required lateral shifts for material (curb) footprint failures.

Wall failures record requiredOffsetShiftM from the impacted triangle normal;
material failures previously had no shift and the repair loop only advanced
0.1 m per pass. Measure the distance from each failed footprint probe back to
drivable asphalt along the lateral axis, so one pass can restore feasibility
with the corrected front-reference body frame instead of iterating slowly.
Writes shifts into line_footprint_violations.json in place (idempotent).
"""
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gt3_line_geometry import front_reference_body_frame
from gt3_surface_model import CollisionSurface, load_collision, surface_directory

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'reports/surface_model'
DRIVABLE = ('asph', 'karussel')


def main():
    directory = surface_directory()
    steering = json.loads((OUT / 'steering_calibration.json').read_text())
    lever = steering['frontReferenceToRearAxleM']
    dimensions = json.loads((directory / 'vehicle_dimensions.json').read_text())
    margin = dimensions['widthM'] / 2 + .5
    arc = json.loads((OUT / 'line_uniform_arc.json').read_text())['samples']
    by_distance = {round(s['lineDistanceM'], 2): s for s in arc}
    triangles, materials, _ = load_collision(directory)
    surface = CollisionSurface(triangles, materials)
    del triangles
    path = OUT / 'line_footprint_violations.json'
    failures = json.loads(path.read_text())
    measured = None
    for record in failures:
        if 'requiredOffsetShiftM' in record:
            continue
        sample = by_distance.get(round(record['lineDistanceM'], 2))
        if sample is None:
            measured = measured or 0
            record.setdefault('requiredOffsetShiftM', .1)
            record['shiftSource'] = 'default_no_dense_sample'
            continue
        pos = np.array(sample['posXYZ'], float)
        tangent = np.array(sample['tangentXYZ'], float)
        up = np.array(sample['normalXYZ'], float)
        fwd, lateral = front_reference_body_frame(tangent, up, float(sample['lateralCurvature']), lever)
        side = record['side']
        probe = pos + fwd * record['longitudinalM'] + lateral * (side * margin)
        probe[2] += .15
        shift = None
        t = 0.0
        while t <= margin + 1.0:
            t += .05
            point = probe - lateral * side * t
            hit = surface.vertical_hit(point)
            if hit and hit['material'] in DRIVABLE:
                shift = t + .08
        break_hat = shift is None
        record['requiredOffsetShiftM'] = shift if shift is not None else .1
        record['shiftSource'] = 'asphalt_march' if not break_hat else 'no_asphalt_found'
        measured = (measured or 0) + 1
    path.write_text(json.dumps(failures, separators=(',', ':')))
    summary = {}
    for record in failures:
        key = record.get('shiftSource', 'wall_precomputed')
        summary[key] = summary.get(key, 0) + 1
    print(json.dumps(dict(measured=measured, summary=summary)))

if __name__ == '__main__':
    main()
