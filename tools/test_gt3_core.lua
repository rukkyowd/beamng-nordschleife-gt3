package.path = './lua/common/?.lua;'..package.path

local corridors = require('gt3/corridors')
local speedPlanner = require('gt3/speedPlanner')
local phase = require('gt3/cornerPhase')
local legality = require('gt3/legality')
local predictor = require('gt3/trafficPredictor')
local ownership = require('gt3/ownership')
local aggressionPlanner = require('gt3/aggressionPlanner')

local observation = {
  vehicleId = 1,
  station = 100,
  speedMps = 55,
  progressMps = 55,
  lineOffsetM = 0,
  trackWidthM = 10,
  trackHalfWidthM = 5,
  forwardMinTrackWidthM = 9.5,
  turnDirection = 'left',
  geometricPhase = 'entry',
  sample = {
    targetSpeedRange = {min = 45, ideal = 55, max = 65},
    targetSpeedByCorridor = {
      normal = {min = 45, ideal = 55, max = 65},
      side_by_side_outside = {min = 38, ideal = 47, max = 58}
    }
  }
}

local generated = corridors.generate(observation)
for _, name in ipairs({'normal', 'inside_attack', 'outside_attack', 'defensive_inside_hold', 'outside_side_by_side', 'center_safe_abort', 'exit_open', 'recovery'}) do
  assert(generated[name] and generated[name].minOffsetM <= generated[name].signedOffsetM and generated[name].signedOffsetM <= generated[name].maxOffsetM)
end

local normalSpeed = speedPlanner.plan(observation, 'normal', generated.normal, nil)
local outsideSpeed = speedPlanner.plan(observation, 'outside_side_by_side', generated.outside_side_by_side, {sideBySide = true, minPredictedSideClearanceM = 0.7})
assert(normalSpeed.targetMps > outsideSpeed.targetMps, 'corridor speeds must differentiate')
assert(outsideSpeed.baselineSource == 'model_corridor_band', 'authored corridor band must be consumed')
local nonCollapsing = speedPlanner.plan(observation, 'outside_side_by_side', generated.outside_side_by_side, {sideBySide = true, minPredictedSideClearanceM = -1, survivalSpeedMps = 0.5})
assert(nonCollapsing.targetMps > 30, 'current-speed feedback must not collapse the target toward zero')

local flat = phase.sequence({geometricPhase = 'off', legality = {state = 'on_track'}}, {targetMps = 70, speedErrorMps = 0, requiredDecelMps2 = 0}, nil, nil)
assert(flat.state == 'flat_out' and flat.brakeFraction == 0 and flat.liftFraction == 0 and not flat.brakeAllowed)
local braking = phase.sequence({geometricPhase = 'entry', inRecognizedBrakeZone = true, legality = {state = 'on_track'}}, {targetMps = 40, speedErrorMps = 8, requiredDecelMps2 = 4}, nil, flat)
assert(braking.state == 'braking' and braking.brakeAllowed and braking.brakeFraction > 0 and braking.commandValid)
local belowCommand = phase.sequence({geometricPhase = 'entry', inRecognizedBrakeZone = true, legality = {state = 'on_track'}}, {targetMps = 60, speedErrorMps = -8, requiredDecelMps2 = 5}, nil, flat)
assert(belowCommand.brakeFraction == 0 and belowCommand.liftFraction == 0, 'future deceleration must not brake below commanded speed')
local recoveryBelowCommand = phase.sequence({geometricPhase = 'entry', legality = {state = 'illegal'}}, {targetMps = 30, speedErrorMps = -5, requiredDecelMps2 = 0}, nil, flat)
assert(recoveryBelowCommand.brakeFraction == 0 and recoveryBelowCommand.liftFraction == 0, 'recovery must not force a near-stop below target')
local recoveryOverspeed = phase.sequence({geometricPhase = 'entry', legality = {state = 'illegal'}}, {targetMps = 20, speedErrorMps = 4, requiredDecelMps2 = 8}, nil, flat)
assert(recoveryOverspeed.brakeFraction > 0 and recoveryOverspeed.brakeFraction <= 0.55, 'recovery braking must follow speed error, not raw future deceleration')
local followLift = phase.sequence({geometricPhase = 'off', legality = {state = 'on_track'}}, {targetMps = 55, speedErrorMps = 2, requiredDecelMps2 = 0}, {softLiftFraction = 0.15}, flat)
assert(followLift.state == 'soft_lift' and followLift.liftAllowed and followLift.liftFraction > 0 and followLift.brakeFraction == 0)

local curb = legality.evaluate({trackHalfWidthM = 5, lineOffsetM = 5.4, geometricPhase = 'release', stationDeltaM = 2, trackLateralSpeedMps = 0.2}, nil)
assert(curb.state == 'curb' and curb.legal)
local illegal = legality.evaluate({trackHalfWidthM = 5, lineOffsetM = 6.2, geometricPhase = 'entry', stationDeltaM = 2, trackLateralSpeedMps = 0.2}, curb)
assert(illegal.state == 'illegal' and illegal.rejoinRequired)

local a = {vehicleId = 1, station = 100, progressMps = 52, speedMps = 52, lineOffsetM = 1.5, trackWidthM = 10, forwardMinTrackWidthM = 9.5, halfWidthM = 1, halfLengthM = 2.3, turnInStation = 120, apexStation = 150, releaseStation = 190}
local b = {vehicleId = 2, station = 102, progressMps = 50, speedMps = 50, lineOffsetM = -1.5, trackWidthM = 10, forwardMinTrackWidthM = 9.5, halfWidthM = 1, halfLengthM = 2.3}
local prediction = predictor.pair(a, b, {totalLength = 1000})
assert(prediction.evaluatedFromStation == a.station and prediction.egoStationAtApex == a.apexStation)
local ledger = {}
local lock = ownership.assign(ledger, a, b, prediction, 1)
local firstSide = ownership.sideFor(lock, a.vehicleId)
a.lineOffsetM, b.lineOffsetM = -2, 2
lock = ownership.assign(ledger, a, b, prediction, 2)
assert(ownership.sideFor(lock, a.vehicleId) == firstSide, 'physical side must remain immutable')

local neutralRisk = aggressionPlanner.plan(1.237, {role = 'neutral', targetCorridor = 'normal', clusterSize = 1}, {geometricPhase = 'off', legality = {state = 'on_track'}}, {}, {state = 'flat_out'}, nil)
local attackRisk = aggressionPlanner.plan(1.237, {role = 'attacker', targetCorridor = 'inside_attack', clusterSize = 1, gapCommit = true, traffic = {minPredictedSideClearanceM = 2.5}}, {geometricPhase = 'entry', legality = {state = 'on_track'}}, {}, {state = 'soft_lift'}, neutralRisk.value)
local crisisRisk = aggressionPlanner.plan(1.237, {role = 'attacker', targetCorridor = 'center_safe_abort', clusterSize = 3, traffic = {sideBySide = true, minPredictedSideClearanceM = 0.1, emergencyTtcS = 0.8}}, {geometricPhase = 'trail', legality = {state = 'illegal'}}, {}, {state = 'collision_emergency'}, attackRisk.value)
assert(neutralRisk.target ~= attackRisk.target and crisisRisk.target < attackRisk.target, 'aggression must react to phase, role, corridor, traffic, legality and cluster risk')

print('PASS deterministic GT3 core fixtures')
