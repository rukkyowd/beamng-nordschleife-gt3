"""High-slip recovery removes drive torque without inventing destabilizing global braking."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

source=(Path(__file__).resolve().parents[1]/'lua/vehicle/gt3/nativeAi.lua').read_text()
start=source.index('    if parameters.gt3RaceEnabled and ego.speed>10 and dirVel>2 then')
end=source.index('    local aggSq',start)
lua=LuaRuntime(unpack_returned_tuples=True)
fn=lua.execute('''
local abs,min,max=math.abs,math.min,math.max
local function clamp(x,a,b) return min(b,max(a,x)) end
return function(slip,brake,enabled)
local M={};local dirAngle,throttle=.1,.8
local parameters={gt3RaceEnabled=enabled,gt3StabilitySlipDeg=7,gt3StabilitySeverityRad=10}
local dirVel=32*math.cos(math.rad(slip))
local ego={speed=32,vel={},rightVec={dot=function() return 32*math.sin(math.rad(slip)) end}}
''' + source[start:end] + '\nreturn throttle,brake,dirAngle,M.gt3Stability\nend')
t,b,steer,state=fn(0,.6,True)
assert t==.8 and b==.6 and steer==.1 and not state.active
t,b,steer,state=fn(20,0,True)
assert t==0 and b==0 and state.active
t,b,steer,state=fn(-20,.4,True)
assert t==0 and b==.4 and steer<.1 and state.active
t,b,steer,state=fn(20,0,False)
assert t==.8 and b==0 and steer==.1
print('PASS unchanged normal driving, power removal, native/obstacle braking retained and no synthetic slide brake')
