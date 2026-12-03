"""Real deployed provider: never build a joined recovery from an old plan point."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1];lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().surface=lua.execute((root/'lua/common/gt3/nativeSurface650.lua').read_text())
lua.execute('''
local Vec={};Vec.__index=Vec
function vec(x,y,z)return setmetatable({x=x,y=y,z=z},Vec)end
function Vec:set(a,b,c) if type(a)=='table' then self.x,self.y,self.z=a.x,a.y,a.z else self.x,self.y,self.z=a,b,c end end
function Vec:setSub2(a,b)self.x,self.y,self.z=a.x-b.x,a.y-b.y,a.z-b.z end
function Vec:setScaled2(a,s)self.x,self.y,self.z=a.x*s,a.y*s,a.z*s end
function Vec:lengthGuarded()return math.max(1e-30,math.sqrt(self.x*self.x+self.y*self.y+self.z*self.z))end
local profile={kind='gt3_physical_surface',schemaVersion=1,restoredBaseline={id='650_20261110'},
 vehicleModel='scintilla',vehicleConfig='sro_gt3_sequential',level='fixture',lengthM=400*math.pi,
 vehicle={widthM=2,lengthM=4.71},validation={restoredBaseline=true},sourceHashes={['line_candidate.json']='fixture'},
 downforceCoefficient=.001,calibratedMaxSpeedMps=90,minimumNormalLoadG=.1,
 frictionBins={{speedMps=0,mu=1.5},{speedMps=100,mu=1.5}},stations={}}
for i=0,79 do local angle=i*2*math.pi/80
 profile.stations[#profile.stations+1]={s=angle*200,center={200*math.cos(angle),200*math.sin(angle),0},preferred={200*math.cos(angle),200*math.sin(angle),0},
 preferredDerivative={-math.sin(angle),math.cos(angle),0},up={0,0,1},left={-math.cos(angle),-math.sin(angle),0},low=-6,high=6,roadLow=-8,roadHigh=8}end
assert(surface.configure(profile,'scintilla','sro_gt3_sequential',{mapVerified=true,level='fixture',sourceHash='fixture',widthM=2,lengthM=4.71}))
local verification={mapVerified=true,level='fixture',sourceHash='fixture',widthM=2,lengthM=4.71}
profile.restoredBaseline=nil
profile.lineReference='front';profile.chassisOrientation='rear_axle_kinematic';profile.lineLengthM=profile.lengthM
profile.validation={footprintViolations=0,wallFootprintViolations=1,denseStepM=.5,footprintSamples=math.ceil(profile.lengthM/.5)}
assert(not surface.configure(profile,'scintilla','sro_gt3_sequential',verification),'uncleared walls must reject a new line')
profile.validation.wallFootprintViolations=0
assert(surface.configure(profile,'scintilla','sro_gt3_sequential',verification),'a complete surveyed line can load without archived provenance')
local function plan()
 local p={planCount=4}
 for i=1,4 do local s=surface.sampleAtStation(30+i*10);local q=s.preferred
  p[i]={pathidx=16+i,pos=vec(q[1],q[2],q[3]),posOrig=vec(q[1],q[2],q[3]),normal=vec(s.left[1],s.left[2],s.left[3]),vec=vec(0,0,0),dirVec=vec(0,0,0)} end
 return p
end
local at=surface.sampleAtStation(45);local q=at.preferred;local t=at.tangent
local ego={pos=vec(q[1]+at.left[1],q[2]+at.left[2],q[3]+at.left[3]),dirVec=vec(t[1],t[2],t[3]),speed=50,staticFrictionCoef=1.5,gt3FrontVelocity={50*t[1],50*t[2],50*t[3]}}
local original=surface.sampleAtStation(40).preferred
local function distance(p,q)return math.sqrt((p.x-q[1])^2+(p.y-q[2])^2+(p.z-q[3])^2)end
local params={gt3RaceEnabled=true,gt3SurfaceLineEnabled=true,gt3SurfaceForceEnabled=true,gt3SurfaceLineJoinM=0,gt3FrontVelocityConnectionEnabled=true}
local old=plan();surface.applyLine(old,ego,params)
assert(distance(old[1].pos,original)<1e-9 and not old.gt3SurfaceConnectionEgoAnchored,'default preserves archived first node')
assert(old.gt3SurfaceOriginalCrestGeometry,'normal surveyed line also keeps original crest heights and distances in the same reference')
params.gt3EgoAnchoredConnectionEnabled=true
local current=plan();assert(surface.applyLine(current,ego,params)>0)
assert(current.gt3SurfaceConnectionEgoAnchored and current[1].pos.x==ego.pos.x and current[1].pos.y==ego.pos.y,'trajectory begins at actual front point')
assert(distance(current[1].posOrig,original)<1e-9 and current[1].pathidx==17,'navigation provenance stays attached')
assert(current[1].lateralXnorm>.8 and current[1].lateralXnorm<1.2,'first-node lateral metadata follows its actual position')
local nextPreferred=surface.sampleAtStation(50).preferred
assert(distance(current[2].pos,nextPreferred)>.1 and distance(current[2].pos,nextPreferred)<1.5,'future return curve retains the real initial displacement')
assert(current[1].gt3ConnectionActive,'actual anchor participates in force stencil')
assert(current[1].gt3SurfaceBlend==1,'fully joined actual anchor uses its verified physical force budget')
surface.annotatePlan(current,ego,params)
assert(current[1].gt3SurfaceForceGeometry=='actual_path' and current[2].gt3SurfaceForceGeometry=='actual_path')
assert(math.abs(current[2].gt3SurfaceForce.kL-current[2].gt3SurfaceSample.kL)>1e-6,'force model sees recovery curvature instead of unchanged preferred geometry')
local traffic=plan();traffic.gt3TrafficManeuver=true;surface.applyLine(traffic,ego,params)
assert(not traffic.gt3SurfaceConnectionEgoAnchored and distance(traffic[1].pos,original)<1e-9,'traffic retains native anchor')
params.gt3SurfaceLineJoinM=100
local partial=plan();surface.applyLine(partial,ego,params)
assert(not partial.gt3SurfaceConnectionEgoAnchored and distance(partial[1].pos,original)<1e-9,'partial entry retains the existing join')
params.gt3SurfaceLineJoinM=0
local backwards=plan();backwards[2].pos:set(ego.pos.x-ego.dirVec.x,ego.pos.y-ego.dirVec.y,ego.pos.z);surface.applyLine(backwards,ego,params)
assert(not backwards.gt3SurfaceConnectionEgoAnchored and distance(backwards[1].pos,original)<1e-9,'never manufacture a backwards first segment')
params.gt3SurfaceConnectionEnabled=false
local disconnected=plan();surface.applyLine(disconnected,ego,params)
assert(not disconnected.gt3SurfaceConnectionEgoAnchored and distance(disconnected[1].pos,original)<1e-9,'connection opt-out preserves its anchor')
params.gt3RaceEnabled=false
surface.applyLine(current,ego,params)
assert(not current.gt3SurfaceOriginalCrestGeometry and not current.gt3SurfaceConnectionEgoAnchored,'race opt-out clears cached anchor/crest state')
for i=2,6 do profile.stations[i].exitKerbRightM=.6 end
assert(not surface.configure(profile,'scintilla','sro_gt3_sequential',verification),'kerb widths require dense survey provenance')
profile.validation.exitKerbDenseStepM=.5
profile.sourceHashes['exit_kerb_dense_screen.json']='fixture'
profile.stations[2].exitKerbRightM=.70000000000000007
assert(surface.configure(profile,'scintilla','sro_gt3_sequential',verification))
assert(profile.stations[2].exitKerbRightM==.7,'BeamNG decoder rounding is accepted and clamped')
local exit=surface.sampleAtStation(50)
local lo,hi=surface.connectionBounds(exit,25,5,nil,true)
assert(math.abs(lo+6.6)<1e-9 and hi==6,'extra room belongs only to the surveyed exit side')
lo,hi=surface.connectionBounds(exit,25,25,nil,true)
assert(lo==-6 and hi==6,'return reaches the unmodified preferred corridor')
local front={exit.preferred[1]-7.2*exit.left[1],exit.preferred[2]-7.2*exit.left[2],0}
local right={-exit.left[1],-exit.left[2],0}
local asphalt=surface.footprint(front,exit.tangent,right,2,4.71)
local extended=surface.footprint(front,exit.tangent,right,2,4.71,true)
assert(asphalt.minClearanceR<0 and extended.minClearanceR>.05 and extended.usesExitKerb,'only an eligible join can count swept kerb clearance')
assert(surface.sampleAtStation(0).exitKerbRightM==0,'extra room tapers to zero outside the approved interval')
params.gt3RaceEnabled=true;params.gt3SurfaceConnectionEnabled=true;params.gt3EgoAnchoredConnectionEnabled=false
local function exitPlan()
 local current=plan()
 local point=surface.sampleAtStation(40)
 current[1].pos:set(point.preferred[1]-6.4*point.left[1],point.preferred[2]-6.4*point.left[2],0)
 return current
end
local wider=exitPlan()
surface.applyLine(wider,ego,params)
assert(wider.gt3SurfaceConnectionUsesExitKerb and wider.gt3SurfaceConnectionFeasible,'a clear-air return can use the surveyed margin')
surface.annotatePlan(wider,ego,params)
assert(not wider[2].gt3SurfaceAeroEligible,'kerb joins have no pavement-based aero uplift')
wider=exitPlan();wider.gt3TrafficManeuver=true
surface.applyLine(wider,ego,params)
assert(not wider.gt3SurfaceConnectionUsesExitKerb,'traffic cannot use the clear-air kerb join')
for i=2,6 do
  profile.stations[i].exitKerbLeftM=nil;profile.stations[i].exitKerbRightM=nil
  profile.stations[i].junction=true
end
assert(surface.configure(profile,'scintilla','sro_gt3_sequential',verification))
local junction=surface.sampleAtStation(50)
local nearEdge={junction.preferred[1]-6.7*junction.left[1],junction.preferred[2]-6.7*junction.left[2],0}
local lane=surface.footprint(nearEdge,junction.tangent,right,2,4.71,false,true)
local apron=surface.footprint(nearEdge,junction.tangent,right,2,4.71)
assert(lane.minClearanceR<0 and apron.minClearanceR>0,'a smooth junction join must fit the marked lane even when the asphalt apron is wider')
''')
print('PASS actual ego anchor/return curve/force stencil, navigation metadata and default/traffic/partial/backwards/disconnected fallbacks')
