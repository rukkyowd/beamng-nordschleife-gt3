#!/usr/bin/env python3
"""Step 1 check: the corner forecast's winSeconds against hand arithmetic.

Loads the real surface model and the real planner, asks compareAtStation for the
followed line and for an unattached line at one corner, then runs the battle
module's cornerPassForecast at two gaps. Every winSeconds is compared with the
value computed here in Python, so a sign error or a missing head start shows up
as a number instead of an opinion.
"""
import json
import pathlib
import sys

from lupa.luajit21 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parents[1]
SURFACE = (ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/'
           'surface_model.json')
STATION = 13703.0     # Karussell approach, a corner the fixtures already use
DISTANCE = None       # chosen from what the plan horizon actually covers
SPEED = 46.0
CONDITION = .97
GAPS = (12.27, 40.0)
LEAD = 43.27


def main():
    profile = json.loads(SURFACE.read_text(encoding='utf-8'))
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().package.path = (ROOT / 'lua/common/?.lua').as_posix() + ';' + lua.globals().package.path
    lua.execute("surface = require('gt3/nativeSurface650')")
    lua.execute("pilot = require('gt3/raceSoloPlanner')")
    lua.execute("battle = require('gt3/raceSoloBattle')")
    lua.globals().profile = lua.table_from(profile, recursive=True)
    lua.globals().context = lua.table_from({
        'mapVerified': True, 'level': profile['level'],
        'sourceHash': profile['sourceHashes']['line_candidate.json'],
        'widthM': profile['vehicle']['widthM'],
        'lengthM': profile['vehicle']['lengthM']})
    if not lua.eval("surface.configure")(lua.globals().profile, profile['vehicleModel'],
                                        'vehicles/scintilla/%s.pc' % profile['vehicleConfig'],
                                        lua.globals().context):
        raise SystemExit('surface did not configure: %s' % lua.eval("surface.error"))

    compare = lua.eval("pilot.compareAtStation")
    distance = None
    for candidate in (240.0, 200.0, 160.0, 130.0, 100.0):
        probe = compare(lua.eval("surface"), STATION, candidate, SPEED, CONDITION,
                        None, None, None, None, None, None, None, None)
        if probe:
            distance = candidate
            break
    if distance is None:
        raise SystemExit('compareAtStation returned nothing at any probe distance')
    print('comparison distance %g m (plan horizon covers it)' % distance)
    forecast = lua.eval("battle.cornerPassForecast")
    failure = 0
    results = []
    for gap in GAPS:
        following = lua.table_from({'gapM': gap, 'leadSpeedMps': LEAD,
                                    'desiredGapM': gap})
        reference = compare(lua.eval("surface"), STATION, distance, SPEED, CONDITION,
                            None, following, None, None, None, None, None, None)
        prediction = compare(lua.eval("surface"), STATION, distance, SPEED, CONDITION,
                             None, None, None, None, None, None, None, None)
        win = forecast(following, reference, prediction)
        expected_rival = reference['seconds'] - gap / max(5.0, LEAD)
        expected_win = expected_rival - prediction['seconds']
        error = abs(win['winSeconds'] - expected_win)
        if error > 1e-9:
            failure = 1
        results.append({'gap': gap, 'reference': reference['seconds'],
                        'prediction': prediction['seconds'],
                        'headStart': win['headStartSeconds'],
                        'win': win['winSeconds'], 'expected': expected_win,
                        'error': error})
        print('gap %5.2f m | follow %7.3f s | line %7.3f s | head start %.4f s | '
              'win %+7.4f s | hand %+7.4f s | err %.2e'
              % (gap, reference['seconds'], prediction['seconds'],
                 win['headStartSeconds'], win['winSeconds'], expected_win, error))

    delta_expected = -(GAPS[1] - GAPS[0]) / max(5.0, LEAD)
    delta_actual = results[1]['win'] - results[0]['win']
    print('\ndelta gap %.2f m moves win by %+0.4f s (hand %+0.4f s)'
          % (GAPS[1] - GAPS[0], delta_actual, delta_expected))
    if abs(delta_actual - delta_expected) > 1e-9:
        failure = 1
    print('verdict:', 'FAIL' if failure else 'pass')
    return failure


if __name__ == '__main__':
    sys.exit(main())
