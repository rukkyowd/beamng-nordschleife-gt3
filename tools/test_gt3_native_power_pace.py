from pathlib import Path
from lupa.luajit21 import LuaRuntime
l=LuaRuntime();l.globals().c=l.execute(Path('lua/common/gt3/nativeCoastPlanner.lua').read_text(encoding='utf-8'))
l.execute('''
local function v(x,y,z)return{x=x,y=y,z=z,dot=function(a,b)return a.x*b.x+a.y*b.y+a.z*b.z end}end
local e={speed=30,pos=v(0,0,0),vel=v(30,0,0),dirVec=v(1,0,0),rightVec=v(0,1,0),staticFrictionCoef=1.5}
local p={planCount=10,targetSpeed=40,egoXnormOnSeg=0}
for i=1,10 do p[i]={pos=v((i-1)*30,0,0),length=30,gt3HorizontalSpeed=100,gt3VerticalSpeed=100,speed=10000}end
p[2].gt3HorizontalSpeed=25
local function run()c.reset();c.thrAccel=3;return c.decide(p,e,.04,{throttle=1,brake=0},4,nil,1,0,nil)end
-- v4 entry law: a feasible future ceiling no longer trims native power. The
-- old .20*target lift stage was the half-throttle plateau; the car now holds
-- full throttle and commits to the brake instead. The opt-in experiments
-- below still only matter for the maxCut/urgent boundary.
local t,b,d=run();assert(t==1 and b==0 and d.reason=='coast_meets_preview','baseline projection retains feasible native power')
p.gt3NativePowerPace=true
local t,b,d=run();assert(t==1 and b==0 and d.reason=='native_power_coast_headroom','clear-air experiment retains feasible native demand')
p[2].gt3HorizontalSpeed=0;t,b=run();assert(t==0 and b>0,'physical braking requirement still wins')
-- Pair the two opt-in experiments: earlier independent trials traded lift
-- for extra braking, or later braking for more lift. Verify the combined
-- approach can retain power inside its recoverable band without bypassing
-- the full physical scan, emergency braking, or an obstacle override.
p[1].gt3SurfaceForceActive=true;p[1].curvature=0
p[2].gt3HorizontalSpeed=math.sqrt(30^2-2*30*(1.04+7.0))
t,b=run();assert(b>0,'default approach still brakes at this demand')
p.gt3RaceClearAir=true
t,b,d=run();assert(t==1 and b==0 and d.raceApproachHeadroom,'combined experiment retains power within later release band')
p[2].gt3HorizontalSpeed=0
t,b=run();assert(t==0 and b>0,'combined experiment cannot suppress urgent physical braking')
p[2].gt3HorizontalSpeed=100
c.reset();t,b,d=c.decide(p,e,.04,{throttle=1,brake=0},4,nil,.2,.6,15)
assert(t==.2 and b==.6 and d.reason=='override_obstacle_or_explicit_deceleration','obstacle authority survives both experiments')
''')
print('PASS opt-in power retention, paired approach, baseline, urgent braking and obstacle priority')
