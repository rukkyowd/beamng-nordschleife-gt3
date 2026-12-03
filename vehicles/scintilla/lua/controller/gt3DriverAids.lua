-- GT3 driver aids: live TC (0 = off, 1..10), ABS (0..12) and engine map (1 = race, 2 = safety car),
-- each change shown as a pop-up on the dash.
-- JBeam parameters (all optional): safetyCarThrottle, absSlipBase, absSlipStep, ABSLevel (start level)

local M = {}
M.type = "auxiliary"

local floor, max, min = math.floor, math.max, math.min

local cfg = {
  tcMax = 10,
  absMax = 12,
  absSlipBase = 0.29,
  absSlipStep = 0.015,
  maps = {
    {name = "1", throttle = 1.0},    -- race
    {name = "2", throttle = 0.55},   -- safety car
  },
}

local tcLevel, absLevel = nil, nil
local startABSLevel = 6
local mapIndex = 1
local initialized = false
local absWarned = false

local function popup(label, value)
  local gauges = controller.getController("gt3Gauges")
  if gauges and gauges.showPopup then gauges.showPopup(label, value) end
end

local function tractionControl()
  return controller.getController("gt3TractionControl")
end

local function applyABS()
  if not absLevel then return end
  local target = cfg.absSlipBase - cfg.absSlipStep * absLevel
  local applied = false
  for _, wd in pairs(wheels.wheels) do
    if wd.slipRatioTarget then
      wd.slipRatioTarget = target
      applied = true
    end
  end
  if not applied and not absWarned then
    absWarned = true
    log("W", "gt3DriverAids", "ABS level shown but not applied: the wheels have no slipRatioTarget")
  end
end

local function applyTC()
  local tc = tractionControl()
  if tc and tc.setLevel and tcLevel then tc.setLevel(tcLevel) end
end

-- read the levels chosen in the tuning menu back from the other systems (first frame only)
local function lazyInit()
  if initialized then return end
  initialized = true
  local tc = tractionControl()
  if tc and tc.getLevel then tcLevel = tc.getLevel() end
  -- ABS level from the tuning menu (passed in from JBeam), so it never depends on internal wheel fields
  absLevel = min(max(floor(startABSLevel + 0.5), 0), cfg.absMax)
end

local brakeBias = 58
local axleBrakes = {}
local function applyBrakeBias()
  local fraction = brakeBias / 100
  for _, brake in ipairs(axleBrakes) do
    local torque = brake.front and fraction or (1-fraction)
    brake.wheel.brakeTorque = brake.total * torque
  end
end

