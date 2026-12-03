"""Real Lua road-relative steering correction: sign, bounds and state ownership."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1];lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().tracking=lua.execute((root/'lua/common/gt3/nativeLineTracking.lua').read_text())
lua.execute('''
function state(error,lateral)
 return {enabled=true,reference={preferred={0,0,0},lateral={0,1,0}},position={0,error,0},
 velocity={50,lateral,0},joinFraction=1,clearAir=true,traffic=false,egoAnchored=false,
 speed=50,forward=50,bodySlipDeg=0,recovering=false,lookahead=30}
end
tracking.reset();local u,info=tracking.update(state(0,0),.02)
assert(u==0 and info.active,'aligned motion has no steering correction')
local heading=state(0,0)
heading.reference.kL=0;heading.yawRateRight=.4
u,info=tracking.update(heading,.02)
assert(u<0 and math.abs(u+.04)<1e-10,'damp excess rightward yaw on a straight')
heading.yawRateRight=-.4
u=tracking.update(heading,.02)
assert(u>0,'same correction for leftward yaw')
heading.reference.kL=.008
u=tracking.update(heading,.02)
assert(math.abs(u)<1e-10,'steady left corner yaw needs no opposition')
heading.bodySlipDeg=10
u=tracking.update(heading,.02)
assert(u==0,'full slide recovery retains authority')

for _,side in ipairs({-1,1})do
 tracking.reset();local previous=0
 for i=1,100 do
  u,info=tracking.update(state(side,side*2),.02)
  assert(math.abs(u)<=.1+1e-12 and math.abs(u-previous)<=.6*.02+1e-12,'bounded command and slew')
  assert(side*u>=0,'left error/drift requires right correction, and vice versa')
  previous=u
 end
 assert(math.abs(u)>.02,'fixture exercises meaningful drift damping')
end
tracking.reset();u=tracking.update(state(0,3),.02)
assert(u>0,'react to road-relative drift before cross-track position grows')
-- Same state rotated into world Y: no world-axis steering bias.
tracking.reset();local a=state(1,2);local first=tracking.update(a,.02)
tracking.reset();a.reference.lateral={-1,0,0};a.position={-1,0,0};a.velocity={-2,50,0}
local rotated=tracking.update(a,.02);assert(math.abs(rotated-first)<1e-12)
for key,value in pairs({enabled=false,clearAir=false,traffic=true,egoAnchored=true,speed=5,forward=-2,bodySlipDeg=6,recovering=true,joinFraction=.5})do
 tracking.reset();tracking.update(state(1,2),.02)
 local s=state(1,2);s[key]=value;u,info=tracking.update(s,.02)
 assert(u==0 and not info.active and tracking.correction==0,'gate/reset: '..key)
end
local junction=state(1,2);junction.reference.junction=true;u,info=tracking.update(junction,.02);assert(u==0 and not info.active)
local missing=state(1,2);missing.velocity=nil;u,info=tracking.update(missing,.02);assert(u==0 and not info.active)
tracking.reset();u=tracking.update(state(100,100),.1);assert(math.abs(u)<=.06+1e-12,'large error still respects slew')
''')
lua.execute("""
tracking.reset();local s=state(1.7,2);s.bodySlipDeg=7
local u,info=tracking.update(s,.05);assert(u==0 and tracking.settling)
s.bodySlipDeg=2.3;u,info=tracking.update(s,.05)
assert(u==0 and info.reason=='native_recovery_settling','zero crossing is still recovery')
s.bodySlipDeg=2.5;u,info=tracking.update(s,.05);assert(u==0)
for i=1,8 do u,info=tracking.update(s,.05);assert(u==0,'continuous calm interval required')end
s.bodySlipDeg=4;u,info=tracking.update(s,.05);assert(u==0 and tracking.settledSeconds==0,'renewed oscillation resets settling')
s.bodySlipDeg=2
for i=1,12 do u,info=tracking.update(s,.05)end
assert(info.active and u>0 and u<=.03+1e-10,'resume bounded correction after settling')
tracking.reset();assert(not tracking.settling and tracking.previousSlip==nil,'session reset clears history')
""")
for path in (root/'lua').rglob('*.lua'):lua.execute('assert(loadstring(...))',path.read_text(encoding='utf-8-sig'))
print('PASS road-relative damping before body slip, left/right/rotation symmetry, bounds/slew, neutral alignment and all native/traffic/override fallbacks; all Lua compiles')
