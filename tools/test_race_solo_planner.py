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
local fasterStraight=pilot.buildPlan(surface,0,55,1,1.04)
assert(fasterStraight.rows[1].ceiling>84.7,
  'the faster race setting leaves additional speed headroom on a verified straight')
local function within(a,b,eps) return math.abs(a-b)<(eps or 1e-9) end
local keepoutSurface=setmetatable({},{__index=surface})
function keepoutSurface.sampleAtStation(station)
  return {s=station,tangent={1,0,0},lateral={0,1,0},up={0,0,1},
    preferred={station,0,0},center={station,0,0},left={0,1,0},high=8,low=-8,kL=0,kN=0}
end
local keepoutFast=pilot.buildPlan(keepoutSurface,1500,55,1,1.04)
local keepoutBase=pilot.buildPlan(keepoutSurface,1500,55,1,.9)
assert(within(keepoutFast.rows[1].ceiling,keepoutBase.rows[1].ceiling),
  'a keepout corner keeps the un-boosted ceiling')
local openFast=pilot.buildPlan(keepoutSurface,3000,55,1,1.04)
assert(openFast.rows[1].ceiling>keepoutFast.rows[1].ceiling,
  'the corner-pace extra still applies away from a keepout')
-- braking() spends .025*attackPace of extra reserve and the backward pass adds
-- .30*qualifyingPace of entry blend. Both must be zero inside a keepout.
local gated=pilot.buildPlan(keepoutSurface,1400,55,1,1.04)
assert(gated.rows[1].attackPace==0 and gated.rows[1].qualifyingPace==0,
  'a keepout removes the braking and entry bonuses')
assert(within(gated.rows[1].gripReserve,.90) and within(gated.rows[1].baseReserve,.90),
  'a keepout keeps the plain grip reserve')
assert(openFast.rows[1].attackPace>0 and openFast.rows[1].qualifyingPace>0,
  'the braking and entry bonuses still apply away from a keepout')
assert(straight.rows[2].reachableSq>straight.rows[1].reachableSq and straight.rows[2].reachableSq<straight.rows[2].speedSq)
lateralCurve=.027
verticalCurve=-.01
local turn=pilot.buildPlan(surface,0,55,1,.9)
local attackTurn=pilot.buildPlan(surface,0,55,1,.97)
local fasterTurn=pilot.buildPlan(surface,0,55,1,1.04)
assert(attackTurn.rows[23].ceiling>turn.rows[23].ceiling*1.04,
  'reduce the corner speed margin on a supported tight bend')
assert(attackTurn.rows[29].ceiling==turn.rows[29].ceiling,
  'keep the minimum normal load limit at the crest')
assert(fasterTurn.rows[23].ceiling==attackTurn.rows[23].ceiling
  and fasterTurn.rows[29].ceiling==attackTurn.rows[29].ceiling,
  'keep the previous pace ceiling in very tight turns and at crests')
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
local fastBend=pilot.buildPlan(surface,0,55,1,1.04)
assert(fastBend.rows[23].ceiling>pilot.buildPlan(surface,0,55,1,.97).rows[23].ceiling*1.035,
  'raise the ceiling further on a supported faster bend')
local curveRow=wideBend.rows[23]
local _,normal,lateral,grip=surface.forceBudget((curveRow.ceiling/.995)^2,curveRow)
assert(math.abs(lateral)>1.04*grip*normal and math.abs(lateral)<=1.06*grip*normal,
  'use part of the lateral reserve on a wide and settled bend')
assert(curveRow.ceiling>.985*math.sqrt((1.06*grip*normal)/curveRow.kL),
  'spend less speed margin in the supported middle of a corner')
local battlePath=require('gt3/raceSoloBattlePath')
local settledPath=battlePath.build(surface,surface.sampleAtStation(60),0,.60,0,25,2)
settledPath.gripLimited=true
local settledPlan=pilot.buildPlan(surface,100,45,1,.9,nil,nil,settledPath)
assert(settledPlan.rows[3].ceiling>=wideBend.rows[23].ceiling*.99,
  'a settled lane can use the grip available on its own line')
local coldBend=pilot.buildPlan(surface,0,55,.80,.9)
curveRow=coldBend.rows[23]
_,normal,lateral,grip=surface.forceBudget((curveRow.ceiling/.985)^2,curveRow)
assert(math.abs(lateral)<=grip*normal,'keep the lateral reserve when measured grip is low')
local lowGrip=pilot.buildPlan(surface,0,55,.70,.9)
local lowGripAttack=pilot.buildPlan(surface,0,55,.70,.97)
assert(lowGripAttack.rows[23].ceiling==lowGrip.rows[23].ceiling,
  'higher race pace does not spend the extra tire budget in low grip')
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
pilot.reset()
local usual=pilot.step(surface,ego,.04,0,1,tires)
local protected=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,nil,nil,.84)
assert(protected.gripReserve==.84 and protected.target<usual.target,
  'the pack grip margin must update the cached horizon and ease the corner approach')
