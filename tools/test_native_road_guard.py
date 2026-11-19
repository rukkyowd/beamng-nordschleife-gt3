"""Production guard math and actual native AI source regression checks."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
lua = LuaRuntime(unpack_returned_tuples=True)
source = (root / 'lua/vehicle/gt3/nativeAi.lua').read_text()
lua.execute('assert(loadstring(...))', source)
lua.globals().guard = lua.execute((root / 'lua/common/gt3/nativeRoadGuard.lua').read_text())
lua.execute(''' 
local settings={gt3RaceEnabled=true,gt3RoadEdgeClearance=0.5}
assert(guard.margin(2,{},0.8)==0.8)
assert(guard.margin(2,settings,0.8)==1.5)
-- A corner target must remain identical to the native, speed-planned target,
-- including when a long sightline crosses an inside curb.
for _,side in ipairs({-1,1}) do
 local plan={planCount=4,targetSeg=3,targetPos={x=10,y=15*side,z=2}}
 assert(guard.constrainTarget(plan,{width=2,pos={x=0,y=0}},settings)==0)
 assert(plan.targetPos.x==10 and plan.targetPos.y==15*side and plan.targetPos.z==2)
end
assert(guard.diagnostics({}, {}, {}, 0)==nil)
''')
# Execute the actual upstream longitudinal integrators, not a reimplementation.
start = source.index('local function acc_eval_1(')
end = source.index('local function setRacing(', start)
solver = source[start:end]
lua.execute('''
local max,min,sqrt,abs=math.max,math.min,math.sqrt,math.abs
local function square(x) return x*x end
local M={speedMode='off'}
-- The extracted solver consults the surface model first; the tests below
-- exercise the acc_eval fallback, so the surface stub defers to it.
M._gt3Surface={acceleration=function() return nil end}
''' + solver + '''
local function plan()
 return {planCount=3,stopSeg=math.huge,
  {speed=25,trafficSqVel=math.huge,acc_max=10,curvature=0,length=20},
  {speed=10000,trafficSqVel=math.huge,acc_max=10,curvature=0,length=20},
  {speed=100,trafficSqVel=math.huge,acc_max=10,curvature=0,length=20}}
end
local forward=plan(); solver_f_acc_profile(forward); solver_b_acc_profile(forward)
local backward=plan(); solver_b_acc_profile(backward)
assert(backward[2].speed>forward[2].speed, 'forward pass propagates local bottleneck into clear road')
-- Backward-only still enforces braking for a stopped endpoint and traffic.
local stop=plan(); stop[1].speed=10000;stop[3].speed=0
solver_b_acc_profile(stop)
assert(stop[1].speed<30 and stop[3].speed==0)
local traffic=plan();traffic[1].trafficSqVel=4;solver_b_acc_profile(traffic)
assert(traffic[1].speed==2, 'traffic restriction retained')
local original=plan();original[1].speed=10000;original[3].speed=0
solver_b_acc_profile(original)
local reserve=plan();reserve[1].speed=10000;reserve[3].speed=0
for _,n in ipairs(reserve) do n.gt3BrakeAccel=n.acc_max*.75 end
solver_b_acc_profile(reserve)
assert(reserve[1].speed<original[1].speed,'braking reserve starts slowing earlier')
assert(reserve[3].speed==0,'stopped endpoint unchanged')
local pace=plan();pace[1].speed=10000;pace[3].speed=0
for _,n in ipairs(pace) do n.gt3BrakeAccel=n.acc_max*.80 end
solver_b_acc_profile(pace)
assert(pace[1].speed>reserve[1].speed and pace[1].speed<original[1].speed,'pace braking lies between validated reserve and stock solver')
assert(pace[3].speed==0,'pace still stops at endpoint')


''')
assert source.count('gt3RoadGuard.margin(') == 2
assert source.count('gt3RoadGuard.constrainTarget(') == 1
assert source.index('gt3RoadGuard.constrainTarget(') < source.index('local throttle, brake = throttleBrakeController(plan)', source.index('-- Mission-scoped'))
print('PASS native AI syntax, opt-in road margin, unchanged native steering targets, diagnostics and production speed-solver regression')
