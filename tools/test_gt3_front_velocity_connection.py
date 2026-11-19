"""Real Lua: match the front trajectory tangent, with explicit opt-in/fallback."""
import math
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
surface=lua.execute((root/'lua/common/gt3/nativeSurface650.lua').read_text())
table=lambda x:lua.table_from(x,recursive=True)
for heading in (0,.6,2.4,-1.2):
    forward=[math.cos(heading),math.sin(heading),0]
    left=[-forward[1],forward[0],0]
    for speed in (15,35,65):
        for yaw in (-.5,0,.5):
            offset=[v*1.876 for v in forward]
            velocity=[speed*f+.3*l for f,l in zip(forward,left)]
            actual=surface.frontReferenceVelocity(table(velocity),table([0,0,1]),yaw,table(offset))
            expected=[v+yaw*1.876*l for v,l in zip(velocity,left)]
            assert max(abs(actual[i+1]-expected[i]) for i in range(3))<1e-10
            ego=table(dict(dirVec=forward,gt3FrontVelocity=expected))
            base,active=surface.connectionDirection(ego,table({}))
            assert not active and all(abs(base[i+1]-forward[i])<1e-12 for i in range(3))
            corrected,active=surface.connectionDirection(ego,table(dict(gt3FrontVelocityConnectionEnabled=True)))
            length=math.sqrt(sum(x*x for x in expected))
            assert active and all(abs(corrected[i+1]-expected[i]/length)<1e-12 for i in range(3))
for velocity in ([0,0,0],[2,0,0],[-20,1,0]):
    d,active=surface.connectionDirection(table(dict(dirVec=[1,0,0],gt3FrontVelocity=velocity)),table(dict(gt3FrontVelocityConnectionEnabled=True)))
    assert not active and d[1]==1 and d[2]==0
_,active=surface.connectionDirection(table(dict(dirVec=[1,0,0])),table(dict(gt3FrontVelocityConnectionEnabled=True)))
assert not active
# Verify production actuation uses the helper only under the opt-in flag.
source=(root/'lua/vehicle/gt3/nativeAi.lua').read_text()
assert 'parameters.gt3RaceEnabled and (parameters.gt3FrontVelocityConnectionEnabled or parameters.gt3LineTrackingEnabled)' in source
assert 'obj:getFrontPosition()-obj:getPosition()' in source
assert 'M.connectionDirection(ego,parameters)' in (root/'lua/common/gt3/nativeSurface650.lua').read_text()
for p in (root/'lua').rglob('*.lua'):
    lua.execute('assert(loadstring(...))',p.read_text(encoding='utf-8-sig'))
print('PASS 36 world-frame front velocity/tangent cases, disabled/missing/slow/reverse fallbacks; all Lua compiles')
