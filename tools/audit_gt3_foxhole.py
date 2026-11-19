"""First-passage Foxhole approach/sector commands, excluding post-damage driving."""
import argparse
import collections
import json
from pathlib import Path


def audit(path):
    counts = collections.Counter()
    checkpoints = {}
    baseline = None
    previous = None
    entry = None
    end = None
    last = None
    exit_reason = 'capture_end'
    brake_episodes = []
    episode = None
    for line in path.open():
        try:
            r = json.loads(line)
        except ValueError:
            continue
        if r.get('type') != 'sample':
            continue
        damage = r.get('engineDamageSum')
        if baseline is None and damage is not None:
            baseline = damage
        if baseline is not None and damage is not None and damage > baseline + .05:
            exit_reason = 'first_added_damage'
            break
        t = r['simTime']
        dt = t - previous if previous is not None else 0
        previous = t
        node = r.get('nearestNodeId', -1)
        if entry is not None and node >= 303:
            end = t
            exit_reason = 'completed_window'
            break
        if not 233 <= node <= 302:
            continue
        if entry is None:
            entry = t
        last = dict(simTime=t, node=node, speedKph=r.get('speedKph'))
        if node in (233, 240, 245, 250, 253, 257, 260, 270, 280, 290, 300) and str(node) not in checkpoints:
            checkpoints[str(node)] = {k: r.get(k) for k in (
                'simTime', 'speedKph', 'brake', 'targetSpeed', 'geometryTargetSpeed',
                'trafficTargetSpeed', 'surfaceTrafficBypass', 'racecraftMode', 'pedalDecision')}
        if not 0 < dt <= .2:
            continue
        counts['observedSeconds'] += dt
        braking = (r.get('brake') or 0) > .05
        if braking:
            counts['brakeSeconds'] += dt
            counts['brakeIntegralSeconds'] += dt * r['brake']
            if r.get('surfaceTrafficBypass'):
                counts['nativeTrafficPathBrakeSeconds'] += dt
            if r.get('racecraftAttacking'):
                counts['attackBrakeSeconds'] += dt
            if r.get('racecraftDefending'):
                counts['defenseBrakeSeconds'] += dt
            reason = (r.get('pedalDecision') or {}).get('reason', 'unknown')
            counts['brakeReason:' + reason] += dt
            if episode is None:
                episode = dict(start=t, startNode=node, seconds=0, entrySpeedKph=r.get('speedKph'))
            episode.update(end=t, endNode=node, exitSpeedKph=r.get('speedKph'))
            episode['seconds'] += dt
        elif episode is not None:
            brake_episodes.append(episode)
            episode = None
    if episode is not None:
        brake_episodes.append(episode)
    return dict(capture=str(path), complete=end is not None, exitReason=exit_reason,
                startSim=entry, endSim=end, elapsedSeconds=end-entry if end is not None else None,
                lastObserved=last, counts=dict(counts), checkpoints=checkpoints, brakeEpisodes=brake_episodes)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('captures', type=Path, nargs='+')
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    result = dict(window=dict(approachFromNode=233, missionSectorFromNode=253, toNode=302),
                  vehicles=[audit(p) for p in args.captures],
                  interpretation=['Recorded brake commands are not automatically unnecessary: inspect the limiting path, corner and closure demand.',
                                  'Only complete windows support traversal-time comparisons; damaged or truncated windows remain explicitly incomplete.',
                                  'Planner speeds use m/s; achieved speeds explicitly named Kph use km/h.'])
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps([dict(capture=v['capture'], complete=v['complete'], elapsedSeconds=v['elapsedSeconds'], counts=v['counts']) for v in result['vehicles']], indent=2))
