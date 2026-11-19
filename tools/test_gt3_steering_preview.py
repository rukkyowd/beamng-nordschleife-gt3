from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
policy=lua.execute((root/'lua/common/gt3/nativeGripPlanner.lua').read_text())
pere=(root.parent/'peregrinusRacingFramework_v014/lua/vehicle/pereAiModule.lua').read_text()
start=pere.index('function M.calculateDynamicTargetLength(')
end=pere.index('    if plan.planCount >= 3 then',start)
lua.execute('M={state={raceMode="off"}};local max,min=math.max,math.min\n'+pere[start:end]+'return targetLength end')
fn=lua.globals().M.calculateDynamicTargetLength
for speed in (10,30,45,60,80):
    base=max(speed*.65,4.5)
    for traffic in (0,2):
        cars=lua.table_from([{}]*traffic,recursive=True)
        adjusted=policy.steeringBase(base,speed,True)
        result=fn(adjusted,lua.table(),cars,lua.table_from({'speed':speed}),.02,lua.table())
        assert abs(result-base*(1-.1*traffic))<1e-8
        assert policy.steeringBase(base,speed,False)==base
print('PASS GT3 removes duplicate speed gain in production Peregrinus prefix; traffic scaling and stock opt-out retained')
