"""Streaming audit of unified GT3 JSONL, live road geometry, and sector tuning.

Usage: python tools/analyze_fulltelemetry.py --run RUN --output reports/fulltelemetry/RUN
No previous/slip-only runs are mixed into the selected capture.
"""
import argparse
import collections
import csv
import hashlib
import json
import math
import statistics
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree
from scipy.interpolate import CubicSpline

USER = Path.home() / 'AppData/Local/BeamNG/BeamNG.drive/current'
ROOT = Path(__file__).resolve().parents[1]


def finite(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


def summary(values):
    a = np.asarray(values, dtype=float)
    if not len(a):
        return {'count': 0, 'min': None, 'max': None, 'avg': None, 'p05': None, 'p50': None, 'p95': None}
    return {'count': len(a), 'min': float(a.min()), 'max': float(a.max()), 'avg': float(a.mean()),
            **{f'p{p:02}': float(np.percentile(a, p)) for p in (5, 50, 95)}}


def histogram(values, bins):
    counts, edges = np.histogram(values, bins=bins)
    return {'edges': edges.tolist(), 'counts': counts.tolist(),
            'outsideRange': int(sum(x < bins[0] or x > bins[-1] for x in values))}


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, allow_nan=False), encoding='utf-8')


def track_geometry(manifest, raw, output):
    line = np.array(manifest['nodes'], dtype=float)
    center = np.array([x['middle'] for x in raw['edges']], dtype=float)
    left = np.array([x['left'] for x in raw['edges']], dtype=float)
    right = np.array([x['right'] for x in raw['edges']], dtype=float)
    tree = cKDTree(center)
    distances, indices = tree.query(line)
    # Road edges follow road ordering. Orient the width vector consistently with
    # racing-line forward direction before calling its ends left/right.
    tangent = np.roll(line, -1, axis=0)-line
    horizontal_left = np.column_stack((-tangent[:, 1], tangent[:, 0], np.zeros(len(line))))
    l, r = left[indices].copy(), right[indices].copy()
    flip = np.einsum('ij,ij->i', l-r, horizontal_left) < 0
    l[flip], r[flip] = r[flip].copy(), l[flip].copy()
    width_vec = l-r
    width = np.linalg.norm(width_vec, axis=1)
    camber = np.degrees(np.arctan2(width_vec[:, 2], np.linalg.norm(width_vec[:, :2], axis=1)))
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    rows = []
    for i, pos in enumerate(line):
        rows.append({'node': i, 'distanceM': float(s[i]), 'posXYZ': pos.tolist(),
                     'roadEdgeLeft': l[i].tolist(), 'roadEdgeRight': r[i].tolist(),
                     'roadWidth': float(width[i]), 'roadCamberDeg': float(camber[i]),
                     'roadSampleDistanceM': float(distances[i]), 'roadEdgeIndex': int(indices[i])})
    closing = float(np.linalg.norm(line[-1]-line[0]))
    knots = np.r_[s, s[-1]+closing]
    closed = np.vstack((line, line[0]))
    spline = CubicSpline(knots, closed, bc_type='periodic')
    spline_s = np.arange(0, knots[-1], 2.0)
    spline_rows = [{'distanceM': float(d), 'posXYZ': p.tolist()} for d, p in zip(spline_s, spline(spline_s))]
    data = {'source': raw['provenance'], 'lineSource': 'mission race.race.json pathnodes; cubic interpolation between control samples',
            'lengthM': float(knots[-1]), 'nodes': rows, 'spline2m': spline_rows,
            'camberCaveat': 'DecalRoad cross-slope, not a surveyed collision-surface camber. A flat DecalRoad can conceal banked mesh geometry.'}
    write_json(output/'track_map_3d.json', data)
    with (output/'track_nodes.csv').open('w', newline='', encoding='utf-8') as f:
        writer = csv.writer(f); writer.writerow(['node', 'distanceM', 'x', 'y', 'z', 'leftX', 'leftY', 'leftZ', 'rightX', 'rightY', 'rightZ', 'widthM', 'decalCamberDeg', 'roadSampleDistanceM'])
        for row in rows:
            writer.writerow([row['node'], row['distanceM'], *row['posXYZ'], *row['roadEdgeLeft'], *row['roadEdgeRight'], row['roadWidth'], row['roadCamberDeg'], row['roadSampleDistanceM']])
    return data


