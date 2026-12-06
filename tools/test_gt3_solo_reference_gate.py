"""Offline tests for the solo reference identity gate and keepout census.

The harness itself needs a live BeamNG bridge, but the gate that turns a capture
into `cleanOfficialLap` and the census that counts the planner's keepout fields
are pure: they read lap metrics and a capture. A regression there would silently
publish a lap whose capture proves nothing, so every missing-identity path and
every counter is exercised here.
"""
import json
import os
import sys
import tempfile
import types
from argparse import Namespace
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
os.environ.setdefault('LOCALAPPDATA', tempfile.gettempdir())

# Importing the harness pulls the bridge helper, which is only meaningful in a
# live BeamNG session. These tests never call it.
bridge = types.ModuleType('beamng_native_mcp')
bridge.call = lambda *args, **kwargs: (_ for _ in ()).throw(RuntimeError('no bridge offline'))
sys.modules['beamng_native_mcp'] = bridge

import run_gt3_solo_reference as harness  # noqa: E402

STABLE = Namespace(laps=1, grip_reserve=None, pace_bias=None, pace_profile='stable')


def lap(number=1, profiles=('stable',), revisions=('2026-12-06-cornerpace-wouldsupport',),
        reserves=(.93,), dropped=0, damage=0, off_track=0):
    return {
        'lapNo': number,
        'sectors': [140.0, 140.0, 130.0],
        'metrics': {
            'activePaceProfiles': list(profiles), 'plannerRevisions': list(revisions),
            'configuredGripReserves': list(reserves), 'maximumDroppedIntervals': dropped,
            'timedSamples': 100, 'timedMarginSamples': 100, 'timedDamageSamples': 100,
            'timedAddedEngineDamage': damage, 'timedOffTrackSamples': off_track,
        },
    }


def metrics(**overrides):
    values = {'recorderFooter': {'type': 'end', 'samples': 100}, 'timedSamples': 100,
              'timedMarginSamples': 100, 'timedDamageSamples': 100, 'addedEngineDamage': 0,
              'offTrackSamples': 0, 'activePaceProfiles': ['stable']}
    values.update(overrides)
    return values


# The flow's own receipt of what it applied; the gate cross-checks it against
# the requested reserve.
TIMING = {'lastSectors': [140.0, 140.0, 130.0], 'appliedGripReserve': .90}

CHECKS = []


def expect(expected, label, **kwargs):
    value, identity = verdict(**kwargs)
    assert value is expected, (label, value, identity)
    CHECKS.append(label)
    print('ok   %-52s clean=%s' % (label, value))
    return identity


def verdict(laps=(), args=STABLE, outcome='official_lap', recorded=None):
    identity = harness.planner_identity(laps, args.pace_profile, args.grip_reserve)
    return harness.clean_official_lap({'outcome': outcome}, laps, recorded or metrics(),
                                      TIMING, identity, args), identity


expect(True, 'a capture with profile, revision and reserve', laps=[lap()])
expect(False, 'no recorded pace profile', laps=[lap(profiles=())])
expect(False, 'no recorded planner revision', laps=[lap(revisions=())])
expect(False, 'a lap recorded on the attack profile', laps=[lap(profiles=('attack',))])
expect(False, 'dropped recorder intervals', laps=[lap(dropped=3)])
expect(False, 'added engine damage', laps=[lap(damage=12.5)])
expect(False, 'off-track samples', laps=[lap(off_track=1)])
expect(False, 'no completed lap', laps=[])
expect(False, 'a timeout instead of an official lap', laps=[lap()], outcome='timeout')
expect(False, 'a recorder without its footer', laps=[lap()], recorded=metrics(recorderFooter=None))

# A requested reserve must be the reserve the planner actually received.
requested = Namespace(laps=1, grip_reserve=.90, pace_bias=None, pace_profile='stable')
expect(True, 'a requested reserve that matches the capture', laps=[lap(reserves=(.90,))], args=requested)
expect(False, 'a requested reserve the capture never used', laps=[lap(reserves=(.93,))], args=requested)

# Multi-lap runs gate every lap, not just the first.
expect(False, 'a second lap that lost its identity', laps=[lap(1), lap(2, profiles=())])


def identity_reports_the_gap():
    _, identity = verdict(laps=[lap(profiles=(), revisions=())])
    assert identity['missingPaceProfileLaps'] == [1], identity
    assert identity['missingPlannerRevisionLaps'] == [1], identity
    print('ok   missing identity is named per lap, not just counted')


identity_reports_the_gap()
CHECKS.append('identity report names the gap')


def counter_census():
    """The keepout census counts support, suppression and bonus per sample."""
    rows = [
        # (wouldSupport, support, bonus, keepout margin)
        (True, True, .01, 1.0),
        (True, True, .01, 1.0),
        (True, True, .01, 1.0),
        (True, False, None, 0.0),   # would-support suppressed by a keepout
        (True, False, None, 0.0),
        (True, False, None, .5),    # would-support faded by a partial keepout
        (False, False, None, 1.0),
    ]
    with tempfile.TemporaryDirectory() as folder:
        capture = Path(folder) / 'capture.jsonl'
        with capture.open('w', encoding='utf-8') as stream:
            for index, (would, support, bonus, margin) in enumerate(rows):
                planner = {'station': 100.0 * index, 'cornerPaceKeepoutMargin': margin,
                           'cornerPaceWouldSupport': would or None,
                           'cornerPaceSupport': support or None,
                           'cornerGripBonus': bonus,
                           'paceProfile': 'attack', 'plannerRevision': 'rev',
                           'gripReserveConfigured': 1.04}
                stream.write(json.dumps({'type': 'sample', 'simTime': index,
                                         'missionSimTime': index, 'dtSim': .04,
                                         'engineDamageSum': 0,
                                         'standaloneSoloPlanner': planner}) + '\n')
        counted = harness.telemetry_metrics(capture, 100, 0)
    expected = {'cornerPaceBonusSamples': 3, 'cornerPaceSupportSamples': 3,
                'cornerPaceWouldSupportSamples': 6, 'cornerPaceKeepoutBlockedSamples': 2,
                'cornerPaceKeepoutFadeSamples': 1, 'cornerPaceKeepoutSuppressedSamples': 2,
                'cornerPaceKeepoutFadedSupportSamples': 1, 'configuredGripReserves': [1.04]}
    for key, value in expected.items():
        assert counted[key] == value, (key, counted[key], value)
    print('ok   the keepout census counts support, suppression and bonus')


counter_census()
CHECKS.append('keepout census counters')
print('\n%d gate checks passed' % len(CHECKS))
