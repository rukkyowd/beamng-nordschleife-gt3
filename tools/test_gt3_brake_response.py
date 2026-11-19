"""Exercise measured pedal authority, expiry, condition shifts and urgent fallback."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
lua = LuaRuntime()
lua.globals().response = lua.execute((root/'lua/common/gt3/nativeBrakeResponse.lua').read_text())
lua.globals().coast = lua.execute((root/'lua/common/gt3/nativeCoastPlanner.lua').read_text())
lua.execute('''
local function reading(speed,brake,overrides)
 local r={speed=speed,brake=brake,dt=.05,throttle=0,parkingBrake=0,
   gear=4,slip=0,lateralG=0,grade=0,resistance=1,grip=1.5,loadedWheels=4}
 for k,v in pairs(overrides or {}) do r[k]=v end
 return r
end
assert(response.pedal(5,9,40,1.5)==nil,'no invented authority before measurement')
-- .4 pedal produces10m/s2 additional brake plus1m/s2 coast drag.
local speed=45
for i=1,15 do response.observe(reading(speed,.4));speed=speed-.55 end
local pedal,gain=response.pedal(5,9,speed,1.5)
assert(pedal and pedal<5/9 and pedal>=5/18,'screened stronger brakes reduce excessive pedal with bounded authority')
assert(gain==18,'response gain cannot exceed twice the original budget')
assert(response.pedal(8.2,9,speed,1.5)==nil,'urgent requirement retains established braking')
assert(response.pedal(5,9,75,1.5)==nil,'no speed extrapolation')
assert(response.pedal(5,9,speed,1.2)==nil,'no grip-condition extrapolation')
for i=1,210 do response.observe(reading(speed,0)) end
assert(response.pedal(5,9,speed,1.5)==nil,'stale authority expires')
-- Grip-limited cornering and sliding must not teach pedal response.
for _,bad in ipairs({{lateralG=1.2},{slip=8},{throttle=.5},{parkingBrake=1},{loadedWheels=3}}) do
 response.reset();speed=45
 for i=1,15 do response.observe(reading(speed,.4,bad));speed=speed-.55 end
 assert(response.pedal(5,9,speed,1.5)==nil,'unsettled/competing actuator evidence is rejected')
end
response.reset();speed=45
for i=1,15 do response.observe(reading(speed,.4,{gear=i%2+3}));speed=speed-.55 end
assert(response.pedal(5,9,speed,1.5)==nil,'gear transitions cannot supply authority')
response.reset();speed=45
for i=1,15 do response.observe(reading(speed,.4));speed=speed-5 end
assert(response.pedal(5,9,40,1.5)==nil,'discontinuity cannot teach optimistic brake response')
-- Exercise the real production coast integration, including opt-out/reset.
local function vec(x,y,z) return {x=x,y=y,z=z,dot=function(a,b)return a.x*b.x+a.y*b.y+a.z*b.z end} end
sensors={gx=0}
wheels={wheels={{downForceRaw=2000},{downForceRaw=2000},{downForceRaw=2000},{downForceRaw=2000}}}
local ego={speed=45,pos=vec(0,0,0),vel=vec(45,0,0),dirVec=vec(1,0,0),rightVec=vec(0,1,0),staticFrictionCoef=1.5}
local plan={planCount=10,targetSpeed=60,egoXnormOnSeg=0,gt3BrakeResponse=response}
for i=1,10 do plan[i]={pos=vec((i-1)*30,0,0),length=30,gt3HorizontalSpeed=100,gt3VerticalSpeed=100,speed=100} end
local last={throttle=0,brake=.4,parkingbrake=0}
coast.reset()
for i=1,16 do
 ego.speed=45-(i-1)*.55;ego.vel.x=ego.speed
 coast.decide(plan,ego,.05,last,4,nil,1,0,nil)
end
ego.speed=ego.speed-.55;ego.vel.x=ego.speed
local resistance=math.min(3.5,.5+.0006*ego.speed^2)
plan[2].gt3HorizontalSpeed=math.sqrt(ego.speed^2-60*(resistance+5.5))
local t,b,d=coast.decide(plan,ego,.05,last,4,nil,1,0,nil)
assert(t==0 and b>0 and d.brakeResponseGain and b<d.brakeResponseBaselinePedal,'actual coast branch uses the measured conversion')
plan[2].gt3HorizontalSpeed=0
t,b,d=coast.decide(plan,ego,.05,last,4,nil,1,0,nil)
assert(b==1 and not d.brakeResponseGain,'urgent physical ceiling keeps full established braking')
plan.gt3BrakeResponse=nil
coast.decide(plan,ego,.05,last,4,nil,1,0,nil)
assert(coast.brakeResponse==nil and #response.samples==0,'opt-out clears learned state')
''')
print('PASS bounded measured brake response, urgent fallback, expiry and invalid-evidence rejection')
