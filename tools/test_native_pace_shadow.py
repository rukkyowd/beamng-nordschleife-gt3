"""Execute the production shadow block: checkpoint limits cannot reduce pace."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
source = (root / 'lua/vehicle/gt3/nativeAi.lua').read_text()
start = source.index('    M.gt3SafetyTargetSpeed=safetySpeed')
end = source.index('    if parameters.gt3RaceEnabled then', start)
lua = LuaRuntime(unpack_returned_tuples=True)
block = lua.execute('return function(target,limit,active) '
    'local plan={targetSpeed=target}; local M={}; '
    'local safetySpeed,safetyNode,safetyActive=limit,164,active\n'
    + source[start:end] + '\nreturn plan.targetSpeed,M end')
for target in (20, 60, 90):
    for limit in (10, 50, 100):
        for active in (False, True):
            actual, state = block(target, limit, active)
            assert actual == target
            assert state.gt3SafetyActive is False
            assert state.gt3SafetyWouldActivate == active
            assert state.gt3NativeTargetSpeed == target
assert 'if safetySpeed and safetyActive then plan.targetSpeed=min(' not in source
assert 'plan.targetSpeed=min(plan.targetSpeed,obstacle.targetSpeed)' in source
print('PASS production checkpoint preview is shadow-only; native targets retained; obstacle limiter retained')
