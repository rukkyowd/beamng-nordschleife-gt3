#!/usr/bin/env python3
"""Run the solo planner against the real surface model, offline.

Racing changes used to need a ten-minute recorded lap to answer questions the
plan itself can answer: what ceiling does the planner set at a station, does a
corner satisfy the support and `joined` tests, and does the corner-grip recovery
have any budget headroom at this reserve. This bench loads the surveyed surface
model, loads `raceSoloPlanner.lua`, and builds real plans at real stations.

    python tools/planner_bench.py                      # corner-bonus census
    python tools/planner_bench.py --station 11400      # one station, all reserves
    python tools/planner_bench.py --reserve 0.96 --corner-scan

The planner's plan rows are the authority for `pavedClearance`, `kL`, `kN`,
`baseReserve` and `cornerGripBonus`; the full-telemetry capture only carries the
current station, which is why the counter census alone could not say why the
bonus never fired.

Exit: 0 normally, 1 if the surface model or the planner cannot be loaded.
"""
import argparse
import json
import statistics
import sys
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
SURFACE = (ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/'
           'surface_model.json')
PROBE = """
function(station, reserve, support)
  local plan = pilot.buildPlan(surface, station, 40, .97, reserve, nil, nil, nil, nil, nil,
                               nil, 'attack', true, support)
  local row = plan.rows[1]
  return {ceilingKph=row.ceiling*3.6, bonus=row.cornerGripBonus, joined=row.attackApproach,
          clearance=row.pavedClearance, kL=row.kL, kN=row.kN, gripReserve=row.gripReserve,
          baseReserve=row.baseReserve, attackPace=row.attackPace,
          qualifyingPace=row.qualifyingPace}
end
"""


def bench():
    profile = json.loads(SURFACE.read_text(encoding='utf-8'))
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().package.path = (ROOT / 'lua/common/?.lua').as_posix() + ';' + lua.globals().package.path
    lua.execute("surface = require('gt3/nativeSurface650')")
    lua.execute("pilot = require('gt3/raceSoloPlanner')")
    lua.globals().profile = lua.table_from(profile, recursive=True)
    lua.globals().context = lua.table_from({
        'mapVerified': True, 'level': profile['level'],
        'sourceHash': profile['sourceHashes']['line_candidate.json'],
        'widthM': profile['vehicle']['widthM'],
        'lengthM': profile['vehicle']['lengthM']})
    if not lua.eval("surface.configure")(lua.globals().profile, profile['vehicleModel'],
                                        'vehicles/scintilla/%s.pc' % profile['vehicleConfig'],
                                        lua.globals().context):
        raise SystemExit('surface model did not configure: %s' % lua.eval("surface.error"))
    return lua, lua.eval(PROBE), lua.eval("surface.profile.lengthM")


def corners(probe, length, reserve, step):
    total = joined = headroom = bonus = 0
    stations = []
    for station in range(0, int(round(length)), step):
        row = probe(station, reserve, True)
        if not .0035 <= abs(row['kL'] or 0) <= .014:
            continue
        total += 1
        if not row['joined']:
            continue
        joined += 1
        if (row['gripReserve'] or 0) < .99 / 1.06:
            headroom += 1
        if row['bonus']:
            bonus += 1
            stations.append(station)
    return {'reserve': reserve, 'cornerStations': total, 'joined': joined,
            'budgetHeadroom': headroom, 'bonus': bonus, 'bonusStations': stations[:8]}


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--reserve', type=float, default=1.04,
                        help='grip reserve to plan with (default 1.04, the race setting)')
    parser.add_argument('--station', type=int, help='probe one station across several reserves')
    parser.add_argument('--step', type=int, default=50, help='corner-scan station step in metres')
    parser.add_argument('--corner-scan', action='store_true',
                        help='count joined corners and budget headroom at 1.04, 0.96, 0.90, 0.78')
    parser.add_argument('--json', type=Path, help='write the scan or probe result here')
    args = parser.parse_args()

    lua, probe, length = bench()
    output = {}
    if args.station is not None:
        for reserve in (1.04, .96, .90, .78):
            row = probe(args.station, reserve, True)
            print('s=%5d reserve %.2f | ceiling %5.1f kph | clearance %.2f | kL %+.4f | '
                  'kN %+.4f | base %.3f grip %.3f | joined %s | bonus %s'
                  % (args.station, reserve, row['ceilingKph'], row['clearance'], row['kL'],
                     row['kN'], row['baseReserve'], row['gripReserve'],
                     bool(row['joined']), row['bonus']))
            output['reserve_%.2f' % reserve] = dict(row)
    else:
        reserves = (1.04, .96, .90, .78) if args.corner_scan else (args.reserve,)
        for reserve in reserves:
            census = corners(probe, length, reserve, args.step)
            print('reserve %.2f | corner stations %3d | joined %3d | budget headroom %3d | bonus %3d'
                  % (reserve, census['cornerStations'], census['joined'],
                     census['budgetHeadroom'], census['bonus']))
            if census['bonusStations']:
                print('            bonus at %s m ...' % census['bonusStations'][:6])
            output['reserve_%.2f' % reserve] = census
        if not args.corner_scan:
            print('\nthe 99%% budget cap only leaves room for the corner-grip recovery while '
                  'the row reserve is below 0.99/1.06 = %.3f' % (.99 / 1.06))
    if args.json:
        args.json.write_text(json.dumps(output, indent=1) + '\n', encoding='utf-8')
        print('wrote %s' % args.json)
    return 0


if __name__ == '__main__':
    sys.exit(main())
