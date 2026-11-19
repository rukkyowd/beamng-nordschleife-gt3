"""Screen recorded no-pedal windows by gear and speed; never installs calibration."""
import argparse
import json
import math
from collections import defaultdict
from pathlib import Path


def audit(paths):
    bins = defaultdict(lambda: defaultdict(list))
    for path in paths:
        previous = None
        settled = 0
        with path.open(encoding='utf-8') as stream:
            for line in stream:
                row = json.loads(line)
                if row.get('type') != 'sample':
                    continue
                if previous is not None:
                    dt = row['simTime'] - previous['simTime']
                    speed = row.get('speedMps', 0)
                    direction = row.get('dirVecXYZ')
                    valid = (0 < dt <= .1 and direction and speed >= 10
                             and row.get('gear', 0) > 0
                             and row.get('gear') == previous.get('gear')
                             and abs(row.get('bodySlipAngleDeg') or 0) < 2.86
                             and abs(row.get('lateralG') or 0) < .35
                             and all((r.get('throttle', 1) < .01
                                      and r.get('brake', 1) < .01
                                      and r.get('parkingbrake', 1) < .01)
                                     for r in (previous, row)))
                    if valid:
                        resistance = -9.80665 * direction[2] - (speed - previous['speedMps']) / dt
                        valid = math.isfinite(resistance) and 0 < resistance < 6.3
                    settled = settled + dt if valid else 0
                    if settled >= .5:
                        key = (row['gear'], int(speed // 5) * 5)
                        bins[key][path.name].append(resistance)
                previous = row
    result = []
    for (gear, speed), runs in sorted(bins.items()):
        values = sorted(v for run in runs.values() for v in run)
        q10 = values[int((len(values) - 1) * .1)]
        result.append(dict(gear=gear, minSpeedMps=speed, maxSpeedMps=speed + 5,
                           samples=len(values), independentFiles=len(runs),
                           perFileSamples={k: len(v) for k, v in runs.items()},
                           q10ResistanceMps2=q10,
                           conservativeCandidateMps2=max(0, q10 - .3),
                           speedFallbackMps2=min(3.5, max(.6, .5 + .0006 * (speed + 2.5)**2))))
    return dict(policy='Evidence only; correlated race samples do not establish isolated coast calibration.', bins=result)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('files', nargs='+', type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    result = audit(args.files)
    args.output.write_text(json.dumps(result, indent=2), encoding='utf-8')
    print(json.dumps({k: v for k, v in result.items() if k != 'bins'}))
    print(json.dumps([{k: v for k, v in row.items() if k != 'perFileSamples'} for row in result['bins']], indent=2))
