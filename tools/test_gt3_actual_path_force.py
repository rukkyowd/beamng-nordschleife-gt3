"""Actual-path curvature, aero and bank stay active through traffic and merges."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().surface=lua.execute(Path('lua/common/gt3/nativeSurface650.lua').read_text(encoding='utf-8'))
lua.execute('''
surface.profile={downforceCoefficient=.001,minimumNormalLoadG=.1,calibratedMaxSpeedMps=90}
surface.rawMu=function() return 1.5 end
local load={kL=0,kN=.02,up={0,0,1},lateral={0,1,0},conditionScale=1,frictionMult=1,gripReserve=1}
local _,unlimited=surface.forceBudget(900,load)
load.maximumCompression=2
local _,limited=surface.forceBudget(900,load)
assert(limited<unlimited and limited>9.80665+2,'limit compression while retaining aero')
load.kN=-.01
local _,crest=surface.forceBudget(900,load)
assert(crest<limited,'the cap does not erase a crest')
load.measuredNormalLoad=1
local _,measured=surface.forceBudget(900,load)
assert(measured==1,'current observed support is authoritative')

local p={planCount=3,gt3BaselineTraffic=true}
for i=1,3 do p[i]={pos={x=(i-1)*10,y=i==3 and 5 or 0,z=0},gt3SurfaceBlend=0,
 gt3SurfaceSample={kL=0,kN=0,up={0,0,1},lateral={0,1,0},tangent={1,0,0},s=i*10}} end
local params={gt3RaceEnabled=true,gt3SurfaceForceEnabled=true,staticFrictionCoefMult=1}
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForceActive,'traffic keeps physical load model')
assert(p[2].gt3SurfaceForce.kL>.03,'curved actual path overrides straight preferred line')
assert(p[2].gt3SurfaceCeiling<30,'actual curve imposes a physical corner limit')
p.gt3BaselineTraffic=false
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForce.kL>.03,'partial merge uses actual curvature')
for i=1,3 do p[i].gt3SurfaceBlend=1 end
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForce.kL==0,'fully joined preferred line retains surveyed curvature')
p[2].gt3ConnectionActive=true
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForce.kL>.03 and p[2].gt3SurfaceForceGeometry=='actual_path','fully joined connection must budget its actual curve')
p[2].gt3ConnectionActive=false;p[3].gt3SurfaceClipped=true
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForce.kL>.03,'a clipped neighbor changes the local curvature stencil too')
p[3].gt3SurfaceClipped=false
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForce.kL==0,'unchanged surveyed geometry remains authoritative')
p.gt3AttackTarget=.6
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForceGeometry=='actual_path' and not p[2].gt3SurfaceAeroEligible,'tactical offsets use their real geometry and never raise the ceiling')
p.gt3AttackTarget=nil
p[2].gt3ConnectionActive=true
p.gt3SurfaceConnectionFeasible=true
p.gt3SurfaceConnectionForceFeasible=nil
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
local node=p[2]
node.curvature=node.gt3SurfaceForce.kL
local base=node.gt3SurfaceCeiling*.92
node.speed=base*base;node.gt3HorizontalSpeed=base;node.gt3VerticalSpeed=base+.1
surface.applyAeroPace(node,base,1)
assert(node.gt3HorizontalSpeed>base and node.gt3AeroPaceRaised,'verified actual curvature earns aero headroom')
assert(math.abs(math.sqrt(node.speed)-node.gt3VerticalSpeed)<1e-6,'the original crest remains a hard limit')
assert(not node.gt3SurfacePaceVerified,'a connection needs verified smoothness and clearance for extra pace')
p.gt3SurfaceConnectionClearance=.4
p.gt3SurfaceConnectionPeakAddedCurvature=.002
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(node.gt3SurfacePaceVerified,'a smooth connection with clearance can use more of the force budget')
p.gt3SurfaceConnectionPeakAddedCurvature=.004
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(not node.gt3SurfacePaceVerified,'extra pace requires a smooth connection')
p.gt3SurfaceConnectionForceFeasible=false
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(surface.downforceCeiling(node,base,1)==base,'an adverse continuous force check vetoes aero pace')
p.gt3SurfaceConnectionForceFeasible=nil
p[3].gt3SurfaceClipped=true
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(surface.downforceCeiling(node,base,1)==base,'a clipped stencil cannot raise the legacy ceiling')
local verified={gt3SurfaceForceActive=true,gt3SurfaceAeroEligible=true,
 gt3SurfaceForceGeometry='preferred_spline',gt3SurfaceBlend=1,gt3SurfaceCeiling=65,
 gt3SurfaceForce={kL=.004,kN=0},curvature=.006}
local limit=surface.downforceCeiling(verified,50,1)
local aeroFraction=.001*50*50/9.80665
assert(math.abs(limit-50/math.sqrt(1-aeroFraction))<.001,'solve aero at the corner speed')
verified.gt3SurfaceForce.kL=.006
assert(math.abs(surface.downforceCeiling(verified,50,1)-limit*1.08)<.001,
  'an agreeing verified corner spends available mechanical grip')
verified.gt3SurfaceCeiling=60
assert(surface.downforceCeiling(verified,50,1)==60*.99,'leave room for tracking at the force boundary')
verified.gt3SurfaceCeiling=53
assert(surface.downforceCeiling(verified,50,1)==53,'surface force ceiling always wins')
verified.gt3SurfacePaceVerified=true
verified.gt3SurfaceCeiling=75
assert(math.abs(surface.downforceCeiling(verified,50,1)-limit*1.08)<.001,
  'a normal race retains the measured baseline after the experimental trial')
surface.profile.extraCornerPaceEnabled=true
assert(math.abs(surface.downforceCeiling(verified,50,1)-limit*1.08*1.05)<.001,
  'use more measured headroom where both curvature estimates agree')
verified.gt3SurfaceCeiling=66
assert(surface.downforceCeiling(verified,50,1)==66*.99,'extra headroom leaves a force reserve')
verified.gt3SurfaceCeiling=95
assert(surface.downforceCeiling(verified,50,1)==limit,'do not spend additional grip outside calibration')

surface.profile.useSurveyedCornerCeilings=true
verified.gt3SurfaceCeiling=72
verified.gt3VerticalSpeed=69
verified.gt3HorizontalSpeed=50
verified.speed=50^2
surface.applyAeroPace(verified,50,1)
assert(verified.gt3SurveyedCornerCeiling==72*.99 and math.sqrt(verified.speed)==69,
  'the verified force ceiling replaces the legacy estimate but cannot raise a crest limit')
verified.gt3VerticalSpeed=100
verified.manSpeed=61
surface.applyAeroPace(verified,50,1)
assert(math.sqrt(verified.speed)==61,'an explicit node speed still caps the physics target')
verified.manSpeed=nil
verified.gt3SurfaceCeiling=48
surface.applyAeroPace(verified,50,1)
assert(math.abs(math.sqrt(verified.speed)-48*.99)<1e-9,'lower grip can lower the target')
verified.gt3SurfaceForceGeometry='actual_path'
surface.applyAeroPace(verified,50,1)
assert(verified.gt3SurveyedCornerCeiling==nil,'actual connections do not borrow the spline force ceiling')

local entry={length=20,gt3SurfaceForceActive=true,
 gt3SurfaceForce={kL=.019,kN=0,up={0,0,1},lateral={0,1,0},tangent={1,0,0},conditionScale=1,frictionMult=1,gripReserve=1}}
local exitNode={gt3SurfaceForceActive=true,
 gt3SurfaceForce={kL=0,kN=0,up={0,0,1},lateral={0,1,0},tangent={1,0,0},conditionScale=1,frictionMult=1,gripReserve=1}}
local exitSq=25^2
assert(surface.brakingEntrySpeedSq(exitSq,900,entry,exitNode)==nil,'the trial envelope requires explicit opt-in')
surface.profile.solveBrakingEnvelope=true
local upper=exitSq+2*entry.length*surface.acceleration(exitSq,exitNode,true)
assert(surface.acceleration(upper,entry,true)==0,'the old projection can leave no estimated grip')
local solved=surface.brakingEntrySpeedSq(exitSq,900,entry,exitNode)
assert(solved>exitSq+70 and solved<900,'recover feasible entry speed without exceeding the local cap')
local function reachable(v)
 return exitSq+2*entry.length*math.min(surface.acceleration(v,entry,true),surface.acceleration(exitSq,exitNode,true))
end
assert(solved<=reachable(solved) and solved+.06>reachable(solved+.06),'the solution brackets the force boundary')
assert(surface.brakingEntrySpeedSq(exitSq,648,entry,exitNode)==648,'a binding traffic or corner cap still wins')
surface.profile.solveBrakingEnvelope=false
entry.gt3SoloForceGeometry=true
assert(surface.brakingEntrySpeedSq(exitSq,900,entry,exitNode)==nil,'the option falls back across an unverified edge')
exitNode.gt3SoloForceGeometry=true
assert(math.abs(surface.brakingEntrySpeedSq(exitSq,900,entry,exitNode)-solved)<.05,'verified solo edges use combined-force braking')

-- The join contributes real lateral demand on an otherwise straight spline.
surface.sampleAtStation=function(s)
  return {s=s, preferred={s,0,0}, center={s,0,0}, left={0,1,0}, up={0,0,1},
     low=-4,high=4,junction=s>=70 and s<75}
end
local connection={anchor={s=0},delta={0,2},derivative={0,0},length=40}
local curve=surface.connectionGeometry(connection,10)
assert(curve and math.abs(curve.kL)>.004 and math.abs(curve.kN)<1e-9,'use the real lateral shape of the join')
assert(math.abs(surface.connectionGeometry(connection,41).kL)<1e-9,'the connection ends on the surveyed line')
connection.anchor.s=70
assert(surface.connectionGeometry(connection,1)==nil,'junction geometry retains the native fallback')
exitNode.gt3SurfaceForceActive=false
assert(surface.brakingEntrySpeedSq(exitSq,900,entry,exitNode)==nil,'preserve the native fallback with no surveyed exit data')

''')
print('PASS actual traffic/merge curvature and physical ceilings; joined surveyed geometry retained')
