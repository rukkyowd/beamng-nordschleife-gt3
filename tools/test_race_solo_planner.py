"""Exercise the standalone controller with measured force and steering conventions."""
from pathlib import Path

from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
lua = LuaRuntime()
lua.globals().package.path = (root / 'lua/common/?.lua').as_posix() + ';' + lua.globals().package.path
lua.globals().pilot = lua.execute((root / "lua/common/gt3/raceSoloPlanner.lua").read_text())
lua.execute("""
local function vector(x,y,z)
  return {x=x,y=y,z=z,dot=function(a,b) return a.x*b.x+a.y*b.y+a.z*b.z end}
end
local calibration={wheelbaseM=2.6596,frontReferenceToRearAxleM=3.77,
  points={{input=-1,wheelAngleRad=.56},{input=0,wheelAngleRad=0},{input=1,wheelAngleRad=-.55}}}
local surface={generation=1,profile={lengthM=1000,calibratedMaxSpeedMps=80,
  minimumNormalLoadG=.44,steeringCalibration=calibration,
  driveCalibration={bins={{speedMps=16,accelerationMps2=7},{speedMps=76,accelerationMps2=1}}}}}
local lateralCurve,verticalCurve,clearance=0,0,3
function surface.sampleAtStation(s)
  s=s%1000
  return {s=s,tangent={1,0,0},lateral={0,1,0},up={0,0,1},
    preferred={s,0,0},center={s,0,0},left={0,1,0},high=clearance,low=-clearance,kL=(s>=100 and s<130) and lateralCurve or 0,
    kN=(s>=140 and s<150) and verticalCurve or 0}
end
function surface.forceBudget(v2,row)
  local normal=9.80665+v2*(.0016*(row.aeroScale or 1)+row.kN)
  local side=v2*row.kL
  local mu=1.35*row.conditionScale*row.gripReserve
  return math.sqrt(math.max(0,(mu*math.max(0,normal))^2-side^2)),normal,side,mu
end
function surface.frontBodyFrame(tangent) return tangent end
function surface.projectPreferred(pos) return surface.sampleAtStation(pos.x) end
local tires={drivenLoaded=2,driveSlip=.02}
local ego={pos=vector(0,0,0),dirVec=vector(1,0,0),rightVec=vector(0,-1,0),
  speed=55,vel=vector(55,0,0)}
local straight=pilot.buildPlan(surface,0,55,1,.9)
assert(straight.rows[1].speedSq==80^2,'flat-out straights reach the calibrated speed ceiling')
assert(straight.rows[2].reachableSq>straight.rows[1].reachableSq and straight.rows[2].reachableSq<straight.rows[2].speedSq)
lateralCurve=.027
verticalCurve=-.01
local turn=pilot.buildPlan(surface,0,55,1,.9)
local reducedLoad=pilot.buildPlan(surface,0,55,1,.9,nil,nil,nil,nil,.48)
assert(reducedLoad.rows[18].speedSq<turn.rows[18].speedSq,
  'measured loss of downforce advances braking before a loaded turn')
assert(reducedLoad.rows[21].speedSq<turn.rows[21].speedSq)
assert(pilot.buildPlan(surface,0,55,1,.9,nil,nil,nil,nil,1).rows[21].speedSq==turn.rows[21].speedSq,
  'clean air uses the original speed envelope')
local wet=pilot.buildPlan(surface,0,55,.8,.9)
assert(turn.rows[1].speedSq<straight.rows[1].speedSq)
assert(wet.rows[21].ceiling<turn.rows[21].ceiling)
assert(turn.rows[29].ceiling<straight.rows[29].ceiling)
assert(turn.rows[18].speedSq>turn.rows[21].speedSq)
assert(turn.rows[18].limit>=21)
local extraBrakeReserve=pilot.buildPlan(surface,0,55,1,.9,nil,{{25,105,.10}})
assert(extraBrakeReserve.rows[16].speedSq<turn.rows[16].speedSq,'reserve more force by easing the planned approach')
assert(extraBrakeReserve.rows[21].ceiling==turn.rows[21].ceiling,'preserve the available lateral ceiling')
assert(extraBrakeReserve.rows[29].speedSq==turn.rows[29].speedSq,'leave downstream braking outside the window unchanged')
assert(extraBrakeReserve.rows[6].brakeReserveReduction==0 and extraBrakeReserve.rows[14].brakeReserveReduction==.10)
clearance=.15
local narrowApproach=pilot.buildPlan(surface,0,55,1,.9)
clearance=3
assert(turn.rows[11].speedSq>narrowApproach.rows[11].speedSq,
  'support and road room let the car brake harder on the approach')
assert(turn.rows[21].ceiling==narrowApproach.rows[21].ceiling,'retain the tight corner limit')
lateralCurve=.008
local wideBend=pilot.buildPlan(surface,0,55,1,.9)
local curveRow=wideBend.rows[23]
local _,normal,lateral,grip=surface.forceBudget((curveRow.ceiling/.985)^2,curveRow)
assert(math.abs(lateral)>1.04*grip*normal and math.abs(lateral)<=1.06*grip*normal,
  'use part of the lateral reserve on a wide and settled bend')
local coldBend=pilot.buildPlan(surface,0,55,.80,.9)
curveRow=coldBend.rows[23]
_,normal,lateral,grip=surface.forceBudget((curveRow.ceiling/.985)^2,curveRow)
assert(math.abs(lateral)<=grip*normal,'keep the lateral reserve when measured grip is low')
clearance=.4
local narrowBend=pilot.buildPlan(surface,0,55,1,.9)
assert(wideBend.rows[23].ceiling>1.02*narrowBend.rows[23].ceiling,'carry more speed on the supported steady arc')
assert(wideBend.rows[21].ceiling==narrowBend.rows[21].ceiling,'preserve the speed margin at a sudden turn-in')
assert(wideBend.rows[29].ceiling==narrowBend.rows[29].ceiling,'preserve the crest speed limit')
clearance=3
local referenceDriver=pilot.driverProfiles.reference
assert(pilot.buildPlan(surface,0,55,1,.9,nil,nil,nil,nil,nil,referenceDriver).rows[23].ceiling
  ==wideBend.rows[23].ceiling, 'the reference driver preserves the calibrated envelope')
lateralCurve=.006
local conservative=pilot.buildPlan(surface,0,55,1,.9,nil,nil,nil,nil,nil,pilot.driverProfiles['fast-corner-reserve'])
local standard=pilot.buildPlan(surface,0,55,1,.9)
assert(conservative.rows[23].ceiling<standard.rows[23].ceiling and conservative.rows[29].ceiling==standard.rows[29].ceiling,
  'the fast-corner profile preserves the crest limit and uses less tire force on loaded fast bends')
lateralCurve=.008
local shiftedHorizon=pilot.buildPlan(surface,110,55,1,.9)
assert(wideBend.rows[23].ceiling==shiftedHorizon.rows[1].ceiling,'keep the same limit as the horizon advances')
local riskWindows={{80,155,.04}}
local riskPlan=pilot.buildPlan(surface,0,55,1,.9,riskWindows)
assert(riskPlan.rows[17].gripReserve==.9,'keep the baseline reserve at a window edge')
assert(riskPlan.rows[18].gripReserve>.9 and riskPlan.rows[18].gripReserve<.912)
assert(math.abs(riskPlan.rows[23].gripReserve-.912)<1e-9)
assert(riskPlan.rows[23].ceiling>wideBend.rows[23].ceiling,'raise the forecast corner ceiling')
assert(riskPlan.rows[29].gripReserve==.9,'keep the crest reserve inside a risk window')
pilot.reset()
ego.pos.x=110
tires.normalLoad=9.81
local riskSample=pilot.step(surface,ego,.04,0,1,tires,nil,riskWindows,1.24)
assert(math.abs(riskSample.soloRisk-1.28)<1e-9 and riskSample.requestedRiskDelta==.04)
tires.normalLoad=5
local unloadedSample=pilot.step(surface,ego,.04,0,1,tires,nil,riskWindows,1.24)
assert(unloadedSample.soloRisk==1.24,'withdraw live Risk when the tires unload')
tires.normalLoad=9.81
local highRisk=pilot.step(surface,ego,.04,0,1,tires,nil,{{80,155,.76}},1.24)
assert(math.abs(highRisk.soloRiskRequested-2.0)<1e-9,'record the absolute Risk request')
assert(math.abs(highRisk.gripReserve-.99)<1e-9 and highRisk.target>riskSample.target,
  'higher Risk uses the available grip without exceeding the tire budget')
ego.pos.x,tires.normalLoad=0,nil
assert(pilot.steeringInput(calibration.points,.28)==-.5)
assert(pilot.steeringInput(calibration.points,-.275)==.5)
local fast,fastEdge=pilot.steeringAuthority(2.66,67,17)
local hairpin,hairpinEdge=pilot.steeringAuthority(2.66,22,17)
assert(fast<.04 and fastEdge<.005 and hairpin>2*fast and hairpinEdge>fastEdge)


local t,b=pilot.longitudinalDecision(40^2,41^2,8,5,1)
assert(t==1 and b==0,'keep full power below the impending speed profile')
t,b=pilot.longitudinalDecision(40^2,40^2-12,8,5,1)
assert(math.abs(t-.05)<1e-6 and b==0,'use the remaining drive even when speed needs to fall')
t,b=pilot.longitudinalDecision(40^2,40^2-16,8,5,1)
assert(t==0 and b==0,'lift when coast reaches the limit exactly')
t,b=pilot.longitudinalDecision(40^2,40^2-48,8,5,1)
assert(t==0 and math.abs(b-2)<1e-6,'brake only for the remaining work')
t,b=pilot.longitudinalDecision(40^2,40^2-24,8,5,1,.15)
assert(t==0 and b==0,'coast through a small preview error when permitted')
t,b=pilot.longitudinalDecision(40^2,40^2-24,8,5,1)
assert(t==0 and math.abs(b-.5)<1e-6,'apply the small brake request when tolerance is disabled')
t,b=pilot.longitudinalDecision(40^2,40^2-48,8,5,1,.15)
assert(t==0 and math.abs(b-2)<1e-6,'tolerance does not reduce braking for a larger error')
t,b=pilot.longitudinalDecision(40^2,40^2,8,5,1)
assert(math.abs(t-.2)<1e-6 and b==0,'hold steady engine power on an established speed ceiling')
t,b=pilot.longitudinalDecision(40^2,41^2,8,0,1)
assert(t==0 and b==0,'coast when no drive force is available')

lateralCurve,verticalCurve=0,0
pilot.reset()
ego.speed,ego.vel.x=0,0
local launch=pilot.step(surface,ego,.04,0,1,tires)
assert(launch.throttle==1 and launch.brake==0,'launch at full power with loaded tires and a clear straight')
ego.speed,ego.vel.x=55,55
local power=pilot.step(surface,ego,.04,0,1,tires)
assert(power.throttle==1 and power.brake==0)
local calmYaw=pilot.step(surface,ego,.04,.12,1,tires)
assert(calmYaw.transientYawDamping==0,'allow small yaw corrections')
local excessYaw=pilot.step(surface,ego,.04,.52,1,tires)
assert(excessYaw.transientYawDamping>.04 and excessYaw.steering>calmYaw.steering,
  'counter an unexpected yaw spike before body slip grows')
ego.vel.y=3
local unwindingYaw=pilot.step(surface,ego,.04,.52,1,tires)
assert(unwindingYaw.transientYawDamping==0,'avoid extra damping when yaw is already unwinding slip')
ego.vel.y=0
ego.pos.x=35
tires.normalLoad=13
local yawWindows={{5,65,.08}}
local earlyYaw=pilot.step(surface,ego,.04,.36,1,tires,nil,nil,nil,nil,nil,yawWindows)
assert(earlyYaw.yawDampingExtra>.02,'damp excess rotation before significant slip')
local ordinaryYaw=pilot.step(surface,ego,.04,.08,1,tires,nil,nil,nil,nil,nil,yawWindows)
assert(ordinaryYaw.yawDampingExtra==0,'allow expected rotation and small corrections')
ego.vel.y=3
local returningYaw=pilot.step(surface,ego,.04,.36,1,tires,nil,nil,nil,nil,nil,yawWindows)
assert(returningYaw.yawDampingExtra==0,'avoid damping rotation that is unwinding slip')
ego.pos.x,ego.vel.y,tires.normalLoad=0,0,nil
pilot.reset()
pilot.brake=.3
local pressureOn=pilot.step(surface,ego,.04,0,1,tires)
assert(pressureOn.brakePreviewDistanceM<power.brakePreviewDistanceM-2,
  'established pressure needs less brake application preview')
pilot.brake=.3
ego.vel.y=4
local unsettled=pilot.step(surface,ego,.04,0,1,tires)
assert(unsettled.brakePreviewDistanceM==power.brakePreviewDistanceM,'keep the full preview when unsettled')
ego.vel.y=0
pilot.reset()
lateralCurve=.018
ego.pos.x,ego.speed,ego.vel.x=40,40,40
tires.normalLoad=13
local approach=pilot.step(surface,ego,.04,0,1,tires)
pilot.reset()
local earlyDriver=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,nil,
  pilot.driverProfiles['earlier-braking'])
assert(earlyDriver.driverBrakePreviewExtraSeconds==.010 and earlyDriver.brakePreviewDistanceM>approach.brakePreviewDistanceM,
  'the braking profile advances the preview on a slower corner approach')
pilot.reset()
local brakeLeadWindows={{10,75,.035}}
local lateApproach=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,brakeLeadWindows)
assert(lateApproach.brakeLeadReductionSeconds>.03 and lateApproach.brakePreviewDistanceM<approach.brakePreviewDistanceM,
  'shorten the application lead on a supported approach with braking room')
ego.vel.y=3
local unsettledApproach=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,brakeLeadWindows)
assert(unsettledApproach.brakeLeadReductionSeconds==0,'withdraw the change during lateral slip')
ego.vel.y,tires.normalLoad=0,nil
local noMeasuredSupport=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,brakeLeadWindows)
assert(noMeasuredSupport.brakeLeadReductionSeconds==0,'require measured load')

lateralCurve=.003
ego.pos.x,ego.speed,ego.vel.x=127,45,45
pilot.reset()
local normalExit=pilot.step(surface,ego,.04,.135,1,tires)
pilot.reset()
local gentleExit=pilot.step(surface,ego,.04,.135,1,tires,nil,nil,nil,nil,nil,nil,nil,nil,
  pilot.driverProfiles['gentler-exit'])
assert(gentleExit.driverExitThrottleCap==.974 and gentleExit.throttle<normalExit.throttle,
  'the gentler driver uses less throttle in a loaded corner exit')
lateralCurve=0
ego.pos.x,ego.speed,ego.vel.x=0,55,55
pilot.reset()
ego.pos.y=.65
local correct=pilot.step(surface,ego,.04,0,1,tires)
assert(correct.steering>0,'left cross-track displacement calls for right correction')
tires.driveSlip=.25
assert(pilot.step(surface,ego,.04,0,1,tires).throttle<.1)
tires.driveSlip=.02
ego.pos.y=2.65;ego.vel.y=.7
local recovery=pilot.step(surface,ego,.04,0,1,tires)
assert(recovery.projectedEdgeMargin<0 and recovery.recoveringEdgeMargin>.15 and recovery.steering>0)
assert(recovery.throttle==1 and recovery.brake==0 and recovery.edgeBrake==0,'steer back at full power when recovery fits')
ego.pos.y=2.65;ego.vel.y=2.5
local edge=pilot.step(surface,ego,.04,0,1,tires)
assert(edge.steering>0 and edge.throttle==0 and edge.brake>0,'outward edge approach is constrained before departure')
local dampingWindows={{5,65,.32}}
ego.pos.x=35
pilot.reset()
local damped=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,dampingWindows)
assert(damped.lateralDampingExtra>.30,'add damping only where outward drift threatens clearance')
ego.vel.y=-2.5
local returning=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,dampingWindows)
assert(returning.lateralDampingExtra==0,'release the extra damping while the car returns inward')
ego.pos.x=0
pilot.reset()
ego.vel.y=6
local sliding=pilot.step(surface,ego,.04,0,1,tires)
assert(sliding.edgeBrake>.2 and sliding.brake<sliding.edgeBrake*.75 and sliding.throttle==0,
  'release brake pressure to recover lateral grip during an outward slide')
ego.vel.y=0
local reference=surface.sampleAtStation(0)
local sampleAtStation=surface.sampleAtStation
surface.sampleAtStation=function(s)
  local row=sampleAtStation(s)
  if s>=10 then row.low=-1;row.high=1 end
  return row
end
local current,prediction,side,deficit=pilot.previewCorridor(surface,reference,-.75,-1,30)
assert(current>2 and prediction<0 and side==-1 and deficit<0,'preview the narrower downstream corridor')
local _,_,_,_,recoverable=pilot.previewCorridor(surface,reference,-.75,-1,30,10)
assert(recoverable>0,'credit a feasible correction before braking for a narrowing corridor')
local _,_,_,_,unrecoverable=pilot.previewCorridor(surface,reference,-.75,-3,30,2)
assert(unrecoverable<-.2,'retain protection when the available correction cannot recover the margin')

surface.sampleAtStation=sampleAtStation
ego.pos.y=6
assert(pilot.step(surface,ego,.04,0,1,tires).reason=='outside_tracking_envelope')
ego.pos=vector(999,0,0)
pilot.reset()
assert(pilot.step(surface,ego,.04,0,1,tires).station==999)
ego.pos.x=1
assert(pilot.step(surface,ego,.04,0,1,tires).station==1)

-- Battle inputs are optional and only alter the line when supplied.
ego.pos=vector(0,0,0)
ego.pos.y,ego.vel.y=0,0
ego.speed,ego.vel.x=55,55
pilot.reset()
local clearLine=pilot.step(surface,ego,.04,0,1,tires)
pilot.reset()
local offsetLine=pilot.step(surface,ego,.04,0,1,tires,
  nil,nil,nil,nil,nil,nil,nil,{offsetM=1.2})
assert(offsetLine.lineOffsetM==1.2,'report the requested battle line offset')
assert(offsetLine.steering<clearLine.steering,'battle offset steers toward the requested side')
pilot.reset()
local capped=pilot.step(surface,ego,.04,0,1,tires,
  nil,nil,nil,nil,nil,nil,nil,{speedCap=25})
assert(capped.battleSpeedCap==25,'report the battle speed cap')
assert(capped.throttle<=clearLine.throttle and capped.brake>=clearLine.brake,
  'the battle cap cannot add drive beyond the clear-air line')
ego.speed,ego.vel.x=0,0
pilot.reset()
local held=pilot.step(surface,ego,.05,0,1,tires,
  nil,nil,nil,nil,nil,nil,nil,{speedCap=0})
assert(held.reason=='battle_stop_hold' and held.target==0 and held.throttle==0 and held.brake>=.4)
local restarted
for _=1,10 do restarted=pilot.step(surface,ego,.05,0,1,tires) end
assert(restarted.throttle>0 and restarted.brake==0)
local followEstimate=pilot.compareAtStation(surface,0,40,5,1,nil,{leadSpeedMps=5,gapM=3.4,desiredGapM=3.4})
local roomierFollow=pilot.compareAtStation(surface,0,40,5,1,nil,{leadSpeedMps=5,gapM=3.4,desiredGapM=5})
local clearEstimate=pilot.compareAtStation(surface,0,40,20,1,nil)
assert(math.abs(followEstimate.exitSpeedMps-5)<1e-8 and math.abs(followEstimate.seconds-8)<1e-8)
assert(roomierFollow.seconds>followEstimate.seconds,'predict the gap requested by the live following constraint')
assert(clearEstimate.exitSpeedMps>followEstimate.exitSpeedMps and clearEstimate.seconds<followEstimate.seconds)

lateralCurve=.018
ego.pos,ego.speed,ego.vel=vector(45,0,0),40,vector(40,2.75,0)
pilot.reset()
local soloApproach=pilot.step(surface,ego,.04,0,1,tires)
local traffic={followingVehicleId=9,speedCap=60}
pilot.reset()
local slidingFollower=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,traffic)
assert(soloApproach.throttle==1 and slidingFollower.throttle<.05 and slidingFollower.brake==0,
  'lift through the traffic-induced slide without adding brake')
ego.vel.y=0
local settledFollower=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,traffic)
assert(settledFollower.throttle==1 and settledFollower.brake==0,'return full power when the follower settles')

pilot.reset()
lateralCurve=0
local emergencyTraffic={trafficLine='follow',brakeDemandMps2=7}
local trafficBrake=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,emergencyTraffic)
assert(trafficBrake.brake>0 and trafficBrake.throttle==0)
ego.vel.y=3
local recovery
for _=1,8 do
  recovery=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,{trafficLine='follow'})
end
assert(recovery.brake==0 and recovery.throttle==0 and recovery.trafficRecoveryThrottleLimit==0,
  'hold power while the car is still rotating after the emergency demand clears')
ego.vel.y=0
local recovered=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,{trafficLine='follow'})
assert(recovered.throttle>0 and recovered.brake==0)

local paths=require('gt3/raceSoloBattlePath')
local laneChange=paths.build(surface,surface.sampleAtStation(200),0,2,0,20,15)
local distance=laneChange.transition*.5
ego.pos=vector(200+distance,paths.offsetAt(laneChange,distance),0)
ego.speed,ego.vel=20,vector(20,1,0)
pilot.reset()
local changing=pilot.step(surface,ego,.04,0,1,tires,
  nil,nil,nil,nil,nil,nil,nil,{path=laneChange})
assert(changing.plannedLateralVelocityMps>1,'the steering damper receives planned lane-change motion')
""")
print("PASS shared trajectory, combined brake solve, grip/crest ceilings, steering sign, traction and finish wrap")
