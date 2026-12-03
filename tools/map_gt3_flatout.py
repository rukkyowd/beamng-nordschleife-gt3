"""Map mission-designated and repeatedly observed flat-out sections."""
import argparse
import json
import math
import re
from collections import defaultdict
from html import escape
from itertools import groupby
from pathlib import Path


MISSION = (Path(__file__).resolve().parents[1] /
           'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla')
MIN_SPEED_KPH = 90
MIN_THROTTLE = 0.98
MAX_BRAKE = 0.02
MIN_RATIO = 0.95
MIN_NODE_SECONDS = 0.12


def capture_support(path, node_count):
    durations = defaultdict(float)
    full_power = defaultdict(float)
    risk = defaultdict(set)
    with path.open(encoding='utf-8') as stream:
        for line in stream:
            try:
                row = json.loads(line)
            except json.JSONDecodeError:
                continue  # A capture may still be writing its last line.
            if row.get('type') != 'sample' or row.get('speedMode') != 'off':
                continue
            node = row.get('nearestNodeId')
            speed, throttle, brake, dt = (
                row.get(field) for field in ('speedKph', 'throttle', 'brake', 'dtSim')
            )
            if type(node) is not int or not 0 <= node < node_count:
                continue
            if not all(isinstance(value, (float, int)) and math.isfinite(value)
                       for value in (speed, throttle, brake, dt)):
                continue
            if speed < MIN_SPEED_KPH or not 0 < dt <= 0.25:
                continue
            durations[node] += dt
            if throttle >= MIN_THROTTLE and brake < MAX_BRAKE:
                full_power[node] += dt
                aggression = row.get('aggression')
                if isinstance(aggression, (int, float)) and math.isfinite(aggression):
                    risk[node].add(round(aggression, 2))
    return {node: risk[node] for node, duration in durations.items()
            if duration >= MIN_NODE_SECONDS and full_power[node] / duration >= MIN_RATIO}


def consecutive_ranges(nodes):
    for _, group in groupby(enumerate(sorted(nodes)), key=lambda item: item[1] - item[0]):
        sequence = [node for _, node in group]
        yield sequence[0], sequence[-1]


def build_report(mission, captures, min_captures, min_length):
    nodes = json.loads((mission / 'race.race.json').read_bytes())['pathnodes']
    points = [node['pos'] for node in nodes]
    stations = [0.0]
    for i, point in enumerate(points):
        stations.append(stations[-1] + math.dist(point, points[(i + 1) % len(points)]))
    source = (mission / 'script.lua').read_text(encoding='utf-8-sig')
    flat_out = re.search(r'local flatOut\s*=\s*(.+)', source)
    mission_ranges = re.findall(r'nodeIdx >= (\d+) and nodeIdx <= (\d+)',
                                flat_out[1] if flat_out else '')
    if not mission_ranges:
        raise ValueError('Could not read the mission flatOut node ranges')

    evidence = [capture_support(path, len(points)) for path in captures]
    counts = [sum(node in run for run in evidence) for node in range(len(points))]
    risks = defaultdict(set)
    for run in evidence:
        for node, values in run.items():
            risks[node].update(values)

    def describe(start, end):
        names = dict.fromkeys(node['customFields']['values']['sectorName']
                              for node in nodes[start:end + 1])
        return dict(startNode=start, endNode=end, startM=round(stations[start], 1),
                    endM=round(stations[end + 1], 1),
                    lengthM=round(stations[end + 1] - stations[start], 1),
                    sectors=list(names))

    observed = []
    qualifying = (node for node, count in enumerate(counts) if count >= min_captures)
    for start, end in consecutive_ranges(qualifying):
        if stations[end + 1] - stations[start] < min_length:
            continue
        observed.append(dict(describe(start, end),
                             minCaptureSupport=min(counts[start:end + 1]),
                             observedAggression=sorted(set().union(
                                 *(risks[node] for node in range(start, end + 1))))))
    return points, dict(
        trackLengthM=round(stations[-1], 1),
        criteria=dict(minSpeedKph=MIN_SPEED_KPH, minThrottle=MIN_THROTTLE,
                      maxBrakeExclusive=MAX_BRAKE, minFullPowerFraction=MIN_RATIO,
                      minNodeSeconds=MIN_NODE_SECONDS, minCaptures=min_captures,
                      minLengthM=min_length, speedMode='off'),
        captures=[dict(file=str(path), qualifyingNodes=len(run))
                  for path, run in zip(captures, evidence)],
        missionFlatOut=[describe(int(start), int(end)) for start, end in mission_ranges],
        observedFlatOut=observed,
    )


