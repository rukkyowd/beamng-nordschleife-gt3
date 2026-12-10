-- Read-only. Dumps the KTS tyre compound/profile state and the module's API
-- surface so the garage can name and set a compound without guessing. Changes
-- no tyre setting and writes no vehicle state.
--
-- Run it in the engine VM (MCP load_file / onGameEngineLua):
--   load_file('tools/probe_gt3_tyre_compounds.lua')
-- then read the GE table and the log lines below:
--   extensions.gt3SessionFlow  -- unrelated; this probe only logs
--   __gt3TyreCompoundAudit
--
-- The vehicle half captures what the snapshots already publish:
--   tyreData[id].tyre_profile        KTS's classified tyre (the compound the
--                                    tyre menu's preset resolves to)
--   tyreData[id].condition           remaining tread
--   tyreData[id].working_temp        working window for that profile
--   wheelFlashGripState[id].modelCurveProfile  the dry model curve in use
--                                    ('race' is the only one our peak budget
--                                    accepts; see nativeTirePeakBudget.lua)
-- The GE half lists the module's callable names so the next change can call
-- the real preset/compound setter instead of inventing one.

local vehicle = be:getPlayerVehicle(0)
if not vehicle then
  log('W', 'GT3-TyreProbe', 'no player vehicle; spawn or load the garage first')
  return 'no player vehicle'
end

vehicle:queueLuaCommand([[
  local okTyre, tyre = pcall(function() return extensions and extensions.luukstyrethermalsandwear end)
  local out = {vehicleId = obj:getID(), available = okTyre and tyre ~= nil, wheels = {}, errors = {}}
  if not (okTyre and tyre) then
    obj:queueGameEngineLua('__gt3TyreCompoundAudit='..serialize(out))
    return
  end

  local okSnap, snapshot = pcall(tyre.forzaRewindCaptureState)
  if not (okSnap and type(snapshot) == 'table') then
    out.errors[#out.errors+1] = 'forzaRewindCaptureState: '..tostring(snapshot)
    obj:queueGameEngineLua('__gt3TyreCompoundAudit='..serialize(out))
    return
  end
  out.snapshotSchema = snapshot.schema

  -- The tyre menu is a CEF app, but the compound lives vehicle-side; list the
  -- vehicle extension's callable names too, since the preset setter is one of
  -- them (class RACE/SEMI-SLICK/..., race compound SS/S/M/H, preheat mode).
  out.moduleFunctions = {}
  for key, value in pairs(tyre) do
    if type(value) == 'function' then out.moduleFunctions[#out.moduleFunctions+1] = tostring(key) end
  end
  table.sort(out.moduleFunctions)

  local applied = tyre._gripRefresh and tyre._gripRefresh.applied or {}
  local targets = tyre._gripRefresh and tyre._gripRefresh.targets or {}

  for id, data in pairs(snapshot.tyreData or {}) do
    local state = (snapshot.wheelFlashGripState or {})[id] or {}
    local layers = {}
    for _, value in ipairs(data.temp or {}) do
      if type(value) == 'number' and value == value then layers[#layers+1] = value end
    end
    -- Every key of tyreData, so a compound field we have not seen yet shows up
    -- instead of being silently dropped.
    local keys = {}
    for key, value in pairs(data) do
      if type(value) ~= 'table' then keys[#keys+1] = key..'='..tostring(value) end
    end
    table.sort(keys)
    out.wheels[#out.wheels+1] = {
      wheelId = id,
      profile = data.tyre_profile,
      condition = data.condition,
      workingTemp = data.working_temp,
      layers = #layers > 0 and layers or nil,
      modelCurveEnabled = state.modelCurveEnabled,
      modelCurveProfile = state.modelCurveProfile,
      applied = applied[id],
      target = targets[id],
      gripMultiplier = state.gripMultiplier,
      tyreDataKeys = keys,
    }
  end
  table.sort(out.wheels, function(a, b) return (a.wheelId or 0) < (b.wheelId or 0) end)

  obj:queueGameEngineLua('__gt3TyreCompoundAudit='..serialize(out))
  obj:queueGameEngineLua('print("GT3-TyreProbe vehicle audit ready")')
]])

-- GE-side API surface. A module that can classify and preset a tyre must
-- expose something callable; this lists the candidates by name so the garage
-- calls one instead of poking a private table.
local okModule, module = pcall(function() return extensions and extensions.luukstyrethermalsandwear end)
local surface = {available = okModule and module ~= nil, functions = {}, fields = {}}
if okModule and module then
  for key, value in pairs(module) do
    if type(value) == 'function' then
      surface.functions[#surface.functions+1] = tostring(key)
    elseif type(value) ~= 'table' then
      surface.fields[#surface.fields+1] = tostring(key)..'='..tostring(value)
    end
  end
  table.sort(surface.functions)
  table.sort(surface.fields)
  -- Two tables are named in the docs as the tyre/preset state holders; list
  -- their keys because the setter is usually next to the preset value.
  local function keysOf(name)
    local list = {}
    local value = module[name]
    if type(value) ~= 'table' then return list end
    for key in pairs(value) do list[#list+1] = tostring(key) end
    table.sort(list)
    return list
  end
  surface.trafficSimulationKeys = keysOf('_trafficSimulation')
  surface.presetKeys = keysOf('_presets')
  surface.compoundKeys = keysOf('_compounds')
  surface.profileKeys = keysOf('_profiles')
  surface.tyreStateKeys = keysOf('_tyreState')
end

__gt3TyreCompoundApi = surface
log('I', 'GT3-TyreProbe', 'KTS available='..tostring(surface.available)
  ..' functions='..#surface.functions..' fields='..#surface.fields)
for _, name in ipairs(surface.functions) do
  log('I', 'GT3-TyreProbe', 'kts function '..name)
end
return surface.available and 'requested' or 'KTS not loaded'
