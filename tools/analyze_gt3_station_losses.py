"""Station-level time-loss decomposition for a driven GT3 lap against the
offline pace model.

Every metre of the lap belongs to exactly one zone (launch, corner, straight)
and every zone is split with the exact identity

    observed = dt_actual - dt_model = path + plan + exec

    path = (ds_actual - ds_model) / v_actual     extra distance driven
    plan = ds_model * (1/v_target - 1/v_model)   controller target vs envelope
    exec = ds_model * (1/v_actual - 1/v_target)  car vs its own target

A corner zone is then split into entry / apex / exit sub-windows, each with
its own path/plan/exec, so the mechanisms are measured per window rather than
shared out:

    brake-onset error  = net (plan+exec) from the model brake start to the apex
    minimum-speed error= net from apex-window start to apex-window end
    exit-speed error   = net from the apex window to the corner end

Nothing is apportioned: the zones partition the driven arc and each window is
computed from its own frames.

Usage:
  python tools/analyze_gt3_station_losses.py \
      --capture <gt3_fulltelemetry_RUN_veh_ID.jsonl> --run RUN --vehicle ID \
      --model reports/surface_model/pace_search_20261122/hedwigshoehe_margin \
      --out reports/station_losses/RUN [--bin-m 100] [--top 12]
"""
import argparse
import bisect
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
USER = Path.home() / 'AppData/Local/BeamNG/BeamNG.drive/current'
CAUSES = ('path', 'plan', 'brake', 'apex', 'exit', 'straight', 'launch')


# --------------------------------------------------------------------------
# model
# --------------------------------------------------------------------------
def load_model(model_dir):
    geo = json.loads((model_dir / 'surface_model.json').read_text(encoding='utf-8'))
    speed = json.loads((model_dir / 'speed_candidate.json').read_text(encoding='utf-8'))
    stations, plan = geo['stations'], speed['stations']
    if len(stations) != len(plan):
        raise SystemExit('model geometry and speed plan differ in station count')

    points = [s['preferred'] for s in stations]
    arc = [0.0]
    for a, b in zip(points, points[1:]):
        arc.append(arc[-1] + math.dist(a, b))

    v = [max(1.0, p['targetSpeedKph'] / 3.6) for p in plan]
    ceiling = [max(1.0, p['localCeilingKph'] / 3.6) for p in plan]
    pedal = [p['pedalPhase'] for p in plan]

    corners = []
    i = 0
    while i < len(pedal):
        if pedal[i] != 'brake':
            i += 1
            continue
        j = i
        while j + 1 < len(pedal) and pedal[j + 1] == 'brake':
            j += 1
        apex = min(range(i, j + 1), key=lambda k: v[k])
        # extend past the braking run so the exit phase has real distance
        k = j
        while k + 1 < len(v) and k - apex < 80:
            if v[k + 1] >= 0.98 * ceiling[k + 1] and k - apex > 6:
                break
            k += 1
        corners.append(dict(apexIdx=apex, endIdx=k, startM=arc[i], apexM=arc[apex],
                            endM=arc[k], apexKph=v[apex] * 3.6,
                            exitKph=v[k] * 3.6))
        i = j + 1

    result_path = model_dir / 'result.json'
    planned = (json.loads(result_path.read_text(encoding='utf-8')).get('plannedLapSeconds')
               if result_path.is_file() else None)
    return dict(points=points, arc=arc, length=arc[-1], v=v, ceiling=ceiling,
                pedal=pedal, corners=corners, plannedLapSeconds=planned,
                hashes=geo.get('sourceHashes') or {})


def station_at(arc, m):
    lo, hi = 0, len(arc) - 1
    while lo < hi:
        mid = (lo + hi + 1) // 2
        if arc[mid] <= m:
            lo = mid
        else:
            hi = mid - 1
    return lo


# --------------------------------------------------------------------------
# capture -> arc coordinate
# --------------------------------------------------------------------------
def frames(path):
    with path.open(encoding='utf-8') as stream:
        for line in stream:
            try:
                row = json.loads(line)
            except ValueError:
                continue
            if row.get('type') == 'sample':
                yield row


