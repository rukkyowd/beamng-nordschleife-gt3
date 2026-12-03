from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().coast=lua.execute((root/'lua/common/gt3/nativeCoastPlanner.lua').read_text())
lua.execute('''
local function vec(x,y,z) return {x=x,y=y,z=z,dot=function(a,b) return a.x*b.x+a.y*b.y+a.z*b.z end} end
local ego={speed=30,pos=vec(0,0,0),vel=vec(30,0,0),dirVec=vec(1,0,0),rightVec=vec(0,1,0),staticFrictionCoef=1.5}
local function plan()
 local p={planCount=10,targetSpeed=29,egoXnormOnSeg=0,stopSeg=math.huge}
 for i=1,10 do p[i]={pos=vec((i-1)*30,0,0),length=30,gt3HorizontalSpeed=40,gt3VerticalSpeed=100,speed=40} end
 return p
end
local last={throttle=.5,brake=0,parkingbrake=0}
local function test(p,mode,obstacle)
 coast.reset();return coast.decide(p,ego,.02,last,4,mode,0,.4,obstacle)
end
local t,b,r=test(plan());assert(t==0 and b==0 and r.action=='coast')
local p=plan();p[4].gt3HorizontalSpeed=20
t,b,r=test(p);assert(b==.4 and r.reason=='coast_exceeds_future_ceiling')
p=plan();for i=1,8 do p[i].pos.z=-(i-1)*10;p[i].gt3HorizontalSpeed=32 end
t,b=test(p);assert(b==.4,'downhill gravity must be included')
p=plan();p.stopSeg=3;t,b=test(p);assert(b==.4)
p=plan();p[10].speed=0;t,b=test(p);assert(b==.4)
t,b=test(plan(),'set');assert(b==.4)
t,b=test(plan(),nil,25);assert(b==.4)
p=plan();p.planCount=3;t,b=test(p);assert(b==.4,'short preview retains braking')
ego.staticFrictionCoef=.3;ego.speed=80;ego.vel.x=80
p=plan();p.targetSpeed=79;for i=1,8 do p[i].gt3HorizontalSpeed=120;p[i].gt3VerticalSpeed=120 end
t,b=test(p);assert(b==.4,'high speed low grip needs stopping-distance preview')
ego.staticFrictionCoef=1.5;ego.speed=30;ego.vel.x=30;ego.vel.y=5
t,b=test(plan());assert(b==.4,'unsettled car retains native protection')
ego.vel.y=0;p=plan();p.targetSpeed=20;t,b=test(p);assert(b==.4)
coast.reset();t,b,r=coast.decide(plan(),ego,.02,last,4,nil,1,0,nil)
assert(t==1 and b==0 and r.action=='full_throttle')
-- Requests across the old >=.5 threshold keep their power on a clear road.
-- A multiplier of zero here incorrectly turned every such request to coast.
for _,power in ipairs({.49,.5,.51,.8,1}) do
 coast.reset();coast.thrAccel=3
 t,b,r=coast.decide(plan(),ego,.02,last,4,nil,power,0,nil)
 assert(t==power and b==0,'feasible native power must survive: '..power)
end

-- Positive-pedal guard v3: coasting violations brake proportionally; throttle
-- violations lift the throttle instead of chopping it.
-- Flugplatz 2026-11-10: native throttle at 214 km/h with a corner ceiling
-- ~100 m ahead while the coast planner already knew it was infeasible.
local function guardPlan()
  local p=plan()
  for i=4,8 do p[i].gt3HorizontalSpeed=27.5 end -- corner ceiling ~99 km/h ~90-210 m ahead
  return p
end
ego.speed=59;ego.vel.x=59 -- 212 km/h full throttle
coast.reset();t,b,r=coast.decide(guardPlan(),ego,.02,last,4,nil,1,0,nil)
assert(t==0 and b==1 and r.reason=='coast_exceeds_future_ceiling','throttle past a braking point must be cut to guard brake')
-- With the near nodes feasible the scan walks to the corner ceiling itself.
local deep=plan();for i=1,3 do deep[i].gt3HorizontalSpeed=70 end
for i=4,10 do deep[i].gt3HorizontalSpeed=27.5 end
coast.reset();t,b,r=coast.decide(deep,ego,.02,last,4,nil,1,0,nil)
assert(t==0 and b==1 and r.reason=='coast_exceeds_future_ceiling' and r.ceilingMps==27.5 and (r.limitingDistanceM or 0)>60,'deep corner ceiling must cut throttle')
-- Pure coast past the ceiling is caught the same way.
coast.reset();t,b,r=coast.decide(guardPlan(),ego,.02,last,4,nil,0,0,nil)
assert(t==0 and b==1 and r.reason=='coast_exceeds_future_ceiling','coast past a braking point must brake')
-- Surface force can report an unconstrained ceiling while the raw crest/kink
-- cap binds. Both positive-pedal guarding and native-brake suppression must
-- consult the same cap as the speed solver (Flugplatz regression).
local capped=plan()
for i=1,10 do capped[i].gt3HorizontalSpeed=1e6;capped[i].gt3VerticalSpeed=1e6 end
capped[4].gt3CrestCapSq=27.5^2
coast.reset();t,b,r=coast.decide(capped,ego,.02,last,4,nil,1,0,nil)
assert(t==0 and b==1 and r.ceilingMps==27.5,'crest cap must override unconstrained surface ceilings')
coast.reset();capped.targetSpeed=ego.speed
t,b,r=coast.decide(capped,ego,.02,last,4,nil,0,.4,nil)
assert(b==.4 and r.reason=='coast_exceeds_future_ceiling','coast guard must not cancel required crest braking')
-- Sub-engage requirements must not brake: coasting is free, so the guard
-- coasts (or lifts) through requirements well below braking capability and
-- only brakes once the requirement nears racing decel. A 48 m/s ceiling 120 m
-- out needs ~2.3 m/s^2 net of coasting - below the 0.55*capability engage
-- fraction (~5.26 at staticFrictionCoef 1.5) - so the guard must not brake.
local mild=plan();for i=1,4 do mild[i].gt3HorizontalSpeed=70 end
mild[5].gt3HorizontalSpeed=48
for i=6,10 do mild[i].gt3HorizontalSpeed=70 end
coast.reset();coast.thrAccel=nil
t,b,r=coast.decide(mild,ego,.02,last,4,nil,1,0,nil)
assert(t==1 and b==0,'sub-engage demand inside the recoverable band must retain power, not feather-brake or coast')
-- Requirements beyond the engage fraction brake proportionally: a 38 m/s
-- ceiling 120 m out needs (59^2-2*2.59*120-38^2)/(2*120) ~= 5.9 m/s^2, past
-- the ~5.26 engage point, so the pedal starts at req/capability ~0.62.
local mild=plan();for i=1,4 do mild[i].gt3HorizontalSpeed=70 end
mild[5].gt3HorizontalSpeed=33
for i=6,10 do mild[i].gt3HorizontalSpeed=70 end
coast.reset();t,b,r=coast.decide(mild,ego,.02,last,4,nil,1,0,nil)
assert(t==0 and b>0.65 and b<0.90 and r.reason=='coast_exceeds_future_ceiling' and r.requiredDecelMps2>6.8,'supercritical violation demands racing brake')
-- v3.4.1 Flugplatz fix: an unsettled positive-pedal car must NOT be blinded.
-- Run 20261111T165928Z: the chop unsettled the car (slip 6.7 deg) right when
-- the Flugplatz ceiling demanded ~7 m/s^2 of racing braking, and the old
-- unsettled pass-through relayed the raw native pedal (brake 0.10-0.23) into
-- the wall. The brake branch must stay armed while unsettled; only the
-- throttle shaping is skipped.
local mild=plan();for i=1,4 do mild[i].gt3HorizontalSpeed=70 end
mild[5].gt3HorizontalSpeed=33
for i=6,10 do mild[i].gt3HorizontalSpeed=70 end
ego.vel.y=5 -- slip: rightVec (0,1,0) dot vel = 5 > 59*0.05
coast.reset();t,b,r=coast.decide(mild,ego,.02,last,4,nil,1,0,nil)
assert(t==0 and b>0.65 and b<0.90 and r.reason=='coast_exceeds_future_ceiling' and r.requiredDecelMps2>6.8,'unsettled car must still brake for a supercritical ceiling')
-- While unsettled with no braking need, the native throttle passes through
-- untouched (no projection lift on top of a slide the native controller is
-- already managing). v4 removed the separate unsettled early return: the car
-- now reaches the same answer through the normal preview, so the guard proves
-- there is nothing to brake for instead of trusting the slip flag. The brake
-- branch stays armed above (the supercritical case).
local gentle=plan();for i=1,4 do gentle[i].gt3HorizontalSpeed=70 end
gentle[5].gt3HorizontalSpeed=48
for i=6,10 do gentle[i].gt3HorizontalSpeed=70 end
coast.reset();coast.thrAccel=nil
t,b,r=coast.decide(gentle,ego,.02,last,4,nil,1,0,nil)
assert(t==1 and b==0 and r.reason=='coast_meets_preview','unsettled car without braking need keeps its native pedal untouched')
ego.vel.y=0
-- Low residual demand must release a latched brake instead of feathering
-- through the corner while the native planner still requests acceleration.
local last0={throttle=0,brake=0,parkingbrake=0}
local band=plan();for i=1,8 do band[i].gt3HorizontalSpeed=70 end
band[9].gt3HorizontalSpeed=45.5
coast.reset();coast.decide(deep,ego,.02,last,4,nil,1,0,nil) -- latch
t,b,r=coast.decide(band,ego,.02,last,4,nil,1,0,nil)
assert(t==1 and b==0,'latched guard must release instead of feather-braking a .35m/s^2 demand')
coast.reset();t,b,r=coast.decide(band,ego,.02,last0,4,nil,1,0,nil)
assert(t==1 and b==0,'below engage threshold a fresh guard must not fire')
-- A genuine demand between .55 release and .72 engage retains hysteresis.
band[9].gt3HorizontalSpeed=70;band[5].gt3HorizontalSpeed=37.7
coast.reset();coast.decide(deep,ego,.02,last,4,nil,1,0,nil)
t,b,r=coast.decide(band,ego,.02,last,4,nil,1,0,nil)
assert(t==0 and b>.55 and b<.72,'strong latched braking continues inside the hysteresis band')
coast.reset();t,b,r=coast.decide(band,ego,.02,last0,4,nil,1,0,nil)
assert(b==0,'fresh guard must wait for the engage level')
-- v4 entry law: flat, then brake. There is no proportional throttle-lift
-- stage. Holding power to the braking point is never slower than lifting
-- early - both arrive at the same ceiling, but the late brake carries more
-- speed for the whole approach. Power is retained whenever the brakes could
-- still recover the projected arrival; the only lift-free alternative is the
-- maxCut backstop, which brakes once holding power would need more than the
-- whole brake budget.
local function liftPlan(low,split)
  local p=plan()
  for i=1,split do p[i].gt3HorizontalSpeed=low end
  for i=split+1,10 do p[i].gt3HorizontalSpeed=53 end
  return p
end
-- 40 m/s, 43 m/s ceiling ~60 m out, measured 5 m/s^2 pull: an overshoot the
-- brakes easily absorb must not cost push time.
ego.speed=40;ego.vel.x=40
coast.reset();coast.thrAccel=5 -- measured pull from recent full-throttle phases
t,b,r=coast.decide(liftPlan(43,4),ego,.02,last0,4,nil,1,0,nil)
assert(b==0 and t==1,'recoverable future overshoot must retain full native power')
-- The same decision must not trim a partial native power request either.
coast.reset();coast.thrAccel=9
t,b,r=coast.decide(liftPlan(43,4),ego,.02,last0,4,nil,.4,0,nil)
assert(t==.4 and b==0 and r.nativeThrottle==.4,'native partial power passes through unshaped')
-- 46 m/s, 45 m/s ceiling 30 m out, weak 1 m/s^2 pull: ~2.5 m/s^2 overshoot is
-- trivially absorbable by the ~9.5 m/s^2 brakes.
ego.speed=46;ego.vel.x=46
coast.reset();coast.thrAccel=1
t,b,r=coast.decide(liftPlan(45,3),ego,.02,last0,4,nil,1,0,nil)
assert(b==0 and t==1,'absorbable overshoot must retain full power')
-- Past the whole brake budget: the maxCut backstop commits to the brake
-- instead of feathering the throttle. A lift and a late brake reach the same
-- ceiling, so the brake is simply the faster of the two.
ego.speed=46;ego.vel.x=46
coast.reset();coast.thrAccel=12
t,b,r=coast.decide(liftPlan(45,3),ego,.02,last0,4,nil,1,0,nil)
assert(t==0 and b>0 and r.action=='brake' and r.reason=='coast_exceeds_future_ceiling','overshoot beyond the brake budget must brake, not feather')
for _=1,15 do t,b,r=coast.decide(liftPlan(45,3),ego,.02,last0,4,nil,1,0,nil) end
assert(t==0 and b>0,'the committed brake stays latched through the approach')
-- A short corner preview with usable brake work still available should
-- preserve power, while an equally close crest must retain the old decision.
local ramp=plan()
ramp.gt3RaceClearAir=true;ramp.gt3NativePowerPace=true;ramp.gt3SurfaceJoinFraction=1;ramp.targetSpeed=60
for i=1,10 do ramp[i].gt3SurfaceForceActive=true;ramp[i].gt3HorizontalSpeed=70 end
ramp[1].length=6;ramp[2].pos.x=6;ramp[2].gt3HorizontalSpeed=math.sqrt(1600-2*6*8)
ego.speed=40;ego.vel.x=40
coast.reset();coast.thrAccel=4
t,b,r=coast.decide(ramp,ego,.02,last0,4,nil,1,0,nil)
assert(t==0 and b>0,'old abrupt load estimate commits immediately')
ramp.gt3BrakePreviewRiseRate=14
coast.reset();coast.thrAccel=4
t,b,r=coast.decide(ramp,ego,.02,last0,4,nil,1,0,nil)
assert(t==1 and b==0 and r.brakeRampPreviewUsed,'verified horizontal ceiling may retain recoverable power')
ramp[2].gt3CrestCapSq=(ramp[2].gt3HorizontalSpeed-.02)^2
coast.reset();coast.thrAccel=4
t,b,r=coast.decide(ramp,ego,.02,last0,4,nil,1,0,nil)
assert(t==0 and b>0 and not r.brakeRampPreviewUsed,'do not recalibrate a binding crest')
assert(math.abs(coast.brakeWorkAfterDelay(6,40,10,10,.02,4)-28.8)<1e-6)
assert(coast.brakeWorkAfterDelay(.5,40,10,10,.02,4)==-2)

-- Descent: gravity must not be counted twice (v3.1 fix). A GT3 at 180 km/h
-- downhill under throttle still accelerates (~+2 m/s^2 observed) but almost
-- all of it is gravity, which the projection already includes via the plan
-- elevations. Storing it raw made the guard coast down Eschbach at 180 km/h
-- under 250-311 km/h targets. Here a 16-degree descent plan with 60 m/s
-- ceilings sits between the gravity-free prediction (~58) and the old
-- double-counted one (~70), so only the fixed module passes.
local function descentPlan()
  local p=plan()
  for i=1,10 do
    p[i].pos=vec((i-1)*30,0,-(i-1)*10)
    p[i].gt3HorizontalSpeed=60
  end
  return p
end
local descEgo={speed=50,pos=vec(0,0,0),vel=vec(50,0,0),dirVec=vec(1,0,-0.3),rightVec=vec(0,1,0),staticFrictionCoef=1.5}
local dl={throttle=1,brake=0,parkingbrake=0}
coast.reset()
for _=1,25 do -- converge the gravity-free pull estimate while descending
  descEgo.speed=descEgo.speed+0.04;descEgo.vel.x=descEgo.speed
  t,b,r=coast.decide(descentPlan(),descEgo,.02,dl,4,nil,1,0,nil)
end
assert(t==1 and b==0 and r.reason=='coast_meets_preview','descent must not coast under targets above the car (gravity double-count)')
-- Once feasible the guard releases and native control resumes.
coast.reset();coast.decide(deep,ego,.02,last,4,nil,1,0,nil) -- latch
ego.speed=20;ego.vel.x=20
t,b,r=coast.decide(plan(),ego,.02,last,4,nil,1,0,nil)
assert(t==1 and b==0,'feasible throttle must pass through after release')
-- Fail open: missing ceilings never cut a native command.
ego.speed=59;ego.vel.x=59
local openP=guardPlan();for i=1,8 do openP[i].gt3HorizontalSpeed=nil end
coast.reset();t,b,r=coast.decide(openP,ego,.02,last,4,nil,1,0,nil)
assert(t==1 and b==0 and r.reason=='missing_physical_ceilings','missing ceilings must not invent a brake')
-- Low speed and obstacle overrides still defer to native positive pedals.
ego.speed=8;ego.vel.x=8
coast.reset();t,b,r=coast.decide(guardPlan(),ego,.02,last,4,nil,1,0,nil)
assert(t==1 and b==0 and r.reason=='low_speed_or_unsettled','low speed keeps native throttle')
ego.speed=59;ego.vel.x=59
coast.reset();t,b,r=coast.decide(guardPlan(),ego,.02,last,4,nil,1,0,25)
assert(t==1 and b==0 and r.reason=='override_obstacle_or_explicit_deceleration','obstacle keeps native throttle')
-- High-speed coast observations retain actual drag instead of clipping it
-- to 1.5 m/s^2. Shifts, slides and braking never supply a coast measurement.
coast.reset();ego.speed=80;ego.vel.x=80
for _=1,35 do
 ego.speed=ego.speed-.08;ego.vel.x=ego.speed
 coast.decide(plan(),ego,.02,last0,6,'set',0,0,nil)
end
assert(coast.resistance>3.6 and coast.resistance<3.8 and coast.measureSpeed>70)
ego.speed=40;ego.vel.x=40
t,b,r=coast.decide(plan(),ego,.02,last0,6,nil,1,0,nil)
assert(r.coastDragSource~='recent_measurement','different speed must not reuse high-speed drag')
coast.reset();coast.thrAccel=3;coast.previousSpeed=40
coast.decide(plan(),ego,.02,{throttle=.5,brake=.4},6,'set',0,0,nil)
assert(coast.thrAccel<3,'braking must not refresh engine pull')
''')
print('PASS coast-first feasibility: clear road, corner, downhill, stop, route end, overrides, low grip, slip, full throttle preservation and proportional positive-pedal guard (brake depth, hysteresis, throttle lift, release, fail-open)')