ego.vel=vector(55,4,0)
pilot.reset()
local baselineSlip=pilot.step(surface,ego,.04,0,1,tires)
pilot.reset()
local packSlip=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,nil,nil,.84)
assert(baselineSlip.slideWeight==0 and packSlip.slideWeight>0,'the pack controller responds earlier to growing slip')
-- Clipping countersteer at 5 degrees spun the car through the banked Karussell:
-- 18 degrees of slip has to be answered with roughly 18 degrees of wheel.
ego.vel=vector(40,8,0)
pilot.reset()
local slid
for i=1,10 do slid=pilot.step(surface,ego,.04,0,1,tires) end
assert(slid.slideWeight>.5,'the growing slide is recognised')
assert(slid.steeringLimit>=.2,'countersteer authority follows the size of the slide')
assert(slid.steering<-.1,'the wheel actually counters a right-hand slide')
ego.vel=vector(55,0,0)
pilot.reset()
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
-- The edge response arms on the forecast body margin the car still has, not
-- on the deficit that only turns negative once 0.65 m of it is spent, and its
-- brake starts while the margin is still closing instead of after it is gone.
lateralCurve=0
ego.pos.x=0
ego.speed,ego.vel.x=50,50
ego.pos.y,ego.vel.y=1.20,1.60
pilot.reset()
local closingEdge=pilot.step(surface,ego,.04,0,1,tires)
assert(closingEdge.edgeDeficit>0 and closingEdge.projectedEdgeMargin<.95
  and closingEdge.edgeClosingMarginM>.5 and closingEdge.edgeArmed,
  'outward drift arms the edge response while the body still has margin')
assert(closingEdge.edgeBrake==0,
  'a closing forecast alone must not brake a car that still has road in hand')
ego.pos.y,ego.vel.y=1.20,0
pilot.reset()
local parkedEdge=pilot.step(surface,ego,.04,0,1,tires)
assert(parkedEdge.edgeDeficit>0 and not parkedEdge.edgeArmed,
  'a car standing close to the edge is not braked for geometry alone')
ego.speed,ego.vel.x=55,55
ego.pos.y,ego.vel.y=2.40,2.0
pilot.reset()
local armedEdgeBrake
for _=1,4 do armedEdgeBrake=pilot.step(surface,ego,.04,0,1,tires) end
assert(armedEdgeBrake.edgeMargin<.95 and armedEdgeBrake.edgeArmed and armedEdgeBrake.edgeBrake==0,
  'arming the edge response must not add pedal while the correction still recovers')
ego.pos.y,ego.vel.y=2.40,2.5
pilot.reset()
local spentEdgeBrake
for _=1,4 do spentEdgeBrake=pilot.step(surface,ego,.04,0,1,tires) end
assert(spentEdgeBrake.edgeArmed and spentEdgeBrake.edgeBrake>0 and spentEdgeBrake.brake>0,
  'the edge brake still starts once the corrected path runs past the edge')
ego.pos.y,ego.vel.y=0,0
ego.speed,ego.vel.x=55,55
lateralCurve=0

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
-- Wide but still pointing down the road and still gripping: keep the normal
-- controller. Handing this car the recovery branch at the Karussell (110 km/h,
-- 3.6 degrees of slip) gave it opposite lock and 0.65 brake, unloading the rear
-- into a 65-degree spin in 20261204T194901Z_1654706.
ego.pos.y=6
local wide=pilot.step(surface,ego,.04,0,1,tires)
assert(wide.reason~='outside_tracking_envelope','a wide but gripping car stays on the normal controller')
-- A car that has actually lost control still gets caught, and the catch eases
-- the pedal at speed instead of unloading the rear further.
ego.speed,ego.vel.x,ego.vel.y=55,55,40
pilot.reset()
local outside=pilot.step(surface,ego,.04,0,1,tires)
assert(outside.reason=='outside_tracking_envelope')
-- The recovery command must still point the car: zeroing the wheel there spun
-- every 30-degree slide to 86 degrees in 20261204T174313Z_3709767.
assert(outside.recoverySteering,'the tracking-envelope fallback keeps steering authority')
assert(outside.brake>0 and outside.brake<=.35,'the fallback eases the brake at speed instead of unloading the rear')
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
local gapControl={speedCap=51,followingGap=15}
pilot.reset()
local shortResponse=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,gapControl)
gapControl.trafficPaceSource='following_gap'
pilot.reset()
local smoothResponse=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,gapControl)
assert(smoothResponse.speedBrakeDemandMps2<shortResponse.speedBrakeDemandMps2,
  'normal gaps can close smoothly before requesting strong braking')
gapControl.brakeDemandMps2=9
pilot.reset()
local emergencyResponse=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,gapControl)
assert(emergencyResponse.speedBrakeDemandMps2==9,
  'apply the emergency demand without making the ordinary gap correction an emergency too')
gapControl.brakeDemandMps2,gapControl.speedCap=nil,55
local released
for _=1,6 do
  released=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,gapControl)
end
assert(released.brake==0,'release the brakes once both the collision demand and the pace error clear')
pilot.reset()
pilot.brake=.12
local coastToPass={speedCap=53.9,followingGap=7.5,followingLeadSpeedMps=54.8,trafficPaceSource='following_gap'}
local readyToPullOut=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,coastToPass)
assert(readyToPullOut.brake==0 and readyToPullOut.speedBrakeDemandMps2==0,
  'release ordinary braking for a small pace error when the closing gap still has room')
