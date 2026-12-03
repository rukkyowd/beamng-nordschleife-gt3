"""Match clean-air and following telemetry at the same operating point."""

import argparse
import json
from bisect import bisect_left, bisect_right
from collections import defaultdict
from statistics import median

from run_gt3_recovery_check import telemetry_samples


def read_trace(ref):
    run, vehicle = ref.rsplit(':', 1)
    return list(telemetry_samples(run, int(vehicle)))


def station(row):
    return (row.get('standaloneSoloPlanner') or {}).get('station')


def eligible(row, low, high):
    position = station(row)
    return (position is not None and low <= position < high and (row.get('gear') or 0) > 0
            and row.get('throttle') is not None and row.get('brake') is not None
            and row.get('steering') is not None and row.get('speedMps', 0) >= 15)


def difference(following, clean, key, tolerance):
    return abs(following[key] - clean[key]) / tolerance


def compare(clean, following, leaders, low, high, minimum_gap=4, maximum_gap=30,
            minimum_lateral=0, maximum_lateral=.65, minimum_corner_acceleration=0):
    def comparison_sample(row):
        return (eligible(row, low, high)
                and abs(row.get('accelY') or 0) >= minimum_corner_acceleration)

    controls = sorted((row for row in clean if comparison_sample(row)), key=station)
    control_stations = [station(row) for row in controls]
    leader_times = [row['simTime'] for row in leaders]
    used = set()
    matched = []
    eligible_following = 0
    for row in following:
        if not comparison_sample(row):
            continue
        time = row['simTime']
        index = bisect_left(leader_times, time)
        nearby = leaders[max(0, index - 1):index + 1]
        if not nearby:
            continue
        lead = min(nearby, key=lambda peer: abs(peer['simTime'] - time))
        if abs(lead['simTime'] - time) > .07 or station(lead) is None:
            continue
        s = station(row)
        gap = station(lead) - s - 4.71
        own_offset = row['standaloneSoloPlanner'].get('offset')
        lead_offset = lead['standaloneSoloPlanner'].get('offset')
        if not minimum_gap <= gap <= maximum_gap or own_offset is None or lead_offset is None:
            continue
        lateral_gap = abs(own_offset-lead_offset)
        if not minimum_lateral <= lateral_gap <= maximum_lateral:
            continue
        eligible_following += 1
        best = None
        for i in range(bisect_left(control_stations, s - 3), bisect_right(control_stations, s + 3)):
            peer = controls[i]
            if i in used or peer['gear'] != row['gear']:
                continue
            peer_offset = peer['standaloneSoloPlanner'].get('offset')
            if peer_offset is None or abs(peer_offset - own_offset) > .30:
                continue
            errors = [difference(row, peer, key, tol) for key, tol in (
                ('speedMps', .7), ('throttle', .05), ('brake', .03), ('steering', .03))]
            if max(errors) > 1:
                continue
            cost = sum(errors) + abs(control_stations[i] - s) / 3
            if best is None or cost < best[0]:
                best = (cost, i)
        if best is not None:
            used.add(best[1])
            matched.append((s, gap, lateral_gap, row, controls[best[1]]))

    def signals(row):
        aero = row.get('aeroForceBodyXYZ') or [None, None, None]
        wheel_loads = [wheel.get('downForce') for wheel in row.get('wheels', ())]
        return dict(longitudinalAccelerationMps2=row.get('accelX'), lateralAccelerationMps2=row.get('accelY'),
                    dragN=-aero[0] if aero[0] is not None else None,
                    downforceN=-aero[2] if aero[2] is not None else None,
                    tireLoadN=sum(wheel_loads) if len(wheel_loads)==4 and all(load is not None for load in wheel_loads) else None,
                    steering=row.get('steering'))

    by_signal = defaultdict(lambda: defaultdict(list))
    peak_speed = None
    for s, _, _, row, peer in matched:
        peak_speed = max(peak_speed or 0, row['speedMps'])
        reference = signals(peer)
        speed_ratio_sq = (row['speedMps'] / peer['speedMps']) ** 2
        block = int(s // 10)
        for key, value in signals(row).items():
            baseline = reference[key]
            if value is None or baseline is None:
                continue
            by_signal[key][block].append(value - baseline)
            if key in ('dragN', 'downforceN'):
                by_signal['speedAdjusted' + key[0].upper() + key[1:]][block].append(
                    value - baseline * speed_ratio_sq)
    effects = {}
    for key, blocks in by_signal.items():
        medians = [median(values) for values in blocks.values()]
        effects[key] = {'stationBlocks': len(medians), 'medianDelta': median(medians),
                        'minimumBlockDelta': min(medians), 'maximumBlockDelta': max(medians)}
    return {'cleanSamples': len(controls), 'wakeSamples': eligible_following, 'matchedSamples': len(matched),
            'maximumMatchedSpeedMps': peak_speed,
            'medianMatchedGapM': median(gap for _, gap, _, _, _ in matched) if matched else None,
            'medianMatchedLateralGapM': median(lateral for _, _, lateral, _, _ in matched) if matched else None,
            'wakeMinusClean': effects}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--clean', required=True, metavar='RUN:VEHICLE')
    parser.add_argument('--following', required=True, metavar='RUN:VEHICLE')
    parser.add_argument('--leader', required=True, metavar='RUN:VEHICLE')
    parser.add_argument('--stations', nargs=2, type=float, required=True, metavar=('START', 'END'))
    parser.add_argument('--gap', nargs=2, type=float, default=(4, 30), metavar=('MIN_M', 'MAX_M'))
    parser.add_argument('--lateral-gap', nargs=2, type=float, default=(0, .65), metavar=('MIN_M', 'MAX_M'))
    parser.add_argument('--min-corner-acceleration', type=float, default=0, metavar='MPS2')
    args = parser.parse_args()
    if not args.stations[0] < args.stations[1]:
        parser.error('stations must be increasing')
    if not 0 <= args.gap[0] < args.gap[1]:
        parser.error('gap must be a nonnegative increasing range')
    if not 0 <= args.lateral_gap[0] < args.lateral_gap[1]:
        parser.error('lateral gap must be a nonnegative increasing range')
    if not args.min_corner_acceleration>=0:
        parser.error('minimum corner acceleration must be nonnegative')
    report = compare(read_trace(args.clean), read_trace(args.following), read_trace(args.leader),
                     *args.stations, *args.gap, *args.lateral_gap, args.min_corner_acceleration)
    print(json.dumps(report, indent=2))