def project(points, arc, hint, p, window=40):
    n = len(points)
    best = (1e18, 0.0, 0.0, hint)
    for i in range(max(0, hint - window), min(n - 2, hint + window) + 1):
        a, b = points[i], points[i + 1]
        sx, sy = b[0] - a[0], b[1] - a[1]
        seg = sx * sx + sy * sy
        t = 0.0 if seg <= 1e-9 else ((p[0] - a[0]) * sx + (p[1] - a[1]) * sy) / seg
        t = 0.0 if t < 0 else (1.0 if t > 1 else t)
        qx, qy = a[0] + t * sx, a[1] + t * sy
        d2 = (p[0] - qx) ** 2 + (p[1] - qy) ** 2
        if d2 < best[0]:
            lateral = math.copysign(math.sqrt(d2), sx * (p[1] - a[1]) - sy * (p[0] - a[0]))
            best = (d2, arc[i] + t * (arc[i + 1] - arc[i]), lateral, i)
    return best[1], best[2], best[3]


def track(model, capture):
    """Arc coordinate per frame on a three-copy unrolled line.

    The grid sits a few metres before the end of the surveyed line, so one
    copy would place the whole lap at station zero.
    """
    points, arc, length = model['points'], model['arc'], model['length']
    tiled_points = points * 3
    tiled_arc = arc + [a + length for a in arc] + [a + 2 * length for a in arc]

    first = next((r for r in frames(capture) if r.get('posXYZ')), None)
    if first is None:
        raise SystemExit('capture has no positioned frames')
    p0 = first['posXYZ']
    seed = min(range(len(points)),
               key=lambda i: (p0[0] - points[i][0]) ** 2 + (p0[1] - points[i][1]) ** 2)
    hint = len(points) + seed

    rows = []
    for row in frames(capture):
        p = row.get('posXYZ')
        if not p:
            continue
        s, lateral, hint = project(tiled_points, tiled_arc, hint, p)
        rows.append(dict(s=s - length, lateral=lateral, t=row['simTime'],
                         speed=row.get('speedMps') or (row.get('speedKph') or 0) / 3.6,
                         target=row.get('targetSpeed') or row.get('geometryTargetSpeed'),
                         brake=row.get('brake') or 0.0, throttle=row.get('throttle') or 0.0,
                         node=row.get('nearestNodeId'), pos=p,
                         sector=row.get('sectorName'),
                         hash=row.get('surfaceModelSourceHash')))
    return rows


# --------------------------------------------------------------------------
# exact window statistics
# --------------------------------------------------------------------------
def build_series(rows, s0):
    """Monotone arc/time/distance series used for exact window boundaries."""
    u = [r['s'] - s0 for r in rows]
    cum = [0.0]
    for a, b in zip(rows, rows[1:]):
        cum.append(cum[-1] + math.dist(a['pos'], b['pos']))
    invc = []
    for r in rows:
        v_c = r['target'] if isinstance(r['target'], (int, float)) and r['target'] > 1 \
            else max(0.5, r['speed'])
        invc.append(1.0 / max(0.5, v_c))
    return dict(u=u, t=[r['t'] for r in rows], cum=cum, invc=invc)


def _at(series, key, m):
    """Linear interpolation of a series at arc coordinate m."""
    u, arr = series['u'], series[key]
    i = bisect.bisect_left(u, m)
    if i <= 0:
        return arr[0]
    if i >= len(u):
        return arr[-1]
    span = u[i] - u[i - 1]
    f = 0.0 if span <= 0 else (m - u[i - 1]) / span
    return arr[i - 1] + f * (arr[i] - arr[i - 1])