lateralCurve=.027
pilot.reset()
local cornerResponse=pilot.step(surface,ego,.04,0,1,tires)
gapControl.brakeDemandMps2,gapControl.speedCap=nil,cornerResponse.target-2
pilot.reset()
local followingIntoCorner=pilot.step(surface,ego,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,gapControl)
assert(cornerResponse.speedBrakeDemandMps2>0 and
  followingIntoCorner.speedBrakeDemandMps2>=cornerResponse.speedBrakeDemandMps2,
  'following smoothly preserves the independent corner braking demand')
lateralCurve=0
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

-- Run the battle and pedal planners together. The fixture tracks the chosen
-- lateral path exactly and integrates the commanded pedals longitudinally.
local battle=require('gt3/raceSoloBattle')
surface.profile.lengthM=4000
local sample=surface.sampleAtStation
function surface.sampleAtStation(s)
  local row=sample(s)
  row.s=s%4000
  row.center[1],row.preferred[1]=row.s,row.s
  row.roadLow,row.roadHigh=row.low,row.high
  return row
end
function surface.project(pos) return surface.sampleAtStation(pos.x) end
lateralCurve,verticalCurve,clearance=0,0,5
local follower={id=1,pos=vector(300,0,0),dirVec=vector(1,0,0),rightVec=vector(0,1,0),
  length=4.5,width=2,speed=45,vel=vector(45,0,0)}
local leader={id=2,pos=vector(324,0,0),dirVec=vector(1,0,0),length=4.5,width=2,vel=vector(45,0,0)}
local options={gt3SoloBattlePathEnabled=true,gt3SoloBattleJointEnabled=true}
local command,passed,merging,merged
local positioning=battle.update(surface,follower,{leader},options,.04,10,
  {condition=1,clearAirPaceMps=62,usableDriveMps2=3,passPreviewDistanceM=0})
assert(positioning.passPhase=='positioning' and math.abs(positioning.path.target)>=1.4
  and positioning.followingVehicleId==leader.id and positioning.speedCap,
  'prepare a separate lane without releasing the leader cap before the pass is checked')
pilot.reset()
battle.reset()
for i=1,320 do
  leader.snapshotTime=i*.04
  local result=battle.update(surface,follower,{leader},options,.04,10,command)
  command=pilot.step(surface,follower,.04,0,1,tires,nil,nil,nil,nil,nil,nil,nil,result)
  local progress=follower.pos.x-leader.pos.x
  if result.passPhase=='pass' and progress>7 then passed=true end
  if passed and result.passPhase=='merge' then merging=true end
  if merging and not result.path and math.abs(follower.pos.y)<.25 then merged=true;break end
  assert(math.abs(progress)>=5 or math.abs(follower.pos.y)>=2.25,
    'keep lateral clearance throughout overlap')
  follower.speed=math.max(0,follower.speed+(command.throttle*3-command.brake*10-.18)*.04)
  follower.pos.x=follower.pos.x+follower.speed*.04
  local offset=result.path and battlePath.offsetAt(result.path,battlePath.advance(result.path,follower.pos.x)) or result.offsetM
  follower.vel.x,follower.vel.y=follower.speed,(offset-follower.pos.y)/.04
  follower.pos.y=offset
  leader.pos.x=leader.pos.x+leader.vel.x*.04
end
assert(passed and merged,'accelerate from matched pace, complete the pass and merge')

lateralCurve,verticalCurve,clearance=.012,0,5
tires.normalLoad=13
ego.length,ego.width=4.5,2
local function fastApproach(station,speed,traffic)
  pilot.reset()
  ego.pos,ego.speed,ego.vel=vector(station,0,0),speed,vector(speed,0,0)
  return pilot.step(surface,ego,.04,0,.97,tires,nil,nil,nil,nil,nil,nil,nil,traffic,nil,1.04)
end
local flat=fastApproach(10,36.4)
assert(flat.throttle>.98 and flat.brake==0,'stay flat when the next bend accepts full power')
local lift=fastApproach(56,35.6)
assert(lift.coastingThroughCorner and lift.throttle>.70 and lift.throttle<1 and lift.brake==0,
  'lift slightly for the bend when the projected coasting speed fits')
local distantCar=fastApproach(56,35.6,{followingVehicleId=9,speedCap=60,
  followingGap=82,trafficPaceSource='following_gap',trafficLine='follow'})
assert(distantCar.coastingThroughCorner and distantCar.brake==0 and distantCar.throttle==lift.throttle,
  'a nonbinding follow cap must preserve the same lift as clear air')
local overspeed=fastApproach(96,55)
assert(not overspeed.coastingThroughCorner and overspeed.brake>0,
  'brake when the car cannot coast down to the corner speed in time')
local hazard=fastApproach(50,36.4,{speedCap=28,brakeDemandMps2=8,trafficLine='follow'})
assert(hazard.brake>0 and hazard.trafficBrakeSource=='emergency',
  'flat or lift planning never replaces emergency braking')
