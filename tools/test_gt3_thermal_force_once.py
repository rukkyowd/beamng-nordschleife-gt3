"""Applied tire grip affects native traffic planning and the force model exactly once."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().grip=lua.execute((root/'lua/common/gt3/nativeGripPlanner.lua').read_text())
lua.globals().peak=lua.execute((root/'lua/common/gt3/nativeTirePeakBudget.lua').read_text())
lua.globals().surface=lua.execute((root/'lua/common/gt3/nativeSurface650.lua').read_text())
source=(root/'lua/vehicle/gt3/nativeAi.lua').read_text()
start=source.index('  ego.gt3BaseFrictionCoef =')
end=source.index('  dataLogger.logData()',start)
lua.globals().readGrip=lua.execute('''
return function(enabled,peakEnabled)
 local ego={};local M={_gt3GripPlanner=grip,_gt3TirePeakBudget=peak};local dt=.02
 local parameters={staticFrictionCoefMult=1.08,gt3RaceEnabled=enabled,gt3TirePeakBudgetEnabled=peakEnabled}
 local obj={getStaticFrictionCoef=function() return 1.5 end}
''' + source[start:end] + '\nreturn ego\nend')
lua.execute('''
extensions={luukstyrethermalsandwear={_gripRefresh={applied={[0]=.6,[1]=.6,[2]=.6,[3]=.6}}}}
local ego=readGrip(true)
assert(math.abs(ego.staticFrictionCoef-1.5*1.08*.6)<1e-10)
assert(math.abs(ego.gt3BaseFrictionCoef-1.5*1.08)<1e-10)
assert(readGrip(false).staticFrictionCoef==1.5*1.08,'stock AI does not inherit GT3 overrides')
surface.profile={downforceCoefficient=0,minimumNormalLoadG=.1,calibratedMaxSpeedMps=90}
surface.rawMu=function() return 1.5 end
local plan={planCount=1,{gt3SurfaceSample={kL=.01,kN=0,up={0,0,1},lateral={0,1,0},tangent={1,0,0},s=0}}}
local parameters={gt3RaceEnabled=true,gt3SurfaceForceEnabled=true,staticFrictionCoefMult=1.08,gt3SurfaceGripReserve=.95}
ego.speed=10
surface.annotatePlan(plan,ego,parameters)
assert(math.abs(plan[1].gt3SurfaceForce.conditionScale-.6)<1e-10,'force model must not square the tire multiplier')
local _,_,_,mu=surface.forceBudget(100,plan[1].gt3SurfaceForce)
assert(math.abs(mu-1.5*1.08*.6*.95)<1e-10)
parameters.gt3SurfaceGripReserveOverride=1
surface.annotatePlan(plan,ego,parameters)
local _,_,_,nominal=surface.forceBudget(100,plan[1].gt3SurfaceForce)
assert(math.abs(nominal-1.5*1.08*.6)<1e-10 and surface.gripReserveActive==1,'nominal-model test removes only the explicit reserve')
parameters.gt3SurfaceGripReserveOverride=2
surface.annotatePlan(plan,ego,parameters)
assert(plan[1].gt3SurfaceForce.gripReserve==1,'reserve override cannot exceed nominal model capacity')
parameters.gt3SurfaceGripReserveOverride=nil
surface.annotatePlan(plan,ego,parameters)
assert(plan[1].gt3SurfaceForce.gripReserve==.95,'normal configured reserve remains authoritative without test override')
parameters.gt3SurfaceGripReserve=1
parameters.gt3DriverCornerReserve=.97
surface.annotatePlan(plan,ego,parameters)
assert(plan[1].gt3SurfaceForce.gripReserve==.97 and plan[1].gt3SurfaceForce.conditionScale==.6,
 'driver style only changes the planning reserve')
parameters.gt3SurfaceGripReserveOverride=1
surface.annotatePlan(plan,ego,parameters)
assert(plan[1].gt3SurfaceForce.gripReserve==1,'matched test can run each driver at nominal planning reserve')
parameters.gt3SurfaceGripReserveOverride=nil
parameters.gt3DriverCornerReserve=nil
parameters.gt3SurfaceGripReserve=.95
local snap={schema=2,tyreGripTable={},wheelFlashGripState={}}
for id=0,3 do snap.tyreGripTable[id]=1.2;snap.wheelFlashGripState[id]={modelCurveEnabled=true,modelCurveProfile='race',gripMultiplier=1.5};extensions.luukstyrethermalsandwear._gripRefresh.applied[id]=1.2 end
extensions.luukstyrethermalsandwear.forzaRewindCaptureState=function()return snap end
ego=readGrip(true,true);ego.speed=10
assert(ego.gt3TirePeakBudget.available and math.abs(ego.gt3TireGripMultiplier-.8)<1e-10)
surface.annotatePlan(plan,ego,parameters)
assert(math.abs(plan[1].gt3SurfaceForce.conditionScale-.8)<1e-10,'same selected peak budget exactly once in surface planner')
local _,_,_,peakMu=surface.forceBudget(100,plan[1].gt3SurfaceForce)
assert(math.abs(peakMu-1.5*1.08*.8*.95)<1e-10)
extensions={}
ego=readGrip(true);assert(ego.staticFrictionCoef==1.5*1.08 and not ego.gt3TireGripAvailable)
''')
print('PASS effective grip in native traffic planner and surface forces, no double counting, absent-mod/stock fallback')
