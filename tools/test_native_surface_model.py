"""Execute actual Lua surface provider and native traffic/stop solvers."""
import json
from pathlib import Path
import numpy as np
from scipy.interpolate import CubicSpline
from lupa.luajit21 import LuaRuntime
from gt3_speed_envelope import tire_budget

ROOT=Path(__file__).resolve().parents[1]
# This suite exercises the archived front-reference provider against its
# matching archived model. The deployed mission model is the restored 650
# baseline (lineReference='legacy_baseline'); the archived provider must
# reject it because front-reference footprint provenance is required.
deployed=json.loads((ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json').read_text())
profile=json.loads((ROOT/'reports/surface_model/before_codex_restore/surface_model.json').read_text())
lua=LuaRuntime(unpack_returned_tuples=True)
surface=lua.execute((ROOT/'lua/common/gt3/nativeSurfaceModel.lua').read_text())
model=lua.table_from(profile,recursive=True)
legacy=dict(profile,lineReference='center')
context=lua.table_from(dict(level=profile['level'],mapVerified=True,sourceHash=profile['sourceHashes']['line_candidate.json'],widthM=profile['vehicle']['widthM'],lengthM=profile['vehicle']['lengthM']))
assert not surface.configure(lua.table_from(legacy,recursive=True),'scintilla','sro_gt3_sequential',context)
assert surface.error=='line_reference_mismatch'
assert surface.configure(lua.table_from(deployed,recursive=True),'scintilla','vehicles/scintilla/sro_gt3_sequential.pc',lua.table_from(dict(level=deployed['level'],mapVerified=True,sourceHash=deployed['sourceHashes']['line_candidate.json'],widthM=deployed['vehicle']['widthM'],lengthM=deployed['vehicle']['lengthM'])))
assert not surface.configure(model,'vivace','sro_gt3_sequential',context)
assert not surface.configure(model,'scintilla','sro_gt3_sequential',lua.table_from(dict(level=profile['level'],mapVerified=False)))
assert surface.configure(model,'scintilla','vehicles/scintilla/sro_gt3_sequential.pc',context)
s=np.array([r['s'] for r in profile['stations']]);p=np.array([r['preferred'] for r in profile['stations']])
spline=CubicSpline(np.r_[s,profile['lengthM']],np.vstack((p,p[0])),axis=0,bc_type='periodic')
maximum_error=0
for index in range(0,len(s),17):
    following=(index+1)%len(s);ds=(s[following]-s[index])%profile['lengthM']
    sample=surface.sample(index+1,.37)
    actual=np.array([sample['preferred'][i] for i in (1,2,3)])
    maximum_error=max(maximum_error,float(np.linalg.norm(actual-spline((s[index]+.37*ds)%profile['lengthM']))))
assert maximum_error<1e-8,maximum_error
assert surface.project(lua.table_from(profile['stations'][700]['center'])) is not None
assert surface.project(lua.table_from([0,0,10000])) is None

data=dict(kL=.003,kN=-.0005,up=[0,0,1],lateral=[0,1,0],tangent=[1,0,0],conditionScale=1,frictionMult=1)
for speed in (15,30,55,75):
    actual=surface.forceBudget(speed*speed,lua.table_from(data,recursive=True))
    mu=surface.rawMu(speed)*.95
    expected=tire_budget(speed,dict(lateralCurvature=data['kL'],normalCurvature=data['kN'],normalXYZ=data['up'],leftXYZ=data['lateral']),mu,profile['downforceCoefficient']*min(speed**2,profile['calibratedMaxSpeedMps']**2)/speed**2)
    assert np.max(abs(np.array(actual[:3])-np.array([expected[2],expected[0],expected[1]])))<1e-8
# Beyond calibration, aero contribution is constant rather than extrapolated.
straight=lua.table_from(dict(data,kL=0,kN=0),recursive=True)
assert abs(surface.forceBudget(90**2,straight)[1]-surface.forceBudget(profile['calibratedMaxSpeedMps']**2,straight)[1])<1e-8

# Verify the connection endpoint position, heading and smooth merge.
f=surface.connectionOffset
h=1e-3;length=20.;offset=.8;slope=.05
assert abs(f(0,length,offset,slope)-offset)<1e-12
assert abs((f(h,length,offset,slope)-f(0,length,offset,slope))/h-slope)<1e-6
assert abs(f(length,length,offset,slope))<1e-12
assert abs((f(length,length,offset,slope)-f(length-h,length,offset,slope))/h)<1e-6
assert abs((f(length,length,offset,slope)-2*f(length-h,length,offset,slope)+f(length-2*h,length,offset,slope))/h**2)<1e-4
lua.globals().surface=surface;lua.globals().profile=model
lua.execute('''
local V={};V.__index=V
function vec3(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
function V:set(x,y,z) self.x=x;self.y=y;self.z=z end
function V:setSub2(a,b) self:set(a.x-b.x,a.y-b.y,a.z-b.z) end
function V:setScaled2(a,k) self:set(a.x*k,a.y*k,a.z*k) end
function V:lengthGuarded() return math.max(1e-12,math.sqrt(self.x^2+self.y^2+self.z^2)) end
plan={planCount=30,offset=0}
for i=1,30 do
 local s=profile.stations[701+i]
 plan[i]={pos=vec3(unpack(s.center)),posOrig=vec3(unpack(s.center)),normal=vec3(unpack(s.left)),
  vec=vec3(),dirVec=vec3(),length=5,curvature=0,acc_max=12,pathidx=i}
end
ego={speed=30,width=profile.vehicle.widthM,staticFrictionCoef=1.45}
parameters={gt3RaceEnabled=true,staticFrictionCoefMult=1.05}
assert(surface.applyLine(plan,ego,parameters)==0)
surface.annotatePlan(plan,ego,parameters)
assert(not plan[10].gt3SurfaceForceActive and plan[10].gt3SurfaceCeiling)
parameters.gt3SurfaceLineEnabled=true;parameters.gt3SurfaceForceEnabled=true
parameters.gt3SurfaceLineJoinM=0
local x,y,z=plan[1].pos.x,plan[1].pos.y,plan[1].pos.z
assert(surface.applyLine(plan,ego,parameters)>0)
assert(plan[1].pos.x==x and plan[1].pos.y==y and plan[1].pos.z==z)
for i=2,plan.planCount do
 local n=plan[i];local s=n.gt3SurfaceSample
 local offset=(n.pos.x-s.center[1])*s.left[1]+(n.pos.y-s.center[2])*s.left[2]
 assert(offset>=s.low-1e-8 and offset<=s.high+1e-8)
end
surface.annotatePlan(plan,ego,parameters)
assert(plan[10].gt3SurfaceForceActive)
-- A fully joined line retains its analytic force geometry at the moving
-- first anchor, even when that anchor is not on the preferred spline.
assert(plan[1].gt3SurfaceBlend==0 and plan.gt3SurfaceJoinFraction==1)
assert(math.abs(plan[1].gt3SurfaceForce.kL-plan[1].gt3SurfaceSample.kL)<1e-12)
local before=plan[1].gt3SurfaceForce.kL
plan[1].pos.x=plan[1].pos.x+1
surface.annotatePlan(plan,ego,parameters)
assert(math.abs(plan[1].gt3SurfaceForce.kL-before)<1e-12)
plan[1].pos.x=plan[1].pos.x-1
plan[1].curvature=.12
-- The correction is low-pass filtered; one call must not adopt it
-- instantaneously (that one-cycle collapse caused the measured T1 spin).
surface.annotatePlan(plan,ego,parameters)
assert(math.abs(plan[1].gt3SurfaceForce.kL)<.12, 'transient curvature must not collapse the envelope in one cycle')
-- Iterate until the filter converges: grip must still be fully consumed.
for _=1,400 do surface.annotatePlan(plan,ego,parameters) end
assert(math.abs(plan[1].gt3SurfaceForce.kL)>=.12-1e-6, 'tracking correction must consume grip')
plan[1].curvature=0
surface.annotatePlan(plan,ego,parameters)
plan[10].speed=400;surface.applyCeiling(plan[10]);assert(plan[10].speed>=0)
local a,b=plan[10],plan[11]
for _,v in ipairs({10,20,30,40}) do
 local endSq=v*v;local ceiling=endSq+500
 local sq=surface.backwardSpeedSq(endSq,ceiling,a,b,5)
 local budget=math.min(surface.acceleration(endSq,b,true),surface.acceleration(sq,a,true))
 assert(sq<=ceiling and sq>=endSq-1e-8)
 assert(sq-endSq<=10*budget+1e-5, 'segment braking inequality violated')
end
assert(surface.backwardSpeedSq(100,500,{},{},5)==nil)
local control={a,b,targetSpeed=30}
a.speed=30;b.speed=28;a.length=10
local pedal,desired,gradient=surface.envelopeBrakeDemand(control,30)
assert(pedal>0 and pedal<=1 and desired<0 and math.abs(gradient+5.8)<1e-8)
assert(surface.envelopeBrakeDemand(control,20)==0, 'under-target car must accelerate toward envelope')
b.speed=30
assert(surface.envelopeBrakeDemand(control,30)==0, 'steady envelope must not request feedforward braking')
b.speed=40
assert(surface.envelopeBrakeDemand(control,35)>0, 'rising next-node speed must not cancel current overspeed braking')
assert(surface.envelopeBrakeDemand({},30)==nil)

''')
source=(ROOT/'lua/vehicle/gt3/nativeAi.lua').read_text();start=source.index('local function acc_eval_1(');end=source.index('local function setRacing(',start)
reset_start=source.index('local function resetParameters()');reset_end=source.index('\nresetParameters()',reset_start)
lua.execute('''local M={mode='manual'};local parameters={gt3RaceEnabled=true,gt3SurfaceLineEnabled=true,turnForceCoef=1.9,lookAheadKv=.65}
'''+source[reset_start:reset_end]+'''
resetParameters();assert(parameters.gt3RaceEnabled and parameters.gt3SurfaceLineEnabled and parameters.turnForceCoef==1.9)
parameters.gt3RaceEnabled=false;resetParameters();assert(not parameters.gt3RaceEnabled and parameters.turnForceCoef==2)
parameters.gt3RaceEnabled=true;M.mode='traffic';resetParameters();assert(not parameters.gt3RaceEnabled)
''')
lua.execute('''
local max,min,sqrt,abs=math.max,math.min,math.sqrt,math.abs
local function square(x) return x*x end
local M={speedMode='off',_gt3Surface=surface}
'''+source[start:end]+'''
local function make()
 local p={planCount=3,stopSeg=math.huge}
 for i=1,3 do p[i]={speed=i==3 and 0 or 10000,trafficSqVel=math.huge,acc_max=12,curvature=0,length=20,
  gt3SurfaceForceActive=true,gt3SurfaceForce={kL=0,kN=0,up={0,0,1},lateral={0,1,0},tangent={1,0,0},conditionScale=1,frictionMult=1}} end
 return p
end
local stopped=make();solver_b_acc_profile(stopped);assert(stopped[3].speed==0 and stopped[1].speed>0 and stopped[1].speed<100)
local traffic=make();traffic[1].trafficSqVel=4;solver_b_acc_profile(traffic);assert(traffic[1].speed==2)
M.speedMode='set';M.routeSpeed=40;local override=make();solver_b_acc_profile(override);assert(override[1].speed==40)
''')
assert not surface.configure(model,'vivace','sro_gt3_sequential',context)
assert surface.acceleration(900,lua.table_from(dict(gt3SurfaceForceActive=True,gt3SurfaceForce=data),recursive=True),True) is None
assert surface.configure(model,'scintilla','sro_gt3_sequential',context)
bad_context=lua.table_from(dict(level=profile['level'],mapVerified=True,sourceHash='stale',widthM=profile['vehicle']['widthM'],lengthM=profile['vehicle']['lengthM']))
assert not surface.configure(model,'scintilla','sro_gt3_sequential',bad_context)
assert surface.error=='model_verification_hash_mismatch'
assert surface.configure(model,'scintilla','sro_gt3_sequential',context)
lua.execute('''
-- Applied thermal authority must reduce force availability without changing
-- the road geometry. Missing/partial authority is explicitly unavailable.
local s=surface.sample(701,.5)
local p={planCount=3}
for i=1,3 do p[i]={pos=vec3(unpack(s.preferred)),gt3SurfaceSample=s,gt3SurfaceBlend=1} end
local e={speed=20,staticFrictionCoef=surface.rawMu(20)}
local params={gt3RaceEnabled=true,gt3SurfaceLineEnabled=true,gt3SurfaceForceEnabled=true,staticFrictionCoefMult=1}
extensions=nil;surface.annotatePlan(p,e,params)
local warm=select(4,surface.forceBudget(400,p[1].gt3SurfaceForce))
extensions={luukstyrethermalsandwear={_gripRefresh={applied={[0]=.6,[1]=.7,[2]=.8,[3]=.9}}}}
surface.annotatePlan(p,e,params)
assert(surface.thermalGripAvailable and surface.thermalGripMultiplier==.6)
assert(math.abs(select(4,surface.forceBudget(400,p[1].gt3SurfaceForce))-warm*.6)<1e-10)
extensions.luukstyrethermalsandwear._gripRefresh.applied[3]=nil
surface.annotatePlan(p,e,params);assert(not surface.thermalGripAvailable)
local right={-s.lateral[1],-s.lateral[2],-s.lateral[3]}
local footprint=surface.footprint(s.preferred,s.tangent,right,2.232,4.71)
assert(footprint.complete and #footprint.corners==4)
for _,corner in ipairs(footprint.corners) do
 assert(footprint.minClearanceL<=corner.clearanceL and footprint.minClearanceR<=corner.clearanceR)
end
assert(not surface.footprint({0,0,10000},s.tangent,right,2.232,4.71).complete)
''')
print(f'PASS actual Lua provider: model/hash gates, exact Hermite ({maximum_error:.2g}m), force parity, thermal authority, footprint estimates, native stop/traffic/user override')

# A finite car can require a shorter merge than a point-only connector.
fixture=json.loads(json.dumps(profile));fixture['lengthM']=200;fixture['vehicle']['widthM']=2
fixture['stations']=[]
for i in range(40):
    fixture['stations'].append(dict(s=i*5,center=[i*5,0,0],preferred=[i*5,0,0],preferredDerivative=[1,0,0],up=[0,0,1],left=[0,1,0],low=-2,high=2,roadLow=-4.1,roadHigh=4.1,junction=False))
check=lua.execute((ROOT/'lua/common/gt3/nativeSurfaceModel.lua').read_text())
fixture_context=lua.table_from(dict(level=fixture['level'],mapVerified=True,sourceHash=fixture['sourceHashes']['line_candidate.json'],widthM=2,lengthM=fixture['vehicle']['lengthM']))
assert check.configure(lua.table_from(fixture,recursive=True),'scintilla','sro_gt3_sequential',fixture_context)
anchor=check.sampleAtStation(50)
selected=check.selectConnection(anchor,lua.table_from([0,1.5]),lua.table_from([0,.2]),20)
assert selected['feasible'] and selected['length']<20 and selected['minimumClearance']>=0, str({k:selected[k] for k in ['feasible','length','minimumClearance']})
retained=check.selectConnection(anchor,lua.table_from([0,1.5]),lua.table_from([0,.2]),8,selected['length'])
assert retained['feasible'] and retained['length']==selected['length'], 'feasible previous connection must survive preferred-length changes'
bad=check.selectConnection(anchor,lua.table_from([0,5]),lua.table_from([0,0]),20)
assert not bad['feasible'] and bad['minimumClearance']<0
assert check.sampleAtStation(205)['s']==5
print('PASS connection selection: outward heading, finite footprint, shorter feasible merge, infeasibility and loop wrap')
