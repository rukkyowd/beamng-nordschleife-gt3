"""Summarize one capture without mixing runs or treating targets as achieved pace."""
import argparse
import collections
import json
from pathlib import Path


def brief(row):
    keys = ('simTime', 'nearestNodeId', 'speedKph', 'posXYZ', 'bodySlipAngleDeg',
            'engineDamageSum', 'rawThrottle', 'throttle', 'rawBrake', 'brake',
            'targetSpeed', 'pedalDecision', 'aggression', 'govAgg', 'turnForceCoef',
            'govTf', 'nativeControllerRevision', 'surfaceThermalGripMultiplier',
            'nativeLineOffsetM', 'nativeLineHeadingErrorRad', 'steeringLookAheadM')
    return {k: row.get(k) for k in keys}


def audit(path):
    counts = collections.Counter()
    events = []
    first = last = previous = None
    maximum_node = 0
    max_speed = 0
    for line in path.open(encoding='utf-8'):
        row = json.loads(line)
        if row.get('type') != 'sample':
            continue
        first = first or row
        last = row
        counts['samples'] += 1
        speed = row.get('speedMps') or 0
        maximum_node = max(maximum_node, row.get('nearestNodeId') or 0)
        max_speed = max(max_speed, row.get('speedKph') or 0)
        if speed > 10:
            counts['moving'] += 1
            decision = row.get('pedalDecision') or {}
            counts['pedal:' + str(decision.get('action')) + ':' + str(decision.get('reason'))] += 1
            if (row.get('rawThrottle') or 0) >= .5 and (row.get('throttle') or 0) < .01 and (row.get('brake') or 0) == 0:
                counts['power_request_cut_to_coast'] += 1
            if abs((row.get('aggression') or 0) - (row.get('govAgg') or 0)) > .05:
                counts['aggression_differs_from_request'] += 1
            if abs((row.get('turnForceCoef') or 0) - (row.get('govTf') or 0)) > .05:
                counts['turn_force_differs_from_request'] += 1
        if previous:
            damage_delta = (row.get('engineDamageSum') or 0) - (previous.get('engineDamageSum') or 0)
            slip = abs(row.get('bodySlipAngleDeg') or 0)
            old_slip = abs(previous.get('bodySlipAngleDeg') or 0)
            if damage_delta > 100 or (speed > 10 and slip > 15 and old_slip <= 15):
                if len(events) < 16:
                    events.append({'damageDelta': damage_delta, 'before': brief(previous), 'at': brief(row)})
        previous = row
    return {'file': path.name, 'first': brief(first) if first else None,
            'last': brief(last) if last else None, 'maxNode': maximum_node,
            'maxSpeedKph': max_speed, 'counts': dict(counts), 'events': events}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    user = Path.home() / 'AppData/Local/BeamNG/BeamNG.drive/current'
    paths = sorted(user.glob(f'gt3_fulltelemetry_{args.run}_veh_*.jsonl'))
    if not paths:
        parser.error('No captures found for selected run')
    results = [audit(p) for p in paths]
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(results, indent=2), encoding='utf-8')
    for r in results:
        print(json.dumps({k: r[k] for k in ('file', 'maxNode', 'maxSpeedKph', 'counts')}))
        print(json.dumps({'firstEvents': r['events'][:2], 'last': r['last']}))
