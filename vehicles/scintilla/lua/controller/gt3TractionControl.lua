-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt

-- GT3 traction control: cuts the throttle progressively when the driven axle slips more than the target
-- relative to the non-driven axle, and restores it smoothly. setLevel(0..10) for live changes (0 = off).
-- JBeam parameters: TCDriveWheel, TCSlipTarget, TCMinReferenceSpeed, TCSpeedMargin, TCThrottleCut,
--   TCMinEngineRPM, TCBrakeSwitch, TCSpeedSmoothing, TCRecoveryRate

local M = {}
M.type = "auxiliary"
M.relevantDevice = "mainEngine"

local max, min, abs = math.max, math.min, math.abs

local engine = nil
local speedSmoother = {}
local frontLeft, frontRight, rearLeft, rearRight = "", "", "", ""
local currentCut = 0
local tcLevel = 5
local tcEnabled = true

local tcs = {
  driveWheel = 1,
  slipTarget = 0.06,
  minRefSpeed = 3,
  speedMargin = 0.5,
  throttleCut = 0.4,
  minEngineAV = 1000 * 0.104719755,
  brakeSwitch = 0.01,
  recoveryRate = 5,
}

local function wheelRadius(w)
  return w.radius or w.tireRadius or 0.34
end

local function init(jbeamData)
  engine = powertrain.getDevice(jbeamData.engineName or "mainEngine")

  tcs.driveWheel      = jbeamData.TCDriveWheel or 1
  tcs.slipTarget      = max(jbeamData.TCSlipTarget or ((jbeamData.TCSpeedRatioLimit or 1.06) - 1), 0.005)
  tcs.minRefSpeed     = jbeamData.TCMinReferenceSpeed or 3
  tcs.speedMargin     = max(jbeamData.TCSpeedMargin or 0.5, 0.05)
  tcs.throttleCut     = jbeamData.TCThrottleCut or 0.4
  tcs.minEngineAV     = (jbeamData.TCMinEngineRPM or 1000) * 0.104719755
  tcs.brakeSwitch     = jbeamData.TCBrakeSwitch or 0.01
  tcs.recoveryRate    = jbeamData.TCRecoveryRate or 5
  local smoothing     = jbeamData.TCSpeedSmoothing or 4
  -- level set in the tuning menu, read back from the slip target (SSC: target = (11 - level) / 100)
  tcLevel = clamp(math.floor(11 - tcs.slipTarget * 100 + 0.5), 1, 10)
  tcEnabled = true

  -- sort the wheels into front/rear and left/right from their positions
  local avgPos, count = vec3(0, 0, 0), 0
  for _, w in pairs(powertrain.wheels) do
    avgPos = avgPos + vec3(v.data.nodes[w.node1].pos)
    count = count + 1
  end
  avgPos = avgPos / max(count, 1)
  local ref = v.data.refNodes[0]
  local forward = vec3(v.data.nodes[ref.ref].pos) - vec3(v.data.nodes[ref.back].pos)
  local up = vec3(v.data.nodes[ref.up].pos) - vec3(v.data.nodes[ref.ref].pos)
  local right = forward:cross(up)

  speedSmoother = {}
  for _, w in pairs(powertrain.wheels) do
    speedSmoother[w.name] = newExponentialSmoothing(smoothing)
    local rel = vec3(v.data.nodes[w.node1].pos) - avgPos
    if forward:dot(rel) >= 0 then
      if right:dot(rel) >= 0 then frontRight = w.name else frontLeft = w.name end
    else
      if right:dot(rel) >= 0 then rearRight = w.name else rearLeft = w.name end
    end
  end
  currentCut = 0
end

-- live level change: 0 = off, 1 (least intervention, 10% slip) .. 10 (most, 1% slip)
local function setLevel(level)
  tcLevel = clamp(math.floor(level + 0.5), 0, 10)
  tcEnabled = tcLevel > 0
  if tcEnabled then
    tcs.slipTarget = (11 - tcLevel) / 100
  end
end

local function getLevel()
  return tcEnabled and tcLevel or 0
end

local function reset()
  for _, s in pairs(speedSmoother) do s:reset() end
  currentCut = 0
  electrics.values.tcsActive = 0
end

local function updateGFX(dt)
  if not engine then return end

  -- ground speed of each wheel in m/s (front and rear tyres have different radii)
  local speed = {}
  for _, w in pairs(powertrain.wheels) do
    speed[w.name] = speedSmoother[w.name]:get(w.angularVelocity * w.wheelDir * wheelRadius(w))
  end
  if not (speed[frontLeft] and speed[frontRight] and speed[rearLeft] and speed[rearRight]) then return end

  local frontAvg = (speed[frontLeft] + speed[frontRight]) * 0.5
  local rearAvg = (speed[rearLeft] + speed[rearRight]) * 0.5
  local driven = tcs.driveWheel == 1 and rearAvg or frontAvg
  local reference = tcs.driveWheel == 1 and frontAvg or rearAvg
  local direction = driven >= 0 and 1 or -1

  local drivenSpeed = max(driven * direction, 0)
  local referenceSpeed = max(reference * direction, 0)
  -- relative slip of the driven axle, and how far past the target it is (0..1)
  local slip = (drivenSpeed - referenceSpeed) / max(referenceSpeed, tcs.minRefSpeed)
  local excess = (slip - tcs.slipTarget) / (tcs.slipTarget * tcs.speedMargin)
  local targetCut = tcs.throttleCut * clamp(excess, 0, 1)

  local active = input.parkingbrake < tcs.brakeSwitch and input.brake < tcs.brakeSwitch and engine.outputAV1 > tcs.minEngineAV
  if not active or not tcEnabled then targetCut = 0 end

  -- cut immediately, give the throttle back smoothly
  if targetCut >= currentCut then
    currentCut = targetCut
  else
    currentCut = max(targetCut, currentCut - tcs.recoveryRate * dt)
  end

  if currentCut > 0 then
    input.throttle = input.throttle * (1 - currentCut)
  end
  electrics.values.tcsActive = currentCut > 0.02 and 1 or 0
end

M.init = init
M.reset = reset
M.updateGFX = updateGFX
M.setLevel = setLevel
M.getLevel = getLevel

return M
