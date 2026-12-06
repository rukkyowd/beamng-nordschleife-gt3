"""Compare two recorded GT3 laps on one distance grid.

Pace claims need the same corners to be compared on the same ground. This tool
takes two full-telemetry captures and each lap's timed window in mission-clock
seconds, bins both laps at 100 m of planner station, and reports the delta per
bin, per timing sector and inside versus outside the corner-pace keepouts in
``lua/common/gt3/raceSoloPlanner.lua``. The keepout ranges are parsed out of the
source so the split cannot drift from the code that applies them.

The pair must be like-for-like. Both captures print the pace profile and planner
revision they recorded; a recorded pace profile mismatch refuses to compare
unless ``--allow-mismatch`` is passed, because a delta across different driving
profiles is not attributable to a build change. A capture that predates the
identity emitter records no profile at all: that side is labelled unrecorded and
compared, never read as agreement. A revision mismatch is only reported:
comparing two revisions is the usual reason to run this.

Usage, from the repository root:

    python tools/compare_gt3_pace.py --a-report reports/solo-reference/attempt_A \\
        --b-report reports/solo-reference/attempt_B

    python tools/compare_gt3_pace.py --a cap.jsonl --a-start 6.15 --a-end 428.19 \\
        --b cap2.jsonl --b-start 6.20 --b-end 427.33 [--json out.json]

Exit: 0 when both laps were compared, 1 when a lap or the grid has no usable
samples, 2 on a refused pair.
"""
import argparse
import json
import re
from pathlib import Path

from brake_census import SURFACE, rows, track_length

ROOT = Path(__file__).resolve().parents[1]
PLANNER = ROOT / 'lua/common/gt3/raceSoloPlanner.lua'
BIN_M = 100.0
# A station that falls back by more than this between samples crossed the
# start/finish line of the distance basis, not a real reverse.
WRAP_M = 500.0


def keepouts():
    """The corner-pace keepout ranges, read from the planner source."""
    text = PLANNER.read_text(encoding='utf-8')
    match = re.search(r'local cornerPaceKeepouts=\{(.*?)\n\}', text, re.S)
    if not match:
        raise SystemExit('no cornerPaceKeepouts table in %s' % PLANNER)
    return [(int(a), int(b)) for a, b in re.findall(r'\{(\d+)\s*,\s*(\d+)\}', match.group(1))]


def report_lap(directory):
    """Lap one of a harness attempt directory: window and timing sectors."""
    directory = Path(directory)
    laps_path, result_path = directory / 'laps.json', directory / 'result.json'
    if laps_path.is_file():
        lap = json.loads(laps_path.read_text(encoding='utf-8'))[0]
        return {'start': lap['startClock'], 'end': lap['endClock'],
                'seconds': lap['durationS'], 'sectors': lap.get('sectors'),
                'source': str(laps_path)}
    result = json.loads(result_path.read_text(encoding='utf-8'))
    state = result.get('finalState') or {}
    if state.get('lastLap') is None or state.get('lapStart') is None:
        raise SystemExit('%s has no official lap' % directory)
    return {'start': state['lapStart'] - state['lastLap'], 'end': state['lapStart'],
            'seconds': state['lastLap'], 'sectors': state.get('lastSectors'),
            'source': str(result_path)}


def window_samples(capture, start, end, length):
    """(mission clock, unwrapped station) for every sample inside the window."""
    out, offset, previous = [], 0.0, None
    for row in rows(capture):
        clock = row.get('missionSimTime')
        planner = row.get('standaloneSoloPlanner') or {}
        station = planner.get('station')
        if clock is None or station is None:
            continue
        clock += row.get('contextAgeSim') or 0
        if not start <= clock <= end:
            continue
        station += offset
        if previous is not None and station < previous - WRAP_M:
            offset += length
            station += length
        previous = station
        out.append((clock, station))
    return out


def identity(capture, start, end):
    """The pace profile and planner revision the capture actually recorded."""
    profiles, revisions = set(), set()
    for row in rows(capture):
        clock = row.get('missionSimTime')
        if clock is None:
            continue
        clock += row.get('contextAgeSim') or 0
        if not start <= clock <= end:
            continue
        planner = row.get('standaloneSoloPlanner') or {}
        if planner.get('paceProfile'):
            profiles.add(planner['paceProfile'])
        if planner.get('plannerRevision'):
            revisions.add(planner['plannerRevision'])
    return sorted(profiles), sorted(revisions)


