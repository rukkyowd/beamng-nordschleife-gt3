"""Rear lock uses longitudinal wheel slip, not lateral cornering slip or load averages."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().axle=lua.execute((Path(__file__).resolve().parents[1]/'lua/common/gt3/nativeAxleBrakeControl.lua').read_text())
lua.execute('''
local V={};V.__index=V
local function v(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
function V.__add(a,b) return v(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return v(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__unm(a) return v(-a.x,-a.y,-a.z) end
function V.__mul(a,s) return v(a.x*s,a.y*s,a.z*s) end
function V:dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function V:cross(b) return v(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
function V:normalized() local n=math.sqrt(self:dot(self));return self*(1/math.max(n,1e-12)) end
local object={getNodePosition=function(_,i) return v(0,i,0) end,getNodeVelocityVector=function() return v(30,5,0) end}
local wheels={{isPropulsed=true,node1=1,node2=2,radius=.3,wheelDir=1,angularVelocity=100,downForceRaw=500}}
local coefficient,lock,available=axle.limit(wheels,object,v(1,0,0),v(0,0,1),1,.02)
assert(coefficient==1 and lock==0 and available,'normal cornering lateral speed must not reduce brakes')
wheels[1].angularVelocity=112
local spin=axle.longitudinalSlip(wheels[1],object,v(1,0,0),v(0,0,1),3)
assert(math.abs(spin-3.6/33.6)<1e-8,'wheelspin is positive and independent of lateral hub speed')
assert(axle.longitudinalSlip(wheels[1],{},v(1,0,0),v(0,0,1),3)==nil,'missing API falls back to native traction')

wheels[1].angularVelocity=85 -- 15percent rear lock even on a lightly loaded wheel
coefficient,lock=axle.limit(wheels,object,v(1,0,0),v(0,0,1),1,.02)
assert(math.abs(lock-.15)<1e-8 and coefficient<.8 and coefficient>.7)
coefficient=axle.limit(wheels,object,v(1,0,0),v(0,0,1),.3,.02)
assert(coefficient==.3,'never weaken an existing ABS release')
wheels[1].angularVelocity=100
coefficient=axle.limit(wheels,object,v(1,0,0),v(0,0,1),1,.02)
assert(coefficient<1,'pressure restoration is progressive')
for i=1,20 do coefficient=axle.limit(wheels,object,v(1,0,0),v(0,0,1),1,.02) end
assert(coefficient==1)
wheels[1].downForceRaw=0
coefficient,lock,available=axle.limit(wheels,object,v(1,0,0),v(0,0,1),.5,.02)
assert(coefficient==.5 and not available,'unloaded or missing data retains native ABS')
''')
print('PASS rear lock detection, lateral-slip rejection, native ABS priority, pressure recovery and unavailable data')
