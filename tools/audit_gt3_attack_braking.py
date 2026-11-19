"""Describe recorded attack braking; target gaps alone do not prove wasted braking."""
import argparse
import collections
import json
from pathlib import Path


def audit(path, end):
    counts = collections.Counter()
    episodes = []
    current = None
    previous = None
    with path.open() as source:
        for line in source:
            try:
                row = json.loads(line)
            except ValueError:
                continue  # A live capture can end with an incomplete row.
            if row.get('type') != 'sample':
                continue
            now = row.get('simTime')
            if not isinstance(now, (int, float)) or now > end:
                continue
            dt = now - previous if previous is not None else 0
            previous = now
            if not 0 < dt <= .2:
                continue  # Do not count missing telemetry as observed driving.
            counts['observedSeconds'] += dt
            attacking = row.get('racecraftAttacking') is True
            braking = (row.get('brake') or 0) > .05
            traffic = row.get('trafficTargetSpeed')
            native = row.get('nativeTargetSpeedBeforeHelpers')
            geometry = row.get('geometryTargetSpeed')
            if attacking:
                counts['attackingSeconds'] += dt
            if attacking and braking:
                counts['attackBrakingSeconds'] += dt
                counts['attackBrakeIntegralSeconds'] += dt * row['brake']
                mode = row.get('racecraftMode') or 'unknown'
                counts['attackBrakingMode:' + mode] += dt
                if isinstance(traffic, (int, float)) and isinstance(geometry, (int, float)) and traffic + .5 < geometry:
                    counts['attackBrakingTrafficBelowGeometrySeconds'] += dt
                if current is None:
                    current = dict(start=now, end=now, seconds=0, startNode=row.get('nearestNodeId'), examples=[])
                current['end'] = now
                current['seconds'] += dt
                if len(current['examples']) < 3:
                    current['examples'].append(dict(simTime=now, node=row.get('nearestNodeId'), speedKph=row.get('speedKph'), brake=row['brake'], mode=mode, trafficTarget=traffic, nativeTarget=native, geometryTarget=geometry))
            elif current is not None:
                episodes.append(current)
                current = None
    if current is not None:
        episodes.append(current)
    return dict(capture=str(path), counts=dict(counts), longestEpisodes=sorted(episodes, key=lambda e: e['seconds'], reverse=True)[:12])


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('captures', type=Path, nargs='+')
    parser.add_argument('--seconds', type=float, required=True, help='Fixed end time for a reproducible live snapshot')
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    result = dict(endSimTime=args.seconds, vehicles=[audit(p, args.seconds) for p in args.captures], limitations=['Observed commands only; traffic below geometry is not proof of unnecessary braking.', 'Geometry and native targets can refer to different planner horizons; inspect opponent clearance and the full speed envelope before changing control.'])
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps([r['counts'] for r in result['vehicles']], indent=2))