def bin_crossings(samples):
    """Time at which the lap first reaches each 100 m boundary."""
    crossings = {}
    for (t0, d0), (t1, d1) in zip(samples, samples[1:]):
        if d1 <= d0:
            continue
        first = int(d0 // BIN_M) + 1
        last = int(d1 // BIN_M)
        for step in range(first, last + 1):
            boundary = step * BIN_M
            fraction = (boundary - d0) / (d1 - d0)
            crossings.setdefault(boundary, t0 + fraction * (t1 - t0))
    return crossings


def bin_seconds(samples):
    crossings = bin_crossings(samples)
    boundaries = sorted(crossings)
    return {start: crossings[start + BIN_M] - crossings[start]
            for start in boundaries[:-1] if start + BIN_M in crossings}


def overlaps(station, ranges):
    return [name for lo, hi in ranges for name in ([f'{lo}-{hi}'] if lo <= station < hi else [])]


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--a', type=Path, help='capture of the reference lap')
    parser.add_argument('--a-start', type=float, help='reference lap start clock (s)')
    parser.add_argument('--a-end', type=float, help='reference lap end clock (s)')
    parser.add_argument('--b', type=Path, help='capture of the compared lap')
    parser.add_argument('--b-start', type=float)
    parser.add_argument('--b-end', type=float)
    parser.add_argument('--a-report', type=Path, help='attempt directory with laps.json or result.json')
    parser.add_argument('--b-report', type=Path)
    parser.add_argument('--json', type=Path, help='write the full comparison here')
    parser.add_argument('--allow-mismatch', action='store_true',
                        help='compare even when the pace profiles differ')
    parser.add_argument('--require-same-revision', action='store_true',
                        help='refuse a pair whose planner revisions differ')
    args = parser.parse_args()

    lap_a = report_lap(args.a_report) if args.a_report else {
        'start': args.a_start, 'end': args.a_end, 'seconds': None, 'sectors': None,
        'source': 'command line'}
    lap_b = report_lap(args.b_report) if args.b_report else {
        'start': args.b_start, 'end': args.b_end, 'seconds': None, 'sectors': None,
        'source': 'command line'}
    capture_a = args.a or json.loads((Path(args.a_report) / 'attempt.json')
                                     .read_text(encoding='utf-8'))['telemetry']
    capture_b = args.b or json.loads((Path(args.b_report) / 'attempt.json')
                                     .read_text(encoding='utf-8'))['telemetry']
    capture_a, capture_b = Path(capture_a), Path(capture_b)
    for label, lap, capture in (('A', lap_a, capture_a), ('B', lap_b, capture_b)):
        if lap['start'] is None or lap['end'] is None:
            parser.error('%s needs a lap window' % label)
        if not capture.is_file():
            raise SystemExit('%s capture is missing: %s' % (label, capture))

    profiles_a, revisions_a = identity(capture_a, lap_a['start'], lap_a['end'])
    profiles_b, revisions_b = identity(capture_b, lap_b['start'], lap_b['end'])
    identity_a = {'profiles': profiles_a, 'revisions': revisions_a,
                  'recorded': bool(profiles_a or revisions_a)}
    identity_b = {'profiles': profiles_b, 'revisions': revisions_b,
                  'recorded': bool(profiles_b or revisions_b)}
    # Both sides recorded a profile and they disagree: that is a real mismatch.
    # An unrecorded side is unknown, not equal, and the output says so.
    mismatch = bool(profiles_a and profiles_b and profiles_a != profiles_b)
    revision_change = bool(revisions_a and revisions_b and revisions_a != revisions_b)
    refused = ((mismatch and not args.allow_mismatch)
               or (revision_change and args.require_same_revision))
    if refused:
        print(json.dumps({'refused': 'pair is not like-for-like',
                          'reason': 'pace profile' if mismatch else 'planner revision',
                          'a': identity_a, 'b': identity_b}, indent=2))
        return 2

    length = track_length()
    samples_a = window_samples(capture_a, lap_a['start'], lap_a['end'], length)
    samples_b = window_samples(capture_b, lap_b['start'], lap_b['end'], length)
    bins_a, bins_b = bin_seconds(samples_a), bin_seconds(samples_b)
    common = sorted(set(bins_a) & set(bins_b))
    if not common:
        print(json.dumps({'error': 'no shared 100 m bins',
                          'a': len(samples_a), 'b': len(samples_b)}))
        return 1

    deltas = {start: bins_b[start] - bins_a[start] for start in common}
    total = sum(deltas.values())
    ranges = keepouts()
    inside = [start for start in common if overlaps(start + BIN_M / 2, ranges)]
    in_keepout = sum(deltas[start] for start in inside)
    outside = total - in_keepout
    worst = sorted(deltas.items(), key=lambda item: -abs(item[1]))[:10]

    def sector_row(a_sectors, b_sectors):
        if not a_sectors or not b_sectors or len(a_sectors) != len(b_sectors):
            return None
        return [{'sector': index + 1, 'aSeconds': a, 'bSeconds': b, 'deltaSeconds': b - a}
                for index, (a, b) in enumerate(zip(a_sectors, b_sectors))]

    result = {
        'trackLengthM': length,
        'gridM': BIN_M,
        'coveredBins': len(common),
        'coveredFromM': common[0],
        'coveredToM': common[-1] + BIN_M,
        'note': 'bins are shared 100 m boundaries, so the first partial 100 m of both '
                'laps is excluded from the delta but not from the official lap time',
        'a': {'capture': str(capture_a), 'window': [lap_a['start'], lap_a['end']],
              'seconds': lap_a['seconds'], 'sectors': lap_a['sectors'],
              'source': lap_a['source'], 'identity': identity_a},
        'b': {'capture': str(capture_b), 'window': [lap_b['start'], lap_b['end']],
              'seconds': lap_b['seconds'], 'sectors': lap_b['sectors'],
              'source': lap_b['source'], 'identity': identity_b},
        'identityMismatch': mismatch,
        'totalDeltaSeconds': total,
        'officialDeltaSeconds': (lap_b['seconds'] - lap_a['seconds']
                                 if None not in (lap_a['seconds'], lap_b['seconds']) else None),
        'sectors': sector_row(lap_a['sectors'], lap_b['sectors']),
        'sectorSource': 'timing authority sector times recorded with each lap; '
                        'not reconstructed from sectorName',
        'keepoutsM': [{'startM': lo, 'endM': hi} for lo, hi in ranges],
        'keepoutBins': len(inside),
        'inKeepoutDeltaSeconds': in_keepout,
        'outsideKeepoutDeltaSeconds': outside,
        'worstBins': [{'startM': start, 'deltaSeconds': delta,
                       'keepout': bool(overlaps(start + BIN_M / 2, ranges))}
                      for start, delta in sorted(worst)],
        'bins': [{'startM': start, 'aSeconds': bins_a[start], 'bSeconds': bins_b[start],
                  'deltaSeconds': deltas[start]} for start in common],
    }

    print('%s  %.3f s  %s' % ('A', lap_a['seconds'] or float('nan'),
                              ' '.join(lap_a['sectors'] and ['%.3f' % s for s in lap_a['sectors']] or [])))
    print('%s  %.3f s  %s' % ('B', lap_b['seconds'] or float('nan'),
                              ' '.join(lap_b['sectors'] and ['%.3f' % s for s in lap_b['sectors']] or [])))
    print('A %s %s%s' % (profiles_a, revisions_a,
                         '' if identity_a['recorded'] else '  (identity not recorded)')
          if identity_a['recorded'] else 'A identity not recorded (capture predates the emitter)')
    print('B %s %s%s' % (profiles_b, revisions_b,
                         '' if identity_b['recorded'] else '  (identity not recorded)')
          if identity_b['recorded'] else 'B identity not recorded (capture predates the emitter)')
    if mismatch:
        print('WARNING the pace profiles differ; the delta is not a build comparison')
    if revisions_a != revisions_b:
        print('revision change %s -> %s' % (revisions_a, revisions_b))
    print('grid %d bins over %.0f-%.0f m (first partial 100 m excluded from the delta)'
          % (len(common), common[0], common[-1] + BIN_M))
    print('total delta %+.3f s (official %s)'
          % (total, '%+.3f s' % (lap_b['seconds'] - lap_a['seconds'])
             if None not in (lap_a['seconds'], lap_b['seconds']) else 'n/a'))
    if result['sectors']:
        for row in result['sectors']:
            print('  sector %d  %.3f -> %.3f  %+.3f s'
                  % (row['sector'], row['aSeconds'], row['bSeconds'], row['deltaSeconds']))
    print('in keepouts %+.3f s over %d bins; outside %+.3f s' % (in_keepout, len(inside), outside))
    print('worst bins:')
    for start, delta in worst:
        print('  %6.0f m  %+.3f s%s' % (start, delta,
                                        '  (keepout)' if overlaps(start + BIN_M / 2, ranges) else ''))
    if args.json:
        args.json.parent.mkdir(parents=True, exist_ok=True)
        args.json.write_text(json.dumps(result, indent=1) + '\n', encoding='utf-8')
        print('wrote %s' % args.json)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
