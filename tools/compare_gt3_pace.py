"""Compare two recorded GT3 laps on one distance grid.

Pace claims need the same corners compared on the same ground, so this tool
uses a single bin metric: 100 m of planner station. Two things come out of it:

* **Time per bin.** Both laps are binned at 100 m and the delta is reported per
  bin, per timing sector and split inside versus outside the corner-pace
  keepouts in ``lua/common/gt3/raceSoloPlanner.lua``. The keepout ranges are
  parsed out of the source so the split cannot drift from the code that applies
  them.
* **Corner state per bin.** The sample nearest each bin midpoint carries the
  speed, measured and modelled wheel load, downward aero and whether the
  corner-pace extra was live. Bins where both laps are cornering (|kL| >=
  0.005/m) give the median speed and load deltas, plus applied brake seconds per
  third of the lap. This replaced ``compare_gt3_corner_pace.py``, which binned
  the same captures at 10 m; there is now one grid to argue about.

The pair must be like-for-like. Both captures print the pace profile and planner
revision they recorded; a recorded pace profile mismatch refuses to compare
unless ``--allow-mismatch`` is passed, because a delta across different driving
profiles is not attributable to a build change. A capture that predates the
identity emitter records no profile at all: that side is labelled unrecorded and
compared, never read as agreement. A revision mismatch is only reported:
comparing two revisions is the usual reason to run this. Two harness reports
with different ``surfaceSha256`` are refused outright.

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
from statistics import median

from brake_census import rows, track_length

ROOT = Path(__file__).resolve().parents[1]
PLANNER = ROOT / 'lua/common/gt3/raceSoloPlanner.lua'
BIN_M = 100.0
# A station that falls back by more than this between samples crossed the
# start/finish line of the distance basis, not a real reverse.
WRAP_M = 500.0
# The same curvature floor raceSoloPlanner uses to call a row a corner.
CORNER_CURVATURE = .005
BANDS = ((0, 7000), (7000, 14000), (14000, float('inf')))


def keepouts():
    """The corner-pace keepout ranges, read from the planner source."""
    text = PLANNER.read_text(encoding='utf-8')
    match = re.search(r'local cornerPaceKeepouts=\{(.*?)\n\}', text, re.S)
    if not match:
        raise SystemExit('no cornerPaceKeepouts table in %s' % PLANNER)
    return [(int(a), int(b)) for a, b in re.findall(r'\{(\d+)\s*,\s*(\d+)\}', match.group(1))]


def report_lap(directory):
    """Lap one of a harness attempt directory: window, sectors and surface hash."""
    directory = Path(directory)
    laps_path, result_path = directory / 'laps.json', directory / 'result.json'
    attempt_path = directory / 'attempt.json'
    surface = None
    if attempt_path.is_file():
        surface = json.loads(attempt_path.read_text(encoding='utf-8')).get('surfaceSha256')
    if laps_path.is_file():
        lap = json.loads(laps_path.read_text(encoding='utf-8'))[0]
        return {'start': lap['startClock'], 'end': lap['endClock'],
                'seconds': lap['durationS'], 'sectors': lap.get('sectors'),
                'surfaceSha256': surface, 'source': str(laps_path)}
    result = json.loads(result_path.read_text(encoding='utf-8'))
    state = result.get('finalState') or {}
    if state.get('lastLap') is None or state.get('lapStart') is None:
        raise SystemExit('%s has no official lap' % directory)
    return {'start': state['lapStart'] - state['lastLap'], 'end': state['lapStart'],
            'seconds': state['lastLap'], 'sectors': state.get('lastSectors'),
            'surfaceSha256': result.get('surfaceSha256') or surface, 'source': str(result_path)}


def lap_scan(capture, start, end, length):
    """One pass over a capture: identity, unwrapped station and the bin fields."""
    samples, profiles, revisions = [], set(), set()
    offset, previous = 0.0, None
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
        station = planner.get('station')
        if station is None:
            continue
        station += offset
        if previous is not None and station < previous - WRAP_M:
            offset += length
            station += length
        previous = station
        aero = row.get('aeroForceBodyXYZ')
        samples.append({
            'clock': clock, 'station': station,
            'corner': abs(planner.get('lateralCurvature') or 0) >= CORNER_CURVATURE,
            'speedKph': row.get('speedKph'),
            'observedLoad': planner.get('observedNormalLoad'),
            'modelLoad': planner.get('normalLoad'),
            'downwardAeroN': -aero[2] if isinstance(aero, list) and len(aero) > 2 else None,
            'brake': row.get('brake') or 0.0,
            'bonus': bool(planner.get('cornerGripBonus')),
            'lift': bool(planner.get('attackLift')),
        })
    return samples, sorted(profiles), sorted(revisions)


def bin_crossings(samples):
    """Time at which the lap first reaches each 100 m boundary."""
    crossings = {}
    for previous, row in zip(samples, samples[1:]):
        d0, d1 = previous['station'], row['station']
        if d1 <= d0:
            continue
        for step in range(int(d0 // BIN_M) + 1, int(d1 // BIN_M) + 1):
            boundary = step * BIN_M
            fraction = (boundary - d0) / (d1 - d0)
            crossings.setdefault(boundary, previous['clock'] + fraction * (row['clock'] - previous['clock']))
    return crossings


def bin_seconds(samples):
    crossings = bin_crossings(samples)
    boundaries = sorted(crossings)
    return {start: crossings[start + BIN_M] - crossings[start]
            for start in boundaries[:-1] if start + BIN_M in crossings}


def nearest_bins(samples):
    """The sample closest to each 100 m bin midpoint, one per bin."""
    chosen = {}
    for sample in samples:
        key = int(sample['station'] // BIN_M)
        distance = abs(sample['station'] - (key + .5) * BIN_M)
        best = chosen.get(key)
        if best is None or distance < best[0]:
            chosen[key] = (distance, sample)
    return {key: sample for key, (_, sample) in chosen.items()}


def distribution(pairs, field):
    values = [(old[field], new[field]) for old, new in pairs
              if None not in (old[field], new[field])]
    if not values:
        return None
    return {'baselineMedian': median(old for old, _ in values),
            'candidateMedian': median(new for _, new in values),
            'medianDelta': median(new - old for old, new in values)}


def corner_comparison(samples_a, samples_b):
    """Corner state on the same 100 m grid the lap delta uses."""
    left, right = nearest_bins(samples_a), nearest_bins(samples_b)
    matched = [(left[key], right[key]) for key in sorted(set(left) & set(right))
               if left[key]['corner'] and right[key]['corner']]
    bands = []
    for low, high in BANDS:
        region = [(old, new) for old, new in matched if low <= new['station'] < high]
        bands.append({
            'stationStartM': low, 'stationEndM': None if high == float('inf') else high,
            'matchedCornerBins': len(region),
            'speedKph': distribution(region, 'speedKph'),
            'measuredWheelLoadMps2': distribution(region, 'observedLoad'),
            'usableModelLoadMps2': distribution(region, 'modelLoad'),
            'downwardAeroN': distribution(region, 'downwardAeroN'),
        })
    return {'matchedCornerBins': len(matched),
            'matching': 'Nearest sample to each 100 m bin midpoint; both samples have |kL| >= 0.005/m.',
            'stationBands': bands}


def pedals(samples):
    """Applied brake, corner-pace bonus and brake-free lift seconds per band."""
    brake = [0., 0., 0.]
    bonus = lift = 0.
    previous = None
    for sample in samples:
        dt = 0. if previous is None else max(0., min(.1, sample['clock'] - previous))
        previous = sample['clock']
        if sample['bonus']:
            bonus += dt
        if sample['lift'] and sample['brake'] <= .01:
            lift += dt
        if sample['brake'] > .01:
            for index, (low, high) in enumerate(BANDS):
                if low <= sample['station'] < high:
                    brake[index] += dt
                    break
    return {'appliedBrakeSeconds': [round(value, 3) for value in brake],
            'cornerBonusSeconds': round(bonus, 3), 'brakeFreeLiftSeconds': round(lift, 3)}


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
        'surfaceSha256': None, 'source': 'command line'}
    lap_b = report_lap(args.b_report) if args.b_report else {
        'start': args.b_start, 'end': args.b_end, 'seconds': None, 'sectors': None,
        'surfaceSha256': None, 'source': 'command line'}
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

    refused_surface = bool(lap_a['surfaceSha256'] and lap_b['surfaceSha256']
                           and lap_a['surfaceSha256'] != lap_b['surfaceSha256'])

    length = track_length()
    samples_a, profiles_a, revisions_a = lap_scan(capture_a, lap_a['start'], lap_a['end'], length)
    samples_b, profiles_b, revisions_b = lap_scan(capture_b, lap_b['start'], lap_b['end'], length)
    identity_a = {'profiles': profiles_a, 'revisions': revisions_a,
                  'recorded': bool(profiles_a or revisions_a)}
    identity_b = {'profiles': profiles_b, 'revisions': revisions_b,
                  'recorded': bool(profiles_b or revisions_b)}
    # Both sides recorded a profile and they disagree: that is a real mismatch.
    # An unrecorded side is unknown, not equal, and the output says so.
    mismatch = bool(profiles_a and profiles_b and profiles_a != profiles_b)
    revision_change = bool(revisions_a and revisions_b and revisions_a != revisions_b)
    refused = (refused_surface
               or (mismatch and not args.allow_mismatch)
               or (revision_change and args.require_same_revision))
    if refused:
        print(json.dumps({'refused': 'pair is not like-for-like',
                          'reason': 'surface model' if refused_surface
                          else 'pace profile' if mismatch else 'planner revision',
                          'a': identity_a, 'b': identity_b,
                          'surface': [lap_a['surfaceSha256'], lap_b['surfaceSha256']]
                          if refused_surface else None}, indent=2))
        return 2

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

    corners = corner_comparison(samples_a, samples_b)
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
              'surfaceSha256': lap_a['surfaceSha256'],
              'source': lap_a['source'], 'identity': identity_a},
        'b': {'capture': str(capture_b), 'window': [lap_b['start'], lap_b['end']],
              'seconds': lap_b['seconds'], 'sectors': lap_b['sectors'],
              'surfaceSha256': lap_b['surfaceSha256'],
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
        'corners': corners,
        'pedals': {'baseline': pedals(samples_a), 'candidate': pedals(samples_b)},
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
    print('corner state on the same grid: %d matched corner bins' % corners['matchedCornerBins'])
    for band, brake_a, brake_b in zip(corners['stationBands'],
                                      result['pedals']['baseline']['appliedBrakeSeconds'],
                                      result['pedals']['candidate']['appliedBrakeSeconds']):
        speed = band['speedKph'] or {}
        print('  %5.0f-%s m  %3d bins  median speed %s  brake %+.2f s'
              % (band['stationStartM'], 'end' if band['stationEndM'] is None else '%.0f' % band['stationEndM'],
                 band['matchedCornerBins'],
                 '%+.2f kph' % speed['medianDelta'] if speed else 'n/a', brake_b - brake_a))
    if args.json:
        args.json.parent.mkdir(parents=True, exist_ok=True)
        args.json.write_text(json.dumps(result, indent=1) + '\n', encoding='utf-8')
        print('wrote %s' % args.json)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