lua.globals().slew=lua.execute((root/'lua/common/gt3/nativeBrakeSlew.lua').read_text())
lua.execute('''
local function vec(x,y,z) return {x=x,y=y,z=z,dot=function(a,b) return a.x*b.x+a.y*b.y+a.z*b.z end} end
local ego={speed=45,pos=vec(0,0,0),vel=vec(45,0,0),dirVec=vec(1,0,0),rightVec=vec(0,1,0),staticFrictionCoef=1.5}
local p={planCount=14,targetSpeed=60,gt3RaceClearAir=true,gt3NativePowerPace=true}
for i=1,14 do
  p[i]={pos=vec((i-1)*15,0,0),length=15,gt3HorizontalSpeed=80,gt3VerticalSpeed=100,speed=80}
end
local last={throttle=0,brake=0}
local function decide(throttle,brake)
  return coast.decide(p,ego,.02,last,4,nil,throttle or 1,brake or 0,nil)
end
local drag=.5+.0006*45^2
local function demand(a)
  p[3].gt3HorizontalSpeed=math.sqrt(45^2-60*(drag+a))
end
coast.reset()
demand(7.0)
local t,b,r=decide(1)
assert(t==1 and b==0 and r.brakeEngageMps2>.75*r.brakeBudgetMps2,'power lasts until the later racing engagement')
p.targetSpeed=46
p[1].curvature=.004
t,b,r=decide(1)
assert(t==1 and b==0 and r.raceApproachHeadroom,'a falling target does not trigger early braking on a settled approach')
p[1].curvature=.008
t,b,r=decide(1)
assert(t==0 and b>0 and not r.raceApproachHeadroom,'a loaded corner retains the protective brake threshold')
p.targetSpeed=60
p[1].curvature=nil
coast.reset()
p[1].gt3SurfaceForceActive=true
p.gt3SurfaceJoinFraction=1
demand(9.5)
t,b,r=decide()
assert(t==1 and b==0 and r.brakeBudgetMps2>12,'settled surveyed straights can use measured threshold reserve')
p.targetSpeed=44
coast.reset()
t,b,r=decide(0,1)
assert(t==1 and b==0 and r.nativeBrake==1,
  'a falling native target cannot impose early braking when the verified preview can still carry power')
coast.reset()
coast.thrAccel=5.5
t,b,r=decide(0,1)
assert(t==0 and b==0 and r.powerReentryBlocked,
  'hold the existing lift briefly when full power would exceed braking grip at a nearby corner')
demand(12)
t,b,r=decide(0,1)
assert(t==0 and b>.90,'a rising coast requirement still starts a hard brake after the held lift')
coast.reset()
coast.thrAccel=5.5
demand(9.5)
last.throttle=1
t,b,r=decide(0,1)
assert(t==0 and b==0 and r.powerContinuationBlocked,
  'a hard native request cannot be replaced with infeasible continued power')
last.throttle=0
for _=1,22 do coast.thrAccel=5.5;t,b=decide(0,1) end
coast.thrAccel=5.5
t,b=decide(0,1)
assert(t==0 and b>.75,'a persistent near-limit conflict gets a hard bite after the short coast')
coast.reset()
demand(10.5)
p[1].gt3CrestCapSq=45^2
t,b,r=decide(0,1)
assert(t==0 and b==1,'the current crest cap can veto replanning a native brake')
p[1].gt3CrestCapSq=nil
p.targetSpeed=60
demand(12)
t,b,r=decide(0,1)
assert(t==0 and b>.90,'the later threshold still requests a hard bite')
coast.reset()
p.gt3SurfaceJoinFraction=.4
demand(9.0)
t,b,r=decide()
assert(b>.90 and r.brakeBudgetMps2<10,'unsettled line joins use the usual braking budget')
p[1].gt3SurfaceForceActive=nil
p.gt3SurfaceJoinFraction=nil
coast.reset()
p[1].curvature=9.80665/45^2
coast.thrAccel=5
demand(5.7)
t,b,r=decide()
assert(t==1 and b==0 and r.powerRequiredDecelMps2>r.brakeBudgetMps2,
  'an engine-pull projection may not start a hard brake just above the settled lateral threshold')
p[1].curvature=nil
coast.reset()
demand(7.0)

t,b,r=decide(0,.12)
assert(t==1 and b==0,'native trim cannot drag on a verified approach')
t,b,r=decide(.4)
assert(t==1 and b==0,'low-lateral headroom keeps the throttle open through tentative native lift')
demand(9.0)
t,b,r=decide()
assert(t==0 and b>.90 and r.requiredDecelMps2>8.8,'first braking frame requests a hard bite')
local peak=b
demand(7.5)
t,b=decide()
assert(t==0 and b<peak and b>.70,'latched braking trails as geometric demand falls')
demand(1)
t,b=decide()
assert(t==1 and b==0,'weak residual demand clears the latch')

demand(9.0)
t,b=decide()
assert(t==0 and b>.90 and coast.brake,'prepare a prior committed brake phase')
p.targetSpeed=46
p[3].gt3HorizontalSpeed=80
t,b,r=decide(0,.12)
assert(t==0 and b==0 and r.action=='coast' and not coast.brake,
  'an accepted coast preview releases the native trim and ends the old brake phase')
p.targetSpeed=60
demand(7.0)
t,b=decide()
assert(t==1 and b==0,'a released brake uses the new-zone threshold when the preview moves')

p[3].gt3HorizontalSpeed=80
p[2].gt3HorizontalSpeed=45
coast.reset()
coast.thrAccel=4
for _=1,22 do
  t,b,r=decide()
  assert(t==0 and b==0 and r.reason=='short_entry_coast','coast only in a nearby power conflict that can be met off pedal')
end
decide()
t,b=decide()
assert(t==1 and b==0,'optional entry coast is bounded')
assert(slew.canReleaseForPreview({reason='coast_meets_preview',marginMps=.5}),
  'a complete feasible coast preview can release even with a matching smoothed target')
assert(slew.canReleaseForPreview({reason='coast_meets_preview',coastRequiredDecelMps2=0}),
  'no positive deceleration requirement allows the earlier release')
assert(not slew.canReleaseForPreview({reason='coast_meets_preview',coastRequiredDecelMps2=.1})
  and not slew.canReleaseForPreview({reason='insufficient_preview',coastRequiredDecelMps2=-2})
  and not slew.canReleaseForPreview(nil),
  'future braking needs and missing previews retain the standard trail rate')
slew.reset(.82)
for _=1,6 do slew.limit(0,.02,nil,nil,true) end
assert(slew.value==0,'a planned power exit releases pressure smoothly within .12s')
slew.reset(.82)
local heldRate
_,heldRate=slew.limit(.6,.02,nil,nil,true)
assert(math.abs(heldRate+6.0)<1e-6,'the ordinary trail rate applies while brake demand remains')
slew.reset()
for _=1,5 do slew.limit(.82,.02) end
assert(math.abs(slew.value-.82)<1e-6,'pedal reaches the hard bite in under one tenth of a second')
local previous=slew.value
local featherTime=0
for _=1,20 do
  local applied=slew.limit(0,.02)
  assert(applied<=previous and previous-applied<=.121,'release is smooth and monotonic')
  if applied>0 and applied<.15 then featherTime=featherTime+.02 end
  previous=applied
end
assert(slew.value==0 and featherTime<.1,'release crosses the low-pedal band without dragging')
''')
print('PASS late race engagement, strong bite, trim cancellation, bounded coast, and smooth release')