assert(pilot.warmupSpeed({speed=33,delay=1.1,elapsed=1})==0)
assert(pilot.warmupSpeed({speed=33,delay=1.1,elapsed=1.1})==16)
assert(pilot.warmupSpeed({speed=33,delay=1.1,elapsed=20})==33)

-- A wide, progressively loaded approach followed by a sustained bend.
local function smoothApproach(station)
  local row=sample(station)
  row.s=station%surface.profile.lengthM
  row.center[1],row.preferred[1]=row.s,row.s
  row.kL=row.s<240 and math.min(.019,math.max(0,(row.s-100)*.00025)) or 0
  row.kN=0
  row.junction=false
  return row
end
surface.sampleAtStation=smoothApproach
function surface.forceBudget(v2,row)
  local normal=math.min(row.measuredNormalLoad or math.huge,9.80665+v2*(.0024*(row.aeroScale or 1)+row.kN))
  local side=v2*row.kL
  local mu=1.45*row.conditionScale*row.gripReserve
  return math.sqrt(math.max(0,(mu*math.max(0,normal))^2-side^2)),normal,side,mu
end
tires.normalLoad=19
local function approachPlan(profile,condition,support,path)
  return pilot.buildPlan(surface,0,55,condition,.90,nil,nil,path,nil,nil,nil,profile,support)
end
local function approachPedal(profile,position,speed,pressure,traffic,slip,condition)
  pilot.reset()
  pilot.brake=pressure or 0
  ego.pos,ego.speed,ego.vel=vector(position,0,0),speed,vector(speed,slip or 0,0)
  return pilot.step(surface,ego,.04,0,condition or 1,tires,nil,nil,nil,nil,nil,nil,nil,traffic,nil,.9,profile)
end
local function same(actual,expected)
  for key,value in pairs(expected) do assert(actual[key]==value,'stable command changed: '..key) end
  for key,value in pairs(actual) do assert(expected[key]==value,'stable command added: '..key) end
end
local emergency={trafficLine='follow',speedCap=25,brakeDemandMps2=8}
local stableCases={{45,72},{160,30.2},{160,42},{160,30.2,.3,emergency},
  {40,35,.8},{40,35,0,nil,4},{40,35,0,nil,24},{45,72,0,nil,0,.80}}
