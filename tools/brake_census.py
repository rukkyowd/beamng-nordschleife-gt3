"""Brake census and pedal accounting for a GT3 full-telemetry JSONL capture.

Reports, per lap segment: applied-brake seconds, brake applications with their
durations (and how many are short dabs), coast and full-throttle share, the
distance to the binding corner at each brake onset, and which planner reason
owned the brake. This is the measurement WP0 of the pace work is compared against.

Usage: python tools/brake_census.py <capture.jsonl[.gz]> [--output out.json]
Exit: 0 on success, 1 when the capture has no usable samples.
"""
import argparse
import collections
import gzip
import json
import statistics
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SURFACE = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json'


def rows(path):
    stream = gzip.open(path, 'rt', encoding='utf-8') if path.suffix == '.gz' else path.open(encoding='utf-8')
    with stream:
        for line in stream:
            try:
                row = json.loads(line)
            except json.JSONDecodeError:
                continue
            if isinstance(row, dict) and row.get('type', 'sample') == 'sample' and 'simTime' in row:
                yield row


def track_length():
    try:
        return json.loads(SURFACE.read_bytes())['lengthM']
    except Exception:
        return 30000.0


def segment_summary(samples, length, complete=False, maximum_sample_interval=.1):
    """Summarise one lap segment of consecutive samples."""
    brake = collections.Counter()
    pedal = collections.Counter()
    applications = []
    open_application = None
    for previous, row in zip(samples, samples[1:]):
        dt = max(0.0, min(maximum_sample_interval, (row['simTime'] or 0) - (previous['simTime'] or 0)))
        throttle = row.get('throttle') or 0
        pressure = row.get('brake') or 0
        if pressure > .01:
            pedal['brake'] += dt
            plan = row.get('standaloneSoloPlanner') or {}
            reason = (row.get('pedalDecision') or {}).get('reason') or plan.get('reason') or 'unknown'
            native = 'native' if (row.get('pedalDecision') or {}).get('nativeBrake', 0) > .01 else 'added'
            brake[reason + '/' + native] += dt
            if open_application is None:
                constraint = plan.get('targetStation')
                station = plan.get('station')
                distance = ((constraint - station) % length) if None not in (constraint, station) else None
                open_application = {'startSim': row['simTime'], 'stationM': station,
                                    'speedKph': row.get('speedKph'), 'targetStationM': constraint,
                                    'distanceToCornerM': distance,
                                    'previewM': plan.get('brakePreviewDistanceM'),
                                    'pressure': 0.0}
            open_application['pressure'] = max(open_application['pressure'], pressure)
            open_application['endSim'] = row['simTime']
        else:
            if open_application is not None:
                open_application['seconds'] = open_application['endSim'] - open_application['startSim']
                applications.append(open_application)
                open_application = None
            pedal['power' if throttle > .01 else 'coast'] += dt
        if throttle >= .98:
            pedal['fullThrottle'] += dt
        elif throttle > .01:
            pedal['partialThrottle'] += dt
    if open_application is not None:
        open_application['seconds'] = open_application['endSim'] - open_application['startSim']
        applications.append(open_application)
    durations = [a['seconds'] for a in applications]
    distances = [a['distanceToCornerM'] for a in applications if a['distanceToCornerM'] is not None]
    elapsed = max(1e-6, samples[-1]['simTime'] - samples[0]['simTime'])
    return {
        'complete': complete,
        'startSim': samples[0]['simTime'], 'endSim': samples[-1]['simTime'],
        'elapsedSeconds': samples[-1]['simTime'] - samples[0]['simTime'],
        'samples': len(samples),
        'pedalSeconds': {k: round(v, 3) for k, v in pedal.items()},
        'fullThrottleShare': round(pedal['fullThrottle'] / elapsed, 4),
        'brakeSeconds': round(pedal['brake'], 3),
        'brakeShare': round(pedal['brake'] / elapsed, 4),
        'coastSeconds': round(pedal['coast'], 3),
        'powerSeconds': round(pedal['power'], 3),
        'brakeReasonSeconds': {k: round(v, 3) for k, v in brake.most_common()},
        'brakeApplications': len(applications),
        'brakeApplicationSeconds': {
            'median': round(statistics.median(durations), 3) if durations else None,
            'max': round(max(durations), 3) if durations else None,
            'under0.30s': sum(d < .30 for d in durations),
            'under0.15s': sum(d < .15 for d in durations),
        },
        'brakeOnsetDistanceToCornerM': {
            'median': round(statistics.median(distances), 1) if distances else None,
            'min': round(min(distances), 1) if distances else None,
            'max': round(max(distances), 1) if distances else None,
        },
        'brakeOnsets': applications,
        'peakSpeedKph': round(max((r.get('speedKph') or 0) for r in samples), 2),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('capture', type=Path)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()

    length = track_length()
    samples = [r for r in rows(args.capture) if r.get('simTime') is not None]
    if len(samples) < 50:
        print('no usable samples in %s' % args.capture)
        return 1

    segments, current, previous_node, start = [], [], None, samples[0]['simTime']
    for row in samples:
        node = row.get('nearestNodeId')
        if previous_node is not None and node is not None and previous_node > 1000 and node < 15 \
                and row['simTime'] - start > 200:
            segments.append(segment_summary(current, length, complete=True))
            current, start = [], row['simTime']
        previous_node = node
        current.append(row)
    if current:
        segments.append(segment_summary(current, length))

    result = {'capture': str(args.capture), 'trackLengthM': length, 'segments': segments}
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(result, indent=1), encoding='utf-8')
    for index, segment in enumerate(segments):
        print('segment %d: %.1f s, brake %.1f s in %d applications, full throttle %.0f%%'
              % (index, segment['elapsedSeconds'], segment['brakeSeconds'],
                 segment['brakeApplications'], 100 * segment['fullThrottleShare']))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