import json
profile=json.loads((root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/matched_coast_calibration.json').read_text())
lua.globals().matchedProfile=lua.table_from(profile,recursive=True)
lua.execute("""
assert(coast.configure(matchedProfile,'scintilla','sro_gt3_sequential'))
extensions={luukstyrethermalsandwear={_trafficSimulation={enableAllSpawnedCars=true}}}
local entry=matchedProfile.entries[1];local speed=(entry.minSpeedMps+entry.maxSpeedMps)*.5
assert(entry.resistanceMps2>1.5 and coast.calibratedResistance(entry.gear,speed)==entry.resistanceMps2,'repeated measured drag is not clipped to legacy cap')
assert(coast.calibratedResistance(entry.gear,0)==0,'no unseen speed extrapolation')
extensions={};assert(coast.calibratedResistance(entry.gear,speed)==0,'do not mix absent tire cohort')
local saved=matchedProfile.entries[1].resistanceMps2;matchedProfile.entries[1].resistanceMps2=7
assert(not coast.configure(matchedProfile,'scintilla','sro_gt3_sequential'),'reject invalid authority')
matchedProfile.entries[1].resistanceMps2=saved
assert(not coast.configure(matchedProfile,'vivace','sro_gt3_sequential'),'configuration identity')
""")
print('PASS repeated GFX/KTS measured drag, full observed authority, unsupported speed/tire/configuration and malformed-bin gates')