local function cacheBrakes()
  local front, rear, total = {}, {}, 0
  for _, wheel in pairs(wheels.wheels or {}) do
    if (wheel.initialBrakeTorque or 0)>0 then
      local axle = (wheel.name == 'FL' or wheel.name == 'FR') and front or rear
      axle[#axle+1] = wheel
      total = total + wheel.initialBrakeTorque
    end
  end
  axleBrakes = {}
  for _, wheel in ipairs(front) do axleBrakes[#axleBrakes+1] = {wheel=wheel,front=true,total=total/#front} end
  for _, wheel in ipairs(rear) do axleBrakes[#axleBrakes+1] = {wheel=wheel,total=total/#rear} end
end

local function applyGarageSetup(setup)
  lazyInit()
  if setup.tc then tcLevel=setup.tc; applyTC() end
  if setup.abs then absLevel=setup.abs; applyABS() end
  if setup.bias then
    brakeBias=setup.bias
    cacheBrakes()
    applyBrakeBias()
  end
  if setup.fuel then
    local tanks, capacity = {}, 0
    for _, tank in pairs(energyStorage.getStorages()) do
      if tank.setRemainingVolume and (tank.capacity or 0)>0 then
        tanks[#tanks+1] = tank
        capacity = capacity + tank.capacity
      end
    end
    for _, tank in ipairs(tanks) do tank:setRemainingVolume(setup.fuel*tank.capacity/capacity) end
  end
end

local function changeTC(delta)
  lazyInit()
  if not tcLevel then return end
  tcLevel = min(max(tcLevel + delta, 0), cfg.tcMax)
  applyTC()
  popup("TC", tostring(tcLevel))
  if obj and obj.queueGameEngineLua then
    obj:queueGameEngineLua(string.format("if extensions.gt3CrewChief then extensions.gt3CrewChief.onSetupChange('tc', %d) end", tcLevel))
  end
end

local function changeABS(delta)
  lazyInit()
  if not absLevel then return end
  absLevel = min(max(absLevel + delta, 0), cfg.absMax)
  applyABS()
  popup("ABS", tostring(absLevel))
  if obj and obj.queueGameEngineLua then
    obj:queueGameEngineLua(string.format("if extensions.gt3CrewChief then extensions.gt3CrewChief.onSetupChange('abs', %d) end", absLevel))
  end
end

local function nextEngineMap()
  mapIndex = mapIndex % #cfg.maps + 1
  popup("MAP", cfg.maps[mapIndex].name)
  if obj and obj.queueGameEngineLua then
    obj:queueGameEngineLua(string.format("if extensions.gt3CrewChief then extensions.gt3CrewChief.onSetupChange('map', %d) end", mapIndex))
  end
end

local function changeBrakeBias(delta)
  lazyInit()
  brakeBias = min(max(brakeBias + delta, 50), 68)
  cacheBrakes()
  applyBrakeBias()
  popup("BIAS", string.format("%d%%", brakeBias))
  if obj and obj.queueGameEngineLua then
    obj:queueGameEngineLua(string.format("if extensions.gt3CrewChief then extensions.gt3CrewChief.onSetupChange('bias', %d) end", brakeBias))
  end
end

local function init(jbeamData)
  cfg.absSlipBase = jbeamData.absSlipBase or cfg.absSlipBase
  cfg.absSlipStep = jbeamData.absSlipStep or cfg.absSlipStep
  cfg.maps[2].throttle = jbeamData.safetyCarThrottle or cfg.maps[2].throttle
  startABSLevel = jbeamData.ABSLevel or startABSLevel
  absWarned = false
  axleBrakes = {}
  tcLevel, absLevel, mapIndex, initialized = nil, nil, 1, false
end

-- vehicle reset: keep the driver's levels and make sure every system uses them again
local function reset()
  if initialized then
    applyTC()
    applyABS()
    if #axleBrakes>0 then
      cacheBrakes()
      applyBrakeBias()
    end
  end
end

local function updateGFX(dt)
  lazyInit()
  local map = cfg.maps[mapIndex]
  -- limit the throttle that actually goes to the engine (same place the pit limiter works on)
  if map.throttle < 1 then
    electrics.values.throttle = (electrics.values.throttle or 0) * map.throttle
  end
  electrics.values.gt3TCLevel = tcLevel
  electrics.values.gt3ABSLevel = absLevel
  electrics.values.gt3EngineMap = mapIndex

  -- Export physical thermal maximums to electrics for Crew Chief telemetry
  local maxBrake = 0
  local maxTyre = 0
  if wheels and wheels.wheels then
    for _, wd in pairs(wheels.wheels) do
      if wd.brakeCoreTemperature and wd.brakeCoreTemperature > maxBrake then
        maxBrake = wd.brakeCoreTemperature
      elseif wd.brakeSurfaceTemperature and wd.brakeSurfaceTemperature > maxBrake then
        maxBrake = wd.brakeSurfaceTemperature
      end
      local tCore = wd.tireThermal and wd.tireThermal.coreTemperature
      if tCore and tCore > maxTyre then
        maxTyre = tCore
      end
    end
  end
  electrics.values.brakeTempMax = maxBrake
  electrics.values.tyreTempMax = maxTyre > 0 and maxTyre or 90
end

M.applyGarageSetup = applyGarageSetup
M.init = init
M.reset = reset
M.updateGFX = updateGFX
M.tcUp = function() changeTC(1) end
M.tcDown = function() changeTC(-1) end
M.absUp = function() changeABS(1) end
M.absDown = function() changeABS(-1) end
M.nextEngineMap = nextEngineMap
M.biasFwd = function() changeBrakeBias(1) end
M.biasRear = function() changeBrakeBias(-1) end

return M
