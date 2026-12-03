"""The mission must carry a complete grid for every racer it declares.

`racerCount` is the number of AI the flowgraph spawns and each one takes a grid
slot from `startPositions`, with the player taking `playerStartIndex`. Growing
the grid therefore needs three things kept in step: the mission counts, the
racer group, and the slots themselves. A slot that is off the surveyed road or
facing the wrong way is invisible until the cars spawn there, so it is checked
here against the same surface the session stages on.

Usage: python tools/test_gt3_grid_size.py
Exit: 0 clean, 1 an inconsistent grid.
"""
import json
import math
from pathlib import Path

MISSION = (Path(__file__).resolve().parents[1]
           / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla')
info = json.loads((MISSION / 'info.json').read_text(encoding='utf-8'))['missionTypeData']
roster = json.loads((MISSION / 'racers.vehGroup.json').read_text(encoding='utf-8'))['data']
race = json.loads((MISSION / 'race.race.json').read_text(encoding='utf-8'))
model = json.loads((MISSION / 'surface_model.json').read_text(encoding='utf-8'))

racer_count = info['racerCount']
assert racer_count >= 1
assert racer_count <= info['maxRacerCount'], \
    'racerCount exceeds maxRacerCount: the mission UI could never request this grid'
assert len(roster) >= racer_count, \
    'the racer group holds %d cars but the mission spawns %d' % (len(roster), racer_count)
numbers = [car['carNumber'] for car in roster[:racer_count]]
names = [car['driverName'] for car in roster[:racer_count]]
assert len(set(numbers)) == len(numbers), 'duplicate car numbers: %s' % numbers
assert len(set(names)) == len(names), 'duplicate driver names: %s' % names

positions = race['startPositions']
grid = [slot for slot in positions if slot.get('group') == 'start']
assert len(grid) >= racer_count + 1, \
    'a %d-car grid needs %d slots, the race file has %d' % (
        racer_count + 1, racer_count + 1, len(grid))
# The map only carries five racer start objects, so the game seats the first
# five and the mission seats the rest (script.lua seatGridSlots). Without a
# named slot and transform for every racer the extras stay at the spawn staging
# line, a kilometre behind the grid.
for n in range(1, racer_count + 1):
    slot = next((s for s in positions if s.get('name') == 'Racer Start %d' % n), None)
    assert slot, 'racer %d has no Racer Start %d slot to be seated on' % (n, n)
    assert len(slot.get('pos') or []) == 3 and len(slot.get('rot') or []) == 4, \
        'Racer Start %d has no position/rotation' % n

index = info['playerStartIndex']
assert 1 <= index <= len(positions), 'playerStartIndex %r is outside startPositions' % index
assert positions[index - 1]['name'] == 'Player Start', \
    'playerStartIndex points at %r, not the player slot' % positions[index - 1]['name']

stations, length, step = model['stations'], model['lengthM'], model['stepM']
half_width = model['vehicle']['widthM'] / 2


def nearest_station(point):
    return min(stations, key=lambda st: (st['center'][0] - point[0]) ** 2
               + (st['center'][1] - point[1]) ** 2)


def tangent(entry):
    i = stations.index(entry)
    a, b = stations[max(0, i - 1)]['center'], stations[min(len(stations) - 1, i + 1)]['center']
    d = [b[k] - a[k] for k in range(3)]
    n = math.sqrt(sum(v * v for v in d))
    return [v / n for v in d]


def angle_gap(a, b):
    return abs((a - b + 180.0) % 360.0 - 180.0)


for slot in grid:
    point = slot['pos']
    station = nearest_station(point)
    left = station['left']
    offset = sum((point[k] - station['center'][k]) * left[k] for k in range(3))
    clearance = min(station['roadHigh'] - offset, offset - station['roadLow'])
    assert not station['junction'], '%s sits in a junction' % slot['name']
    assert clearance > half_width + .15, \
        '%s has %.2f m of road clearance, needs more than %.2f' % (
            slot['name'], clearance, half_width + .15)
    rot = slot['rot']
    yaw = math.degrees(2 * math.atan2(rot[2], rot[3]))
    tan = tangent(station)
    heading = math.degrees(math.atan2(tan[1], tan[0])) + 90.0
    assert angle_gap(yaw, heading) < 12.0, \
        '%s faces %.1f deg but the road runs at %.1f deg' % (slot['name'], yaw, heading)

print('PASS %d-car grid: %d racers, %d slots, player slot %d, every slot on the surveyed road'
      % (racer_count + 1, racer_count, len(grid), index))
