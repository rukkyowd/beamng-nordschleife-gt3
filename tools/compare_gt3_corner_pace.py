"""Compare corner speeds at equal stations in two clean, official solo laps."""
import argparse
import json
from pathlib import Path
from statistics import median

from brake_census import rows

STATION_STEP = 10
CORNER_CURVATURE = .005
BANDS = ((0, 7000), (7000, 14000), (14000, float('inf')))


def lap_samples(result):
    timing = result['finalState']
    finish = timing['lapStart']
    start = finish - timing['lastLap']
    for sample in rows(Path(result['telemetry'])):
        if sample.get('missionSimTime') is not None:
            clock = sample['missionSimTime'] + (sample.get('contextAgeSim') or 0)
            if start <= clock <= finish:
                yield sample


def profile(result):
    bins = {}
    brake_seconds = [0., 0., 0.]
    previous = None
    bonus_seconds = lift_seconds = 0.
    for sample in lap_samples(result):
        sim_time = sample['simTime']
        dt = 0 if previous is None else max(0., min(.1, sim_time - previous))
        previous = sim_time
        plan = sample.get('standaloneSoloPlanner') or {}
        station = plan.get('station')
        if station is None:
            continue
        if plan.get('cornerGripBonus'):
            bonus_seconds += dt
        if plan.get('attackLift') and (sample.get('brake') or 0) <= .01:
            lift_seconds += dt
        if (sample.get('brake') or 0) > .01:
            index = next(i for i, (low, high) in enumerate(BANDS) if low <= station < high)
            brake_seconds[index] += dt
        key = int(station / STATION_STEP)
        midpoint = (key + .5) * STATION_STEP
        distance = abs(station - midpoint)
        if key not in bins or distance < bins[key][0]:
            aero = sample.get('aeroForceBodyXYZ')
            bins[key] = (distance, {
                'stationM': station, 'corner': abs(plan.get('lateralCurvature') or 0) >= CORNER_CURVATURE,
                'speedKph': sample['speedKph'], 'wheelLoadMps2': plan.get('observedNormalLoad'),
                'usableModelLoadMps2': plan.get('normalLoad'),
                'downwardAeroN': -aero[2] if aero else None,
                'cornerGripBonus': plan.get('cornerGripBonus'),
            })
    return ({key: value for key, (_, value) in bins.items()}, brake_seconds,
            {'cornerBonusSeconds': bonus_seconds, 'brakeFreeWp2LiftSeconds': lift_seconds})


def distribution(pairs):
    if not pairs:
        return {'matchedStations': 0}
    result = {'matchedStations': len(pairs)}
    for field in ('speedKph', 'wheelLoadMps2', 'usableModelLoadMps2', 'downwardAeroN'):
        values = [(old[field], new[field]) for old, new in pairs if None not in (old[field], new[field])]
        if values:
            result[field] = {'baselineMedian': median(old for old, _ in values),
                             'candidateMedian': median(new for _, new in values),
                             'medianDelta': median(new - old for old, new in values)}
    return result


def compare(baseline, candidate):
    for run in (baseline, candidate):
        if not run['cleanOfficialLap'] or run['manifestCar']['sampleHz'] != 25:
            raise ValueError('Both reports must contain a clean official 25 Hz solo lap')
        if len(run['finalState']['ids']) != 1:
            raise ValueError('Both reports must contain one active racer')
    if not baseline.get('surfaceSha256') or baseline['surfaceSha256'] != candidate.get('surfaceSha256'):
        raise ValueError('The reports use different surface models')
    if baseline['finalState'].get('appliedGripReserve') != candidate['finalState'].get('appliedGripReserve'):
        raise ValueError('The reports used different grip reserve overrides')
    left, earlier_brake, earlier_pedals = profile(baseline)
    right, later_brake, later_pedals = profile(candidate)
    matched = [(left[key], right[key]) for key in sorted(left.keys() & right.keys())
               if left[key]['corner'] and right[key]['corner']]
    regions = []
    for (low, high), earlier, later in zip(BANDS, earlier_brake, later_brake):
        region = [(old, new) for old, new in matched if low <= new['stationM'] < high]
        regions.append({'stationStartM': low, 'stationEndM': None if high == float('inf') else high,
                        'allCorners': distribution(region),
                        'cornersWithGripBonus': distribution([(old, new) for old, new in region
                                                              if new['cornerGripBonus']]),
                        'appliedBrakeSeconds': {'baseline': earlier, 'candidate': later, 'delta': later-earlier}})
    return {
        'baselineRunId': baseline['runId'], 'candidateRunId': candidate['runId'],
        'surfaceSha256': baseline['surfaceSha256'],
        'gripReserve': baseline['finalState'].get('appliedGripReserve'),
        'officialLapSeconds': {key: run['finalState']['lastLap'] for key, run in
                               (('baseline', baseline), ('candidate', candidate))},
        'sectorSeconds': {key: run['finalState']['lastSectors'] for key, run in
                          (('baseline', baseline), ('candidate', candidate))},
        'pedals': {'baseline': earlier_pedals, 'candidate': later_pedals},
        'stationBands': regions,
        'matching': 'Nearest sample to each 10 m station midpoint; both samples have |kL| >= 0.005/m.',
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('baseline', type=Path)
    parser.add_argument('candidate', type=Path)
    parser.add_argument('--baseline-surface-receipt', type=Path,
                        help='earlier matched comparison with a recorded hash for this baseline run ID')
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    baseline = json.loads(args.baseline.read_bytes())
    if not baseline.get('surfaceSha256') and args.baseline_surface_receipt:
        receipt = json.loads(args.baseline_surface_receipt.read_bytes())
        matches = [r['surfaceSha256'] for r in receipt['measurements'].values()
                   if r['runId'] == baseline['runId'] and r.get('surfaceSha256')]
        if len(matches) != 1:
            parser.error('The earlier comparison needs one surface hash for this baseline run')
        baseline['surfaceSha256'] = matches[0]
    result = compare(baseline, json.loads(args.candidate.read_bytes()))
    args.output.write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