def render_map(points, report):
    width, height, padding = 900, 440, 24
    min_x, max_x = min(p[0] for p in points), max(p[0] for p in points)
    min_y, max_y = min(p[1] for p in points), max(p[1] for p in points)
    scale = min((width - padding * 2) / (max_x - min_x),
                (height - padding * 2) / (max_y - min_y))
    xy = [((x - (min_x + max_x) / 2) * scale + width / 2,
           ((min_y + max_y) / 2 - y) * scale + height / 2) for x, y, _ in points]
    start_x, start_y = xy[0]
    xy.append(xy[0])

    def line(start, end, css_class, label):
        positions = ' '.join(f'{x:.1f},{y:.1f}' for x, y in xy[start:end + 2])
        return (f'<polyline class="{css_class}" points="{positions}">'
                f'<title>{escape(label)}</title></polyline>')

    pieces = [line(0, len(points) - 1, 'track', 'Nordschleife')]
    tables = []
    for key, label, css_class in (
        ('missionFlatOut', 'Mission flat-out flags', 'mission'),
        ('observedFlatOut', 'Repeated full throttle', 'observed'),
    ):
        rows = []
        for section in report[key]:
            start, end = section['startNode'], section['endNode']
            names = ' / '.join(section['sectors'])
            risk = ', '.join(f'{value:.2f}' for value in section.get('observedAggression', []))
            pieces.append(line(start, end, css_class, f'{names} ({start}–{end})'))
            rows.append(f'<tr><td>{escape(names)}</td><td>{start}–{end}</td>'
                        f'<td>{section["startM"]/1000:.2f}–{section["endM"]/1000:.2f}</td>'
                        f'<td>{section["lengthM"]:.0f}</td><td>{risk or "—"}</td></tr>')
        tables.append(f'<h2>{label}</h2><table><thead><tr><th>Section</th><th>Nodes</th>'
                      '<th>Lap km</th><th>Length (m)</th><th>Recorded risk</th></tr></thead>'
                      f'<tbody>{"".join(rows)}</tbody></table>' if rows else
                      f'<h2>{label}</h2><p>No ranges met the criteria.</p>')
    criteria = report['criteria']
    captures = ''.join(f'<li>{escape(Path(entry["file"]).name)}'
                       f' ({entry["qualifyingNodes"]} qualifying nodes)</li>'
                       for entry in report['captures'])
    return f"""<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Nordschleife flat-out sections</title>
<style>
body {{ margin: 2rem auto; padding: 0 1rem; max-width: 960px; background: #11161d;
       color: #edf3fa; font: 1rem/1.5 system-ui, sans-serif; }}
p, li {{ color: #bac9dc; overflow-wrap: anywhere; }}
svg {{ width: 100%; background: #19222d; border-radius: .5rem; }}
polyline {{ fill: none; stroke-linecap: round; stroke-linejoin: round; }}
.track {{ stroke: #667588; stroke-width: 2; }}
.mission {{ stroke: #ffb36b; stroke-width: 7; }}
.observed {{ stroke: #6aebb8; stroke-width: 3; }}
.legend-mission {{ color: #ffb36b; }} .legend-observed {{ color: #6aebb8; }}
table {{ width: 100%; border-collapse: collapse; text-align: left; }}
td, th {{ border-bottom: 1px solid #374557; padding: .5rem; }}
</style>
<h1>Nordschleife flat-out sections</h1>
<p><span class="legend-mission">Orange · Mission flat-out flags</span>
   &nbsp; <span class="legend-observed">Green · Repeated full throttle</span>
   &nbsp; White dot · Lap start</p>
<svg viewBox="0 0 {width} {height}" role="img" aria-label="Nordschleife track with flat-out segments">
{''.join(pieces)}
<circle cx="{start_x:.1f}" cy="{start_y:.1f}" r="4" fill="#fff"><title>Lap start</title></circle>
</svg>
<p>Green requires {criteria['minLengthM']:g} m of consecutive nodes and at least
{criteria['minCaptures']} qualifying captures per node. At each node, at least
{MIN_RATIO:.0%} of eligible time must be at {MIN_THROTTLE:.0%} throttle or more and
below {MAX_BRAKE:.0%} brake. Eligible samples use route speed Off and at least
{MIN_SPEED_KPH} km/h. Recorded risk comes from the qualifying full-throttle samples.
The map describes the recorded driving. It cannot establish that an unhighlighted corner is flat-out.</p>
{''.join(tables)}
<details><summary>Telemetry captures</summary><ul>{captures}</ul></details>
</html>
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('captures', metavar='CAPTURE', type=Path, nargs='+',
                        help='BeamNG full-telemetry JSONL files, one per independent run')
    parser.add_argument('--output', type=Path, required=True,
                        help='Output HTML file. A JSON report is written beside it.')
    parser.add_argument('--min-captures', type=int, default=2)
    parser.add_argument('--min-length', type=float, default=100, metavar='METRES')
    args = parser.parse_args()
    captures = list(dict.fromkeys(path.resolve() for path in args.captures))
    if not 1 <= args.min_captures <= len(captures):
        parser.error('--min-captures must be between 1 and the number of distinct capture files')
    if not math.isfinite(args.min_length) or args.min_length <= 0:
        parser.error('--min-length must be positive and finite')
    if args.output.suffix.lower() != '.html':
        parser.error('--output must end in .html')
    output_json = args.output.with_suffix('.json')
    if output_json.resolve() in captures or args.output.resolve() in captures:
        parser.error('Output paths must differ from the input captures')
    points, report = build_report(MISSION, captures, args.min_captures, args.min_length)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(render_map(points, report), encoding='utf-8')
    output_json.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(f'{len(report["missionFlatOut"])} mission ranges, '
          f'{len(report["observedFlatOut"])} observed ranges')
    print(args.output.resolve())
    print(output_json.resolve())


if __name__ == '__main__':
    main()
