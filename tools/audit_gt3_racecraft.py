"""Report passes, defensive lane locks, and damage from two-car validation traces."""

import argparse
import gzip
import json
from collections import Counter
from pathlib import Path


def read_samples(path):
    open_capture = gzip.open if path.suffix == '.gz' else open
    with open_capture(path, 'rt', encoding='utf-8') as capture:
        for raw in capture:
            try:
                sample = json.loads(raw)
            except json.JSONDecodeError:
                continue
            if sample.get('type') == 'sample':
                yield sample


def audit_capture(path):
    modes = Counter()
    passes, defenses = [], []
    passing, defending = None, None
    baseline_damage, maximum_damage, previous = None, None, None
    defense_requests, observation_gaps = 0, 0
    for row in read_samples(path):
        now = row['simTime']
        damage = row.get('engineDamageSum')
        if damage is not None:
            baseline_damage = damage if baseline_damage is None else baseline_damage
            maximum_damage = damage if maximum_damage is None else max(damage, maximum_damage)
        modes[row.get('racecraftMode', 'unreported')] += 1
        defense_requests += row.get('racecraftDefending') is True

        opponent = row.get('racecraftCommittedOpponent')
        if passing and opponent != passing['opponent']:
            passing.update(endSim=now, releaseReason=row.get('racecraftPassReleaseReason'))
            passing = None
        if opponent is not None and passing is None:
            passing = {'opponent': opponent, 'startSim': now, 'startNode': row.get('nearestNodeId'),
                       'sides': [], 'overlapped': False, 'minimumOutsideClearanceM': None}
            passes.append(passing)
        if passing:
            side = row.get('racecraftCommittedSide')
            if side is not None and (not passing['sides'] or passing['sides'][-1] != side):
                passing['sides'].append(side)
            passing['overlapped'] |= row.get('racecraftPassOverlapped') is True
            observation_gaps += bool(row.get('racecraftPassUnseenS'))
            edge = 'roadEdgeClearanceR' if side == 2 else 'roadEdgeClearanceL'
            clearance = row.get(edge) if side is not None else None
            if clearance is not None:
                old = passing['minimumOutsideClearanceM']
                passing['minimumOutsideClearanceM'] = clearance if old is None else min(old, clearance)

        side = row.get('racecraftDefenseSide')
        if defending and side != defending['side']:
            defending['endSim'] = now
            defending = None
        if side is not None and defending is None:
            defending = {'side': side, 'startSim': now, 'startNode': row.get('nearestNodeId'),
                         'maximumLockRemainingS': 0, 'overlapped': False}
            defenses.append(defending)
        if defending:
            lock = row.get('racecraftDefenseLockRemainingS') or 0
            defending['maximumLockRemainingS'] = max(lock, defending['maximumLockRemainingS'])
            defending['overlapped'] |= row.get('racecraftMode') == 'hold_lane'
        previous = row

    if previous is None:
        raise ValueError(f'No vehicle samples in {path}')
    return dict(capture=path.name, controllerRevision=previous.get('nativeControllerRevision'),
                lastSampleSim=previous['simTime'], modes=modes, passes=passes, defenses=defenses,
                defenseRequestSamples=defense_requests, missingOpponentHeldSamples=observation_gaps,
                baselineDamage=baseline_damage, maximumDamage=maximum_damage,
                damageIncrease=None if maximum_damage is None else maximum_damage - baseline_damage)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('status', type=Path, help='status.json from run_gt3_recovery_check.py')
    parser.add_argument('--capture-dir', type=Path,
                        default=Path.home() / 'AppData/Local/BeamNG/BeamNG.drive/current')
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    status = json.loads(args.status.read_text(encoding='utf-8'))
    timing = status.get('raceTiming', {}).get('vehicles', {})
    report = {'run': status['run'], 'outcome': status['outcome'], 'vehicles': {}}
    for vehicle in status['ids']:
        path = args.capture_dir / f"gt3_fulltelemetry_{status['run']}_veh_{vehicle}.jsonl"
        if not path.exists():
            path = path.with_suffix('.jsonl.gz')
        row = audit_capture(path)
        row['missionTiming'] = timing.get(str(vehicle), {})
        row['finishWrapTimesSim'] = status.get('finishWrapTimesSim', {}).get(str(vehicle), [])
        report['vehicles'][str(vehicle)] = row
    args.output.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