stableTrace={}
for _,scenario in ipairs(stableCases) do
  local default=approachPedal(nil,unpack(scenario,1,6))
  same(approachPedal('stable',unpack(scenario,1,6)),default)
  stableTrace[#stableTrace+1]=default
end
-- Past roughly eight degrees of body slip the car is rotating, not slowing:
-- the first reference attempt held 0.66 brake through a -10.5 degree slide at
-- 182 km/h and left the road 8.5 m off its line. The pedal has to bleed there.
local settledPedal=approachPedal(nil,160,55,.6)
local slidingPedal=approachPedal(nil,160,55,.6,nil,9)
local deepSlidePedal=approachPedal(nil,160,55,.6,nil,12)
assert(settledPedal.slipBleed==nil and settledPedal.brake>=.6,
  'a settled car keeps the brake it asked for')
assert(slidingPedal.slipBleed and slidingPedal.slipBleed>.4
  and slidingPedal.brake<settledPedal.brake,
  'body slip past eight degrees bleeds the pedal instead of adding pressure')
assert(deepSlidePedal.slipBleed==1 and deepSlidePedal.brake<slidingPedal.brake,
  'past ten degrees the pressure is released')
-- That bleed used to swallow the edge response as well: from 7,006 to 7,010 m
-- in 20261207T174242Z the pedal sat at 0.00 while edgeBrake asked 0.28 with the
-- body 4.5 m outside the road. The bleed may only remove the speed demand.
pilot.reset()
ego.pos,ego.speed,ego.vel=vector(160,2.40,0),55,vector(55,12,0)
local edgeFromSlide
for _=1,6 do edgeFromSlide=pilot.step(surface,ego,.04,0,1,tires) end
assert(edgeFromSlide.slipBleed==1 and edgeFromSlide.edgeBrake>.2,
  'a deep outward slide still asks the edge response for pressure')
assert(edgeFromSlide.edgeRequest and edgeFromSlide.edgeRequest>0
  and edgeFromSlide.brake>=edgeFromSlide.edgeRequest*.9 and edgeFromSlide.brake>.02,
  'full slip bleed must not zero the edge brake')
local stable=approachPlan('stable',1,true)
for _,row in ipairs(stable.rows) do
  stableTrace[#stableTrace+1]={row.ceiling,row.speedSq,row.reachableSq,row.limit,row.gripReserve}
end

-- Attack-specific regressions.
do
  local attack=approachPlan('attack',1,true)
  assert(attack.rows[10].speedSq>stable.rows[10].speedSq,
    'speed-dependent braking makes a faster approach possible on a verified straight')
  assert((attack.rows[10].speedSq-attack.rows[11].speedSq)/10>16
    and (stable.rows[10].speedSq-stable.rows[11].speedSq)/10<=16,
    'retain measured braking above the former flat cap under sufficient load')
  assert(attack.rows[35].ceiling==stable.rows[35].ceiling,'leave the lateral ceiling unchanged')
  local function firstBrake(profile)
    for station=0,100 do
      if approachPedal(profile,station,70).brake>.015 then return station end
    end
  end
  assert(firstBrake('attack')>firstBrake('stable')+5,
    'the driver actually starts braking later on the same high-speed approach')
  assert(approachPlan('attack',1,false).rows[10].speedSq==stable.rows[10].speedSq,
    'withdraw the extra braking authority when live support drops')
  assert(approachPlan('attack',.80,true).rows[10].speedSq==approachPlan('stable',.80,true).rows[10].speedSq,
    'retain the brake reserve when the grip is low')
  tires.normalLoad=9.5
  local unsupported=approachPedal('attack',45,72)
  tires.normalLoad=10.05
  local partial=approachPedal('attack',45,72)
  tires.normalLoad=19
  local supported=approachPedal('attack',45,72)
  assert(not unsupported.attackSupport and partial.attackSupport>0 and partial.attackSupport<supported.attackSupport
    and unsupported.target<partial.target and partial.target<supported.target,
    'spend only the extra braking force supported by the measured load')
  local tactical=paths.build(surface,surface.sampleAtStation(0),0,.60,0,55,2)
  assert(approachPlan('attack',1,true,tactical).rows[10].speedSq==approachPlan('stable',1,true,tactical).rows[10].speedSq,
    'keep maneuver-path braking conservative with attack selected')
  function surface.sampleAtStation(station)
    local row=smoothApproach(station)
    row.junction=row.s==40
    if row.s==55 then row.kN=-.004 end
    if row.s==65 then row.low,row.high=-.25,.25 end
    return row
  end
  local guarded=approachPlan('attack',1,true)
  assert(not guarded.rows[10].attackBraking and not guarded.rows[11].attackBraking
    and not guarded.rows[14].attackBraking,'junction adjacency, crests and constricted road keep their guards')
  surface.sampleAtStation=smoothApproach
  local ordinary=approachPedal('stable',160,30.2)
  local lifted=approachPedal('attack',160,30.2)
  local late=approachPedal('attack',160,42)
  assert(ordinary.brake>0 and lifted.attackPreview and lifted.coastingThroughCorner
    and lifted.brake==0 and lifted.throttle==0,'coast for a small approach error with room to brake later')
  assert(late.brake>0 and late.throttle==0 and late.brakePreviewDistanceM>lifted.brakePreviewDistanceM,
    'increase the force response distance and brake when lifting no longer suffices')
  assert(approachPedal('attack',40,35,.8).brake<approachPedal('stable',40,35,.8).brake,
    'release residual pressure faster when the road demand clears')
  assert(approachPedal('attack',160,30.2,0,nil,3).attackSupport==false,
    'withdraw the attack schedule while the car is sliding')
  local collision=approachPedal('attack',160,30.2,.3,emergency)
  local stableCollision=approachPedal('stable',160,30.2,.3,emergency)
  assert(collision.reason=='battle_collision_brake' and collision.throttle==0
    and collision.brake==stableCollision.brake,'preserve emergency braking and pedal priority')

  local thermalLift=approachPedal('attack',160,28,0,nil,0,.89)
  local thermalStable=approachPedal('stable',160,28,0,nil,0,.89)
  assert(not thermalLift.attackSupport and thermalLift.attackLift and thermalLift.brake==0
    and thermalLift.throttle==0 and thermalStable.brake>0 and thermalLift.target==thermalStable.target,
    'use the lift ladder within the ordinary speed plan at typical race temperatures')
  local trailed=approachPedal('attack',161,26.5,0,nil,0,.89)
  assert(trailed.attackLift and trailed.brake==0 and trailed.throttle>0 and trailed.throttle<.1,
    'retain partial throttle only within the available coasting headroom')
  local thermalHardBrake=approachPedal('attack',160,42,0,nil,0,.89)
  local thermalCloseBrake=approachPedal('attack',168,29,0,nil,0,.89)
  assert(not thermalHardBrake.attackLift and thermalHardBrake.brake>0
    and not thermalCloseBrake.attackLift and thermalCloseBrake.brake>0,
    'keep braking when deceleration exceeds the lift band or the stopping distance runs out')
  assert(not approachPedal('attack',160,28,0,nil,0,.879).attackPreview,
    'grip below the lift confidence threshold uses the ordinary pedal decision')
  tires.normalLoad=nil
  assert(not approachPedal('attack',160,28,0,nil,0,.89).attackPreview,
    'measured load is required to waive braking')
  tires.normalLoad=9
  assert(not approachPedal('attack',160,28,0,nil,0,.89).attackPreview,
    'do not waive braking with a measured load below the support gate')
  tires.normalLoad=19
  assert(not approachPedal('attack',160,28,0,{raceFlag='yellow'},0,.89).attackPreview
    and not approachPedal('attack',160,28,0,{trafficLine='follow',speedCap=25},0,.89).attackPreview
    and not approachPedal('attack',160,28,.3,emergency,0,.89).attackPreview,
    'race flags, following caps and collision braking retain priority at lift-only confidence')
  function surface.sampleAtStation(station)
    local row=smoothApproach(station)
    row.junction=row.s==165
    return row
  end
  local restricted=approachPedal('attack',160,28,0,nil,0,.89)
  assert(not restricted.attackPreview and restricted.brake>0,
    'preserve braking through a restriction between the car and the limiting corner')
  surface.sampleAtStation=smoothApproach
end

-- Corner pace recovers reserve only with observed load and a verified path.
do
  local originalLength=surface.profile.lengthM
  surface.profile.lengthM=21000
  local function joinedBend(station)
    local row=smoothApproach(station)
    row.kL=.008
    return row
  end
  surface.sampleAtStation=joinedBend
  local function cornerPlan(station,profile)
    return pilot.buildPlan(surface,station,40,.89,.78,nil,nil,nil,nil,nil,nil,profile,false,true)
  end
  local base=cornerPlan(600,'stable').rows[1]
  local loaded=cornerPlan(600,'attack').rows[1]
  assert(base.cornerGripBonus==nil and loaded.cornerGripBonus>.04 and loaded.ceiling>base.ceiling*1.04)
  local _,normal,lateral=surface.forceBudget(loaded.ceiling^2,loaded)
  assert(math.abs(lateral)<=.99*normal*1.45*.89,'preserve at least 1% of measured-model force')
  for _,station in ipairs({1435,2685,11725,13845,16972}) do
    local ordinary=cornerPlan(station,'stable').rows[1]
    local protected=cornerPlan(station,'attack').rows[1]
    assert(protected.cornerGripBonus==nil and protected.ceiling==ordinary.ceiling)
  end
  for _,condition in ipairs({'junction','crest','edge'}) do
    surface.sampleAtStation=function(station)
      local row=joinedBend(station)
      if row.s==605 then
        if condition=='junction' then row.junction=true end
        if condition=='crest' then row.kN=-.003 end
        if condition=='edge' then row.low,row.high=-.30,.30 end
      end
      return row
    end
    assert(cornerPlan(600,'attack').rows[1].cornerGripBonus==nil,
      'adjacent '..condition..' must keep the original ceiling')
  end
  surface.sampleAtStation=joinedBend
  tires.normalLoad=19
  local ordinary=approachPedal('stable',600,38,0,nil,0,.89)
  local qualified=approachPedal('attack',600,38,0,nil,0,.89)
  assert(qualified.cornerGripBonus and qualified.target>ordinary.target,
    'observed/model load agreement unlocks the faster live target')
  assert(not approachPedal('attack',600,38,0,{mode='follow',followingVehicleId=2},0,.89).cornerGripBonus,
    'do not add clean-air pace to an active battle')
  assert(not approachPedal('attack',600,38,0,nil,2,.89).cornerGripBonus,
    'withdraw corner support when the car slides')
  assert(not approachPedal('attack',600,38,0,nil,0,.85).cornerGripBonus,
    'retain the ordinary reserve at low grip confidence')
  tires.normalLoad=10
  assert(not approachPedal('attack',600,38,0,nil,0,.89).cornerGripBonus,
    'model load unsupported by the wheels must not raise the ceiling')
  tires.normalLoad=19
  surface.sampleAtStation=smoothApproach
  surface.profile.lengthM=originalLength
end

-- The entry margin trims the descending preview while the existing plan
-- still has measured stopping room.
do
  local function pavedApproach(station)
    local row=smoothApproach(station)
    if row.s>=240 then row.kL=math.max(0,(320-row.s)*.019/80) end
    row.roadLow,row.roadHigh=-5,5
    return row
  end
  surface.sampleAtStation=pavedApproach
  local function brakeEntryPedal(station,speed,traffic,lateralVelocity,position,load,windows,profile,margin)
    pilot.reset()
    ego.pos=vector(station,position or 0,0)
    ego.vel=vector(speed,lateralVelocity or 0,0)
    ego.speed=speed
    tires.normalLoad=load or 30
    return pilot.step(surface,ego,.04,0,.92,tires,nil,nil,nil,windows,nil,nil,nil,traffic,nil,1.04,profile or 'attack',margin or .01)
  end
  local function onset(surfaceSample)
    surface.sampleAtStation=surfaceSample
    for station=0,100 do
      if brakeEntryPedal(station,70).brake>.015 then return station end
    end
  end
  local function noVerifiedPavement(station)
    local row=pavedApproach(station)
    row.roadLow,row.roadHigh=nil,nil
    return row
  end
  local ordinaryOnset=onset(noVerifiedPavement)
  local marginOnset=onset(pavedApproach)
  assert(marginOnset and ordinaryOnset and marginOnset>ordinaryOnset,
    'delay the actual brake onset on the same attack profile')
  local clear={mode='clear',trafficLine='clear'}
  local live=brakeEntryPedal(ordinaryOnset,70,clear)
  surface.sampleAtStation=noVerifiedPavement
  local untrimmed=brakeEntryPedal(ordinaryOnset,70,clear)
  surface.sampleAtStation=pavedApproach
  assert(live.brake<=.015 and live.throttle==0 and live.brakeEntryOverspeedFraction>0
    and live.brakeEntryOverspeedFraction<=.01+1e-12 and live.target==untrimmed.target
    and live.targetCeiling==untrimmed.targetCeiling and live.targetStation==untrimmed.targetStation,
    'late braking cannot spend more than the entry margin or alter the plan ceiling')
  assert(live.speedBrakeDemandMps2<untrimmed.speedBrakeDemandMps2
    and live.clearAirPaceMps==untrimmed.clearAirPaceMps,
    'reduce brake demand while preserving the pace estimate shared with the battle planner')
  local disabled=brakeEntryPedal(ordinaryOnset,70,clear,nil,nil,nil,nil,'attack',0)
  assert(disabled.brake==untrimmed.brake and disabled.throttle==untrimmed.throttle
    and disabled.target==untrimmed.target and not disabled.brakeEntryOverspeedFraction,
    'the WP4 profile uses the ordinary attack preview when overspeed is disabled')
  local beyondPlan=brakeEntryPedal(ordinaryOnset,75,clear)
  assert(beyondPlan.brake>.015 and not beyondPlan.brakeEntryOverspeedFraction,
    'keep ordinary braking when actual speed already exceeds the current plan')
  local path=paths.build(surface,pavedApproach(ordinaryOnset),0,.5,0,70,3)
  for _,command in ipairs({
    brakeEntryPedal(ordinaryOnset,70,nil,0,0,30,nil,'stable'),
    brakeEntryPedal(ordinaryOnset,70,{mode='clear',path=path}),
    brakeEntryPedal(ordinaryOnset,70,{mode='follow',trafficLine='follow',followingVehicleId=2,speedCap=65}),
    brakeEntryPedal(ordinaryOnset,70,{mode='clear',raceFlag='yellow'}),
    brakeEntryPedal(ordinaryOnset,70,nil,3),
    brakeEntryPedal(ordinaryOnset,70,nil,.5,4.8),
    brakeEntryPedal(ordinaryOnset,70,nil,0,0,9),
    brakeEntryPedal(ordinaryOnset,70,nil,0,0,30,{{ordinaryOnset-5,ordinaryOnset+5,.01}}),
  }) do assert(not command.brakeEntryOverspeedFraction,'a lost live guard restores the ordinary brake preview') end
  local emergency=brakeEntryPedal(ordinaryOnset,70,{mode='clear',brakeDemandMps2=15})
  assert(emergency.reason=='battle_collision_brake' and emergency.brake>.015
    and not emergency.brakeEntryOverspeedFraction)
  brakeEntryPedal(ordinaryOnset,70,clear)
  local resumedBrake=pilot.step(surface,ego,.04,0,.92,tires,nil,nil,nil,nil,nil,nil,nil,
    {mode='clear',raceFlag='yellow'},nil,1.04,'attack',.01)
  assert(not resumedBrake.brakeEntryOverspeedFraction and resumedBrake.brake>.015,
    'withdraw the entry margin on the next control step when an exclusion appears')
  local slide=brakeEntryPedal(ordinaryOnset,60,nil,40)
  assert(slide.reason=='outside_tracking_envelope' and not slide.brakeEntryOverspeedFraction)

  for _,restriction in ipairs({'junction','crest','banking','clearance','curvature'}) do
    surface.sampleAtStation=function(station)
      local row=pavedApproach(station)
      if row.s==math.floor(ordinaryOnset/5)*5+20 then
        if restriction=='junction' then row.junction=true end
        if restriction=='crest' then row.kN=-.0012 end
        if restriction=='banking' then row.lateral[3]=.05 end
        if restriction=='clearance' then row.low,row.high=-.34,.34 end
        if restriction=='curvature' then row.kL=.002 end
      end
      return row
    end
    assert(not brakeEntryPedal(ordinaryOnset,70).brakeEntryOverspeedFraction,
      'preserve braking into a '..restriction..' transient')
  end

  surface.profile.lengthM=21000
  surface.sampleAtStation=function(station)
    local row=pavedApproach(station-13700)
    row.s=station%surface.profile.lengthM
    row.center[1],row.preferred[1]=row.s,row.s
    return row
  end
  assert(not brakeEntryPedal(ordinaryOnset+13700,70).brakeEntryOverspeedFraction,
    'preserve the entire known Karussell braking approach')
end

-- A long, smoothly joined curve has a reachable exit-speed gain on the
-- wider road. The same controller retains the preferred line on a straight,
-- through the known incident windows and if another car has priority.
do
  local length=21000
  local surveyed={generation=11,profile={lengthM=length,calibratedMaxSpeedMps=80,
    minimumNormalLoadG=.44,steeringCalibration=calibration,driveCalibration=surface.profile.driveCalibration,
    vehicle={widthM=2.2,lengthM=4.7},validation={footprintViolations=0,wallFootprintViolations=0}}}
  local station,origin,roadHigh,turn=600,600,4.5,true
  local function heading(distance)
    local u=math.max(0,math.min(1,(distance-72)/70))
    return .016*70*(u*.5-math.sin(2*math.pi*u)/(4*math.pi))
  end
  local function sample(station)
    local d=station-origin
    local yaw=turn and heading(d) or 0
    local x,y=d,0
    if yaw~=0 then
      x=72
      for metre=72,math.floor(d)-1 do
        local rotation=heading(metre+.5)
        x,y=x+math.cos(rotation),y+math.sin(rotation)
      end
      x,y=x+(d-math.floor(d))*math.cos(yaw),y+(d-math.floor(d))*math.sin(yaw)
    end
    local curve=turn and d>72 and d<142 and .016*math.sin(math.pi*(d-72)/70)^2 or 0
    local lateral={-math.sin(yaw),math.cos(yaw),0}
    return {s=station%length,tangent={math.cos(yaw),math.sin(yaw),0},lateral=lateral,left=lateral,up={0,0,1},
      center={x,y,0},preferred={x,y,0},roadLow=-4.5,roadHigh=roadHigh,low=-2.5,high=2.5,kL=curve,kN=0}
  end
  surveyed.sampleAtStation=sample
  surveyed.projectPreferred=function() return sample(station) end
  surveyed.forceBudget=surface.forceBudget
  surveyed.frontBodyFrame=function(tangent,up,kL,lever)
    local yaw=math.atan2(tangent[2],tangent[1])-math.asin(kL*lever)
    return {math.cos(yaw),math.sin(yaw),0},{math.sin(yaw),-math.cos(yaw),0}
  end
  local function drive(profile,battle,lateralPosition,sideSpeed)
    local row=sample(station)
    local x,y,speed=row.preferred[1],row.preferred[2],50
    local car={pos=vector(x,y+(lateralPosition or 0),0),dirVec=vector(row.tangent[1],row.tangent[2],0),
      rightVec=vector(row.tangent[2],-row.tangent[1],0),speed=speed,vel=vector(speed,sideSpeed or 0,0),width=2.2,length=4.7}
    local tyres={drivenLoaded=2,driveSlip=.02,normalLoad=20}
    return pilot.step(surveyed,car,.02,0,.92,tyres,nil,nil,nil,nil,nil,nil,nil,battle,nil,1.04,profile)
  end
  pilot.reset()
  local stable=drive('stable')
  assert(stable.lineOffsetM==0 and not stable.paceLineStartStationM)
  pilot.reset()
  local clear={mode='clear',trafficLine='clear'}
  local active=drive('attack',clear)
  assert(active.paceLineStartStationM and active.paceLineExitSpeedGainMps>=.12
    and active.paceLineMinimumPlanMarginM>=.15 and active.lineOffsetM==0,'select a faster line with room to arrive on it')
  local path=pilot.paceLine
  station=active.paceLineStartStationM+15
  local moving=drive('attack',clear)
  assert(pilot.paceLine==path and math.abs(moving.lineOffsetM)>0 and math.abs(moving.lineOffsetM)<math.abs(path.peakOffset),
    'steering and speed stay on a single continuous path')
  local drifting=drive('attack',clear,.80,1.5)
  assert(drifting.paceLineUsesOrdinarySpeedPlan and drifting.lineOffsetM==moving.lineOffsetM
    and pilot.plan.path==nil,'withdraw the path pace while preserving continuous steering when tracking diverges')
  local collision=drive('attack',{mode='clear',brakeDemandMps2=15})
  assert(collision.reason=='battle_collision_brake' and not collision.paceLineStartStationM and collision.throttle==0)
  station=origin
  for _,battle in ipairs({{mode='clear',opponentId=2},{mode='clear',raceFlag='local_yellow'},
    {mode='follow',followingVehicleId=2,speedCap=45}}) do
    pilot.reset()
    assert(not drive('attack',battle).paceLineStartStationM,'respect the existing traffic owner')
  end
  pilot.reset()
  assert(not drive('attack',clear,.60,0).paceLineStartStationM,'never start an offset too far from the expected line')
  for _,approach in ipairs({1290,13180,13420,16450}) do
    station,origin=approach,approach
    pilot.reset()
    local protected=drive('attack',clear)
    assert(protected.lineOffsetM==0 and not protected.paceLineStartStationM,'do not send a lane change into a known incident window')
  end
  station,origin,turn=600,600,false
  pilot.reset()
  assert(drive('attack',clear).lineOffsetM==0 and not pilot.paceLine,'hold the preferred line without a worthwhile gain')
  roadHigh=3
  local limited=paths.build(surveyed,sample(station),2.05,2.05,0,50)
  limited.paceLine,limited.gripLimited=true,true
  paths.setAnchors(limited,{{distance=30,offset=2.05},{distance=60,offset=0}})
  surveyed.sampleAtStation=function(s)
    local row=sample(s)
    row.exitKerbLeftM=.7
    return row
  end
  assert(not paths.checkPaceLine(surveyed,limited,2.2,4.7,.5),'respect pavement when a kerb is unavailable')
  limited.exitKerbs=true
  assert(paths.checkPaceLine(surveyed,limited,2.2,4.7,.5)>=.15,'allow the screened exit kerb for both ends of the body')
  surveyed.sampleAtStation=function(s)
    local row=sample(s)
    if s>625 then row.exitKerbLeftM=.7 end
    return row
  end
  assert(not paths.checkPaceLine(surveyed,limited,2.2,4.7,.5),'kerb width cannot extend beyond its surveyed span')
end
""")
print("PASS shared trajectory, combined brake solve, grip/crest ceilings, steering sign, traction and finish wrap")
