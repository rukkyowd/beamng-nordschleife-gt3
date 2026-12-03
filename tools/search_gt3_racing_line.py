"""Compare surveyed Nordschleife lines with the same calibrated speed solver."""

import argparse
import json
import math
import shutil
from pathlib import Path

import numpy as np

from build_gt3_surface_line import make_line
from build_gt3_surface_speed import build, has_runnable_envelope


ARCHIVE = Path(__file__).resolve().parents[1] / 'reports' / 'surface_model'
INPUTS = ('corridor.json', 'capability.json', 'capability_evidence.jsonl', 'steering_calibration.json')


def read(path):
    return json.loads(path.read_text(encoding='utf-8'))


def apex_weights(envelope):
    stations = envelope['stations']
    indices = {row['stationM']: i for i, row in enumerate(stations)}
    influence = np.zeros(len(stations))
    for row in stations:
        if row['ceilingReason'] == 'no_limit_in_calibrated_speed_domain':
            continue
        index = indices[row.get('bindingCeilingStationM', row['stationM'])]
        # A slower binding apex affects more time per metre. Use proximity
        # weights across adjacent knots so the optimizer cannot merely move
        # a tight corner from a highly weighted station to its neighbour.
        influence[index] += 1 / max(40, row['targetSpeedKph'])
    smoothed = sum(
        np.roll(influence, shift) * scale
        for shift, scale in zip(range(-2, 3), (.1, .2, .4, .2, .1))
    )
    mean = float(smoothed.mean())
    return np.clip(np.sqrt(smoothed / mean), .40, 2.5) if mean > 0 else np.ones(len(stations))


def check_variant(folder, weight, weights, seed, passes, *, offsets=None):
    folder.mkdir(parents=True, exist_ok=True)
    for name in INPUTS:
        shutil.copy2(ARCHIVE / name, folder / name)
    for attempt in range(1, passes + 1):
        print(f'{folder.name}, geometry pass {attempt}/{passes}', flush=True)
        make_line(folder, ARCHIVE / 'sources', pace_weight=weight, apex_weights=weights, initial=seed, offsets=offsets)
        line = read(folder / 'line_candidate.json')
        checks = line['validation']
        if line['optimizer']['success'] and checks['footprintViolations'] == checks['wallFootprintViolations'] == 0:
            speed = build(report=folder)
            runnable = has_runnable_envelope(speed)
            return {
                'variant': folder.name, 'paceWeight': weight, 'geometryPasses': attempt,
                'plannedLapSeconds': speed['idealizedSteadyLapTimeSeconds'] if runnable else None,
                'minimumSpeedKph': speed['minSpeedKph'],
                'runnableEnvelope': runnable,
                'solverConverged': speed['solverConverged'],
                'lineLengthM': line['lineLengthM'],
                'footprintSamples': checks['denseSamples'],
                'materialViolations': checks['footprintViolations'],
                'wallViolations': checks['wallFootprintViolations'],
                'provisionalJunctionStations': checks['unresolvedJunctionStations'],
                'stationsBelowObservedLoad': speed['acceptance']['stationsBelowObservedSettledLoad'],
            }
    return {
        'variant': folder.name, 'paceWeight': weight, 'geometryPasses': passes,
        'materialViolations': checks['footprintViolations'],
        'wallViolations': checks['wallFootprintViolations'],
        'optimizerConverged': line['optimizer']['success'],
    }


def traversal(folder):
    line = read(folder / 'line_candidate.json')
    speed = read(folder / 'speed_candidate.json')
    v = np.array([row['targetSpeedKph'] / 3.6 for row in speed['stations']])
    times = 2 * np.array(line['segmentLengthsM']) / (v + np.roll(v, -1))
    return np.array([row['offsetM'] for row in line['stations']]), times


def polish_local(folder, reference, alternatives, passes, *, window_stations=80):
    base, base_times = traversal(reference)
    donors = [traversal(candidate) for candidate in alternatives]
    scores = np.array([base_times - times for _, times in donors])
    offsets = base.copy()
    # Compare adjacent regions under the same forward/backward solver. Fade
    # every substitution over the first and last quarters of its region,
    # then recompute the entire lap before accepting the blend.
    blocks = np.array_split(np.arange(len(base)), max(1, round(len(base) / window_stations)))
    for block in blocks:
        gains = scores[:, block].sum(axis=1)
        winner = int(np.argmax(gains))
        if gains[winner] <= .08:
            continue
        edge = np.arange(len(block))
        phase = np.minimum(1, np.minimum(edge, edge[::-1]) / (len(block) / 4))
        blend = phase * phase * (3 - 2 * phase)
        offsets[block] += blend * (donors[winner][0][block] - base[block])
    if np.array_equal(base, offsets):
        return None
    return check_variant(folder, 0, None, base, passes, offsets=offsets)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--weights', type=float, nargs='+', default=[.15, 2, 6])
    parser.add_argument('--max-geometry-passes', type=int, default=6)
    args = parser.parse_args()
    output = args.output.resolve()
    if output == ARCHIVE or ARCHIVE.is_relative_to(output):
        parser.error('Use a separate report directory for the search')
    if len(set(args.weights)) != len(args.weights) or any(
        not math.isfinite(weight) or weight <= 0 for weight in args.weights
    ):
        parser.error('Pace weights must be positive, distinct finite values')
    if args.max_geometry_passes < 1:
        parser.error('At least one geometry check is required')

    minimum_bend = output / 'minimum_bend'
    default = check_variant(minimum_bend, 0, None, None, args.max_geometry_passes)
    results = [default]
    if default.get('runnableEnvelope'):
        baseline_line = read(minimum_bend / 'line_candidate.json')
        baseline_speed = read(minimum_bend / 'speed_candidate.json')
        seed = np.array([row['offsetM'] for row in baseline_line['stations']])
        weights = apex_weights(baseline_speed)
        for weight in args.weights:
            destination = output / f'pace_{weight:g}'
            destination.mkdir(exist_ok=True)
            bounds = destination / 'line_constraints.json'
            if not bounds.exists():
                shutil.copy2(minimum_bend / bounds.name, bounds)
            results.append(check_variant(destination, weight, weights, seed, args.max_geometry_passes))

    accepted = [row for row in results if row.get('runnableEnvelope')]
    best = min(accepted, key=lambda row: row['plannedLapSeconds'], default=None)
    if len(accepted) > 1:
        polished = polish_local(output / 'local_pace', output / best['variant'],
            [output / row['variant'] for row in accepted if row is not best], args.max_geometry_passes)
        if polished:
            results.append(polished)
            if polished.get('runnableEnvelope') and polished['plannedLapSeconds'] < best['plannedLapSeconds']:
                best = polished
    summary = {
        'archivedModelSeconds': read(ARCHIVE / 'speed_candidate.json')['idealizedSteadyLapTimeSeconds'],
        'selectedVariant': best and best['variant'],
        'candidates': results,
        'runtimeValidated': False,
    }
    (output / 'comparison.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
    print(json.dumps(summary, indent=2), flush=True)
    if not best:
        raise SystemExit('No candidate cleared the geometric checks and speed solver')


if __name__ == '__main__':
    main()
