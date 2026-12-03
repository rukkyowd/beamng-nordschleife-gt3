"""Screen surveyed Nordschleife kerbs for possible corner-exit use."""
import argparse
import hashlib
import itertools
import json
from pathlib import Path

import numpy as np

from gt3_line_geometry import barrier_interval, load_barrier_survey
from gt3_surface_model import CollisionSurface, connected_drivable, load_collision, surface_directory


MAX_EXTENSION_M = .7
MAX_STEP_M = .025
MAX_HEIGHT_M = .08
MAX_RELATIVE_SLOPE = .22
MAX_UNSURVEYED_GAP_M = .015
WALL_RESERVE_M = .35


def connected_width(road, side):
    """Follow curb triangles outward from the asphalt edge in survey order."""
    interval = road['roadInterval']
    inner, outer = ('low', 'high') if side > 0 else ('high', 'low')
    z_inner, z_outer = ('zLow', 'zHigh') if side > 0 else ('zHigh', 'zLow')
    edge, height = side * interval[outer], interval[z_outer]
    asphalt = [segment for segment in road['materialSegments']
               if segment['material'] in ('asph', 'karussel')
               and abs(side * segment[outer] - edge) <= .005
               and segment['high'] - segment['low'] > 1e-4]
    if not asphalt:
        return 0.
    edge_segment = max(asphalt, key=lambda segment: segment['high'] - segment['low'])
    bank = (edge_segment[z_outer] - edge_segment[z_inner]) / (edge_segment['high'] - edge_segment['low'])
    end, end_z = edge, height
    curb = sorted((segment for segment in road['materialSegments'] if segment['material'] == 'curb'),
                  key=lambda segment: side * segment[inner])
    for segment in curb:
        low, high = side * segment[inner], side * segment[outer]
        if high <= end:
            continue
        if low > end + MAX_UNSURVEYED_GAP_M:
            break
        span = high - low
        slope = (segment[z_outer] - segment[z_inner]) / span
        start_z = segment[z_inner] + max(0., end - low) * slope
        if abs(start_z - end_z) > MAX_STEP_M or abs(slope - bank) > MAX_RELATIVE_SLOPE:
            break
        next_end = min(high, edge + MAX_EXTENSION_M)
        next_z = segment[z_inner] + (next_end - low) * slope
        if abs(next_z - height - (next_end - edge) * bank) > MAX_HEIGHT_M:
            break
        end, end_z = next_end, next_z
        if end >= edge + MAX_EXTENSION_M:
            break
    return end - edge


def screen_exits(corridor, line, barriers):
    stations = line['stations']
    roads = corridor['stations']
    assert len(stations) == len(roads)
    curvature = np.array([station['lateralCurvature'] for station in stations])
    warp = np.array([station['offsetM'] for station in stations])
    upstream_bend = sum(np.roll(curvature, i) for i in range(2, 8)) / 6
    outward_motion = np.roll(warp, -1) - np.roll(warp, 1)
    widths = np.zeros(len(stations))
    sides = np.zeros(len(stations), dtype=int)
    for i, (road, station) in enumerate(zip(roads, stations)):
        distance = station['stationM']
        assert abs(distance - road['stationM']) < .001
        bend = upstream_bend[i]
        if station['junctionBoundsUnverified'] or not (abs(bend) >= .003 and abs(curvature[i]) <= 1.1 * abs(bend)):
            continue
        side = -1 if bend > 0 else 1
        survey = barriers.get(round(distance, 3))
        interval = road['roadInterval']
        if not survey or not interval or side * outward_motion[i] < .05:
            continue
        width = connected_width(road, side)
        if width < .15:
            continue
        t = road['tangentXYZ']
        left = np.array([-t[1], t[0], 0.])
        left /= np.linalg.norm(left)
        low, high = interval['low'], interval['high']
        guarded = width + WALL_RESERVE_M
        a, b, _ = barrier_interval(road['navigationPosXYZ'], left, survey,
                                   low - guarded if side < 0 else low,
                                   high + guarded if side > 0 else high)
        widths[i] = min(width, (low - a if side < 0 else b - high) - WALL_RESERVE_M)
        sides[i] = side

    result = []
    for i, station in enumerate(stations):
        side = sides[i]
        adjacent = [(i - 1) % len(stations), i, (i + 1) % len(stations)]
        if not side or any(sides[j] != side or widths[j] < .15 for j in adjacent):
            continue
        result.append({'stationM': station['stationM'], 'side': 'left' if side > 0 else 'right',
                       'screenedExtensionM': round(min(widths[j] for j in adjacent), 3)})
    return result


