"""Wait until the GT3 mission is staged and pre-start (grid ready, race not running).

Exits 2 if the race auto-starts before staging completes, so callers can
stop it and retry rather than arming a run without the intended switches.
"""
import sys
import time

sys.path.insert(0, 'tools')
from beamng_native_mcp import call

deadline = time.time() + 240
while time.time() < deadline:
    state = call('run_lua', {'code': open('tools/inspect_gt3_surface_runtime.lua').read()})
    if state.get('raceActive'):
        print('race auto-started before staging caught: aborting', state.get('run'))
        raise SystemExit(2)
    if state.get('pendingTask'):
        time.sleep(.5)
        continue
    if state.get('aiVehicles') and state.get('buttons'):
        print({'staged': True, 'run': state.get('run'), 'aiVehicles': state.get('aiVehicles')})
        raise SystemExit(0)
    time.sleep(.5)
raise SystemExit('grid never staged: %s' % state)