def analyze(paths, manifest):
    sectors = {s['name']: s for s in manifest['sectors']}
    groups = collections.defaultdict(lambda: collections.defaultdict(list))
    vehicles, events = [], []
    for path in paths:
        available = collections.Counter(); total = 0; invalid = 0; nodes = set(); intervals = []
        header, end = None, None; first = last = previous = None
        resets = 0; discontinuities = 0; max_jump = 0; wheel_errors = 0; moving = 0
        unique_frames = set(); nonmonotonic = 0; largest_gap = 0; entered_start = False; race_nodes = set()
        per_vehicle = collections.defaultdict(lambda: collections.defaultdict(list))
        with path.open(encoding='utf-8') as f:
            for lineno, line in enumerate(f, 1):
                try:
                    row = json.loads(line, parse_constant=lambda x: (_ for _ in ()).throw(ValueError(x)))
                except (ValueError, json.JSONDecodeError):
                    invalid += 1; continue
                kind = row.get('type')
                if kind == 'meta':
                    header = row; continue
                if kind == 'end':
                    end = row; continue
                if kind == 'event':
                    events.append({**row, 'file': path.name}); resets += row.get('event') == 'vehicleReset'; continue
                if kind != 'sample':
                    continue
                total += 1; first = first or row; last = row
                available.update(k for k, v in row.items() if v is not None)
                unique_frames.add(row['frameIndex'])
                node = row.get('nearestNodeId')
                if isinstance(node, int): nodes.add(node)
                if finite(row.get('dtSim')): intervals.append(row['dtSim']); largest_gap = max(largest_gap, row['dtSim'])
                wheel_errors += sum(bool(w.get('error')) for w in row.get('wheels', []))
                if previous:
                    if row['simTime'] <= previous['simTime']: nonmonotonic += 1
                    jump = math.dist(row['posXYZ'], previous['posXYZ']); max_jump = max(jump, max_jump)
                    if jump > max(20, row['speedMps']*row['dtSim']*3+5):
                        discontinuities += 1; events.append({'type': 'event', 'event': 'positionDiscontinuity', 'vehicleId': row['vehicleId'], 'simTime': row['simTime'], 'jumpM': jump})
                role = (header or {}).get('config', {}).get('role')
                if role != 'ai':
                    previous = row; continue
                if isinstance(node, int) and 0 <= node <= 14: entered_start = True
                if not entered_start:
                    previous = row; continue
                race_nodes.add(node)
                name = row.get('sectorName')
                if name not in sectors:
                    previous = row; continue
                g = groups[name]; vgroup = per_vehicle[name]
                dt = row.get('dtSim', 0.04)
                for dst in (g, vgroup):
                    dst['duration'].append(dt); dst['speedKph'].append(row['speedKph'])
                speed = row['speedMps']; is_moving = speed > 10
                if is_moving:
                    moving += 1
                    for key in ['lateralG', 'longitudinalG', 'bodySlipAngleDeg', 'yawRate', 'yawRateError', 'racingLineOffsetM',
                                'govAgg', 'govTf', 'govKv', 'govFric', 'govSafety', 'govClearance']:
                        if finite(row.get(key)):
                            for dst in (g, vgroup): dst[key].append(row[key])
                    slip = abs(row.get('bodySlipAngleDeg') or 0)
                    g['absBodySlipAngleDeg'].append(slip)
                    edge_values = [row[k] for k in ('roadEdgeClearanceL', 'roadEdgeClearanceR') if finite(row.get(k))]
                    edge = min(edge_values) if edge_values else None
                    unstable = slip > 10 or (edge is not None and edge < 0)
                    g['movingDuration'].append(dt)
                    if slip > 10: g['highSlipDuration'].append(dt)
                    if edge is not None and edge < 0: g['edgeOverrunDuration'].append(dt)
                    if unstable:
                        if previous is None or not previous.get('_auditUnstable'):
                            events.append({'type': 'incidentCandidate', 'vehicleId': row['vehicleId'], 'sector': name,
                                           'simTime': row['simTime'], 'node': node, 'speedKph': row['speedKph'],
                                           'bodySlipDeg': slip, 'nativeRoadClearanceM': edge, 'posXYZ': row['posXYZ']})
                    row['_auditUnstable'] = unstable
                    geom, traffic = row.get('geometryTargetSpeed'), row.get('trafficTargetSpeed')
                    clear = traffic is None or (finite(geom) and traffic >= geom*0.98)
                    # Native unconstrained solver sentinels can be finite (1000
                    # km/h). Exclude implausible GT3 demand from pace ranking.
                    controlled=row.get('speedMode') in ('set','limit','legal')
                    if controlled: g['speedOverrideDuration'].append(dt)
                    if not controlled and finite(geom) and 0 < geom <= 100 and clear and not unstable and abs(row.get('lateralG') or 0) < 1.8:
                        g['cleanGeometryDeltaKph'].append(max(0, (geom-speed)*3.6))
                    if abs(row.get('curvatureDemand') or 0) > 0.005:
                        g['cornerSpeedKph'].append(row['speedKph'])
                    # This is a demand proxy against the AI's inferred friction
                    # envelope, which includes a tunable multiplier. No claim of
                    # directly measured tire utilization is made.
                    mu = row.get('measuredGrip')
                    if finite(mu) and mu > 0 and finite(row.get('lateralG')) and finite(row.get('longitudinalG')):
                        g['aiFrictionDemandProxyPct'].append(100*math.hypot(row['lateralG'], row['longitudinalG'])/mu)
                    for wheel in row.get('wheels', []):
                        for key in ('slipRatio', 'slipAngle', 'downForce', 'tireTemp'):
                            if finite(wheel.get(key)): g['wheel_'+key].append(wheel[key])
                if previous and speed > 10:
                    brake = row.get('brake') or 0; throttle = row.get('throttle') or 0
                    event = 'brakeOnset' if brake >= 0.1 and (previous.get('brake') or 0) < 0.1 else 'throttleOnset' if throttle >= 0.8 and (previous.get('throttle') or 0) < 0.8 else None
                    if event:
                        events.append({'type': event, 'vehicleId': row['vehicleId'], 'sector': name, 'node': node, 'simTime': row['simTime'], 'speedKph': row['speedKph'], 'posXYZ': row['posXYZ']})
                previous = row
        duration = last['simTime']-first['simTime'] if first and last else 0
        info = {'file': path.name, 'bytes': path.stat().st_size, 'vehicleId': (header or {}).get('vehicleId'),
                'role': (header or {}).get('config', {}).get('role'), 'samples': total, 'invalidLines': invalid,
                'durationSimS': duration, 'achievedHz': (total-1)/duration if duration else None,
                'dtSim': summary(intervals), 'largestSampleGapS': largest_gap, 'uniqueFrames': len(unique_frames),
                'nonmonotonicTimes': nonmonotonic, 'nodesObserved': len(nodes), 'missingNodes': sorted(set(range(len(manifest['nodes'])))-nodes),
                'lastNode': last.get('nearestNodeId') if last else None, 'lastSpeedKph': last.get('speedKph') if last else None,
                'raceNodesObserved': len(race_nodes), 'raceMissingNodes': sorted(set(range(len(manifest['nodes'])))-race_nodes),
                'resets': resets, 'positionDiscontinuities': discontinuities, 'maxSampleJumpM': max_jump, 'wheelErrors': wheel_errors,
                'hasEndRecord': end is not None, 'end': end, 'channelAvailabilityFraction': {k: n/total for k, n in available.items()} if total else {},
                'perSector': {name: {k: summary(vals) for k, vals in g.items()} for name, g in per_vehicle.items()}}
        vehicles.append(info)
    results = []
    for name, source in sectors.items():
        g = groups[name]; duration = sum(g['duration']); moving = sum(g['movingDuration'])
        high = sum(g['highSlipDuration']); edge = sum(g['edgeOverrunDuration'])
        score = 100*(high+edge)/moving if moving else None
        metrics = {key: summary(value) for key, value in g.items() if not key.endswith('Duration') and key != 'duration'}
        results.append({'name': name, 'from': source['from'], 'to': source['to'], 'durationCombinedS': duration, 'movingDurationS': moving,
                        'highSlipSeconds': high, 'edgeOverrunSeconds': edge, 'stabilityScore': score,
                        'speedOverrideSeconds':sum(g['speedOverrideDuration']),
                        'metrics': metrics, 'lateralGHistogram': histogram(g['lateralG'], np.linspace(-3, 3, 25)),
                        'bodySlipHistogram': histogram(g['bodySlipAngleDeg'], np.linspace(-30, 30, 25))})
    return vehicles, results, events