def dense_screen(corridor, stations, directory):
    """Recheck the collision material between adjacent accepted stations."""
    triangles, materials, sources = load_collision(directory)
    geometry_hashes = {Path(path).name: value for path, value in corridor['sourceFiles'].items()}
    for source in map(Path, sources):
        if geometry_hashes.get(source.name) != hashlib.sha256(source.read_bytes()).hexdigest():
            raise ValueError(f'Dense survey uses a different collision source: {source.name}')
    surface = CollisionSurface(triangles, materials)
    road_stations = corridor['stations']
    step = corridor['stationStepM']
    spans = []
    checks = 0
    for a, b in itertools.pairwise(stations):
        distance = b['stationM'] - a['stationM']
        if a['side'] != b['side'] or abs(distance - step) > .01:
            continue
        index = round(a['stationM'] / step)
        begin, end = road_stations[index:index + 2]
        side = 1 if a['side'] == 'left' else -1
        edge = 'high' if side > 0 else 'low'
        width = min(a['screenedExtensionM'], b['screenedExtensionM'])
        drift = 0.
        slices = int(np.ceil(distance / .5))
        for t in np.linspace(0, 1, slices + 1):
            center = (1 - t) * np.array(begin['navigationPosXYZ']) + t * np.array(end['navigationPosXYZ'])
            tangent = (1 - t) * np.array(begin['tangentXYZ']) + t * np.array(end['tangentXYZ'])
            segments = surface.cross_section(center, tangent)
            interval = connected_drivable(segments)
            checks += 1
            if not interval:
                width = 0.
                continue
            interpolated = (1 - t) * begin['roadInterval'][edge] + t * end['roadInterval'][edge]
            edge_error = side * (interpolated - interval[edge])
            drift = max(drift, abs(edge_error))
            measured = connected_width({'roadInterval': interval, 'materialSegments': segments}, side)
            width = min(width, measured - max(0., edge_error))
        if width >= .15:
            spans.append({'startM': a['stationM'], 'endM': b['stationM'], 'side': a['side'],
                          'screenedExtensionM': round(width, 3),
                          'peakAsphaltEdgeInterpolationErrorM': round(drift, 3)})
    return {'sampleChecks': checks, 'maxSpacingM': .5, 'acceptedSpans': len(spans), 'spans': spans,
            'limits': ['Collision triangles rechecked between accepted station pairs. Walls use the coarse ray screen. No tire sweep or live handling validation.']}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('report', type=Path)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--dense-output', type=Path)
    parser.add_argument('--collision-directory', type=Path, default=surface_directory())
    args = parser.parse_args()
    line_path = args.report / 'line_candidate.json'
    corridor_path = args.report / 'corridor.json'
    line = json.loads(line_path.read_bytes())
    corridor = json.loads(corridor_path.read_bytes())
    barrier_path, barriers = load_barrier_survey(args.collision_directory)
    sources = {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
               for p in (line_path, corridor_path, barrier_path)}
    assert sources[barrier_path.name] == line['barrierSha256']
    stations = screen_exits(corridor, line, barriers)
    report = {'surveyStations': len(line['stations']), 'screenedStations': len(stations),
              'sourceHashes': sources, 'stations': stations,
              'limitations': ['Survey cross-sections sample material geometry. Continuous swept tire contact, handling and live pace still need validation.']}
    args.output.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(f'{len(stations)} of {len(line["stations"])} survey stations passed the exit-kerb screen')
    if args.dense_output:
        dense = dense_screen(corridor, stations, args.collision_directory)
        dense['sourceHashes'] = sources
        args.dense_output.write_text(json.dumps(dense, indent=2) + '\n', encoding='utf-8')
        print(f'{dense["acceptedSpans"]} spans passed {dense["sampleChecks"]} dense checks')


if __name__ == '__main__':
    main()
