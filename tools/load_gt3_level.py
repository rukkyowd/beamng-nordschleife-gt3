"""Load Nordschleife 2026 and wait until it reports as the active level."""
import sys, time
sys.path.insert(0, 'tools')
from beamng_native_mcp import call

print(call('run_lua', {'code': "return jsonEncode({path=core_levels.expandMissionFileName('/levels/Gheo_Nordschleife_2026/main.level.json')})"}))
print(call('run_lua', {'code': "core_levels.startLevel('/levels/Gheo_Nordschleife_2026/main.level.json'); return 'startLevel requested'"}))
for _ in range(120):
    state = call('get_status')
    if state.get('level') == '/levels/gheo_nordschleife_2026/main.level.json':
        break
    time.sleep(2)
else:
    raise SystemExit('Level did not come up in time: %s' % state.get('level'))
level = call('run_lua', {'code': 'return getCurrentLevelIdentifier()'})
print({'level': level, 'status': state.get('level')})
assert level == 'gheo_nordschleife_2026', level
print('PASS Nordschleife loaded')
