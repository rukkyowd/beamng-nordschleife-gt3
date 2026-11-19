"""Run the production Lua in LuaJIT 2.1 (pip install lupa). No simulated driving claims."""
from pathlib import Path
import json
import time
from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
FILES = [
    'lua/common/gt3/raceTrajectory.lua', 'lua/common/gt3/raceProfiles.lua', 'lua/common/gt3/racePlanner.lua',
    'lua/vehicle/controller/gt3RacePilot.lua', 'flowEditor/RaceScenario/customNodes/gt3GridLifecycleNode.lua',
    'lua/ge/extensions/gt3RaceControl.lua', 'lua/vehicle/extensions/gt3RaceActuator.lua',
    'flowEditor/RaceScenario/customNodes/aggressionModifierNode.lua',
]
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute("package.path = './lua/common/?.lua;' .. package.path")
for name in FILES:
    raw = (ROOT / name).read_bytes()
    assert not raw.startswith(b'\xef\xbb\xbf'), name
    text = raw.decode('utf-8')
    lua.execute('assert(loadstring(...))', text)
lua.execute((ROOT / 'tools/test_gt3_racing.lua').read_text(encoding='utf-8'))
planner = lua.eval("require('gt3/racePlanner')")
profiles = lua.eval("require('gt3/raceProfiles')")
model = json.loads((ROOT / 'levels/gheo_nordschleife_2026/scenarios/gt3_ai_model.json').read_text())
lua.globals()._testModel = lua.table_from(model, recursive=True)
lua.execute((ROOT / 'tools/test_gt3_integration.lua').read_text(encoding='utf-8'))
track = planner.build(lua.table_from(model, recursive=True))
assert not isinstance(track, tuple), f'Real ribbon rejected: {track}'
p = profiles.resolve(1)
t0 = time.perf_counter()
counts = {}
for i in range(1, len(track.samples) + 1, 8):
    s = track.samples[i]
    pr = lua.table_from(dict(index=i, along=0, sample=s))
    plan = planner.plan(track, pr, 55, p, lua.table(), None)
    counts[plan.zone] = counts.get(plan.zone, 0) + 1
    assert 0 <= plan.throttle <= 1 and 0 <= plan.brake <= 1
    assert plan.brakeEnvelope >= 0 and plan.entrySpeed >= 0
    assert plan.zone in ('threshold_brake', 'trail_brake') or plan.brake == 0
elapsed = time.perf_counter() - t0
print(f'Real ribbon: {len(track.samples)} samples, {track.length:.1f} m; zones at 55 m/s: {counts}')
print(f'Planner benchmark: {elapsed*1000/sum(counts.values()):.3f} ms/car tick (offline, not an in-game FPS claim)')
print('PASS LuaJIT syntax, geometry, actuation, lifecycle and live tuning tests')
additional = [
    'flowEditor/RaceScenario/race.flow.json',
    'levels/gheo_nordschleife_2026/scenarios/nordschleife/scintillarace.json',
    'settings/gt3RaceBridge.json', 'ui/modules/apps/GT3RaceControl/app.json',
    'ui/modules/apps/GT3RaceControl/app.js', 'ui/modules/apps/GT3RaceControl/app.html',
    'GT3_RACING_IMPLEMENTATION.md', 'tools/test_gt3_racing.lua', 'tools/test_gt3_integration.lua',
    'tools/test_gt3_racing.py', 'tools/wire_gt3_racing.py',
]
for name in FILES + additional:
    raw = (ROOT / name).read_bytes()
    assert not raw.startswith(b'\xef\xbb\xbf'), f'BOM: {name}'
    raw.decode('utf-8')
    if name.endswith('.json'):
        json.loads(raw)
print(f'PASS UTF-8/no-BOM and JSON validation for {len(FILES + additional)} implementation files')
