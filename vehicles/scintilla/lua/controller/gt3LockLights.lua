-- Wheel lock-up lights on the dash side pods (left / right wheels, 1..3 LEDs; purple = front, yellow = rear).
-- Outputs the electrics gt3LockL1..3 / gt3LockR1..3 for gt3DashLeds.
-- JBeam parameters (all optional): lockMinSpeed (m/s), lockThresholds (slip ratios), lockHoldTime (s)
local M = {}
M.type = "auxiliary"

local abs = math.abs
local max = math.max

local FRONT_VALUE, REAR_VALUE = 1, 0.3

local cfg = {
  minSpeed = 5,                    -- m/s (18 km/h): below this the slip ratio is meaningless, nothing is shown
  thresholds = {0.12, 0.20, 0.35}, -- slip ratio for 1, 2 and 3 LEDs
  holdTime = 0.12,                 -- s: a level stays lit at least this long, so short locks are still visible
}

local sides = {
  L = {outputs = {"gt3LockL1", "gt3LockL2", "gt3LockL3"}, level = 0, value = 0, timer = 0},
  R = {outputs = {"gt3LockR1", "gt3LockR2", "gt3LockR3"}, level = 0, value = 0, timer = 0},
}

local function writeOutputs(side)
  for i, name in ipairs(side.outputs) do
    electrics.values[name] = i <= side.level and side.value or 0
  end
end

local function slipLevel(slip)
  local level = 0
  for i, threshold in ipairs(cfg.thresholds) do
    if slip >= threshold then level = i end
  end
  return level
end

local function updateGFX(dt)
  local groundSpeed = obj:getGroundSpeed()
  local found = {L = {level = 0, value = 0}, R = {level = 0, value = 0}}

  if groundSpeed > cfg.minSpeed then
    local invSpeed = 1 / groundSpeed
    for _, wd in pairs(wheels.wheels) do
      local name = wd.name or ""
      local axle, sideKey = name:sub(1, 1), name:sub(2, 2)
      local f = found[sideKey]
      if f and (axle == "F" or axle == "R") and not wd.isBroken and wd.hasTire ~= false then
        local slip = (groundSpeed - abs(wd.wheelSpeed or groundSpeed)) * invSpeed
        local level = slipLevel(slip)
        local value = axle == "F" and FRONT_VALUE or REAR_VALUE
        -- the deeper lock wins; on a tie the front wheel wins (purple)
        if level > f.level or (level == f.level and level > 0 and value > f.value) then
          f.level, f.value = level, value
        end
      end
    end
  end

  for key, side in pairs(sides) do
    local f = found[key]
    side.timer = max(side.timer - dt, 0)
    -- rise at once, fall only after the hold time
    if f.level >= side.level or side.timer <= 0 then
      if f.level > 0 then side.timer = cfg.holdTime end
      side.level = f.level
      if f.level > 0 then side.value = f.value end
    end
    writeOutputs(side)
  end
end

local function reset()
  for _, side in pairs(sides) do
    side.level, side.value, side.timer = 0, 0, 0
    writeOutputs(side)
  end
end

local function init(jbeamData)
  cfg.minSpeed = jbeamData.lockMinSpeed or cfg.minSpeed
  if type(jbeamData.lockThresholds) == "table" and #jbeamData.lockThresholds == 3 then
    cfg.thresholds = jbeamData.lockThresholds
  end
  cfg.holdTime = jbeamData.lockHoldTime or cfg.holdTime
  reset()
end

M.init = init
M.reset = reset
M.updateGFX = updateGFX

return M