def recommend(manifest, sectors):
    proposals = []
    lua = ['-- Candidate base values from one measured pass. NOT applied or pace-validated.',
           '-- getSectorTuning adds aggression/turn-force/grip boosts; these are base-table values.',
           'local SECTOR_TUNINGS = {']
    for source, audit in zip(manifest['sectors'], sectors):
        proposal = dict(source); notes = []; score = audit['stabilityScore']
        curb = any(word in source['name'] for word in ['Chicane', 'S-Curves', 'Karussell', 'Wippermann'])
        proposal['safety'] = 1.5 if curb else 1.1
        proposal['clearance'] = 0.75 if curb else 0.5
        confidence = 'insufficient data'
        controlled=audit.get('speedOverrideSeconds',0)>0
        if controlled:
            confidence='confounded by speed-control experiment; do not attribute failure to governor alone'
            notes.append('Observed set/limit/legal speed control. Retain baseline tuning until override segments and normal driving are compared separately.')
        elif audit['movingDurationS'] >= 5:
            confidence = 'single-pass candidate; comparative retest required'
            if score is not None and score >= 5:
                proposal['agg'] = round(max(0.85, source['agg']-0.06), 2)
                proposal['tf'] = round(max(1.65, source['tf']-0.05), 2)
                proposal['kv'] = round(min(0.68, source['kv']+0.02), 2)
                proposal['fric'] = round(max(0.90, source['fric']-0.02), 2)
                if audit['edgeOverrunSeconds'] >= 1:
                    proposal['safety'] += 0.1; proposal['clearance'] += 0.1
                notes.append('Reduce assumed pace/lateral demand and modestly extend lookahead; investigate traffic/contact and line geometry before attributing instability to parameters.')
                if 93 <= source['from'] <= 117 or 973 <= source['from'] <= 1007:
                    proposal['agg'] = source['agg']
                    notes.append('This sector has a fixed 1.65 effective aggression override. Editing base agg cannot reduce it; review the override before an aggression experiment.')
            else:
                notes.append('Retain pace settings. Geometry-speed deficit is diagnostic and does not establish a safe faster setting.')
        else:
            notes.append('Retain baseline: insufficient moving samples.')
        def effective(values):
            elevated = 'Jump' in values['name']
            flat = 93 <= values['from'] <= 117 or 973 <= values['from'] <= 1007
            return {'agg': 1.65 if flat else min(1.5, values['agg']+(0.04 if elevated else 0.28)),
                    'tf': values['tf']+(0 if elevated else 0.25), 'kv': values['kv'],
                    'fric': values['fric'] if elevated else min(1.08, values['fric']+0.06),
                    'safety': values.get('safety', 1.5 if curb else 1.1), 'clearance': values.get('clearance', 0.75 if curb else 0.5)}
        proposals.append({'sector': source['name'], 'baseline': source, 'proposedBase': proposal,
                          'baselineEffectiveBeforeDynamicKv': effective(source), 'proposedEffectiveBeforeDynamicKv': effective(proposal),
                          'confidence': confidence, 'evidence': {'movingDurationS': audit['movingDurationS'], 'highSlipSeconds': audit['highSlipSeconds'], 'edgeOverrunSeconds': audit['edgeOverrunSeconds'], 'stabilityScore': score}, 'rationale': notes})
        lua.append('  { from = %4d, to = %4d, name = %s, agg = %.2f, tf = %.2f, kv = %.2f, fric = %.2f, safety = %.2f, clearance = %.2f },' %
                   (proposal['from'], proposal['to'], json.dumps(proposal['name']), *[proposal[k] for k in ('agg', 'tf', 'kv', 'fric', 'safety', 'clearance')]))
    lua += ['}', 'return SECTOR_TUNINGS', '']
    return proposals, '\n'.join(lua)


