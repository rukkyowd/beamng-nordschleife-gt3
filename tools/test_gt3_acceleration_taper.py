"""Execute the native controller's production window call and policy."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().policy=lua.execute((root/'lua/common/gt3/nativeGripPlanner.lua').read_text())
source=(root/'lua/vehicle/gt3/nativeAi.lua').read_text()
line=next(l for l in source.splitlines() if 'local distT =' in l)
fn=lua.execute('return function(targetSpeedControl,speedDif,gt3,enabled,latVel) local M={_gt3GripPlanner=policy};local abs,max=math.abs,math.max;local ego={speed=50,rightVec={},vel={dot=function() return latVel or 0 end}};local parameters={gt3RaceEnabled=gt3,gt3ExitPace=enabled};'+line+';return distT end')
for target in (10,30,60,80):
 for error in (-10,0,.1,2,8,30):
  native=target*.25
  assert fn(target,error,True,False)==native
  assert fn(target,error,False,True)==native
  v=fn(target,error,True,True)
  if 0<error<native:
   band=max(.04*target,2.0)
   assert error<=v<=native and error/v<=1
   # v4: hold full power until the error is inside a narrow band, then trail
   # over the last few m/s (band). No .20*target floor on fast straights.
   assert v==(error if error>=band else band)
   assert error/v>=error/native
  else: assert v==native
assert fn(50,2,True,True,10)==12.5, 'exit uplift suppressed during large lateral slip'
# v3.3 corner-exit gate: with the raised gt3ExitLatVelMult the racing taper
# (narrow window) survives normal corner-exit slip (~5 deg) and only the
# genuinely-sliding case falls back to the wide stock taper.
fn2=lua.execute('return function(targetSpeedControl,speedDif,enabled,latVel) local M={_gt3GripPlanner=policy};local abs,max=math.abs,math.max;local ego={speed=50,rightVec={},vel={dot=function() return latVel or 0 end}};local parameters={gt3RaceEnabled=true,gt3ExitPace=enabled,gt3ExitLatVelMult=.09};'+line+';return distT end')
assert fn2(50,2,True,4)==2, 'raised gate keeps the racing taper at ~4.6 deg slip (latVel 4 < 50*.09)'
assert fn2(50,2,True,6)==12.5, 'raised gate still falls back to the stock taper past ~6.9 deg slip'
assert fn(50,2,True,True,4)==12.5, 'stock 5 percent gate (default parameter) unchanged'
# v3.3.1 stability: the racing taper is also gated on lateral load. Full
# power through 1.8-3.2 G corners spun Metzgesfeld/Kesselchen/Klostertal in
# run 20261111T061802Z; below the gate slow-corner exits keep the taper.
fn3=lua.execute('return function(targetSpeedControl,speedDif,enabled,latVel,gy) local M={_gt3GripPlanner=policy};local abs,max=math.abs,math.max;local sensors={gx=gy*9.80665};local ego={speed=50,rightVec={},vel={dot=function() return latVel or 0 end}};local parameters={gt3RaceEnabled=true,gt3ExitPace=enabled,gt3ExitLatVelMult=.09,gt3ExitLatGGate=1.4};'+line+';return distT end')
assert fn3(50,2,True,1,2.0)==12.5, 'cornering above the latG gate must shed power (stock taper)'
assert fn3(50,2,True,1,0.8)==2, 'below the latG gate the racing taper survives'
assert fn3(50,2,True,6,0.8)==12.5, 'latvel gate still applies inside the latG gate'
# v3.3.2 Aremberg hotfix: the stability governor must collapse power fast past
# onset. Runs 160557Z + 161343Z spun at the Schwedenkreuz->Aremberg transition
# under the stock 9 deg onset / 16 deg ramp (throttle still ~0.7 at slip 11
# deg); the clean run 162620Z peaked at 10.1 deg there and only just
# recovered. The ramp is parameterized and the mission deploys 7 deg onset /
# 10 deg ramp.
a=source.index('if parameters.gt3RaceEnabled and ego.speed>10 and dirVel>2 then')
b=source.index('local aggSq = square')
block=source[a:b]
lua.globals().slide=lua.execute((root/'lua/common/gt3/nativeSlidePower.lua').read_text(encoding='utf-8-sig'))
stab=lua.execute('return function(slipDeg,thr,brk,onset,sev,enabled) '
 'slide.reset();local dt=.04;local M={_gt3SlidePower=slide} local dirAngle=0 local throttle=thr local brake=brk '
 'local clamp=function(v,lo,hi) if v<lo then return lo elseif v>hi then return hi else return v end end '
 'local abs=math.abs local max=math.max local min=math.min '
 'local ego={speed=33,rightVec={dot=function() return 33*math.tan(math.rad(slipDeg)) end},vel={},dirVec={dot=function() return 1 end}} '
 'local parameters={gt3RaceEnabled=enabled,gt3StabilitySlipDeg=onset,gt3StabilitySeverityRad=sev} '
 'local dirVel=33 '+block+';return M.gt3Stability,throttle,brake end')
active,thr2,brk2=stab(11,1.0,0.0,7,10,True)
assert active and active.active and thr2<=0.37 and brk2==0, 'mission ramp: remove power at slip 11 deg without adding global brake'
active,thr2,brk2=stab(11,1.0,0.0,9,None,True)
assert active.active and thr2<=0.77, 'stock ramp sanity'
active,thr2,brk2=stab(11,1.0,0.0,9,None,True)
assert thr2>0.5, 'stock 16 deg ramp is the gentle behavior the hotfix replaces'
active,thr2,brk2=stab(5,1.0,0.0,7,10,True)
assert not active.active and thr2==1.0, 'normal tyre slip stays untouched below onset'
active,thr2,brk2=stab(11,1.0,0.0,7,10,False)
assert not active.active, 'governor dormant without gt3RaceEnabled'
# v3.4.2 Flugplatz crest fix: the crest (vertical) ceiling carries a load
# reserve so the car never crests into the unstable zone. Measured on track:
# stable crest crossings sit at vertical load factor 0.44-0.49 (node 796 crest
# taken at 191 km/h = 0.49, Flugplatz stable at 225 = 0.44); both crashes
# crested at 239 km/h = 0.55 and slid off on landing. gt3CrestLoadReserve=0.5
# caps the Flugplatz crest at ~228 km/h while leaving every other crest on the
# lap (all currently taken at <=191) untouched.
frag=[l for l in source.splitlines() if 'local crestCeiling=' in l]
assert len(frag)==2, 'both speed-profile loops must scale the crest ceiling'
# # v3.4.4: the smoothed curvatureZ washed the Flugplatz crest out (fresh 650002
# # load still crested at 239 with targets 314/305 - GT3-NativeTrace crest=0.00000),
# # so both loops must also fold the raw-geometry cap (gt3CrestCapSq from
# # nativeGripPlanner.crestCaps) into the ceiling.
assert len([l for l in source.splitlines() if 'crestCaps(plan,' in l])==2, 'both speed-profile loops must compute raw crest caps'
# # v3.4.8: crestCaps must receive the solver's own lateral capability basis
# # (totalAccel, m/s^2) so horizontal kink caps use the same grip budget the
# # corner fold trusts (Flugplatz nodes 123-132 kinks, run 20261112T174940Z).
assert len([l for l in source.splitlines() if 'crestCaps(plan,parameters.gt3CrestLoadReserve or 1,ego.staticFrictionCoef*g*0.95,parameters.gt3KinkZones' in l])==2, 'both loops must pass the latAccel basis into crestCaps'
assert len([l for l in source.splitlines() if 'n1.gt3CrestCapSq<crestCeiling' in l])==2, 'both loops must apply the raw crest cap'
# Both loops must annotate the original crest and use the same combined
# ceiling. The runtime corner-aero tests exercise the actual numeric bound.
assert source.count('M._gt3Surface.applyAeroPace(n1,')==2
surface=(root/'lua/common/gt3/nativeSurface650.lua').read_text()
assert 'local cornerSpeed=min(aeroSpeed,crest,n.manSpeed or math.huge)' in surface
grip=(root/'lua/common/gt3/nativeGripPlanner.lua').read_text()
assert 'function M.crestCaps(plan,reserve,latAccel,zones,' in grip, 'grip planner must expose the raw crest cap builder'
cc=lua.execute('return function(gN,g,kz,reserve) local max=math.max '
 'local parameters={gt3CrestLoadReserve=reserve} local n1={curvatureZ=kz} '
 'local crestCeiling=gN*g/max(n1.curvatureZ,1e-30)*(parameters.gt3CrestLoadReserve or 1) return crestCeiling end')
assert abs(cc(1,9.81,1/800,0.5)-9.81*800*0.5)<1e-6, 'reserve scales the crest ceiling'
assert abs(cc(1,9.81,1/800,None)-9.81*800)<1e-6, 'stock default keeps the full flight ceiling'
mission=(root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua').read_text()
assert 'gt3CrestLoadReserve = 0.70' in mission, 'mission must deploy the crest load reserve'
# v3.4.3: the vehicle bootstrap must clear EVERY gt3/* module and pin the
# version nativeAi declares. Run 20261111T185156Z ran stale vehicle Lua - the
# crest reserve and lift feather were on disk but inactive (crest targets
# still 294+ km/h, throttle stepped 0.87->0.02 in one frame) because the old
# bootstrap gated the reload on a version constant and cleared a fixed module
# list, so a mission restart reusing the vehicle VM skipped it entirely.
import re as _re
boot=_re.search(r'local NATIVE_BOOTSTRAP = \[\[(.*?)\]\]', mission, _re.S).group(1)
ver=_re.search(r'M\.gt3NativeRaceVersion = (\d+)', source).group(1)
assert boot.count(ver)==2 and 'gt3NativeRaceVersion ~= '+ver in boot, 'bootstrap version must match nativeAi gt3NativeRaceVersion'
assert "find('^gt3/')" in boot, 'bootstrap must clear all gt3/* modules, not a fixed list'
mission=(root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua').read_text()
prefix=mission[:mission.index('-- Load a unique module')]
lua.execute("package.path=.....'/lua/common/?.lua;'..package.path",root.as_posix())
sector=lua.execute(prefix+'\nreturn getSectorTuning')
for node in range(1039):
    config=sector(node)
    assert config.exitPace == (node>=15)
    assert 1.00 <= config.paceGain <= 1.15, (node, config.paceGain)
    assert (config.brakingReserve or .75) == .75
assert sector(0).paceGain == 1.08, 'T13 launch keeps its boost'
assert sector(125).paceGain == 1.10, 'Flugplatz sweeps keep their boost'
assert sector(20).paceGain <= 1.06, 'Nordkehre follows qualifying tuning'
assert sector(332).paceGain == 1.00, 'Adenauer chicane apex avoids artificial slowdown'
assert sector(420).paceGain <= 1.06, 'Wehrseifen hairpin is not over-driven'
assert 'tuning.paceGain or 1' in mission
assert 'gt3SurfaceGripReserve = 1.00' in mission, 'mission must deploy the full validated corner grip reserve'
assert 'gt3ExitLatVelMult = 0.16' in mission, 'mission must deploy the raised corner-exit taper gate'
assert 'gt3ExitLatGGate = 2.2' in mission, 'mission must deploy the corner-exit lateral-load gate'
print('PASS full-lap acceleration window, slip gate, all1039 sector assignments, unchanged braking and demand bound')
