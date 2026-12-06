from pathlib import Path
from lupa.luajit21 import LuaRuntime
lua=LuaRuntime(unpack_returned_tuples=True)
root=Path(__file__).resolve().parents[1]
h=lua.execute((root/'lua/common/gt3/nativeRaceHealth.lua').read_text())
p=lua.table_from(dict(x=0,y=0,z=0))
engines=lua.table_from([dict(isBroken=True)],recursive=True)
for _ in range(19):assert h.update(.1,p,0,20,1,engines) is None
for _ in range(3):h.update(.1,p,0,20,1,engines)
assert h.retired=='engine_failure'
h.reset();engines[1].isBroken=False
for _ in range(250):assert h.update(.1,p,0,0,0,engines) is None
for _ in range(301):h.update(.1,p,0,20,1,engines)
assert h.retired=='recovery_no_progress'
h.reset()
for i in range(500):
 p.x=i*.05
 assert h.update(.1,p,1,20,1,engines) is None
assert h.recoveryThrottle(1,2,-.5)==.35
assert h.recoveryThrottle(1,20,-.5)==1
assert h.recoveryThrottle(1,2,.5)==1
assert h.forwardOnlyPedals(0,.2,.65,0)==(0,0,1)
assert h.forwardOnlyPedals(1,0,.1,.5)==(0,0,.5)
assert h.forwardOnlyPedals(0,.4,0,0)==(.4,0,0)
assert h.forwardOnlyPedals(20,0,.65,0)==(0,.65,0)
print('PASS forward-only low-speed brake, failed-engine retirement, trapped-car timeout, healthy progress, intentional stop and recovery throttle')
