"""Load Nordschleife 2026 and wait until it reports as the active level."""
import sys
import time
sys.path.insert(0, 'tools')
from beamng_native_mcp import call

LEVEL = 'gheo_nordschleife_2026'
LEVEL_PATH = f'/levels/{LEVEL}/main.level.json'
state = call('get_status')
if state.get('level') != LEVEL_PATH:
    try:
        print(call('run_lua', {'code': "core_levels.startLevel('/levels/Gheo_Nordschleife_2026/main.level.json'); return 'startLevel requested'"}))
    except TimeoutError:
        # Loading can outlive the request. Wait for the level before staging cars.
        print('Level request timed out while loading')

deadline = time.monotonic() + 240
while time.monotonic() < deadline:
    try:
        state = call('get_status')
        if state.get('level') == LEVEL_PATH and call('run_lua', {'code': 'return getCurrentLevelIdentifier()'}) == LEVEL:
            print(f'PASS Nordschleife loaded ({LEVEL})')
            break
    except TimeoutError:
        pass
    time.sleep(2)
else:
    raise SystemExit('Level did not come up in time: %s' % state.get('level'))