def figures(track, sectors, output):
    import matplotlib
    matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    nodes = track['nodes']; line = np.array([n['posXYZ'] for n in nodes]); distance = [n['distanceM']/1000 for n in nodes]
    speeds = np.full(len(nodes), np.nan)
    for s in sectors:
        speed = s['metrics'].get('speedKph', {}).get('avg')
        if speed is not None: speeds[s['from']:s['to']+1] = speed
    fig = plt.figure(figsize=(15, 11), constrained_layout=True)
    ax = fig.add_subplot(221, projection='3d'); ax.plot(*line.T, lw=1, color='#258b9c'); ax.set_title('Mission racing line (3D)'); ax.set_zlabel('Elevation (m)')
    ax = fig.add_subplot(222); ax.plot(line[:, 0],line[:, 1], color='#c5cbd0', lw=1, label='Unobserved sectors')
    scatter = ax.scatter(line[:, 0], line[:, 1], c=speeds, s=3, cmap='turbo', vmin=40, vmax=280)
    ax.set_aspect('equal'); ax.set_title('Observed mean AI speed by sector'); fig.colorbar(scatter, ax=ax, label='km/h')
    ax = fig.add_subplot(223); ax.plot(distance, line[:, 2]); ax.set(xlabel='Distance (km)', ylabel='Elevation (m)', title='Elevation profile'); ax.grid(alpha=.2)
    ax = fig.add_subplot(224); ax.plot(distance, [n['roadWidth'] for n in nodes], label='DecalRoad width (m)'); ax.plot(distance, [n['roadCamberDeg'] for n in nodes], label='DecalRoad cross-slope (deg)'); ax.set_xlabel('Distance (km)'); ax.legend(); ax.grid(alpha=.2)
    fig.savefig(output/'track_and_speed_map.png', dpi=160); plt.close(fig)
    fig, axes = plt.subplots(2, 1, figsize=(16, 9), constrained_layout=True)
    x = np.arange(len(sectors)); labels = [s['name'] for s in sectors]
    for key, label in [('min', 'min'), ('avg', 'mean'), ('max', 'max')]:
        axes[0].plot(x, [s['metrics'].get('speedKph', {}).get(key) for s in sectors], label=label, marker='.', ms=3)
    axes[0].set(ylabel='km/h', title='Observed AI sector speeds (incidents included)'); axes[0].legend(); axes[0].grid(alpha=.2)
    axes[1].bar(x, [s['stabilityScore'] or 0 for s in sectors]); axes[1].set(ylabel='High slip + road overrun, % of moving time', title='Stability candidates (overlapping criteria can exceed 100%)')
    for ax in axes:
        ax.set_xticks(x, labels, rotation=80, ha='right', fontsize=7)
    fig.savefig(output/'sector_audit.png', dpi=160); plt.close(fig)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run', required=True)
    parser.add_argument('--user-root', type=Path, default=USER)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args(); args.output.mkdir(parents=True, exist_ok=True)
    manifest_path = args.user_root/f'gt3_fulltelemetry_{args.run}_manifest.json'
    manifest = json.loads(manifest_path.read_text())
    paths = sorted(args.user_root.glob(f'gt3_fulltelemetry_{args.run}_veh_*.jsonl'))
    if not paths: raise SystemExit('No matching vehicle files')
    raw = json.loads((args.user_root/'gt3_nordschleife_geometry_live.json').read_text())
    track = track_geometry(manifest, raw, args.output)
    vehicles, sectors, events = analyze(paths, manifest)
    stability = sorted([s for s in sectors if s['stabilityScore'] is not None], key=lambda s: s['stabilityScore'], reverse=True)[:10]
    pace = sorted([s for s in sectors if s['metrics'].get('cleanGeometryDeltaKph', {}).get('count', 0) >= 25],
                  key=lambda s: s['metrics']['cleanGeometryDeltaKph']['p50'], reverse=True)[:10]
    proposals, lua = recommend(manifest, sectors)
    write_json(args.output/'sector_metrics.json', sectors)
    write_json(args.output/'quality_and_coverage.json', vehicles)
    write_json(args.output/'events.json', events)
    write_json(args.output/'tuning_recommendations.json', proposals)
    (args.output/'SECTOR_TUNINGS.proposed.lua').write_text(lua, encoding='utf-8')
    with (args.output/'sector_metrics.csv').open('w', newline='', encoding='utf-8') as f:
        w = csv.writer(f); w.writerow(['sector', 'from', 'to', 'meanKph', 'minKph', 'maxKph', 'cornerMinKph', 'slipP95Deg', 'yawRateP05', 'yawRateP95', 'highSlipS', 'edgeOverrunS', 'geometryDeficitMedianKph'])
        for s in sectors:
            metrics = s['metrics']; speed = metrics.get('speedKph', {})
            w.writerow([s['name'], s['from'], s['to'], speed.get('avg'), speed.get('min'), speed.get('max'), metrics.get('cornerSpeedKph', {}).get('min'), metrics.get('absBodySlipAngleDeg', {}).get('p95'), metrics.get('yawRate', {}).get('p05'), metrics.get('yawRate', {}).get('p95'), s['highSlipSeconds'], s['edgeOverrunSeconds'], metrics.get('cleanGeometryDeltaKph', {}).get('p50')])
    figures(track, sectors, args.output)
    evidence=[]
    for p in [manifest_path, *paths]:
        with p.open('rb') as f: digest=hashlib.file_digest(f, 'sha256').hexdigest()
        evidence.append({'path': str(p), 'bytes': p.stat().st_size, 'sha256': digest})
    write_json(args.output/'evidence_manifest.json', evidence)
    incomplete=any(v['role']=='ai' and v['raceNodesObserved']<len(manifest['nodes']) for v in vehicles)
    status='**Incomplete baseline: no full lap was completed. See RUN_NOTES.json for the stop reason.**' if incomplete else '**Full node coverage observed; verify race completion against the external mission records.**'
    report = [f'# Nordschleife capture {args.run}', '', status, '',
              f'Source: in-game physics telemetry at requested 25 Hz and native BeamNG MCP observations. Captured {sum(v["role"]=="ai" for v in vehicles)} AI and {sum(v["role"]=="player" for v in vehicles)} player vehicle(s).' , '',
              '| Vehicle | Role | Samples | Hz | Nodes / 1039 | End record |', '|---|---|---:|---:|---:|---|']
    for v in vehicles:
        report.append(f"| {v['vehicleId']} | {v['role']} | {v['samples']} | {(v['achievedHz'] or 0):.3f} | {v['nodesObserved']} | {v['hasEndRecord']} |")
    observed=sum(s['durationCombinedS']>0 for s in sectors)
    report += ['', f'Only {observed} of {len(sectors)} sectors have driving samples. Initial grid positions near the final sector are excluded from sector performance statistics. Missing sectors have no supported tuning or pace conclusion. Read RUN_NOTES.json for interventions and baseline channel corrections.', '']
    report += ['', f'## Highest stability scores ({len(stability)} available, up to ten)', '', 'Scores combine time above 10 degrees body slip and time with negative native-road body clearance, at speed >36 km/h. They flag investigation candidates; road estimates do not prove wall contact.', '']
    for s in stability:
        report.append(f"- {s['name']}: {s['highSlipSeconds']:.2f}s high slip, {s['edgeOverrunSeconds']:.2f}s road overrun; score {s['stabilityScore']:.1f}%.")
    report += ['', f'## Largest diagnostic pace margins ({len(pace)} available, up to ten)', '', 'Median geometry-planner speed minus actual speed, limited to moving, stable, traffic-unconstrained samples. This is not a validated safe speed increase. Finite native solver sentinels above 360 km/h are excluded.', '']
    for s in pace:
        report.append(f"- {s['name']}: {s['metrics']['cleanGeometryDeltaKph']['p50']:.1f} km/h median planner deficit.")
    report += ['', '## Interpretation and limits', '',
               '- Proposed base-sector values are in `SECTOR_TUNINGS.proposed.lua`; evidence and rationales accompany every sector. They are not applied. A comparative run is needed before claiming faster, stable racing.',
               '- `measuredGrip` is the native AI friction estimate multiplied by its configured friction multiplier. `aiFrictionDemandProxyPct` is acceleration demand divided by this estimate, not direct tire grip utilization.',
               '- Wheel slip uses hub kinematics, axle orientation, and rolling radius; raw wheel slip velocities and downforce are retained. Suspension travel and inactive bridge/critic channels remain null.',
               '- Road edges and camber come from the live DecalRoad; collision barriers and banked mesh surfaces can differ. Native planner road clearance is an estimate.',
               '- Files with missing end records or incomplete node coverage are incomplete captures. Node coverage is reported separately from mission/race completion.',
               '- Per-sector JSON contains lateral-G and body-slip histograms, speed/apex candidates, wheel distributions and governor ranges. Events contain brake/throttle onset points and incident candidates.', '']
    (args.output/'REPORT.md').write_text('\n'.join(report), encoding='utf-8')
    print(json.dumps({'run': args.run, 'vehicles': [{k: v[k] for k in ('vehicleId', 'samples', 'achievedHz', 'nodesObserved', 'hasEndRecord')} for v in vehicles], 'output': str(args.output)}, indent=2))


if __name__ == '__main__':
    main()
