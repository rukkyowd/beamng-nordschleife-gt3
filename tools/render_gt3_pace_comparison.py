"""Compare actual Nordschleife pace and brake pressure on the surveyed station axis."""
import argparse
import hashlib
import json
from pathlib import Path

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np
from scipy.spatial import cKDTree


def read_trace(capture, points, stations, length):
    rows = []
    with capture.open(encoding='utf-8') as stream:
        for line in stream:
            try:
                row = json.loads(line)
            except json.JSONDecodeError:
                continue  # A live capture can end with a partially written line.
            if row.get('type') == 'sample' and row.get('posXYZ'):
                rows.append(row)
    if not rows:
        raise ValueError(f'No position samples in {capture}')

    position = np.array([row.get('frontPosXYZ') or row['posXYZ'] for row in rows])
    _, nearest = cKDTree(points).query(position)
    candidates = np.column_stack(((nearest - 1) % len(points), nearest))
    ends = (candidates + 1) % len(points)
    delta = points[ends] - points[candidates]
    relative = position[:, None, :] - points[candidates]
    fractions = np.clip((relative * delta).sum(axis=2) / (delta ** 2).sum(axis=2), 0, 1)
    distance = np.linalg.norm(relative - fractions[:, :, None] * delta, axis=2)
    selection = np.argmin(distance, axis=1)
    index = np.arange(len(rows))
    begin, end = candidates[index, selection], ends[index, selection]
    projected = stations[begin] + fractions[index, selection] * (np.where(end, stations[end], length) - stations[begin])
    unwrapped = np.unwrap(projected, period=length)
    if unwrapped[0] > length / 2:
        unwrapped -= length
    adjacent = np.diff(unwrapped)
    if (np.abs(adjacent) > 100).any():
        raise ValueError(f'Discontinuous course projection in {capture}')
    # Interpolate only from the first passage of each station. Ignore any
    # pre-start distance and keep the first lap when more than one was recorded.
    progress = np.maximum.accumulate(unwrapped)
    if (progress > length).any():
        finish = np.flatnonzero(progress > length)[0]
        progress, rows, position = progress[:finish + 1], rows[:finish + 1], position[:finish + 1]
    keep = np.r_[True, np.diff(progress) > 0]
    return progress[keep] / 1000, [r for r, valid in zip(rows, keep) if valid], position[keep]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('capture', nargs='+', type=Path)
    parser.add_argument('--model-report', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--range-km', nargs=2, type=float, metavar=('START', 'END'),
                        help='Zoom all panels to a surveyed station range')
    args = parser.parse_args()
    colors = ('#98a8c3', '#79e7ac', '#d3aaff', '#8bdcf5')
    if len(args.capture) > len(colors):
        parser.error(f'Use at most {len(colors)} traces per figure')
    report = args.model_report
    raw_line = (report / 'line_candidate.json').read_bytes()
    line = json.loads(raw_line)
    model = json.loads((report / 'speed_candidate.json').read_bytes())
    if model['lineSha256'] != hashlib.sha256(raw_line).hexdigest():
        raise ValueError('Modeled speed and surveyed line have different source hashes')
    corridor = json.loads((report / 'corridor.json').read_bytes())
    points = np.array([row['posXYZ'] for row in line['stations']])
    stations = np.array([row['stationM'] for row in line['stations']])
    length = line['lengthM']
    length_km = length / 1000
    first, last = args.range_km or (0, length_km)
    if not 0 <= first < last <= length_km:
        parser.error(f'Choose a station range inside 0–{length_km:.2f} km')
    surveyed = (stations >= first * 1000) & (stations <= last * 1000)
    if np.count_nonzero(surveyed) < 2:
        parser.error('Choose a range containing at least two surveyed stations')
    for source, name in ((model, 'Modeled speed'), (corridor, 'Road survey')):
        source_stations = [row['stationM'] for row in source['stations']]
        if len(source_stations) != len(stations) or not np.allclose(stations, source_stations, atol=.002, rtol=0):
            raise ValueError(f'{name} and line use different surveyed stations')

    plt.style.use('dark_background')
    figure = plt.figure(figsize=(16, 9), layout='constrained', facecolor='#101318')
    grid = figure.add_gridspec(3, 3, width_ratios=(2.3, 1.4, 1.4), height_ratios=(1.8, 1, 1))
    map_ax = figure.add_subplot(grid[:, 0])
    speed_ax = figure.add_subplot(grid[0, 1:])
    pedal_ax = figure.add_subplot(grid[1, 1:], sharex=speed_ax)
    delta_ax = figure.add_subplot(grid[2, 1:], sharex=speed_ax)
    for axis in (map_ax, speed_ax, pedal_ax, delta_ax):
        axis.set_facecolor('#171b22')
        axis.grid(alpha=.15)
        axis.tick_params(colors='#cbcdd3')
    center = np.array([row['navigationPosXYZ'] for row in corridor['stations']])
    normal = np.array([row['tangentXYZ'] for row in corridor['stations']])
    normal = np.column_stack((-normal[:, 1], normal[:, 0]))
    normal /= np.linalg.norm(normal, axis=1)[:, None]
    for edge in ('low', 'high'):
        offsets = np.array([row['roadInterval'][edge] for row in corridor['stations']])
        edge_points = center[:, :2] + normal * offsets[:, None]
        map_ax.plot(*edge_points[surveyed].T, color='#a3a8b0', linewidth=1)
    map_ax.plot(*points[surveyed, :2].T, color='#f9c777', linewidth=1, label='Surveyed line')
    if first == 0:
        map_ax.scatter(*points[0, :2], color='white', s=16)
        map_ax.annotate('Start / finish', points[0, :2], xytext=(-8, 10), textcoords='offset points', ha='right')
    speed_ax.plot(stations / 1000, [row['targetSpeedKph'] for row in model['stations']],
                  color='#f9c777', alpha=.8, linewidth=.8, label='Offline speed model')
    delta_ax.axhline(0, color='#a3a8b0', linewidth=.8)
    baseline = None
    brake_markers = set()
    for color, capture in zip(colors, args.capture):
        distance, rows, driven = read_trace(capture, points, stations, length)
        clock = np.array([r['simTime'] for r in rows])
        complete = distance[-1] >= length_km
        start = float(np.interp(0, distance, clock))
        revision = rows[0].get('nativeControllerRevision', capture.stem)
        reached = rows[-1].get('sectorName') or 'latest sample'
        name = str(revision) if complete else f'{revision} - through {reached}'
        mask = (distance >= 0) & (distance <= length_km)
        map_mask = (distance >= first) & (distance <= last)
        map_ax.plot(*driven[map_mask, :2].T, color=color, alpha=.85, linewidth=.7, label=str(revision))
        actual_speed = np.array([row['speedKph'] for row in rows])
        speed_ax.plot(distance[mask], actual_speed[mask],
                      color=color, linewidth=.9, label=name)
        coast_drag = []
        for row in rows:
            decision = row.get('pedalDecision') or {}
            proven_release = (decision.get('marginMps', 0) >= .5
                              or decision.get('coastRequiredDecelMps2', float('inf')) <= 0)
            coast_drag.append(proven_release and decision.get('reason') == 'coast_meets_preview'
                              and row.get('rawBrake', 1) <= .001 and row.get('brake', 0) > .02)
        brake = np.array([r.get('brake', 0) for r in rows])
        pedal_ax.plot(distance[mask], brake[mask], color=color, linewidth=.65, alpha=.85)
        markers = mask & np.array(coast_drag)
        if markers.any():
            brake_markers.add('dots for residual coast pressure')
            pedal_ax.scatter(distance[markers], brake[markers], color=color, s=4)
        edge_brake = np.array([(row.get('standaloneSoloPlanner') or {}).get('edgeBrake', 0) for row in rows])
        markers = mask & (edge_brake > .02) & (brake > .02)
        if markers.any():
            brake_markers.add('crosses for road-edge brake requests')
            pedal_ax.scatter(distance[markers], brake[markers], color=color, marker='x', s=9, linewidths=.7)
        if baseline is None:
            baseline = distance, clock - start
        else:
            end = min(last, distance[-1], baseline[0][-1])
            begin = max(first, distance[0], baseline[0][0])
            if end > begin:
                common = np.linspace(begin, end, 1600)
                delta = np.interp(common, distance, clock - start) - np.interp(common, *baseline)
                delta_ax.plot(common, delta, color=color, linewidth=1.4, label=str(revision))

    map_ax.set(title='Surveyed line and driven paths', aspect='equal', xlabel='World X (m)', ylabel='World Y (m)')
    map_ax.legend(loc='upper left')
    speed_ax.set(ylabel='Speed (km/h)', xlim=(first, last))
    speed_ax.legend(loc='upper center', ncols=2, fontsize=9)
    pedal_ax.set(ylabel='Brake pedal', title=', '.join(sorted(brake_markers)).capitalize(), ylim=(0, 1))
    delta_ax.set(xlabel='Distance around Nordschleife (km)', ylabel='Time vs. first trace (s)')
    if len(args.capture) > 1:
        delta_ax.legend(loc='best')
    figure.suptitle('Scintilla GT3 - Nordschleife pace and braking', fontsize=16)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    figure.savefig(args.output, dpi=150, facecolor=figure.get_facecolor())
    plt.close(figure)


if __name__ == '__main__':
    main()