def window_stats(model, series, s0, u0, u1, span):
    """Exact path/plan/exec split over one driven arc window."""
    u0, u1 = max(0.0, u0), min(span, u1)
    if u1 - u0 < 5.0:
        return None
    u = series['u']
    if u1 <= u[0] or u0 >= u[-1]:
        return None
    ds_a = _at(series, 'cum', u1) - _at(series, 'cum', u0)
    dt_a = _at(series, 't', u1) - _at(series, 't', u0)
    if ds_a <= 0 or dt_a <= 0:
        return None
    # distance spent at each commanded speed, integrated over the exact window
    ds_c = 0.0
    lo = bisect.bisect_left(u, u0)
    hi = bisect.bisect_left(u, u1)
    for k in range(max(0, lo - 1), min(len(u) - 1, hi)):
        a, b = max(u0, u[k]), min(u1, u[k + 1])
        if b > a:
            ds_c += (b - a) * series['invc'][k]
    if ds_c <= 0:
        return None

    length, arc, n = model['length'], model['arc'], len(model['arc'])
    total = u1 - u0
    ds_m = dt_m = 0.0
    idx = station_at(arc, (s0 + u0) % length)
    covered = 0.0
    k = 0
    while covered < total and k < 2 * n:
        i = (idx + k) % n
        ds = (arc[i + 1] - arc[i]) if i + 1 < n else (length - arc[i])
        frac = min(1.0, max(0.0, (total - covered) / ds)) if ds > 0 else 0.0
        ds_m += ds * frac
        dt_m += ds * frac / model['v'][i]
        covered += ds
        k += 1

    v_a = ds_a / dt_a
    v_m = ds_m / dt_m if dt_m > 0 else v_a
    v_c = ds_a / ds_c if ds_c > 0 else v_a
    return dict(u0=u0, u1=u1, ds_a=ds_a, ds_m=ds_m, dt_a=dt_a, dt_m=dt_m,
                path=(ds_a - ds_m) / v_a,
                plan=ds_m * (1.0 / v_c - 1.0 / v_m),
                exec_=ds_m * (1.0 / v_a - 1.0 / v_c),
                observed=dt_a - dt_m,
                vActual=v_a * 3.6, vModel=v_m * 3.6, vTarget=v_c * 3.6)


def build_zones(model, rows, s0, span, launch_end):
    """Launch + merged corner zones + the straight stretches between them."""
    corners = []
    for c in model['corners']:
        for shift in (0.0, model['length'], -model['length']):
            start, end = c['startM'] + shift - s0, c['endM'] + shift - s0
            if end <= 0 or start >= span or end - start < 10:
                continue
            apex = c['apexM'] + shift - s0
            corners.append(dict(start=start, end=end, apex=apex,
                                apexKph=c['apexKph'], exitKph=c['exitKph'],
                                apexIdx=c['apexIdx'], endIdx=c['endIdx']))
            break
    corners.sort(key=lambda c: c['start'])

    merged = []
    for c in corners:
        if merged and c['start'] <= merged[-1]['end'] - 5:
            m = merged[-1]
            m['end'] = max(m['end'], c['end'])
            if c['apexKph'] < m['apexKph']:
                m['apex'], m['apexKph'], m['apexIdx'], m['endIdx'] = (
                    c['apex'], c['apexKph'], c['apexIdx'], c['endIdx'])
        else:
            merged.append(dict(c))

    zones = []
    cursor = 0.0
    if launch_end > 5:
        zones.append(dict(kind='launch', start=0.0, end=min(launch_end, span)))
        cursor = zones[-1]['end']
    for c in merged:
        start, end = max(cursor, c['start']), min(span, c['end'])
        if end - start < 10:
            cursor = max(cursor, min(span, c['end']))
            continue
        if start - cursor > 0.5:
            zones.append(dict(kind='straight', start=cursor, end=start))
        zones.append(dict(kind='corner', start=start, end=end, apex=c['apex'],
                          apexKph=c['apexKph'], apexIdx=c['apexIdx'],
                          endIdx=c['endIdx']))
        cursor = end
    if span - cursor > 0.5:
        zones.append(dict(kind='straight', start=cursor, end=span))
    return zones


