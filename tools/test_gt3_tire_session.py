"""Vehicle-local tire ownership, idempotence, absent mod, and newer user settings."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().session=lua.execute((Path(__file__).resolve().parents[1]/'lua/common/gt3/nativeTireSession.lua').read_text())
lua.execute('''
local calls={}
local t={_trafficSimulation={enableAllSpawnedCars=false}}
t.setEnableAllSpawnedCarsLocal=function(value)
 calls[#calls+1]=value;t._trafficSimulation.enableAllSpawnedCars=value
end
assert(not session.begin(nil,nil))
assert(session.begin(t,0) and t._trafficSimulation.enableAllSpawnedCars)
assert(session.begin(t,0),'repeat launch must retain original restore value')
assert(session.finish(t,0) and not t._trafficSimulation.enableAllSpawnedCars)
assert(not session.finish(t,0))
t._trafficSimulation.enableAllSpawnedCars=true
assert(session.begin(t,1));assert(session.finish(t,1) and t._trafficSimulation.enableAllSpawnedCars)
t._trafficSimulation.enableAllSpawnedCars=false
assert(session.begin(t,0));assert(not session.finish(t,1))
assert(t._trafficSimulation.enableAllSpawnedCars,'new user global preference wins')
assert(session.begin(t,1));t._trafficSimulation.enableAllSpawnedCars=false
assert(session.finish(t,1) and not t._trafficSimulation.enableAllSpawnedCars,'do not re-enable a user-disabled local simulation')
''')
print('PASS local tire continuity, absent-mod fallback, repeat launch, stop restoration and newer user preference')
