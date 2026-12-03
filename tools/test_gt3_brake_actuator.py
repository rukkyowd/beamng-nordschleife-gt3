"""Actual torque mapping: linear/split pedals, fade, mass, fallback and bounds."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().actuator=lua.execute((Path(__file__).resolve().parents[1]/'lua/common/gt3/nativeBrakeActuator.lua').read_text())
lua.globals().coast=lua.execute((Path(__file__).resolve().parents[1]/'lua/common/gt3/nativeCoastPlanner.lua').read_text())
lua.execute('''
local wheels={}
for i=1,4 do wheels[i]={brakeTorque=i<=2 and 3300 or 2200,dynamicRadius=i<=2 and .347 or .355,
 brakeInputSplit=1,brakeSplitCoef=1,brakeThermalEfficiency=1,downForceRaw=3000} end
assert(not actuator.configure({}), 'missing mass cannot invent a pedal gain')
assert(actuator.pedal(5,9,wheels)==nil)
assert(actuator.configure({{nodeWeight=600},{nodeWeight=602.4}}))
local p,gain=actuator.pedal(5,9,wheels)
local expected=(6600/.347+4400/.355)/1202.4*.85
assert(math.abs(gain-expected)<1e-9)
assert(p<5/9 and p>=5/18,'verified strong brakes reduce excessive pedal within bounds')
assert(actuator.pedal(8.2,9,wheels)==nil,'urgent physical demand retains established authority')
for _,wheel in ipairs(wheels) do wheel.brakeThermalEfficiency=.5 end
local faded=actuator.pedal(5,9,wheels)
assert(faded>p,'faded brakes require more pedal, never optimistic gain')
for _,wheel in ipairs(wheels) do wheel.brakeThermalEfficiency=1;wheel.brakeInputSplit=.2;wheel.brakeSplitCoef=.3 end
local split=actuator.pedal(7,9,wheels)
local delivered=expected*(math.min(split,.2)+math.max(split-.2,0)*.3)
assert(delivered>=7 and delivered<7.001,'inverse follows actual nonlinear split mapping')
wheels[4].downForceRaw=0
assert(actuator.pedal(5,9,wheels)==nil,'unloaded wheel cannot supply assumed authority')
wheels[4].downForceRaw=3000;wheels[4].isBroken=true
assert(actuator.pedal(5,9,wheels)==nil,'broken brakes cannot supply assumed authority')
-- Actual production guard integration: only the opt-in branch changes pedal.
for _,wheel in ipairs(wheels) do wheel.isBroken=false;wheel.brakeInputSplit=1;wheel.brakeSplitCoef=1 end
_G.wheels={wheels=wheels}
local function vec(x,y,z)return{x=x,y=y,z=z,dot=function(a,b)return a.x*b.x+a.y*b.y+a.z*b.z end}end
local ego={speed=35,pos=vec(0,0,0),vel=vec(35,0,0),dirVec=vec(1,0,0),rightVec=vec(0,1,0),staticFrictionCoef=1.5}
local plan={planCount=10,targetSpeed=45,egoXnormOnSeg=0}
for i=1,10 do plan[i]={pos=vec((i-1)*30,0,0),length=30,gt3HorizontalSpeed=100,gt3VerticalSpeed=100,speed=100}end
plan[2].gt3HorizontalSpeed=math.sqrt(35^2-60*(.5+.0006*35^2+7.5))
local function run()coast.reset();return coast.decide(plan,ego,.05,{throttle=0,brake=0},4,nil,1,0,nil)end
local t,baseline=run();assert(t==0 and baseline>0)
plan.gt3BrakeActuator=actuator
local t,pedal,decision=run()
assert(t==0 and pedal<baseline and pedal>=baseline*.5 and decision.brakeTorqueActuatorGain,'production guard uses configured conversion only when enabled')
plan[2].gt3HorizontalSpeed=0
t,pedal,decision=run();assert(t==0 and pedal==1 and not decision.brakeTorqueActuatorGain,'urgent guard braking retains full authority')
''')
print('PASS configured brake torque inversion, split curve, thermal fade, mass and urgent/unloaded fallbacks')
