-- LEDs around the GT3 display: 12 shift lights (all blue at the shift point) and 3 + 3 side lights
-- (lock-up lights from gt3LockLights, yellow flash in the safety car map). Dimmed with the headlights, off with the ignition.
-- Only the glowMap "on" / "on_intense" materials may be used: switching to any other material crashes the game.
-- JBeam parameters (all optional): engineName, mapFlashTime (s), nightBrightness (0..1)
local M = {}
M.type = "auxiliary"

local SIDE = {L = {"f2", "f1", "f0"}, R = {"f5", "f4", "f3"}} -- bottom to top, as in the mesh
local MAT = {
  off = "shiftlight_gt3_off",
  on = "shiftlight_gt3_on",        -- shift lights, own colour
  blue = "shiftlight_gt3_blue",    -- shift lights, shift point
  yellow = "shiftlight_gt3_yellow",-- side lights
  purple = "shiftlight_gt3_purple" -- side lights
}

local cfg = {engineName = "mainEngine", mapFlashTime = 0.4, reapplyTime = 0.5, nightBrightness = 0.25}
local leds = {}          -- "l0".."l11", "f0".."f5" -> list of {msc, current}
local engine = nil
local mapFlashTimer, mapFlashOn = 0, false
local reapplyTimer = 0
local brightness = nil   -- last emissive multiplier sent
local warned = false

local function num(x)
  if x == true then return 1 end
  return type(x) == "number" and x or 0
end

local function findSwitches()
  leds = {}
  local mats = v.data._materials
  if not mats or not mats.triggers then return end
  for _, t in pairs(mats.triggers) do
    local key = type(t.orgMat) == "string" and t.orgMat:match("^shiftlight_gt3_([lf]%d+)$")
    if key and t.msc and t.msc >= 0 then
      leds[key] = leds[key] or {}
      table.insert(leds[key], {msc = t.msc, current = nil})
    end
  end
end

local function forget()
  for _, list in pairs(leds) do
    for _, s in ipairs(list) do s.current = nil end
  end
  brightness = nil
end

local function set(key, matName)
  local list = leds[key]
  if not list then return end
  for _, s in ipairs(list) do
    if s.current ~= matName then
      s.current = matName
      if matName == MAT.off then
        obj:resetMaterials(s.msc)    -- back to the mesh's own (off) material, like the game's glowMap code does
      else
        obj:switchMaterial(s.msc, matName)
      end
    end
  end
end

local function setBrightness(value)
  if value == brightness then return end
  brightness = value
  local c = math.floor(value * 255 + 0.5)
  for _, list in pairs(leds) do
    for _, s in ipairs(list) do
      obj:setMaterialEmissiveFactor(s.msc, color(c, c, c))
    end
  end
end

local function updateGFX(dt)
  if next(leds) == nil then
    if not warned then
      warned = true
      log("W", "gt3DashLeds", "no LED material switches found, check the glowMap of the interior")
    end
    return
  end
  if engine == nil then engine = powertrain.getDevice(cfg.engineName) or false end

  -- re-send the materials now and then, in case something else reset them (vehicle reset, damage)
  reapplyTimer = reapplyTimer - dt
  if reapplyTimer <= 0 then
    reapplyTimer = cfg.reapplyTime
    forget()
  end

  local ev = electrics.values

  -- ignition off (no power): every LED dark
  if num(ev.ignitionLevel or 2) <= 0 then
    mapFlashTimer, mapFlashOn = 0, false
    for i = 0, 11 do set("l" .. i, MAT.off) end
    for _, keys in pairs(SIDE) do
      for _, key in ipairs(keys) do set(key, MAT.off) end
    end
    return
  end

  -- shift lights
  local stalled = engine and engine.isStalled
  local overShift = num(ev.shouldShift) > 0
  local shiftPoint = num(ev.led12) > 0.5
  for i = 0, 11 do
    local lit = num(ev["led" .. i]) > 0.5
    local m
    if not stalled and (overShift or shiftPoint) then
      m = MAT.blue                  -- solid blue at the shift point, also above the shift rpm (no flashing)
    else
      m = lit and MAT.on or MAT.off
    end
    set("l" .. i, m)
  end

  -- side lights
  local safetyCarMap = num(ev.gt3EngineMap) == 2
  if safetyCarMap then
    mapFlashTimer = mapFlashTimer - dt
    if mapFlashTimer <= 0 then
      mapFlashOn = not mapFlashOn
      mapFlashTimer = cfg.mapFlashTime
    end
  else
    mapFlashTimer, mapFlashOn = 0, false
  end
  for sideKey, keys in pairs(SIDE) do
    for i, key in ipairs(keys) do
      local m
      if safetyCarMap then
        m = mapFlashOn and MAT.yellow or MAT.off
      else
        local value = num(ev["gt3Lock" .. sideKey .. i])
        m = value > 0.5 and MAT.purple or (value > 0.01 and MAT.yellow or MAT.off)
      end
      set(key, m)
    end
  end

  -- day / night brightness
  setBrightness(num(ev.lowhighbeam) > 0 and cfg.nightBrightness or 1)
end

local function reset()
  mapFlashTimer, mapFlashOn = 0, false
  reapplyTimer = 0
  forget()
end

local function init(jbeamData)
  cfg.engineName = jbeamData.engineName or cfg.engineName
  cfg.mapFlashTime = jbeamData.mapFlashTime or cfg.mapFlashTime
  cfg.nightBrightness = jbeamData.nightBrightness or cfg.nightBrightness
  engine = nil
  warned = false
  findSwitches()
  reset()
end

M.init = init
M.reset = reset
M.updateGFX = updateGFX

return M
