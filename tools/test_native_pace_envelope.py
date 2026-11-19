from pathlib import Path
from lupa.luajit21 import LuaRuntime

root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().envelope=lua.execute((root/'lua/common/gt3/nativePaceEnvelope.lua').read_text())
lua.execute('''
assert(not envelope.configure({{1,2}}))
local p={}
for i=0,99 do local a=i*2*math.pi/100;p[#p+1]={100*math.cos(a),100*math.sin(a),0} end
assert(envelope.configure(p))
local v,node=envelope.limit({x=100,y=0,z=0},40,1.5,true,'off')
assert(v>34 and v<36, '100m radius follows reserved lateral grip, not a global speed cap')
assert(node>=0 and node<100)
local low,_,active=envelope.limit({x=100,y=0,z=0},20,1.5,true,'off')
assert(not active,'do not force early coasting well below envelope')
local _,_,engaged=envelope.limit({x=100,y=0,z=0},low+2,1.5,true,'off')
assert(engaged,'enforce envelope when speed approaches/exceeds it')
local _,_,held=envelope.limit({x=100,y=0,z=0},low-2,1.5,true,'off')
assert(held,'hysteresis holds near threshold')
local _,_,released=envelope.limit({x=100,y=0,z=0},low-4,1.5,true,'off')
assert(not released,'release once adequate headroom returns')
local before=envelope.limit({x=99.999,y=-0.001,z=0},40,1.5,true,'off')
local after=envelope.limit({x=99.999,y=0.001,z=0},40,1.5,true,'off')
assert(math.abs(before-after)<0.1,'segment crossing must not jump by a whole node distance')
assert(envelope.limit({x=100,y=0,z=0},40,1.5,false,'off')==nil)
assert(envelope.limit({x=100,y=0,z=0},40,1.5,true,'set')==nil,'explicit UI experiment retained')
local wet=envelope.limit({x=100,y=0,z=0},40,0.8,true,'off')
assert(wet<v,'lower measured friction lowers demand')
-- Remote corner is previewed before reaching it; approaching reduces allowed speed.
assert(envelope.configure({{-1000,0,0},{0,0,0},{100,0,0},{200,0,0},{210,10,0},{210,1000,0},{-1000,1000,0}}))
local far=envelope.limit({x=0,y=0,z=0},70,1,true,'off')
local near=envelope.limit({x=200,y=0,z=0},50,1,true,'off')
assert(far>near and far<70,'braking envelope sees upcoming corner')
assert(not envelope.configure({}), 'invalid reconfiguration clears stale route')
assert(envelope.limit({x=0,y=0,z=0},50,1,true,'off')==nil)
''')
print('PASS: curvature/grip envelope, preview braking, opt-in scope, UI set-speed bypass, invalid-route cleanup')