def label_sector(rows, s0, u0, u1):
    counts = {}
    for r in rows:
        u = r['s'] - s0
        if u0 <= u <= u1 and r.get('sector'):
            counts[r['sector']] = counts.get(r['sector'], 0) + 1
    return max(counts, key=counts.get) if counts else None


def onset_error(rows, s0, start):
    """Metres between the model brake start and the nearest brake rise."""
    best = None
    onset = None
    prev_brake = None
    for r in rows:
        u = r['s'] - s0
        if u < start - 250.0:
            prev_brake = r['brake']
            continue
        if u > start + 250.0:
            break
        if prev_brake is not None and prev_brake <= 0.02 and r['brake'] > 0.05:
            d = abs(u - start)
            if best is None or d < best:
                best, onset = d, round(u - start, 1)
        prev_brake = r['brake']
    return onset


def analyse(model, rows, bin_m):
    s0 = rows[0]['s']
    span = rows[-1]['s'] - s0

    launch_end = 0.0
    for r in rows:
        u = r['s'] - s0
        if u > 700.0:
            break
        vt = model['v'][station_at(model['arc'], (s0 + u) % model['length'])]
        if r['speed'] >= max(15.0, 0.98 * vt):
            launch_end = u
            break

    series = build_series(rows, s0)
    zones = build_zones(model, rows, s0, span, launch_end)
    totals = {c: 0.0 for c in CAUSES}
    totals['observed'] = 0.0

    for z in zones:
        if z['kind'] == 'corner':
            win = max(10.0, (z['end'] - z['start']) * 0.10)
            # the three windows must tile the corner exactly (apex can sit
            # outside the zone after merging)
            a0 = min(max(z['apex'] - win, z['start']), z['end'])
            a1 = min(max(z['apex'] + win, z['start']), z['end'])
            entry = window_stats(model, series, s0, z['start'], a0, span)
            apexw = window_stats(model, series, s0, a0, a1, span)
            exitw = window_stats(model, series, s0, a1, z['end'], span)
            parts = [p for p in (entry, apexw, exitw) if p]
            z['path'] = sum(p['path'] for p in parts)
            z['plan'] = sum(p['plan'] for p in parts)
            z['brake'] = entry['exec_'] if entry else 0.0
            z['apexNet'] = apexw['exec_'] if apexw else 0.0
            z['exitNet'] = exitw['exec_'] if exitw else 0.0
            z['observed'] = sum(p['observed'] for p in parts)
            z['dt_a'] = sum(p['dt_a'] for p in parts)
            z['dt_m'] = sum(p['dt_m'] for p in parts)
            z['vActual'] = apexw['vActual'] if apexw else None
            z['vTarget'] = apexw['vTarget'] if apexw else None
            z['sector'] = label_sector(rows, s0, z['start'], z['end'])
            z['onsetErrorM'] = onset_error(rows, s0, z['start'])
            window = [r for r in rows if abs((r['s'] - s0) - z['apex']) <= 60]
            z['apexActualKph'] = (min(r['speed'] for r in window) * 3.6) if window else None
            z['dominant'] = max(('path', 'brake', 'apexNet', 'exitNet'),
                                key=lambda k: z[k])
            totals['path'] += z['path']
            totals['plan'] += z['plan']
            totals['brake'] += z['brake']
            totals['apex'] += z['apexNet']
            totals['exit'] += z['exitNet']
            totals['observed'] += z['observed']
        else:
            w = window_stats(model, series, s0, z['start'], z['end'], span)
            if not w:
                continue
            z.update(w)
            z['sector'] = label_sector(rows, s0, z['start'], z['end'])
            z['dominant'] = 'path' if w['path'] > w['exec_'] else 'exec'
            key = 'launch' if z['kind'] == 'launch' else 'straight'
            totals['path'] += w['path']
            totals['plan'] += w['plan']
            totals['observed'] += w['observed']
            totals[key] += w['exec_']

    totals['closure'] = totals['observed'] - sum(totals[c] for c in CAUSES)
    totals['actualSeconds'] = sum(z['dt_a'] for z in zones if z.get('dt_a'))
    totals['modelSeconds'] = sum(z['dt_m'] for z in zones if z.get('dt_m'))

    bins = []
    nbins = int(math.ceil(span / bin_m)) + 1
    for b in range(nbins):
        w = window_stats(model, series, s0, b * bin_m, (b + 1) * bin_m, span)
        if not w:
            continue
        zone = next((z for z in zones if z['start'] <= b * bin_m < z['end']), None)
        bins.append(dict(bin=b, u0=round(w['u0'], 1), u1=round(w['u1'], 1),
                         vActualKph=round(w['vActual'], 1),
                         vModelKph=round(w['vModel'], 1),
                         vTargetKph=round(w['vTarget'], 1),
                         observed=round(w['observed'], 3),
                         path=round(w['path'], 3), plan=round(w['plan'], 3),
                         exec=round(w['exec_'], 3),
                         zone=(zone['kind'] if zone else None),
                         sector=(zone or {}).get('sector')))

    return dict(s0=s0, span=span, launchEnd=launch_end, zones=zones,
                totals=totals, bins=bins)


