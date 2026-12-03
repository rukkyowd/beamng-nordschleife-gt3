"""Actual coast guard: force-budget approach, raw-profile margin and brake trail."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().coast=lua.execute((root/'lua/common/gt3/nativeCoastPlanner.lua').read_text())
lua.globals().actuator=lua.execute((root/'lua/common/gt3/nativeBrakeActuator.lua').read_text())
lua.execute('''
local function vec(x,y,z)return{x=x,y=y,z=z,dot=function(a,b)return a.x*b.x+a.y*b.y+a.z*b.z end}end
local ego={speed=45,pos=vec(0,0,0),vel=vec(45,0,0),dirVec=vec(1,0,0),rightVec=vec(0,1,0),staticFrictionCoef=1.5}
wheels={wheels={}}
for i=1,4 do wheels.wheels[i]={brakeTorque=3000,dynamicRadius=.35,brakeInputSplit=1,brakeSplitCoef=1,brakeThermalEfficiency=1,downForceRaw=3000}end
actuator.configure({{nodeWeight=1200}})
local plan={planCount=10,targetSpeed=60,egoXnormOnSeg=0,gt3BrakeActuator=actuator}
for i=1,10 do plan[i]={pos=vec((i-1)*30,0,0),length=30,gt3HorizontalSpeed=100,gt3VerticalSpeed=100,speed=100}end
local drag=.5+.0006*45^2
local function requirement(value)plan[2].gt3HorizontalSpeed=math.sqrt(45^2-60*(drag+value))end
local function command()return coast.decide(plan,ego,.05,{throttle=0,brake=0},4,nil,1,0,nil)end
local function run()coast.reset();return command()end
requirement(7.5)
local t,b=run();assert(t==0 and b>0,'baseline brakes at its fixed raw-grip point')
plan.gt3PhysicalBrakeBudget=18;plan.gt3PhysicalProfileMin=60;plan.gt3PhysicalLateralAccel=0
t,b,d=run();assert(t==1 and b==0 and d.physicalApproachHeadroom,'valid force/profile headroom carries power')
plan.gt3PhysicalProfileMin=46
t,b,d=run();assert(b>0 and not d.physicalBrakeBudgetMps2,'raw profile reaction margin is mandatory')
plan.gt3PhysicalProfileMin=60;plan.gt3PhysicalLateralAccel=8
t,b=run();assert(b>0,'corner demand cannot initiate a later approach')
plan.gt3PhysicalLateralAccel=0;plan.gt3BrakeActuator=nil
t,b=run();assert(b>0,'new approach requires configured actuator mapping')
plan.gt3BrakeActuator=actuator;plan.gt3PhysicalBrakeBudget=999
t,b,d=run();assert(d.physicalBrakeBudgetMps2<=1.5*9.80665*.65*2,'budget growth is bounded')
plan.gt3PhysicalBrakeBudget=18;plan[2].gt3HorizontalSpeed=0
t,b,d=run();assert(t==0 and b==1 and coast.physicalBrake,'urgent physical stop retains full braking')
-- Hold a lower trail demand after the initial late application, even when
-- raw-profile headroom disappears, instead of returning immediately to power.
requirement(7.5);plan.gt3PhysicalProfileMin=0
t,b,d=command();assert(t==0 and b>0 and d.physicalBrakeBudgetMps2,'active brake trails to the original release threshold')
requirement(2)
t,b=command();assert(b==0 and not coast.brake and not coast.physicalBrake,'low demand releases the trail latch')
t,b,d=coast.decide(plan,ego,.05,{throttle=0,brake=0},4,nil,.3,.4,20)
assert(t==.3 and b==.4 and d.reason=='override_obstacle_or_explicit_deceleration','obstacle authority is untouched')
''')
print('PASS physical approach margin, force cap, corner/actuator gates, urgent braking, trail latch and overrides')