def by_segment(zones, width=2000.0):
    """Sum each cause into fixed-length segments of the driven arc."""
    keys = ('path', 'plan', 'brake', 'apex', 'exit', 'straight', 'launch')
    seg = {}
    for z in zones:
        if not z.get('observed'):
            continue
        k = int(((z['start'] + z['end']) / 2) // width)
        s = seg.setdefault(k, dict(start=k * width, **{c: 0.0 for c in keys},
                                   observed=0.0, sectors={}))
        s['observed'] += z['observed']
        s['path'] += z.get('path', 0.0)
        s['plan'] += z.get('plan', 0.0)
        if z['kind'] == 'corner':
            s['brake'] += z.get('brake', 0.0)
            s['apex'] += z.get('apexNet', 0.0)
            s['exit'] += z.get('exitNet', 0.0)
        elif z['kind'] == 'straight':
            s['straight'] += z.get('exec_', 0.0)
        else:
            s['launch'] += z.get('exec_', 0.0)
        if z.get('sector'):
            s['sectors'][z['sector']] = s['sectors'].get(z['sector'], 0) + 1
    out = []
    for k in sorted(seg):
        s = seg[k]
        loss = {c: s[c] for c in keys}
        s['dominant'] = max(loss, key=lambda c: loss[c])
        s['sectors'] = [n for n, _ in sorted(s['sectors'].items(),
                                             key=lambda kv: kv[1], reverse=True)[:3]]
        out.append({k2: (round(v, 2) if isinstance(v, float) else v)
                    for k2, v in s.items()})
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--capture', type=Path, required=True)
    ap.add_argument('--run', required=True)
    ap.add_argument('--vehicle', required=True)
    ap.add_argument('--model', type=Path,
                    default=ROOT / 'reports/surface_model/pace_search_20261122/hedwigshoehe_margin')
    ap.add_argument('--out', type=Path, required=True)
    ap.add_argument('--bin-m', type=float, default=100.0)
    ap.add_argument('--top', type=int, default=12)
    args = ap.parse_args()

    capture = args.capture if args.capture.is_file() else USER / args.capture.name
    model = load_model(args.model)
    rows = track(model, capture)
    r = analyse(model, rows, args.bin_m)

    status_path = ROOT / 'reports/pace_stability_recovery' / args.run / 'status.json'
    official = sectors = None
    if status_path.is_file():
        st = json.loads(status_path.read_text(encoding='utf-8'))
        veh = (st.get('raceTiming') or {}).get('vehicles', {}).get(args.vehicle) or {}
        official, sectors = veh.get('lastLap'), veh.get('lastSectors')

    corners = sorted((z for z in r['zones'] if z['kind'] == 'corner'),
                     key=lambda z: z.get('observed', 0.0), reverse=True)
    straights = sorted((z for z in r['zones'] if z['kind'] == 'straight'),
                       key=lambda z: z.get('observed', 0.0), reverse=True)
    t = r['totals']
    summary = dict(
        run=args.run, vehicle=args.vehicle, capture=str(capture), model=str(args.model),
        modelHash=model['hashes'].get('line_candidate.json'),
        captureModelHash=rows[-1].get('hash'),
        officialLapSeconds=official, officialSectors=sectors,
        modelPlannedLapSeconds=model['plannedLapSeconds'],
        coverageM=round(r['span'], 1), modelLengthM=round(model['length'], 1),
        launchEndM=round(r['launchEnd'], 1),
        totals={k: round(v, 3) for k, v in t.items()},
        corners=[{k: (round(v, 3) if isinstance(v, float) else v) for k, v in z.items()}
                 for z in corners],
        straights=[{k: (round(v, 3) if isinstance(v, float) else v) for k, v in z.items()}
                   for z in straights[:15]],
        bins=r['bins'],
        bySegment=by_segment(r['zones']),
        method=('Zones partition the driven arc. Each window: observed = path + plan + exec, '
                'exact. Corners are split into entry/apex/exit windows, so brake/apex/exit are '
                'measured per window, not apportioned. plan+exec per window is the net time '
                'against the model; plan alone is how far the controller target sat from the '
                'envelope.'))

    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / 'station_losses.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
    with (args.out / 'bins.csv').open('w', encoding='utf-8', newline='') as f:
        f.write('bin,u0,u1,zone,sector,vActualKph,vModelKph,vTargetKph,observed,path,plan,exec\n')
        for b in r['bins']:
            f.write(','.join(str(x) for x in (
                b['bin'], b['u0'], b['u1'], b['zone'] or '', b['sector'] or '',
                b['vActualKph'], b['vModelKph'], b['vTargetKph'],
                b['observed'], b['path'], b['plan'], b['exec'])) + '\n')

    print(json.dumps({k: summary[k] for k in
                      ('run', 'vehicle', 'officialLapSeconds', 'officialSectors',
                       'modelPlannedLapSeconds', 'modelHash', 'captureModelHash',
                       'coverageM', 'launchEndM', 'totals')}, indent=2))
    print('\nCorners by loss (net seconds per cause):')
    for z in corners[:args.top]:
        print('  %7.0f-%7.0f m %6.2fs %-27s dom=%-6s path=%5.2f brake=%5.2f '
              'apex=%5.2f exit=%5.2f planGain=%5.2f apex %5.1f/%5.1f onset %+5.0f m'
              % (z['start'], z['end'], z.get('observed', 0.0), (z.get('sector') or '')[:27],
                 z.get('dominant', ''), z.get('path', 0.0), z.get('brake', 0.0),
                 z.get('apexNet', 0.0), z.get('exitNet', 0.0), z.get('plan', 0.0),
                 z.get('apexActualKph') or 0.0, z.get('apexKph') or 0.0,
                 z.get('onsetErrorM') or 0.0))
    print('\n2 km segments (seconds per cause):')
    for s in summary['bySegment']:
        print('  %5.0f-%5.0f km  %6.2fs  %-5s  path=%5.2f plan=%6.2f brake=%5.2f '
              'apex=%5.2f exit=%5.2f straight=%5.2f launch=%5.2f  %s'
              % (s['start'] / 1000, (s['start'] + 2000) / 1000, s['observed'],
                 s['dominant'], s['path'], s['plan'], s['brake'], s['apex'],
                 s['exit'], s['straight'], s['launch'], ', '.join(s['sectors'])))
    print('\nStraights by loss:')
    for z in straights[:8]:
        print('  %7.0f-%7.0f m %6.2fs %-27s vAct %5.1f vMod %5.1f vTgt %5.1f'
              % (z['start'], z['end'], z.get('observed', 0.0), (z.get('sector') or '')[:27],
                 z.get('vActual', 0.0), z.get('vModel', 0.0), z.get('vTarget', 0.0)))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
