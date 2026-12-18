-- ============================================================================

-- Civetta Scintilla GT3 Nordschleife Racecraft Governor

-- 100% Stock GT3 Physics with Full BeamNG Native AI Driving Engine

-- ============================================================================



local C = {}

local raceProgress=require('gt3/raceProgress')
local racecraft=require('gt3/nativeRacecraft')
local pitLane=require('gt3/pitLane')

-- Inline spawn configurations are serialized into partConfig. Recover
-- only the original filename from the engine's loaded vehicle bundle.
local function raceConfigPath(veh,id)
  local path=veh.getField and veh:getField('partConfig','') or ''
  if type(path)=='string' and path~='' and path:sub(1,1)~='{' then return path end
  local data=core_vehicle_manager and core_vehicle_manager.getVehicleData and core_vehicle_manager.getVehicleData(id)
  local original=data and data.config and data.config.partConfigFilename
  return type(original)=='string' and original or ''
end

local DRIVER_STYLES = {
  qualifier = {cornerReserve=1.00, attackPace=1.015, pace=0.018},
  attacker = {cornerReserve=0.970, attackPace=1.03, pace=0.012},
  consistent = {cornerReserve=0.970, attackPace=1.01, pace=0.000},
  conservative = {cornerReserve=0.950, attackPace=1.00, pace=-0.020},
}
-- The authored roster contains twelve named cars today. Keep generated tail
-- slots stylistically varied too if a future field grows beyond that roster;
-- otherwise every added opponent would silently become a qualifier.
local FALLBACK_DRIVER_STYLES = {'attacker', 'conservative', 'qualifier', 'consistent'}

-- Pace offsets are fractions of the planner's clear pace. The mean of the
-- cars actually racing is subtracted before an offset is sent, so an average
-- field keeps the settled baseline pace and the 150 s opening window stays
-- valid. The per-car range stays inside +-3%, the planner's own clamp.
local paceOffsetMean = 0
local function fieldPaceOffset(style)
  return (style and style.pace or 0) - paceOffsetMean
end

local EVENT_LAP_CHOICES = {[1]=true, [2]=true, [3]=true, [5]=true}
local EVENT_OPPONENT_CHOICES = {[1]=true, [3]=true, [6]=true, [9]=true, [12]=true}
-- Pro preserves the shipped 1.0 baseline; lower presets ease the underlying
-- AI skill while roster style and the separate racecraft preset stay distinct.
local EVENT_SKILL_VALUES = {club=0.72, sport=0.86, pro=1.0}

local function driverStyle(entry)
  return DRIVER_STYLES[entry and entry.driverStyle] or DRIVER_STYLES.qualifier
end

-- Garage racecraft presets tune the existing roster styles instead of
-- flattening every opponent into the same driver. Corner reserve changes how
-- much grip each driver leaves in hand; attack pace only affects racecraft
-- approaches that already have permission to attack.
local RACECRAFT_PRESETS = {
  patient = {reserve=0.035, attackScale=0.50},
  clean = {reserve=0, attackScale=1.00},
  assertive = {reserve=-0.035, attackScale=1.20, attackAdd=0.020},
}

-- A subset of the roster can carry a skewed mix of styles. Measure the mean
-- on the cars in this field so the offsets stay zero-mean at the start.
function C:updatePaceOffsetMean()
  local sum, count = 0, 0
  local roster = self.vehicleRosterMap or {}
  for _, id in ipairs(self.aiVehIds or {}) do
    if id ~= self.playerVehicleId then
      local entry = roster[id]
      local style = entry and entry.driverStyle and DRIVER_STYLES[entry.driverStyle]
      if style then sum, count = sum + (style.pace or 0), count + 1 end
    end
  end
  paceOffsetMean = count > 0 and sum / count or 0
end

function C:setRacecraftPreset(preset)
  local adjustment = RACECRAFT_PRESETS[preset]
  if not adjustment then return false end
  local ids = {}
  for _, id in ipairs(self.aiVehIds or {}) do ids[#ids+1] = id end
  if self.playerVehicleId then ids[#ids+1] = self.playerVehicleId end
  local roster = self.vehicleRosterMap or {}
  for _, id in ipairs(ids) do
    local style = driverStyle(roster[id])
    local reserve = math.max(0.90, math.min(1.08, style.cornerReserve + adjustment.reserve))
    local attack = 1 + (style.attackPace - 1) * adjustment.attackScale + (adjustment.attackAdd or 0)
    local vehicle = be:getObjectByID(id)
    if vehicle then
      vehicle:queueLuaCommand(string.format(
        'if ai and ai.setParameters then ai.setParameters({gt3DriverCornerReserve=%.4f,gt3RacecraftAttackPace=%.4f}) end',
        reserve, attack))
    end
  end
  self.aiRacecraftPreset = preset
  return true
end

local COAST_CALIBRATION=(jsonReadFile and (jsonReadFile("/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/matched_coast_calibration.json") or jsonReadFile("/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/coast_calibration.json"))) or {}

local SURFACE_MODEL_PATH='/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json'

-- FULL EXPERIMENTAL baseline (user decision 2026-11-10, revised same day):

-- both the surveyed racing line AND the experimental force model are active.

-- Note: the force budget reproduced the Nordkehre spin in earlier live runs;

-- it is re-enabled at the user's request with the near-field connection,

-- tire preheat and startup ownership guard in place.

local SURFACE_LINE_ENABLED=true

-- v3.4.11 (user request, 2026-11-12): surface FORCE model back ON per the

-- user - they want both the model AND the crash fixes. The crest/kink caps

-- and the anticipatory envelope are model-independent and stay; the v3.4.6

-- post-applyCeiling re-fold keeps the caps alive under the force model, and

-- the v3.4.9 wash-out gate keeps ordinary corners at their old pace.

local SURFACE_FORCE_ENABLED=true

local OPENING_LINE_REPAIR_ENABLED=true

local LINE_TRACKING_ENABLED=true

local SURFACE_CORNER_BUDGET_ENABLED=true

local FRONT_VELOCITY_CONNECTION_ENABLED=true

local TIRE_PEAK_BUDGET_ENABLED=true

local NATIVE_POWER_PACE_ENABLED=true

local CLEAR_AIR_PACE_ENABLED=true

local BRAKE_SLEW_ENABLED=true

local BRAKE_TORQUE_SCALING_ENABLED=true

local BRAKE_TRAIL_FADE_ENABLED=true

local BRAKE_TORQUE_PACE_ENABLED=true

local PHYSICAL_APPROACH_PACE_ENABLED=true

-- Production standalone pilot. This is the accepted paired-race configuration:
-- trajectory control, battle layer, surveyed pass/merge paths, corner tactics,
-- and the verified solo pace calibration. Surveyed passing uses grip
-- checks when the standalone pilot has a live tire-condition estimate.
local STANDALONE_SOLO_ENABLED=true

local STANDALONE_BATTLE_ENABLED=true

local STANDALONE_BATTLE_PATH_ENABLED=true

local STANDALONE_BATTLE_CORNER_ENABLED=true

local STANDALONE_MEASURE_COST=true

-- Diagnostics and capture paths. The race reads none of this, and the target
-- machine is a laptop that already drops frames, so both stay off unless a
-- validation tool explicitly asks for them.
local DIAGNOSTICS_ENABLED=false
local FULL_TELEMETRY_AUTO=false

local SOLO_PACE_CALIBRATION_PATH='/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/solo_pace_calibration.json'

local function readSoloPaceCalibration()
  return (jsonReadFile and jsonReadFile(SOLO_PACE_CALIBRATION_PATH)) or {}
end

local RACE_DRIVER_PROFILES={consistent='gentler-exit',attacker='fast-corner-reserve',
  conservative='earlier-braking',qualifier='reference'}

function C:getStandaloneDriverProfile(rosterEntry)
  if #self.aiVehIds>1 and rosterEntry then return RACE_DRIVER_PROFILES[rosterEntry.driverStyle] end
end

-- stable is the shipped pace. attack is opt-in per start: it has not survived
-- Hatzenbach in a solo car, so it must be requested and cannot be inherited
-- from a stored value. The marker is cleared and the resolved value written
-- back, so a leftover from an earlier session cannot override the default.
local function resolveSoloPaceProfile(settings)
  local requested = settings.gt3SoloPaceProfileRequested == true and settings.gt3SoloPaceProfile or 'stable'
  settings.gt3SoloPaceProfileRequested = nil
  settings.gt3SoloPaceProfile = requested == 'attack' and 'attack' or 'stable'
  return settings.gt3SoloPaceProfile
end

local function getStandaloneSettings(mission, surfaceContext, rosterEntry)

  if mission.productionStandaloneDefaults==false or not STANDALONE_SOLO_ENABLED then return '' end

  -- Spend more of the calibrated tire budget on supported race approaches.
  local parts={'gt3StandaloneSoloEnabled=true','gt3SoloGripReserve=1.04',
    'gt3SoloPaceProfile=' .. serialize(mission.gt3SoloPaceProfile or 'stable')}

  if STANDALONE_MEASURE_COST then parts[#parts+1]='gt3MeasureStandaloneCost=true' end

  if STANDALONE_BATTLE_ENABLED then

    parts[#parts+1]='gt3SoloBattleEnabled=true'
    parts[#parts+1]='gt3MeasuredAeroPreview='..tostring(#(mission.aiVehIds or {})>1
      and not (mission.mission and mission.mission.gt3ValidationGridSize))

    parts[#parts+1]='gt3SoloBattleFollowOnly=false'

    local driverProfile=C.getStandaloneDriverProfile(mission,rosterEntry)
    parts[#parts+1]='gt3RaceDriverProfile='..(driverProfile and serialize(driverProfile) or 'false')

    if STANDALONE_BATTLE_PATH_ENABLED then
      parts[#parts+1]='gt3SoloBattlePathEnabled=true'
      parts[#parts+1]='gt3SoloBattleJointEnabled=true'
    end

    if STANDALONE_BATTLE_CORNER_ENABLED then parts[#parts+1]='gt3SoloBattleCornerEnabled=true' end

  end

  local calibration=readSoloPaceCalibration()

  local sourceHash=surfaceContext and surfaceContext.sourceHash

  if calibration and calibration.schemaVersion==1 and sourceHash and calibration.baseLineSha256==sourceHash then

    for _,entry in ipairs({

      {'gt3SoloRiskWindows','soloRiskWindows'},

      {'gt3SoloBrakeReserveWindows','soloBrakeReserveWindows'},

      {'gt3SoloLateralDampingWindows','soloLateralDampingWindows'},

      {'gt3SoloYawDampingWindows','soloYawDampingWindows'},

    }) do

      local windows=calibration[entry[2]]

      if windows and #windows>0 then parts[#parts+1]=entry[1]..'='..serialize(windows) end

    end

    if calibration.kallenhardExitLine then parts[#parts+1]='gt3KallenhardExitLineEnabled=true' end

    if calibration.eiskurveLine then parts[#parts+1]='gt3EiskurveLineEnabled=true' end

    if calibration.eschbachLine then parts[#parts+1]='gt3EschbachLineEnabled=true' end

  elseif calibration and calibration.schemaVersion then

    log('W','GT3-Standalone','Solo pace calibration does not match the loaded surveyed line; using the uncalibrated pilot.')

  end

  return table.concat(parts,',')

end

-- Driver ownership. The garage offers "You drive" / "AI drives"; the choice
-- arrives through the session flow and is stamped here at launch. The AI holds
-- the player's car from the grid through the rolling start either way, and the
-- session flow flips the stamp to 'human' at the green flag when the driver
-- chose to drive. The all-AI exhibition force stays for calibration runs, which
-- have no garage session.
local ALL_AI_EXHIBITION=false
function C:setPlayerDriver(mode)
  self.playerDriver = (mode == 'human') and 'human' or 'ai'
  log('I','GT3-Governor','player driver: '..self.playerDriver)
end
function C:isAllAi()
  if ALL_AI_EXHIBITION then return true end
  return self.playerDriver ~= 'human'
end



-- Dense timing sectors on the GP and Nordschleife 24h circuit (zero-based, inclusive).
local SECTOR_TUNINGS = {
  { from = 0, to = 12, name = "GP Start", agg = 1.25, tf = 1.88, kv = 0.56, fric = 1.04, appliedAgg = 1.48, appliedTf = 1.95, kvFloor = 0.52, paceGain = 1.08 },
  { from = 13, to = 25, name = "GP Short Hairpin", agg = 1.05, tf = 1.95, kv = 0.52, fric = 0.98, appliedAgg = 1.18, appliedTf = 2.00, kvFloor = 0.52, paceGain = 1.00, clearance = 0.60, safety = 1.30 },
  { from = 26, to = 40, name = "GP Descent", agg = 1.03, tf = 1.92, kv = 0.56, fric = 0.96, appliedAgg = 1.18, appliedTf = 1.96, kvFloor = 0.54, paceGain = 1.00, clearance = 0.55, safety = 1.10 },
  { from = 41, to = 49, name = "Ford Curve Approach", agg = 1.05, tf = 1.95, kv = 0.62, fric = 0.97, appliedAgg = 1.26, appliedTf = 1.95, kvFloor = 0.60, paceGain = 1.02 },
  { from = 50, to = 57, name = "Ford Curve", agg = 1.05, tf = 1.95, kv = 0.52, fric = 0.98, appliedAgg = 1.18, appliedTf = 2.00, kvFloor = 0.52, paceGain = 1.00, clearance = 0.60, safety = 1.30 },
  { from = 58, to = 78, name = "Dunlop Descent", agg = 1.03, tf = 1.92, kv = 0.56, fric = 0.96, appliedAgg = 1.18, appliedTf = 1.96, kvFloor = 0.54, paceGain = 1.00, clearance = 0.55, safety = 1.10 },
  { from = 79, to = 88, name = "Dunlop Hairpin", agg = 1.05, tf = 1.95, kv = 0.52, fric = 0.98, appliedAgg = 1.18, appliedTf = 2.00, kvFloor = 0.52, paceGain = 1.00, clearance = 0.60, safety = 1.30 },
  { from = 89, to = 100, name = "Schumacher Approach", agg = 1.03, tf = 1.92, kv = 0.56, fric = 0.96, appliedAgg = 1.18, appliedTf = 1.96, kvFloor = 0.54, paceGain = 1.00, clearance = 0.55, safety = 1.10 },
  { from = 101, to = 111, name = "Schumacher S", agg = 1.05, tf = 1.95, kv = 0.62, fric = 0.97, appliedAgg = 1.26, appliedTf = 1.95, kvFloor = 0.60, paceGain = 1.02 },
  { from = 112, to = 126, name = "Uphill Straight", agg = 1.25, tf = 1.88, kv = 0.56, fric = 1.04, appliedAgg = 1.48, appliedTf = 1.95, kvFloor = 0.52, paceGain = 1.08 },
  { from = 127, to = 135, name = "GP Left", agg = 1.05, tf = 1.95, kv = 0.52, fric = 0.98, appliedAgg = 1.18, appliedTf = 2.00, kvFloor = 0.52, paceGain = 1.00, clearance = 0.60, safety = 1.30 },
  { from = 136, to = 148, name = "GP Right", agg = 1.05, tf = 1.95, kv = 0.62, fric = 0.97, appliedAgg = 1.26, appliedTf = 1.95, kvFloor = 0.60, paceGain = 1.02 },
  { from = 149, to = 161, name = "Back Straight", agg = 1.25, tf = 1.88, kv = 0.56, fric = 1.04, appliedAgg = 1.48, appliedTf = 1.95, kvFloor = 0.52, paceGain = 1.08 },
  { from = 162, to = 180, name = "GP Kink", agg = 1.03, tf = 1.92, kv = 0.56, fric = 0.96, appliedAgg = 1.18, appliedTf = 1.96, kvFloor = 0.54, paceGain = 1.00, clearance = 0.55, safety = 1.10 },
  { from = 181, to = 194, name = "Fast Chicane", agg = 1.05, tf = 1.95, kv = 0.52, fric = 0.98, appliedAgg = 1.18, appliedTf = 2.00, kvFloor = 0.52, paceGain = 1.00, clearance = 0.60, safety = 1.30 },
  { from = 195, to = 206, name = "Nordschleife Link", agg = 1.05, tf = 1.95, kv = 0.62, fric = 0.97, appliedAgg = 1.26, appliedTf = 1.95, kvFloor = 0.60, paceGain = 1.02 },
  { from = 207, to = 219, name = "Nordkehre", agg = 1.05, tf = 1.95, kv = 0.62, fric = 0.97, appliedAgg = 1.26, appliedTf = 1.95, kvFloor = 0.60, paceGain = 1.02 },
  { from = 220, to = 257, name = "Hatzenbach S-Curves", agg = 1.03, tf = 1.92, kv = 0.56, fric = 0.96, appliedAgg = 1.18, appliedTf = 1.96, kvFloor = 0.54, paceGain = 1.00, clearance = 0.55, safety = 1.10 },
  { from = 258, to = 269, name = "Hatzenbach Exit Curve", agg = 1.02, tf = 1.90, kv = 0.54, fric = 0.95, appliedAgg = 1.16, appliedTf = 1.95, kvFloor = 0.52, paceGain = 1.00, clearance = 0.60, safety = 1.15 },
  { from = 270, to = 284, name = "Hocheichen Bridge", agg = 1.12, tf = 1.95, kv = 0.58, fric = 1.01, appliedAgg = 1.42, appliedTf = 2.15, kvFloor = 0.56, paceGain = 1.10, clearance = 0.45, safety = 1.05 },
  { from = 285, to = 309, name = "Quiddelbacher Crest", agg = 1.12, tf = 1.85, kv = 0.60, fric = 1.00, paceGain = 1.08 },
  { from = 310, to = 344, name = "Flugplatz Fast Sweeps", agg = 1.20, tf = 2.05, kv = 0.60, fric = 1.05, appliedAgg = 1.50, appliedTf = 2.20, kvFloor = 0.58, paceGain = 1.10, clearance = 0.50 },
  { from = 345, to = 369, name = "Kottenborn", agg = 1.14, tf = 2.00, kv = 0.60, fric = 1.02, paceGain = 1.10 },
  { from = 370, to = 389, name = "Schwedenkreuz Blind Sweep", agg = 1.16, tf = 2.02, kv = 0.62, fric = 1.04, appliedAgg = 1.44, appliedTf = 2.14, kvFloor = 0.58, paceGain = 1.08 },
  { from = 390, to = 399, name = "Aremberg Heavy Braking", agg = 1.10, tf = 1.92, kv = 0.56, fric = 1.00, appliedAgg = 1.32, appliedTf = 2.05, kvFloor = 0.54, paceGain = 1.04, clearance = 0.55, safety = 1.15 },
  { from = 400, to = 424, name = "Aremberg Exit Chute", agg = 1.14, tf = 1.95, kv = 0.58, fric = 1.02, paceGain = 1.10 },
  { from = 425, to = 444, name = "Poststrasse Plunge", agg = 1.14, tf = 2.00, kv = 0.60, fric = 1.02, appliedAgg = 1.45, appliedTf = 2.15, paceGain = 1.12 },
  { from = 445, to = 464, name = "Fuchsroehre Compression Dip", agg = 1.12, tf = 1.98, kv = 0.58, fric = 1.02, appliedAgg = 1.38, appliedTf = 2.08, kvFloor = 0.56, paceGain = 1.08, clearance = 0.45, safety = 1.15 },
  { from = 465, to = 494, name = "Fuchsroehre Uphill Power", agg = 1.20, tf = 2.05, kv = 0.60, fric = 1.04, appliedAgg = 1.65, appliedTf = 2.22, kvFloor = 0.58, paceGain = 1.10 },
  { from = 495, to = 503, name = "Adenauer Forst Approach", agg = 1.08, tf = 1.96, kv = 0.56, fric = 1.00, appliedAgg = 1.25, appliedTf = 2.05, paceGain = 1.02, clearance = 0.55, safety = 1.15 },
  { from = 504, to = 518, name = "Adenauer Forst Downhill", agg = 1.08, tf = 1.98, kv = 0.58, fric = 0.99, appliedAgg = 1.28, appliedTf = 2.05, kvFloor = 0.56, paceGain = 1.00, clearance = 0.55, safety = 1.15 },
  { from = 519, to = 523, name = "Adenauer Forst Braking", agg = 1.08, tf = 2.05, kv = 0.46, fric = 1.00, appliedAgg = 1.24, appliedTf = 2.15, kvFloor = 0.44, paceGain = 1.00, clearance = 0.60, safety = 1.30 },
  { from = 524, to = 528, name = "Adenauer Forst Chicane Apex", agg = 1.08, tf = 2.05, kv = 0.44, fric = 1.00, appliedAgg = 1.24, appliedTf = 2.28, kvFloor = 0.44, paceGain = 1.00, clearance = 0.65, safety = 1.30 },
  { from = 529, to = 554, name = "Metzgesfeld Flowing Curves", agg = 1.12, tf = 1.95, kv = 0.58, fric = 1.01, appliedAgg = 1.48, appliedTf = 2.15, kvFloor = 0.58, paceGain = 1.10, clearance = 0.50 },
  { from = 555, to = 602, name = "Kallenhard Triple Right", agg = 1.06, tf = 1.92, kv = 0.63, fric = 0.98, appliedAgg = 1.24, appliedTf = 2.00, kvFloor = 0.60, paceGain = 1.00 },
  { from = 603, to = 624, name = "Wehrseifen Hairpin", agg = 1.04, tf = 1.90, kv = 0.54, fric = 0.97, appliedAgg = 1.18, appliedTf = 2.00, kvFloor = 0.46, paceGain = 1.00, clearance = 0.60, safety = 1.15 },
  { from = 625, to = 644, name = "Breidscheid Bridge", agg = 1.10, tf = 1.90, kv = 0.58, fric = 1.00, paceGain = 1.08 },
  { from = 645, to = 664, name = "Ex-Muehle Uphill Climb", agg = 1.12, tf = 1.95, kv = 0.58, fric = 1.00, appliedAgg = 1.32, appliedTf = 2.10, paceGain = 1.03 },
  { from = 665, to = 689, name = "Lauda-Linksknick Full Throttle", agg = 1.20, tf = 2.00, kv = 0.62, fric = 1.04, paceGain = 1.10 },
  { from = 690, to = 714, name = "Bergwerk Blind Right", agg = 1.12, tf = 1.95, kv = 0.56, fric = 1.02, paceGain = 1.10 },
  { from = 715, to = 777, name = "Kesselchen 3km Uphill Power", agg = 1.20, tf = 1.95, kv = 0.64, fric = 1.05, appliedAgg = 1.65, appliedTf = 2.22, paceGain = 1.12 },
  { from = 778, to = 794, name = "Kesselchen S-Curve Apex", agg = 1.06, tf = 1.96, kv = 0.54, fric = 0.98, appliedAgg = 1.22, appliedTf = 2.00, kvFloor = 0.52, paceGain = 1.00, clearance = 0.55, safety = 1.20 },
  { from = 795, to = 822, name = "Mutkurve Fast Blind Sweep", agg = 1.14, tf = 2.00, kv = 0.65, fric = 1.06, appliedAgg = 1.50, appliedTf = 2.22, kvFloor = 0.60, paceGain = 1.10 },
  { from = 823, to = 847, name = "Klostertal S-Curves", agg = 1.14, tf = 2.00, kv = 0.58, fric = 1.03, paceGain = 1.10 },
  { from = 848, to = 869, name = "Steilstrecke Braking", agg = 1.06, tf = 1.90, kv = 0.56, fric = 0.98, appliedAgg = 1.22, appliedTf = 2.05, kvFloor = 0.54, paceGain = 1.00, clearance = 0.50 },
  { from = 870, to = 894, name = "Caracciola-Karussell Banked", agg = 1.08, tf = 1.85, kv = 0.55, fric = 1.00, paceGain = 1.05 },
  { from = 895, to = 917, name = "Hohe Acht Apex", agg = 1.06, tf = 1.94, kv = 0.58, fric = 0.98, appliedAgg = 1.24, appliedTf = 2.02, kvFloor = 0.56, paceGain = 1.00, clearance = 0.55 },
  { from = 918, to = 932, name = "Hedwigshoehe Crest Flow", agg = 1.12, tf = 1.95, kv = 0.60, fric = 1.02, appliedAgg = 1.40, appliedTf = 2.12, kvFloor = 0.56, paceGain = 1.08, clearance = 0.50 },
  { from = 933, to = 959, name = "Wippermann Curb Chicane", agg = 1.08, tf = 1.96, kv = 0.58, fric = 0.99, appliedAgg = 1.30, appliedTf = 2.02, kvFloor = 0.56, paceGain = 1.02, clearance = 0.60, safety = 1.05 },
  { from = 960, to = 979, name = "Eschbach Downhill", agg = 1.08, tf = 1.96, kv = 0.58, fric = 0.99, appliedAgg = 1.30, appliedTf = 2.02, kvFloor = 0.56, paceGain = 1.02, clearance = 0.60, safety = 1.15 },
  { from = 980, to = 1009, name = "Bruennchen Double Rights", agg = 1.12, tf = 1.95, kv = 0.58, fric = 1.02, appliedAgg = 1.38, appliedTf = 2.10, kvFloor = 0.56, paceGain = 1.08, clearance = 0.50 },
  { from = 1010, to = 1032, name = "Eiskurve Off-Camber", agg = 1.08, tf = 1.92, kv = 0.62, fric = 1.00, appliedAgg = 1.32, appliedTf = 1.95, kvFloor = 0.58, paceGain = 1.06 },
  { from = 1033, to = 1049, name = "Pflanzgarten 1 Fast", agg = 1.16, tf = 2.02, kv = 0.60, fric = 1.04, appliedAgg = 1.40, appliedTf = 2.05, kvFloor = 0.58, paceGain = 1.08, clearance = 0.50, safety = 1.10 },
  { from = 1050, to = 1069, name = "Sprunghuegel Airborne Jump", agg = 1.10, tf = 1.95, kv = 0.58, fric = 1.00, appliedAgg = 1.24, appliedTf = 2.05, kvFloor = 0.54, paceGain = 1.02, clearance = 0.55, safety = 1.15 },
  { from = 1070, to = 1094, name = "Pflanzgarten 2 Technical", agg = 1.14, tf = 2.05, kv = 0.64, fric = 1.04, appliedAgg = 1.50, appliedTf = 2.18, kvFloor = 0.60, paceGain = 1.10 },
  { from = 1095, to = 1119, name = "Schwalbenschwanz Uphill", agg = 1.14, tf = 2.00, kv = 0.60, fric = 1.03, appliedAgg = 1.52, paceGain = 1.10 },
  { from = 1120, to = 1139, name = "Kleines Karussell Banked", agg = 1.06, tf = 1.85, kv = 0.55, fric = 0.98, appliedAgg = 1.25, appliedTf = 2.05, paceGain = 1.05 },
  { from = 1140, to = 1164, name = "Galgenkopf Launch Sweeper", agg = 1.16, tf = 2.05, kv = 0.60, fric = 1.03, appliedAgg = 1.68, appliedTf = 2.25, paceGain = 1.10 },
  { from = 1165, to = 1199, name = "Doettinger Hoehe Straight", agg = 1.20, tf = 1.95, kv = 0.66, fric = 1.02, appliedAgg = 1.70, appliedTf = 2.25, paceGain = 1.10 },
  { from = 1200, to = 1210, name = "Antoniusbuche", agg = 1.16, tf = 1.95, kv = 0.62, fric = 1.03, appliedAgg = 1.55, paceGain = 1.10 },
  { from = 1211, to = 1224, name = "Tiergarten 290km/h Braking", agg = 1.10, tf = 1.95, kv = 0.58, fric = 1.00, appliedAgg = 1.25, appliedTf = 2.05, kvFloor = 0.52, paceGain = 1.04, clearance = 0.45, safety = 1.15 },
  { from = 1225, to = 1231, name = "Hohenrain Chicane", agg = 1.05, tf = 1.95, kv = 0.52, fric = 0.98, appliedAgg = 1.18, appliedTf = 2.00, kvFloor = 0.52, paceGain = 1.00, clearance = 0.60, safety = 1.30 },
  { from = 1232, to = 1236, name = "Hohenrain Exit", agg = 1.05, tf = 1.95, kv = 0.62, fric = 0.97, appliedAgg = 1.26, appliedTf = 1.95, kvFloor = 0.60, paceGain = 1.02 },
  { from = 1237, to = 1245, name = "GP Return", agg = 1.05, tf = 1.95, kv = 0.52, fric = 0.98, appliedAgg = 1.18, appliedTf = 2.00, kvFloor = 0.52, paceGain = 1.00, clearance = 0.60, safety = 1.30 },
  { from = 1246, to = 1267, name = "GP Pit Straight", agg = 1.25, tf = 1.88, kv = 0.56, fric = 1.04, appliedAgg = 1.48, appliedTf = 1.95, kvFloor = 0.52, paceGain = 1.08 },
}



-- ============================================================================

-- Dynamic Curvature Lookahead

-- Adapted from Peregrinus Racing (peregrinusRacingAI_v014 / pereAiModule.lua,

-- "calculateCurvature" + "calculateDynamicTargetLength"), licensed free to

-- use/modify with attribution to the original author.

-- ============================================================================



-- Planar (z-flattened) 3-point curvature: |v1 x v2| / (|v1| |v2| * avgLen) = 1/R (in 1/meters).

-- z is zeroed because Nordschleife elevation swings (Fuchsroehre, Doettinger)

-- would otherwise read as fake "corner" curvature.

local function calculateCurvature(pos1, pos2, pos3)

  local v1 = pos2 - pos1

  local v2 = pos3 - pos2

  v1.z = 0

  v2.z = 0

  local l1 = v1:length()

  local l2 = v2:length()

  local avgLen = (l1 + l2) * 0.5

  if avgLen < 1e-4 then return 0 end

  local cross = v1:cross(v2)

  return cross:length() / (l1 * l2 * avgLen + 1e-30)

end



-- Peregrinus curvature constants calibrated for 1/R in 1/m:

-- Straightaways read near 0.0001 (R > 10,000m).

-- Corner entries start around 0.008 (R < 125m).

-- Tight hairpins (Nordkehre, Wehrseifen) reach 0.035 (R ~ 28m).

local PERE_CURV_THRESHOLD = 0.008   -- 1/m; lookahead compression trigger (~R < 125m)

local PERE_KV_SATURATE    = 0.035   -- 1/m; curvature where shrink is deepest (~R < 28m)

local PERE_KV_SHRINK_CAP  = 0.85    -- floor multiplier: max horizon cut at saturation (15%)

local PERE_KV_MIN         = 0.50    -- absolute kv floor: never blind the steering controller

local PERE_KV_STEP_DOWN   = 0.015   -- max kv tightening per node crossing (smooth entry)

local PERE_KV_STEP_UP     = 0.035   -- horizon re-grows smoothly on exit



-- Interior windows of repeated full-throttle telemetry, with room to
-- restore the sector tune before braking or tighter bends.
-- Physical kink locations shared by warm-up and race launches.
local KINK_ZONES = {{id=311,r=280,pace=1.48},{id=744,r=180,pace=1.45},{id=507,r=160,pace=1.18},{id=558,r=85,pace=1.18},{id=458,r=155,pace=1.32}}

local FLAT_OUT_TRIAL_WINDOWS = {
  {347, 360}, -- Kottenborn
  {675, 682}, -- Lauda-Linksknick
  {707, 724}, -- Bergwerk exit into Kesselchen
  {1166, 1187}, -- Doettinger Hoehe
}

local function getSectorTuning(nodeIdx, flatOutTrial)

  local source

  for _, sec in ipairs(SECTOR_TUNINGS) do

    if nodeIdx >= sec.from and nodeIdx <= sec.to then source = sec; break end

  end

  source = source or {name = "Unknown sector", agg = 1.08, tf = 1.95, kv = 0.60, fric = 1.0}

  local elevated = source.name:find('Jump')

  local flatOut = (nodeIdx >= 285 and nodeIdx <= 309) or (nodeIdx >= 466 and nodeIdx <= 490) or (nodeIdx >= 715 and nodeIdx <= 782) or (nodeIdx >= 1140 and nodeIdx <= 1199)

  local aggression = source.appliedAgg or (flatOut and 1.75 or math.min(1.65, source.agg + (elevated and 0.12 or 0.35)))
  if flatOutTrial then
    for _, window in ipairs(FLAT_OUT_TRIAL_WINDOWS) do
      if nodeIdx >= window[1] and nodeIdx <= window[2] then
        aggression = 2.0
        break
      end
    end
  end
  local curbZone = source.name:find('Chicane') or source.name:find('S%-Curves')

    or source.name:find('Karussell') or source.name:find('Wippermann')

  return {

    name = source.name,

    exitPace = nodeIdx >= 207 and nodeIdx < 1232,

    paceGain = source.paceGain or 1,

    agg = aggression,

    tf = source.appliedTf or (source.tf + (elevated and 0 or 0.25)),

    kvFloor = source.kvFloor or PERE_KV_MIN,

    kv = source.kv,

    -- Native AI still measures surface/tire grip; avoid the old 1.85-2x overrides.

    fric = elevated and source.fric or math.min(1.12, source.fric + 0.08),

    -- Peregrinus reduces road-edge clearance at its default 0.5 setting.

    -- Restore the full margin in curb-heavy sectors and leave room elsewhere.

    safety = source.safety or (curbZone and 1.5 or 1.1),

    clearance = source.clearance or (curbZone and 0.75 or 0.50)

  }

end



-- Load a unique module for mission participants instead of competing with

-- Peregrinus for the global virtual path lua/vehicle/ai.lua.

local NATIVE_BOOTSTRAP = [[

  -- v3.4.3: clear every mission-owned gt3/* module, not a fixed list - the

  -- planner tree (coast, grip, pace envelope, obstacle awareness) is required

  -- BY nativeAi, and stale package.loaded entries made a version match skip

  -- the reload entirely. Run 20261111T185156Z proved it: the crest reserve

  -- and lift feather fixes were on disk but the vehicle VM kept the old

  -- modules (crest targets still 294+ km/h, throttle stepped 0.87->0.02 in

  -- one frame, both violating the deployed fixes) and the car crashed at

  -- Flugplatz a third time.

  if ai.gt3NativeRaceVersion ~= 650112 or not ai.signalGo then

    if ai.endGt3TireSession then ai.endGt3TireSession() end

    ai.setMode('disabled')

    for k in pairs(package.loaded) do

      if type(k)=='string' and k:find('^gt3/') then package.loaded[k]=nil end

    end

    local ok, native = pcall(require, 'gt3/nativeAi')

    if not ok or type(native) ~= 'table' or native.gt3NativeRaceVersion ~= 650112 then

      controller.setFreeze(1)

      log('E', 'GT3-Native', 'Native race module failed to load: ' .. tostring(native))

      return

    end

    ai.setMode('disabled')

    ai = native

    package.loaded.ai = native

    log('I', 'GT3-Native', 'Loaded mission-owned native AI guard version ' .. tostring(ai.gt3NativeRaceVersion))

  end

]]



-- These are exported Peregrinus APIs, not generic ai.setParameters fields.

-- Keep stock AI compatible when the optional enhancement is absent.

local function clearanceCommand(tuning, sessionAgg, sessionTf, rosterEntry)

  local style=driverStyle(rosterEntry)

  return string.format([[

    if ai then

      ai.setParameters({gt3SessionAggression=%.4f,gt3SessionTurnForce=%.4f,
          gt3DriverCornerReserve=%.4f,gt3RacecraftAttackPace=%.3f,gt3RacePaceOffset=%.4f})

      ai.setParameters({gt3RaceEnabled = true, gt3RoadEdgeClearance = %.2f, gt3ExitPace = %s, gt3CornerPaceGain = %.3f, gt3SurfaceGripReserve = 1.00, gt3ExitLatVelMult = 0.16, gt3ExitLatGGate = 2.2, gt3StabilitySlipDeg = 6.2, gt3StabilitySeverityRad = 8.0, gt3CrestLoadReserve = 0.70, gt3OpeningLineRepairEnabled = true, gt3LineTrackingEnabled = true, gt3SurfaceCornerBudgetEnabled = true, gt3FrontVelocityConnectionEnabled = true, gt3TirePeakBudgetEnabled = true, gt3NativePowerPaceEnabled = true, gt3ClearAirPaceEnabled = true, gt3BrakeSlewEnabled = true, gt3BrakeTorqueScalingEnabled = true, gt3BrakeTrailFadeEnabled = true, gt3BrakeTorquePaceEnabled = true, gt3PhysicalApproachPaceEnabled = true, understeerThrottleControl = 'off', oversteerThrottleControl = 'on', underSteerBrakeControl = 'off'})

      if not ai.gt3NativeRaceVersion then

        log('W', 'GT3-Native', 'Road guard unavailable: reload vehicle Lua after restarting the mission')

      end

    end

    if ai and ai.setSafetyDistance then ai.setSafetyDistance(%.2f) end

    if ai and ai.setLateralOffsetRange then ai.setLateralOffsetRange(0.15) end

    if ai and ai.setLateralOffsetScale then ai.setLateralOffsetScale(0.10) end

  ]], sessionAgg or tuning.agg, sessionTf or tuning.tf, style.cornerReserve, style.attackPace, fieldPaceOffset(style), tuning.clearance, tostring(tuning.exitPace == true), tuning.paceGain or 1, tuning.safety)

end



function C:init(args)

  -- Native MCP level loading can precede freeroam dependency initialization.

  if extensions and extensions.load then extensions.load("core_multiSpawn");extensions.load("gameplay_seatOccupants") end

  self.mission = args and args.mission

  self:resetState()

  self:loadRoster()

end



function C:loadRoster()

  local data = jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/racers.vehGroup.json')

  if data and data.data then

    self.roster = data.data

    log('I', 'GT3-Governor', string.format('Loaded %d-racer roster for livery/driver display.', #self.roster))

  else

    self.roster = {}

    log('W', 'GT3-Governor', 'Roster file not found; driver names/car numbers unavailable.')

  end

end



function C:resetState()

  self.gt3FlatOutAggressionTrial = false

  self.raceActive = false

  self.playerVehicleId = nil

  self.aiVehIds = self.soloSession and {} or nil

  self.lastNode = {}

  self.stuckState = {}
  self.retirements = {}
  self.contacts, self.contactCount = {}, 0

  self.watchdogTimer = 0

  self.launchError = nil
  self.launchPackets, self.cachedPathPayload = nil, nil

  self.activeAggression = {}

  self.activeTurnForce = {}

  self.activeFrictionMult = {}

  self.activeKv = {}

  self.activeSafety = {}

  self.cachedNodes = nil

  self.cachedAiPath = nil

  self.cachedAiPath = nil

  self.stagedHoldTimer = 0

  self.raceStartTime = 0

  self.raceClock = 0

  self.progressTracker = nil

  self.traceTimer = 0

  self.fullTelemetryIds = nil

  self.fullTelemetrySuppressed = false

  self.surfaceModelContext=nil

  self.playerStartIndex = self.soloSession and 1 or
    math.max(1, math.floor(tonumber(self.mission and self.mission.missionTypeData and self.mission.missionTypeData.playerStartIndex) or 1))

  self.vehicleRosterMap = {}

  self.racecraftState = {}

  self.racecraftAttackHold = {}

  -- Per-car lap / sector timing for the broadcast HUD. Filled by recordTiming()

  -- from the per-frame progress tracker; never drives the governor itself.

  self.timing = {}
  self.timingDiscontinuities = {}

  self.activeRcAgg = {}

  self.activeRcTf = {}

  self.activeRcSafety = {}

  self.activeRcIntent = {}

end



function C:loadSurfaceModelContext()

  local model=jsonReadFile(SURFACE_MODEL_PATH)
  if model and model.stations then self.surfaceModelData=model end

  local expectedHash=model and model.sourceHashes and model.sourceHashes['line_candidate.json']

  if self.surfaceModelContext and self.surfaceModelContext.mapVerified and expectedHash

    and self.surfaceModelContext.sourceHash==expectedHash then return self.surfaceModelContext end

  local context={level=getCurrentLevelIdentifier and getCurrentLevelIdentifier(),mapVerified=false,probes=0,maxHeightErrorM=0}

  if not model or model.level~=context.level or not model.stations then

    context.error='surface model unavailable or wrong level';self.surfaceModelContext=context;return context

  end

  for i=1,#model.stations,100 do

    local row=model.stations[i];local p=vec3(row.preferred)

    local hit=castRay(p+vec3(0,0,1),p-vec3(0,0,1),true,false)

    if not hit or math.abs(hit.pt.z-p.z)>.05 or hit.norm:dot(vec3(row.up))<.98 then

      context.error='live collision landmark mismatch at station '..tostring(row.s)

      self.surfaceModelContext=context;return context

    end

    context.probes=context.probes+1;context.maxHeightErrorM=math.max(context.maxHeightErrorM,math.abs(hit.pt.z-p.z))

  end

  context.mapVerified=true;context.sourceHash=model.sourceHashes['line_candidate.json']

  self.surfaceModelContext=context

  log('I','GT3-Surface',string.format('Verified %d collision landmarks, maximum height error %.5fm',context.probes,context.maxHeightErrorM))

  return context

end



function C:startFullTelemetry()
  if self.fullTelemetryIds then return end
  -- Validation tools call this directly; their capture then keeps running even
  -- though production launches no longer auto-start the recorder.
  self.fullTelemetryRequested=true
  self.fullTelemetrySuppressed=false

  self:loadNodes()

  self.fullTelemetryIds={}

  self.fullTelemetryRunId=os.date('!%Y%m%dT%H%M%SZ')..'_'..tostring(math.floor(os.clock()*1000))

  local nodes={}

  for _,n in ipairs(self.cachedNodes or {}) do nodes[#nodes+1]={n.pos.x,n.pos.y,n.pos.z} end

  local ids={}; if self.playerVehicleId then ids[#ids+1]=self.playerVehicleId end

  for _,id in ipairs(self.aiVehIds or {}) do if id~=self.playerVehicleId then ids[#ids+1]=id end end

  local manifest={runId=self.fullTelemetryRunId,level='gheo_nordschleife_2026',mission='001-Scintilla',sampleHz=25,sectors=SECTOR_TUNINGS,nodes=nodes,vehicles={}}

  -- Full 25 Hz telemetry is expensive. With a 32-car grid we log the player

  -- and the front pack at 25 Hz, the rest of the field at 5 Hz. The governor

  -- trace tick (every 2 s) still records per-car diagnostics for everyone.

  local fullHzCars = {}

  if self.playerVehicleId then fullHzCars[self.playerVehicleId]=true end

  local fullCount = 0

  -- A recorded baseline can lower this so the field keeps a usable frame rate:

  -- the cars beyond the limit still log, at 5 Hz.

  local fullHzLimit = self.gt3FullHzLimit or 6

  for _,id in ipairs(self.aiVehIds or {}) do

    if id~=self.playerVehicleId and fullCount < fullHzLimit then

      fullHzCars[id]=true; fullCount=fullCount+1

    end

  end

  for _,id in ipairs(ids) do

    local veh=be:getObjectByID(id)

    if veh then

      local sampleHz = fullHzCars[id] and 25 or 5

      local config={runId=self.fullTelemetryRunId,mission=manifest.mission,level=manifest.level,sampleHz=sampleHz,outputRoot=FS:getUserPath(),

        role=(id==self.playerVehicleId and not self:isAllAi()) and 'player' or 'ai',nodes=nodes,sectors=SECTOR_TUNINGS,

        vehicleConfig=raceConfigPath(veh,id),vehicleModel=veh.getJBeamFilename and veh:getJBeamFilename()}

      veh:queueLuaCommand('extensions.load("gt3FullTelemetry"); if extensions.gt3FullTelemetry then extensions.gt3FullTelemetry.start('..serialize(config)..') end')

      self.fullTelemetryIds[#self.fullTelemetryIds+1]=id

      manifest.vehicles[#manifest.vehicles+1]={id=id,role=config.role,model=config.vehicleModel,config=config.vehicleConfig,sampleHz=sampleHz}

    end

  end

  jsonWriteFile('gt3_fulltelemetry_'..self.fullTelemetryRunId..'_manifest.json',manifest,true)

end



function C:stopFullTelemetry(reason)

  self.fullTelemetrySuppressed=true

  for _,id in ipairs(self.fullTelemetryIds or {}) do

    local veh=be:getObjectByID(id)

    if veh then veh:queueLuaCommand('if extensions.gt3FullTelemetry then extensions.gt3FullTelemetry.stop('..serialize(reason or 'race_stop')..') end') end

  end

  self.fullTelemetryIds=nil

end



function C:updateFullTelemetry(dtSim)

  if not self.raceActive or self.fullTelemetrySuppressed then return end
  if not self.fullTelemetryIds then
    -- Opt-in only: a normal race writes no capture and pays nothing for it.
    if not (FULL_TELEMETRY_AUTO or self.fullTelemetryRequested) then return end
    self:startFullTelemetry()
  end
  self.fullTelemetryClock=(self.fullTelemetryClock or 0)+(dtSim or 0)
  -- The governor context follows the sector tuning, not the frame. 5 Hz keeps
  -- contextAgeSim meaningful and cuts the per-car command traffic fivefold.
  if (self.fullTelemetryContextAt or -1)+0.2>self.fullTelemetryClock then return end

  self.fullTelemetryContextAt=self.fullTelemetryClock

  for _,id in ipairs(self.fullTelemetryIds or {}) do

    local veh=be:getObjectByID(id)

    if veh then

      local n=self.lastNode[id] or 0; local tuning=getSectorTuning(n, self.gt3FlatOutAggressionTrial)

      local k=self.nodeCurvFwd and self.nodeCurvFwd[n+1]

      local context={missionSimTime=self.fullTelemetryClock,govAgg=self.activeAggression[id],govTf=self.activeTurnForce[id],govKv=self.activeKv[id],

        govFric=self.activeFrictionMult[id],govSafety=self.activeSafety[id],govClearance=(self:isAllAi() or id~=self.playerVehicleId) and tuning.clearance or nil,

        kappaAhead=k,curvApplied=self.activeKv[id] and self.activeKv[id]<tuning.kv or false}

      veh:queueLuaCommand('if extensions.gt3FullTelemetry then extensions.gt3FullTelemetry.setContext('..serialize(context)..') end')

    end

  end

end



-- Strictly acquires vehicle IDs without ever polling non-existent variables

function C:updateVehicleIds(transData)

  -- State transitions keep the authoritative roster in transitionStack. BeamNG

  -- may call the mission hook with nil transData after the stack was populated.

  if self.mission and self.mission.mgr and self.mission.mgr.states then

    for _,st in pairs(self.mission.mgr.states.states or {}) do

      local stack=st.transitionStack

      if st.active and stack and stack.aiVehIds and #stack.aiVehIds>0 then

        local roster={}

        for _,id in ipairs(stack.aiVehIds) do roster[#roster+1]=id end

        self.aiVehIds=roster

      end

    end

  end

  -- 1. Direct transition payload

  if transData and transData.aiVehIds and #transData.aiVehIds > 0 then

    local roster={}

    for _,id in ipairs(transData.aiVehIds) do roster[#roster+1]=id end

    self.aiVehIds = roster

  end



  -- 2. Authoritative player ID from flowgraph variables

  if self.mission and self.mission.mgr and self.mission.mgr.variables then

    local pId = self.mission.mgr.variables:get('playerId')

    -- Spectating another car updates the flowgraph player variable. Capture

    -- the enrolled human once per session; camera focus is a separate role.

    if not self.playerVehicleId and pId and tonumber(pId) and tonumber(pId) > 0 then

      self.playerVehicleId = tonumber(pId)

    end

  end



  -- 3. AI-vs-AI mode: the player's vehicle is driven by the same native AI

  -- engine as the enrolled racers (copy the roster; never mutate the

  -- flowgraph's transitionStack table).

  if self:isAllAi() and self.playerVehicleId then

    local roster=self.aiVehIds or {}

    local enrolled=false

    for _,id in ipairs(roster) do if id==self.playerVehicleId then enrolled=true;break end end

    if not enrolled then roster[#roster+1]=self.playerVehicleId end

    self.aiVehIds=roster

  end



  -- Build vehicle -> roster entry mapping so the UI can show driver names

  -- and car numbers. Roster entries are assigned in spawn order: the player

  -- takes playerStartIndex, AI racers fill the remaining slots in order.

  if self.aiVehIds then

    local roster = self.roster or {}

    local playerSlot = self.playerStartIndex or 1

    local rosterIdx = 1

    self.vehicleRosterMap = {}

    -- The supplied player car is additional to the spawned vehicle group.

    -- Never wrap a short group and give two cars the same driver/number.

    local numbers = {}

    for _,entry in ipairs(roster) do if entry.carNumber then numbers[tostring(entry.carNumber)] = true end end

    local fallbackNumber = 1

    local function identity(slot)

      if roster[slot] then return roster[slot] end

      while numbers[tostring(fallbackNumber)] do fallbackNumber=fallbackNumber+1 end

      local number=tostring(fallbackNumber);numbers[number]=true

      local styleIndex = ((math.max(1, slot - #roster) - 1) % #FALLBACK_DRIVER_STYLES) + 1
      return {driverName=string.format('GT3 %02d',slot),carNumber=number,
        driverStyle=FALLBACK_DRIVER_STYLES[styleIndex]}

    end

    if self.playerVehicleId then self.vehicleRosterMap[self.playerVehicleId]=identity(playerSlot) end

    for _, id in ipairs(self.aiVehIds) do

      if id ~= self.playerVehicleId then

        if rosterIdx==playerSlot then rosterIdx=rosterIdx+1 end

        self.vehicleRosterMap[id] = identity(rosterIdx)

        rosterIdx=rosterIdx+1

      end

    end

  end



  self:updatePaceOffsetMean()

  -- Never infer a partial grid from vehicles while asynchronous spawning is in

  -- progress, or enroll ambient vehicles as mission racers.

end



-- Loads 3D track pathnode geometry from race.race.json for sector tracking

function C:loadNodes()

  if self.cachedNodes then return end

  local data = jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json')

  if not data or not data.pathnodes then

    data = jsonReadFile('mods/unpacked/scintillagt3races/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json')

  end

  if data and data.pathnodes then

    self.cachedNodes = {}

    for i, pn in ipairs(data.pathnodes) do

      table.insert(self.cachedNodes, {

        id = i - 1,

        pos = vec3(pn.pos[1], pn.pos[2], pn.pos[3]),

        radius = pn.radius or 35

      })

    end

    self.progressTracker=raceProgress.new(self.cachedNodes)

    log('I', 'GT3-Governor', string.format('Loaded %d track nodes for Nordschleife sector governor.', #self.cachedNodes))



    -- Precompute planar curvature per node + forward-max over the calibrated

    -- window so each node crossing knows the tightest bend coming AT/IN FRONT

    -- of the car, not just behind it. This is the lookahead-horizon signal.

    self.nodeCurv    = {}

    self.nodeCurvFwd = {}

    local cnt = #self.cachedNodes

    for i = 1, cnt do

      local a = self.cachedNodes[i].pos

      local b = self.cachedNodes[(i % cnt) + 1].pos

      local c = self.cachedNodes[((i + 1) % cnt) + 1].pos

      self.nodeCurv[i] = calculateCurvature(a, b, c)

    end

    local fwdWindow = 120.0  -- six typical 20 m node steps ahead

    for i = 1, cnt do

      local walked, best, j = 0.0, self.nodeCurv[i], i

      while walked < fwdWindow do

        j = (j % cnt) + 1

        walked = walked + (self.cachedNodes[j].pos - self.cachedNodes[(j == 1) and cnt or (j - 1)].pos):length()

        if self.nodeCurv[j] > best then best = self.nodeCurv[j] end

      end

      self.nodeCurvFwd[i] = best

    end

    local maxCurv = 0.0

    for _, k in ipairs(self.nodeCurv) do if k > maxCurv then maxCurv = k end end

    log('I', 'GT3-Governor', string.format(

      'Curvature map built: %.0fm forward window, max node curvature %.4f (1/R=%.0fm).', fwdWindow, maxCurv, 1.0 / math.max(maxCurv, 1e-6)))

  end

end



-- Resolves the authoritative AI waypoint list for the circuit

function C:getRaceAiPath()

  if self.cachedAiPath and #self.cachedAiPath > 0 then

    return self.cachedAiPath

  end



  if self.mission and self.mission.race and self.mission.race.aiPath and #self.mission.race.aiPath > 0 then

    self.cachedAiPath = self.mission.race.aiPath

    return self.cachedAiPath

  end



  local racePath = require('/lua/ge/extensions/gameplay/race/path')("GT3 Race")

  local raceJson = jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json')

  if not raceJson then

    raceJson = jsonReadFile('mods/unpacked/scintillagt3races/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json')

  end

  if raceJson then

    racePath:onDeserialized(raceJson)

    racePath:autoConfig()

    -- Native noOfLaps only loops when the final waypoint repeats the first.

    -- Preserve racePath's list and close the mission-owned copy explicitly.

    local ap = require('gt3/nativeRaceRoute').closed(racePath:getAiPath())

    if ap and #ap > 0 then

      self.cachedAiPath = ap

      log('I', 'GT3-Governor', string.format('Resolved %d AI waypoints from race path definition.', #ap))

      return self.cachedAiPath

    end

  end

  return nil

end



-- STAGING: Freezes gearbox & locks brakes strictly on AI opponents (never calls ai.setMode('stop'))

function C:stageGrid(transData)

  self:stopFullTelemetry('staged_or_finished')

  self.raceActive = false
  self.retirements = {}
  self.contacts, self.contactCount = {}, 0

  -- A restart must not inherit the previous attempt's clock. getRaceState()

  -- reports 'finished' whenever the clock is beyond a second, so a stale clock

  -- painted CHEQUERED over the grid on the second run.

  self.raceClock = 0

  self.raceStartTime = 0

  -- Fresh attempt, fresh timing: old lap/sector/finish times must not survive.

  self.timing = {}
  self.timingDiscontinuities = {}

  self:updateVehicleIds(transData)

  if not self.aiVehIds or #self.aiVehIds == 0 then return end



  for _, id in ipairs(self.aiVehIds) do

    if self:isAllAi() or id ~= self.playerVehicleId then

      local veh = be:getObjectByID(id)

      if veh then

        veh:queueLuaCommand([[

          controller.setFreeze(1)

          electrics.values.parkingbrake = 1

          electrics.values.brake = 1

          electrics.values.throttle = 0

        ]])

      end

    end

  end

  log('I', 'GT3-Governor', string.format('Grid staged: %d AI opponents locked motionless on grid.', #self.aiVehIds))

end



-- GREEN FLAG: Unfreezes opponents and launches full native AI driving engine at max GT3 race pace

function C:startRaceLaunch(transData)

  if self.launchError then return end

  local ok, err = xpcall(function() self:launchRaceChecked(transData) end, debug.traceback)

  if not ok then

    self.launchError = tostring(err)

    self:stageGrid(transData)

    log('E', 'GT3-Governor', 'Launch failed; grid held: '..self.launchError)

    if ui_message then ui_message('GT3 grid setup failed. Restart the race with fresh vehicles.',10,'gt3') end

  end

end



-- The race file is the one grid definition. The warm-up seating, the launch
-- guard and the rolling start all read this list, so no car can sit in one
-- place in the garage and in another place during the roll.
local RACE_FILE = '/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json'

local function readRaceData()
  local data = jsonReadFile and jsonReadFile(RACE_FILE)
  if not data or not data.startPositions then
    data = jsonReadFile and jsonReadFile('mods/unpacked/scintillagt3races'..RACE_FILE)
  end
  return data
end

-- Grid slots in grid order: pole first. Both the warm-up and the rolling start
-- take their positions from this list.
function C:gridSlots()
  local slots = {}
  local data = readRaceData()
  for _, position in ipairs(data and data.startPositions or {}) do
    if position.group == 'start' and position.pos and position.rot then
      slots[#slots+1] = position
    end
  end
  return slots
end

-- One transform for the warm-up grid and the rolling start. The race marker's
-- quaternion supplies the heading; map.safeTeleport applies the same vehicle
-- forward-axis correction in both phases.
function C:gridSlotTransform(slot)
  if not slot or not slot.pos or not slot.rot then return nil end
  local point=vec3(slot.pos[1],slot.pos[2],slot.pos[3])
  local yaw=2*math.atan2(slot.rot[3],slot.rot[4])
  local dir=vec3(-math.sin(yaw),math.cos(yaw),0)
  local up=vec3(0,0,1)
  return point,dir,up,quatFromDir(dir,up)
end

-- The player's slot when the garage has no choice of its own: the file's
-- Player Start entry. A session that invents its own default (it used to be
-- ceil(n/2)) puts the player in a different slot from the one the grid shows.
function C:playerGridSlot()
  for index, slot in ipairs(self:gridSlots()) do
    if slot.name == 'Player Start' then return index end
  end
  return nil
end

-- The start-grid guard must allow the whole grid, not just the cars on it:
-- the grid is long and its front slot sits hundreds of metres behind pathnode
-- 0, so an allowance sized from the car count alone rejected the field.
function C:gridAllowance(start)
  local allowance = math.max(150, #(self.aiVehIds or {}) * 20 + 50)
  if not start or not start.pos then return allowance end
  for _, slot in ipairs(self:gridSlots()) do
    local d = math.sqrt(start.pos:squaredDistance(vec3(slot.pos[1], slot.pos[2], slot.pos[3]))) + 50
    if d > allowance then allowance = d end
  end
  return allowance
end

-- Seat the AI on the grid. The player's slot is skipped, so the n-th AI takes
-- the n-th free slot: the same rule the rolling start uses for its cars.
function C:seatGridSlots(ids, playerSlot)
  local grid = self:gridSlots()
  if #grid == 0 then return 0 end
  local seated, index = 0, 0
  for _, id in ipairs(ids or {}) do
    repeat index = index + 1 until index > #grid or index ~= playerSlot
    local slot = grid[index]
    if not slot then break end
    local car = be:getObjectByID(id)
    if car and car.getPosition then
      local point,_,_,rotation=self:gridSlotTransform(slot)
      if point and rotation then
        local moved = car:getPosition():squaredDistance(point) > 1
        map.safeTeleport(id,point.x,point.y,point.z,rotation.x,rotation.y,rotation.z,rotation.w,
          true,nil,false,true,true)
        if moved then seated = seated + 1 end
      end
    end
  end
  if seated > 0 then
    log('I', 'GT3-Governor', string.format('Seated %d racers on the race grid.', seated))
  end
  return seated
end

-- The formation launch boots a full native-AI stack and a 20 km path in each
-- car. Spread over frames it is one vehicle VM per tick instead of six in the
-- frame the pack is released, which is what stalled the countdown.
function C:queueLaunchPacket(veh, commands)

  self.launchPackets = self.launchPackets or {}

  self.launchPackets[#self.launchPackets+1] = {id=veh:getID(), veh=veh, commands=commands}

end

-- The garage's formation hold has to travel with its car's launch, or it would
-- reach a car that has no AI path yet.
function C:queueLaunchCommand(id, command)

  if not self.launchPackets then return false end

  for _, packet in ipairs(self.launchPackets) do

    if packet.id == id then packet.commands[#packet.commands+1] = command; return true end

  end

  return false

end

function C:launchRaceChecked(transData, sessionMode, formationSlots)

  self:updateVehicleIds(transData)

  -- A formation launch is the start of a race, so the counter starts at zero.
  -- The garage contact test and the previous race must not carry into it.
  if sessionMode == 'formation' then
    self.contacts, self.contactCount = {}, 0
  end
  -- Any launch hands the player's car to the AI: warm-up parks it, formation
  -- drives it. The green flag is the only place ownership can return.
  self:setPlayerDriver('ai')

  if not self.aiVehIds or #self.aiVehIds == 0 then

    log('W', 'GT3-Governor', 'startRaceLaunch: aiVehIds not ready yet, deferring launch.')

    return

  end

  if self.raceActive then return end

  self:loadNodes()

  local start=self.cachedNodes and self.cachedNodes[1]

  -- An interrupted multiSpawn job can leave racers at its temporary spawn

  -- location near Doettinger Hoehe. Never send those cars toward waypoint 1

  -- through the nearby barrier as if the grid had completed setup.

  local ids = self.aiVehIds
  if sessionMode == 'warmup' then
    ids = {}
    for _, id in ipairs(self.aiVehIds) do
      if id ~= self.playerVehicleId then ids[#ids+1] = id end
    end
  elseif formationSlots then
    ids = {}
    for _, slot in ipairs(formationSlots) do ids[#ids+1] = slot.id end
  end
  local garageSeats=sessionMode=='warmup' and self.sessionFlow and self.sessionFlow.garageSlots
  if garageSeats then
    for _,id in ipairs(ids) do
      local seat=assert(garageSeats[id],'Missing pit assignment')
      local a,b=seat.pos,seat.rot
      map.safeTeleport(id,a.x,a.y,a.z,b.x,b.y,b.z,b.w,true,nil,false,true,true)
    end
  elseif sessionMode=='warmup' then self:seatGridSlots(ids,self.playerStartIndex) end

  if sessionMode == 'warmup' then

    -- The player is parked during the warm-up, so it is not in ids: warm its
    -- AI stack now or the formation launch has to boot it in the countdown
    -- frame, which is exactly the stall this avoids.
    local player = be:getObjectByID(self.playerVehicleId)

    if player then player:queueLuaCommand(NATIVE_BOOTSTRAP) end

  end

  for _,id in ipairs(sessionMode == 'formation' and {} or ids) do

    local veh=assert(be:getObjectByID(id),'Grid participant missing: '..tostring(id))

    if start and veh.getPosition then

      local position=veh:getPosition()

      local target=garageSeats and garageSeats[id].pos or start.pos
      local allowance=garageSeats and 15 or self:gridAllowance(start)

      assert(position and position:squaredDistance(target)<=allowance*allowance,
        'Participant outside assigned position: '..tostring(id)..
        ' ('..(position and math.floor(math.sqrt(position:squaredDistance(target))) or -1)..' m from target)')

    end

  end

  if not sessionMode then
    self.raceActive = true
    self.raceStartTime = os.clock()
    self.raceClock = 0
    self.fullTelemetrySuppressed = false
    self.fullTelemetryClock, self.fullTelemetryContextAt = 0, nil
    log('I', 'GT3-Governor', string.format('=== GREEN FLAG! Unleashing %d GT3 AI Opponents ===', #self.aiVehIds))
    ui_message('GREEN FLAG! GT3 Racers Unleashed', 5, 'gt3')
  end

  local aiPath = self:getRaceAiPath()

  if self.cachedPathPayload == nil then self.cachedPathPayload = aiPath and serialize(aiPath) or nil end

  local pathPayload = self.cachedPathPayload

  local totalLaps = (self.mission and self.mission.missionTypeData and self.mission.missionTypeData.lapCount) or 3

  -- Built once for the whole field: these payloads are identical for every car,
  -- and the preview track is a dense node list that used to be rebuilt and
  -- re-serialised six times inside the launch loop.
  self:loadNodes()

  local coastCalibration = serialize(COAST_CALIBRATION)

  local surfaceModelPath = serialize(SURFACE_MODEL_PATH)

  local previewPayload

  do

    local previewNodes = {}

    for _, node in ipairs(self.cachedNodes or {}) do previewNodes[#previewNodes+1] = {node.pos.x, node.pos.y, node.pos.z} end

    previewPayload = serialize(previewNodes)

  end

  local kinkPayload

  do

    local zoneSpecs = KINK_ZONES

    local zones = {}

    for _, zs in ipairs(zoneSpecs) do

      local cn = self.cachedNodes and self.cachedNodes[zs.id+1]

      if cn then zones[#zones+1] = {x=cn.pos.x,y=cn.pos.y,r=zs.r,pace=zs.pace} end

    end

    kinkPayload = serialize(zones)

  end

  local packet = {}

  local queue = function(text) packet[#packet+1] = text end

  -- The garage owns the preheat. The launch applies the choice that is on the
  -- car instead of hard-coding a soak over the setting made in the KTS tyre
  -- menu; `soaked` with no explicit temperature is the shipped front-axle soak
  -- the solo pace was calibrated on. It goes to the whole field: the compound
  -- and the blanket are a session condition, not a per-car upgrade.
  local sessionFlow = self.sessionFlow
  local preheatMode = sessionFlow and sessionFlow.preheatMode or 'soaked'
  local preheatTemp = sessionFlow and sessionFlow.preheatTemp or nil
  local preheatCall
  if preheatMode == 'soaked' and preheatTemp == nil then
    preheatCall = "kts.preheatTyres('soaked', nil, {cornerTargets={FL=120,FR=120}})"
  else
    preheatCall = string.format('kts.preheatTyres(%q, %s)', preheatMode,
      preheatTemp and tostring(math.floor(preheatTemp)) or 'nil')
  end
  local preheatNote = 'Tire preheat at launch: '..preheatMode
    ..(preheatTemp and (' '..math.floor(preheatTemp)..' C') or ' (per-wheel)')



  for index, id in ipairs(ids) do

    local veh = be:getObjectByID(id)

    if veh then

      if sessionMode == 'formation' then
        -- Race start: fresh tyres and pre-warm-up fuel for every car.
        local sf=self.sessionFlow
        local fuelL=id==self.playerVehicleId and sf and sf.setup and tonumber(sf.setup.fuel) or nil
        local compound=(sf and sf.compound) or 'medium'
        queue(string.format("if not extensions.gt3PitService then extensions.load('gt3PitService') end; local pit=extensions.gt3PitService; if pit then pit.prepareRace(%q,{compound=%q,fuelL=%s,gridReset=true}) end",
          tostring(sf and sf.token or 0),compound,fuelL and string.format('%.1f',fuelL) or 'nil'))
      end

      self.lastNode[id] = 0

      self.stuckState[id] = nil

      local initTuning = getSectorTuning(0, self.gt3FlatOutAggressionTrial)

      self.activeSafety[id] = initTuning.safety

      self.activeAggression[id] = initTuning.agg

      self.activeTurnForce[id] = initTuning.tf

      self.activeFrictionMult[id] = initTuning.fric

      self.activeKv[id] = initTuning.kv



      -- 1. Unfreeze gearbox, release all brakes, configure GT3 powertrain & safety assists

      queue(NATIVE_BOOTSTRAP .. '\n' .. [[

        controller.setFreeze(0)

        if controller.mainController then controller.mainController.setFreeze(0) end

        electrics.values.parkingbrake = 0

        electrics.values.brake = 0

        electrics.values.throttle = 0

        if ai.beginGt3TireSession then ai.beginGt3TireSession() end

        -- Grid placement resets every car, including the opponents that
        -- drove the warm-up. Bring the whole field back up to temperature.
        local kts=extensions and rawget(extensions,'luukstyrethermalsandwear')
        if kts and kts.preheatTyres then
          -- The garage's choice is emitted below as a literal call. With no
          -- explicit choice it is the shipped soak: the front axle has no
          -- drive torque and no brake heat path in KTS (race profile
          -- brakeConductance is 0), so from the launch soak it only cools
          -- (-0.028 C/s at 97 percent reserve); starting the fronts above the
          -- working window keeps the lap inside it, rears on the per-profile
          -- default.
          ]] .. preheatCall .. [[

          log('I','GT3-Governor',]] .. string.format('%q', preheatNote) .. [[)
        else
          log('W','GT3-Governor','Tire preheat unavailable; launching on cold tires')
        end



        if controller and controller.getControllerSafe('gt3PitLimiter') then

          controller.getControllerSafe('gt3PitLimiter').enabled = false

        end

      ]])



      -- 2. Unleash Peregrinus-enhanced racing AI engine

      if self:isAllAi() or id ~= self.playerVehicleId or not sessionMode then
        queue([[local tc=controller.getController('gt3TractionControl'); if tc then tc.setLevel(1) end]])
      end

      local launchCmd

      if pathPayload then

        launchCmd = string.format([[

          if ai then

            if ai.signalGo then ai.signalGo() end

            ai.setRacing(true)

            ai.driveUsingPath({

              wpTargetList = %s,

              raceMode = "on",

              avoidCars = "on",

              noOfLaps = %d,

              aggression = %.2f,

              safetyDistance = 0.5,

              lateralOffsetRange = 0.15,

              lateralOffsetScale = 0.10,

              shortestPathBias = 0.7

            })

            ai.setSpeedProfileMode('Back')

            ai.setSpeedMode('off')

            ai.setSpeed(nil)

            ai.setParameters({

              turnForceCoef = %.2f,

              lookAheadKv = %.2f,

              staticFrictionCoefMult = %.2f,

              throttleSkill = 1.0,

              brakeSkill = 1.0,

              safetyDistance = 0.5,

              shortestPathBias = 0.7,

              understeerThrottleControl = 'off',

              oversteerThrottleControl = 'on',

              throttleTcs = 'on'

            })

          end

        ]], pathPayload, totalLaps, initTuning.agg, initTuning.tf, initTuning.kv, initTuning.fric)

      else

        launchCmd = string.format([[

          if ai then

            if ai.signalGo then ai.signalGo() end

            ai.setRacing(true)

            ai.setAggression(%.2f)

            ai.setSpeedProfileMode('Back')

            ai.setSpeedMode('off')

            ai.setSpeed(nil)

            ai.setParameters({

              turnForceCoef = %.2f,

              lookAheadKv = %.2f,

              staticFrictionCoefMult = %.2f,

              throttleSkill = 1.0,

              brakeSkill = 1.0,

              safetyDistance = 0.5,

              shortestPathBias = 0.7,

              understeerThrottleControl = 'off',

              oversteerThrottleControl = 'on',

              throttleTcs = 'on'

            })

          end

        ]], initTuning.agg, initTuning.tf, initTuning.kv, initTuning.fric)

      end

      queue(NATIVE_BOOTSTRAP .. launchCmd .. clearanceCommand(initTuning,nil,nil,self.vehicleRosterMap[id]))

      local coastModel=veh.getJBeamFilename and veh:getJBeamFilename() or ''

      local coastConfig=raceConfigPath(veh,id)

      queue('if ai.setGt3CoastCalibration then ai.setGt3CoastCalibration('..coastCalibration..','..serialize(coastModel)..','..serialize(coastConfig)..') end')

      local surfaceConfig=coastConfig
      if sessionMode and coastModel == 'scintilla' then
        -- The grid uses the same chassis, with per-opponent wing settings.
        -- A garage reload can also clear partConfig on the enrolled player.
        local configName=coastConfig:match('([^/]+)%.pc$') or coastConfig
        local livery
        for _, entry in ipairs(self.roster) do
          if entry.config == configName then livery=entry.config; break end
        end
        if id == self.playerVehicleId or (livery and livery == configName) then
          surfaceConfig='sro_gt3_sequential'
        end
      end
      local surfaceContext=deepcopy(self:loadSurfaceModelContext())

      surfaceContext.widthM=veh.getInitialWidth and veh:getInitialWidth();surfaceContext.lengthM=veh.getInitialLength and veh:getInitialLength()

      queue('if ai.loadGt3SurfaceModel then local ok=ai.loadGt3SurfaceModel('..surfaceModelPath..','..serialize(coastModel)..','..serialize(surfaceConfig)..','..serialize(surfaceContext)..'); ai.setParameters({gt3SurfaceLineEnabled=ok and '..tostring(SURFACE_LINE_ENABLED)..',gt3SurfaceForceEnabled=ok and '..tostring(SURFACE_FORCE_ENABLED)..',gt3OpeningLineRepairEnabled=ok and '..tostring(OPENING_LINE_REPAIR_ENABLED)..',gt3LineTrackingEnabled='..tostring(LINE_TRACKING_ENABLED)..',gt3SurfaceCornerBudgetEnabled='..tostring(SURFACE_CORNER_BUDGET_ENABLED)..',gt3FrontVelocityConnectionEnabled='..tostring(FRONT_VELOCITY_CONNECTION_ENABLED)..',gt3TirePeakBudgetEnabled='..tostring(TIRE_PEAK_BUDGET_ENABLED)..',gt3NativePowerPaceEnabled='..tostring(NATIVE_POWER_PACE_ENABLED)..',gt3ClearAirPaceEnabled='..tostring(CLEAR_AIR_PACE_ENABLED)..',gt3BrakeSlewEnabled='..tostring(BRAKE_SLEW_ENABLED)..',gt3BrakeTorqueScalingEnabled='..tostring(BRAKE_TORQUE_SCALING_ENABLED)..',gt3BrakeTrailFadeEnabled='..tostring(BRAKE_TRAIL_FADE_ENABLED)..',gt3BrakeTorquePaceEnabled='..tostring(BRAKE_TORQUE_PACE_ENABLED)..',gt3PhysicalApproachPaceEnabled='..tostring(PHYSICAL_APPROACH_PACE_ENABLED)..',gt3StabilitySlipDeg=6.2,gt3StabilitySeverityRad=8.0,gt3SurfaceGripReserve=1.00}) end')

      local standaloneSettings=getStandaloneSettings(self,surfaceContext,self.vehicleRosterMap[id])

      if standaloneSettings~='' then

        queue('if ai and ai.setParameters then ai.setParameters({'..standaloneSettings..'}) end')

      end

      -- Solo telemetry validated this heading correction through Kesselchen.
      -- A multi-car grid has its own lane transitions and uses the prior join.
      local headingZone=#self.aiVehIds==1 and '{13143.594,15143.594}' or 'false'
      queue('if ai and ai.setParameters then ai.setParameters({gt3HeadingTransportZone='..headingZone..'}) end')

      local previewNodes={}

      self:loadNodes()

      -- The preview track is serialised once, before the loop.

      queue('if ai and ai.setGt3Track then ai.setGt3Track('..previewPayload..') end')

      -- v3.4.12: declare the proven-crash kink zones by world position so

      -- crestCaps applies horizontal caps ONLY here (raw 3-point curvature

      -- over-reads ordinary bends and cost the capped lap ~90 s). Zone pace

      -- Historical node numbers below refer to the original telemetry. Pace squared scales the cap for Flugplatz crest-following kinks 1.42 (the

      -- user's override lap passed the complex at a flat 210 - crashes all

      -- happened at 212-225 with crest arrival 217-239), Kesselchen 1.2

      -- (v3.4.12.1, telemetry 20261112T192534Z: the clean full lap transited

      -- 550-557 at 129-160 with lateral usage only 0.45-0.59 of measured

      -- grip; pace 1.2 puts the caps at 158-191, still under the 197 km/h

      -- 555 crash speed of the uncapped 035206Z lap), Adenauer Forst 1.0

      -- (v3.4.12.2, crash 20261112T194504Z: the engine's horizon saw the

      -- corner only ~70 m out at 177 km/h - target collapsed 155->77 in one

      -- node - and full brake + 8.5 deg slip snap-spun the car into the

      -- barrier, dmg 1461; the 035206Z lap already paid 383 there and the

      -- clean 192534Z lap survived blind on 2.9 g peaks - a coin flip. Zone

      -- caps 115/134 at n361-367 bake the constraint into the plan ~150 m

      -- early so the approach is paced for the apex instead of discovering

      -- it at braking-impossible distance), Fuchsroehre entry 1.0 (v3.4.12.3,

      -- crash 20261112T202710Z: identical failure class at n263-266 - the plan

      -- target FLICKERED (163 down, 183 up, then 120->61 collapse) while the

      -- car was at 169-172 with blind targets 197-227 at n259-262; full brake

      -- at 106 with slip building -> 87 deg spin, dmg 3754. The clean lap

      -- survived the same flicker by ~10 km/h only. Menger caps 117-124 at

      -- n262-268 and 80-87 at the tight n269-275 dip, zone r=155 from node

      -- 266 covers n262-275 so the approach is paced ~200 m early). zones=nil

      -- would keep the everywhere behavior for fixtures; a missing zone spec

      -- means the raw caps apply nowhere outside these circles.

      self:loadNodes()

      local zoneSpecs = KINK_ZONES

      local zones={}

      for _,zs in ipairs(zoneSpecs) do

        local cn=self.cachedNodes and self.cachedNodes[zs.id+1]

        if cn then zones[#zones+1]={x=cn.pos.x,y=cn.pos.y,r=zs.r,pace=zs.pace} end

      end

      queue('if ai and ai.setParameters then ai.setParameters({gt3KinkZones='..kinkPayload..'}) end')
      queue('if ai and ai.setParameters then ai.setParameters({gt3RaceDebugCapture='..
        tostring(self.raceDiagnostics == true)..'}) end')

      if sessionMode == 'warmup' then
        queue([[if ai then
          if ai.setGt3SessionPace then ai.setGt3SessionPace('warmup',0) end
          ai.setMode('disabled')
        end
        controller.setFreeze(true)]])
      end

      if sessionMode == 'formation' then

        self:queueLaunchPacket(veh, packet)

      else

        for _, command in ipairs(packet) do veh:queueLuaCommand(command) end

      end

      packet = {}

    end

  end

end



-- Flowgraph State Lifecycle Hooks

-- Pre-race flowgraph states. A scenario restart re-enters one of these while
-- the previous attempt is still on its finish screen (or on track), so they
-- are where the driver is handed back to the GT3 Garage.
local garageStates = {
  ['Start Screen']=true, Setup=true, Countdown=true,
  ['Spawn Vehicles']=true, ['Fade Transition']=true
}

-- Restore the stock graph methods before installing a new session's wrappers.
function C:openGarage(restart)
  local session = self.sessionFlow
  if session then
    if session.phase == 'GARAGE_WARMUP' and not restart then return end
    session:stop()
    self.sessionFlow = nil
  end
  if self.mission and self.mission.gt3ValidationGridSize then return end
  if not (self.mission and self.mission.mgr) then return end
  extensions.load('gt3SessionFlow')
  self.sessionFlow = extensions.gt3SessionFlow.new(self)
  self.sessionFlow:patchGraph()
end

function C:returnToGarage()
  local previous=self.sessionFlow
  local states=self.mission and self.mission.mgr and self.mission.mgr.states
  if not previous or not previous.warmupGrid or not states or not states.startState then return false end
  local finish, race
  for _, state in pairs(states.states or {}) do
    if state.active and (state.name=='Finish Screen' or state.name=='Fail Screen') then finish=state end
    if state.name=='Race' then race=state end
  end
  if not finish or not race or not race.graph or not race.graph.nodes[237] then return false end
  local stack=finish.transitionStack or race.transitionStack
  for _, slot in ipairs(previous.warmupGrid) do
    if not be:getObjectByID(slot.id) then return false end
  end
  states:stopState(finish.id)
  self:openGarage()
  if not self.sessionFlow then return false end
  for _, slot in ipairs(previous.warmupGrid) do
    local p,q=slot.pos,slot.rot
    local car=be:getObjectByID(slot.id)
    if car then
      -- Restore through the same marker transform used to place the warm-up
      -- and rolling grids, including the shared forward-axis correction.
      map.safeTeleport(slot.id,p.x,p.y,p.z,q.x,q.y,q.z,q.w,true,nil,false,true,true)
    end
  end
  self.sessionFlow.warmupDelay=.5
  race.graph.nodes[237].started=false
  race.transitionStack=deepcopy(stack or {})
  states:startState(race.id,race.transitionStack)
  if extensions.ui_router then extensions.ui_router.navigate('play') end
  return true
end

function C:onFlowgraphStateStarted(stateName, state, transData)
  log('I', 'GT3-Governor', 'Flowgraph state started: ' .. tostring(stateName))
  transData = transData or (state and state.transitionStack)
  self:updateVehicleIds(transData)

  local session = self.sessionFlow

  if session then
    -- A restart can begin while the garage is still open or while the field
    -- is forming. A standalone stock Countdown callback leaves it alone.
    local restart = session.enterRequested or session.phase == 'FINISHED' or session.phase == 'RACING'
    if stateName == 'Race' then
      if restart then self:openGarage(true) end
      -- The garage session reads the cached route, which a restart cleared.
      self:loadNodes()
      if self.sessionFlow then
        local ok, err = pcall(self.sessionFlow.enter, self.sessionFlow, transData)
        if not ok then log('E', 'GT3-Governor', 'Garage warm-up failed: ' .. tostring(err)) end
      end
    elseif stateName == 'Finish Screen' or stateName == 'Fail Screen' then
      if extensions.gt3RaceControl and extensions.gt3RaceControl.captureRun then
        pcall(extensions.gt3RaceControl.captureRun,self)
      end
      session.finishedState=self:getRaceState()
      session.finishedState.state='finished'
      session.finishedState.raceActive=false
      session:finish(stateName)
      self:stageGrid(transData)
    elseif restart and garageStates[stateName] and stateName ~= 'Countdown' then
      self.launchError = nil
      self:openGarage(true)
      self:loadNodes()
      self:stageGrid(transData)
    end
    return
  end

  if stateName == 'Race' then
    self:startRaceLaunch(transData)
  elseif garageStates[stateName] then
    self.launchError = nil
    self:openGarage()
    self:stageGrid(transData)
  elseif stateName == 'Finish Screen' or stateName == 'Fail Screen' then
    self:stageGrid(transData)
  end
end

function C:restoreValidationSpawnGroup()
  local saved=self.gt3ValidationSpawnGroup
  if saved and core_multiSpawn and core_multiSpawn.spawnGroup==saved.wrapper then
    core_multiSpawn.spawnGroup=saved.original
  end
  self.gt3ValidationSpawnGroup=nil
end

-- One group entry per opponent. Resolve the named livery with BeamNG's
-- loader and edit a private spawn copy only. The supplied car is separate.
local opponentWings={8,6,10,7,9,8}
local function tuneOpponent(entry,index,roster)
  local name=entry.config
  if type(name)~='string' then return end
  name=name:match('^/?vehicles/scintilla/([%w_]+)%.pc$') or name
  if not name:match('^sro_gt3_[%w_]+$') then return end
  local known=false
  for _,car in ipairs(roster or {}) do
    if name==car.config then known=true break end
  end
  local load=core_vehicle_partmgmt and core_vehicle_partmgmt.buildConfigFromString
  if not known or not load then return end
  local dir='vehicles/scintilla/'
  local path=dir..name..'.pc'
  local ok,source,chosen=pcall(load,dir,path,true)
  if not ok or not chosen or type(source)~='table' or source.partConfigFilename~=path
    or (not source.parts and not source.partsTree) or source.linkedPCFile
    or (source.vars and type(source.vars)~='table') then return end
  local config=deepcopy(source)
  config.vars=config.vars or {}
  config.vars['$spoiler_angle_R']=opponentWings[(index-1)%#opponentWings+1]
  entry.config=config
end

function C:useRaceGrid(matched)
  self:restoreValidationSpawnGroup()
  if not core_multiSpawn or type(core_multiSpawn.spawnGroup)~='function' then return end
  local original=core_multiSpawn.spawnGroup
  local function wrapper(group,amount,options)
    if options and options.name=='gt3-racers' then
      self:restoreValidationSpawnGroup()
      group=deepcopy(group)
      for index,entry in ipairs(group) do
        if entry.model=='scintilla' then
          if matched then entry.config='sro_gt3_sequential'
          else tuneOpponent(entry,index,self.roster) end
        end
      end
    end
    return original(group,amount,options)
  end
  self.gt3ValidationSpawnGroup={wrapper=wrapper,original=original}
  core_multiSpawn.spawnGroup=wrapper
end

function C:onStart()
  local mission = self.mission
  local gridSize = mission and mission.gt3ValidationGridSize
  local settings = mission and mission.lastUserSettings or {}
  local typeData = mission and mission.missionTypeData or {}
  local skillPreset = EVENT_SKILL_VALUES[settings.gt3AiSkill] and settings.gt3AiSkill or 'pro'
  local defaultLaps = math.floor(tonumber(typeData.gt3DefaultLapCount) or tonumber(typeData.lapCount) or 5)
  local requestedLaps = math.floor(tonumber(settings.gt3RaceLaps) or defaultLaps)
  local raceLaps = EVENT_LAP_CHOICES[requestedLaps] and requestedLaps or defaultLaps
  local defaultOpponents = math.floor(tonumber(typeData.gt3DefaultOpponentCount) or tonumber(typeData.racerCount) or 3)
  local requestedOpponents = math.floor(tonumber(settings.gt3OpponentCount) or defaultOpponents)
  local maxOpponents = math.max(1, math.floor(tonumber(typeData.maxRacerCount) or 12))
  local opponentCount = EVENT_OPPONENT_CHOICES[requestedOpponents] and requestedOpponents or defaultOpponents
  opponentCount = math.max(1, math.min(maxOpponents, opponentCount))
  typeData.lapCount, typeData.goalLaps = raceLaps, raceLaps
  typeData.racerCount = opponentCount
  typeData.racerSkill = EVENT_SKILL_VALUES[skillPreset]
  self.soloSession = not gridSize and settings.gt3SoloSession == true
  -- The qualifying flowgraph supplies the player's car directly and must not
  -- let the mission type clamp its zero-opponent spawn back up to one AI.
  typeData.minRacerCount = self.soloSession and 0 or math.max(1, tonumber(typeData.minRacerCount) or 1)
  -- stable is the shipped pace; attack must be requested for this start.
  self.gt3SoloPaceProfile = resolveSoloPaceProfile(settings)
  local variables = mission and mission.mgr and mission.mgr.variables
  if variables then
    -- Reset both values when a reused flowgraph changes session type.
    local fieldSlot = mission.fgVariables and mission.fgVariables.playerStartIndex or
      typeData.playerStartIndex
    -- The field size is a mission setting: info.json racerCount. It used to be
    -- the literal 12 here, so that setting was never read.
    local count = gridSize and gridSize-1 or (self.soloSession and 0 or opponentCount)
    -- The player's slot has to exist inside the field the mission just set, or
    -- a 3-car field keeps slot 6 from the file.
    local slot = math.floor(tonumber(gridSize or (self.soloSession and 1) or fieldSlot) or 1)
    slot = math.max(1, math.min(count+1, slot))
    self.playerStartIndex = slot
    variables:changeInstant('racerCount',count)
    variables:changeInstant('lapCount',raceLaps)
    variables:changeInstant('playerStartIndex',slot)
    if not self.soloSession then self:useRaceGrid(gridSize and true or false) end
  end

  self:stopFullTelemetry('mission_start_reset')
  self:resetState()
  -- A restart must drop the previous attempt's session before the new one
  -- opens, otherwise its graph wrappers and parked grid leak into the run.
  self:openGarage(true)
  self:updateVehicleIds()
  self:loadNodes()
  self:getRaceAiPath()
  if not self.sessionFlow then self:stageGrid() end

  if extensions.gt3CrewChief then
    extensions.reload('gt3CrewChief')
  else
    extensions.load('gt3CrewChief')
  end
  if core_input_actions and core_input_actions.onFileChanged then
    core_input_actions.onFileChanged('/lua/ge/extensions/core/input/actions/gt3_crewchief.json')
  end

  log('I', 'GT3-Governor', '=== GT3 Mission Started - Opponents Staged ===')
end

function C:onVehicleReset(id)

  if self.sessionFlow and self.sessionFlow.phase ~= 'RACING' then return end
  self:updateVehicleIds()
  -- Some manual recoveries move the car less than the progress tracker's
  -- 100 m teleport threshold. Preserve this reset signal until the next timing
  -- sample consumes it, without changing player vehicle controls.
  self.timingDiscontinuities = self.timingDiscontinuities or {}
  self.timingDiscontinuities[id] = true

  if self.playerVehicleId and id == self.playerVehicleId and not self:isAllAi() then

    -- Player vehicle: never touch controls (except in self:isAllAi(), where the

    -- governor drives it like any other racer)

    return

  end



  if self.raceActive and self.aiVehIds then

    for _, aiId in ipairs(self.aiVehIds) do

      if id == aiId then

        local veh = be:getObjectByID(id)

        if veh then

          local curN = self.lastNode[id] or 0

          local tuning = getSectorTuning(curN, self.gt3FlatOutAggressionTrial)

          veh:queueLuaCommand(NATIVE_BOOTSTRAP .. string.format([[

            controller.setFreeze(0)

            if controller.mainController then controller.mainController.setFreeze(0) end

            electrics.values.parkingbrake = 0

            electrics.values.brake = 0

            if ai then

              if ai.signalGo then ai.signalGo() end

              ai.setRacing(true)

              ai.setAggression(%.2f)

              ai.setSpeedProfileMode('Back')

              ai.setSpeedMode('off')

              ai.setSpeed(nil)

              ai.setParameters({

                turnForceCoef = %.2f,

                lookAheadKv = %.2f,

                staticFrictionCoefMult = %.2f,

                throttleSkill = 1.0,

                brakeSkill = 1.0,

                safetyDistance = 0.5,

                shortestPathBias = 0.7,

                understeerThrottleControl = 'off',

                oversteerThrottleControl = 'on',

                throttleTcs = 'on'

              })

            end

          ]], tuning.agg, tuning.tf, tuning.kv, tuning.fric) .. clearanceCommand(tuning,nil,nil,self.vehicleRosterMap[id]))

        end

        break

      end

    end

  end

end



function C:startRollingTiming()
  self.progressTracker = raceProgress.new(self.cachedNodes)
  self.timing = {}
  self.timingDiscontinuities = {}
  self.raceClock = 0
  self.raceStartTime = os.clock()
  self.raceActive = true
  self.fullTelemetrySuppressed = false
  self.fullTelemetryClock = 0
  self.fullTelemetryContextAt = nil
end

function C:onUpdate(dtReal, dtSim, dtRaw)

  -- One car's launch packet per frame: each one boots an AI stack and builds
  -- its path in that vehicle's VM, so six in one frame froze the countdown.
  if self.launchPackets and #self.launchPackets > 0 then

    local packet = table.remove(self.launchPackets, 1)

    for _, command in ipairs(packet.commands) do packet.veh:queueLuaCommand(command) end

  end

  if self.sessionFlow then
    self.sessionFlow:update(dtSim or 0,dtReal,dtRaw)
    if self.sessionFlow.phase ~= 'RACING' then return end
  end

  if self.raceActive then self.raceClock=(self.raceClock or 0)+(dtSim or 0) end

  if self.launchError then self:stageGrid(); return end

  self:updateFullTelemetry(dtSim)

  if not self.cachedNodes or #self.cachedNodes == 0 then

    self:loadNodes()

    if not self.cachedNodes then return end

  end



  -- The roster only changes when the grid spawns or the mission restarts;
  -- rebuilding every car's identity table each frame was pure allocation.
  self.rosterTimer = (self.rosterTimer or 0) + (dtSim or 0)
  if self.rosterTimer >= 0.5 then
    self.rosterTimer = 0
    self:updateVehicleIds()
  end

  -- Flowgraph state fallback detection

  local isRaceActive = false

  local isPreRaceActive = false

  if self.mission and self.mission.mgr and self.mission.mgr.states and self.mission.mgr.states.states then

    for _, st in pairs(self.mission.mgr.states.states) do

      if st.active then

        if st.name == 'Start Screen' or st.name == 'Countdown' or st.name == 'Setup' or st.name == 'Spawn Vehicles' or st.name == 'Fade Transition' then

          isPreRaceActive = true

        elseif st.name == 'Race' then

          isRaceActive = true

        end

      end

    end

  end



  if isRaceActive then

    isPreRaceActive = false

  end



  if isPreRaceActive and self.raceActive then

    self:stageGrid()

    return

  elseif isRaceActive and not self.raceActive then

    self:startRaceLaunch()

  end



  if not self.aiVehIds or #self.aiVehIds == 0 then return end



  -- Pre-race staging enforcement (every 0.25s)

  if not self.raceActive then

    self.stagedHoldTimer = (self.stagedHoldTimer or 0) + (dtSim or 0.02)

    if self.stagedHoldTimer >= 0.25 then

      self.stagedHoldTimer = 0

      for _, id in ipairs(self.aiVehIds) do

        if self:isAllAi() or id ~= self.playerVehicleId then

          local veh = be:getObjectByID(id)

          if veh then

            veh:queueLuaCommand([[

              controller.setFreeze(1)

              electrics.values.parkingbrake = 1

              electrics.values.brake = 1

              electrics.values.throttle = 0

            ]])

          end

        end

      end

    end

    return

  end

  self.traceTimer = self.traceTimer + (dtSim or 0.02)

  if self.traceTimer >= 2 then

    self.traceTimer = 0

    for _, id in ipairs(self.aiVehIds) do

      local veh = be:getObjectByID(id)

      if veh then

        -- Startup ownership guard: native manual-route rebuilds were observed

        -- rewriting the parameter table (aggression 2.0 / turnForce 4.0 while

        -- the mission requested 1.28 / 1.90). Verify the actually-applied

        -- values against the current mission sector tuning every trace tick

        -- and re-issue the mission values when they drift.

        local guardTuning = getSectorTuning(self.lastNode[id] or 0, self.gt3FlatOutAggressionTrial)

        veh:queueLuaCommand(string.format([[

          if ai and ai.getFullTelemetryState then

            local st = ai.getFullTelemetryState()

            local agg = st and st.aggression or -1

            local tf = st and st.turnForceCoef or -1

            local expAgg, expTf = %.4f, %.4f

            if math.abs(agg - expAgg) > 0.02 or math.abs(tf - expTf) > 0.02 then

              log('W', 'GT3-Governor', 'Setting drift detected: aggression ' .. agg .. ' (mission ' .. expAgg .. '), turnForce ' .. tf .. ' (mission ' .. expTf .. ') - re-issuing mission values')

              ai.setAggression(expAgg)

              ai.setParameters({ turnForceCoef = expTf })

            end

          end

        ]], self.activeAggression[id] or guardTuning.agg, self.activeTurnForce[id] or guardTuning.tf))

        if DIAGNOSTICS_ENABLED then
        veh:queueLuaCommand([[

          if ai and ai.getGt3Diagnostics then

            local d = ai.getGt3Diagnostics()

            if d then

              log('I', 'GT3-NativeTrace', string.format(

                'speed=%.1f target=%.1f geometry=%.1f traffic=%.1f curve=%.5f crest=%.5f grip=%.2f correction=%.2f reserve=%.2f clearance=%.2f mode=%s throttle=%.2f brake=%.2f rawThrottle=%.2f rawBrake=%.2f x=%.2f y=%.2f z=%.2f lateralG=%.2f crestReserve=%s crestKz=%.6f crestCap=%.0f capNodes=%d posOrig=%d',

                (d.speed or 0)*3.6, (d.targetSpeed or 0)*3.6,

                (d.geometryTargetSpeed or 0)*3.6, (d.trafficTargetSpeed or 0)*3.6,

                d.curvature or 0, d.verticalCurvature or 0, d.measuredGrip or 0,

                d.targetCorrection or 0, d.roadReserve or -999, d.bodyClearance or -999, tostring(ai.speedMode),

                electrics.values.throttle or 0, electrics.values.brake or 0,

                d.rawThrottle or -1, d.rawBrake or -1, d.x or 0, d.y or 0, d.z or 0, d.lateralG or 0,

                tostring(d.gt3CrestReserve), d.gt3CrestKzMax or 0, d.gt3CrestCapMin or -1, d.gt3CrestCapNodes or 0, d.gt3PlanPosOrig or 0))

            end

          end

        ]])
        end

      end

    end

  end



  -- STUCK WATCHDOG: a wedged or spun AI must never deadlock the race. Detects

  -- vehicles making no progress during the race and re-issues the native launch

  -- (fresh plan), escalating to a hard control reset if still pinned.

  self.watchdogTimer = (self.watchdogTimer or 0) + (dtSim or 0.02)

  if self.watchdogTimer >= 0.5 then

    self.watchdogTimer = 0

    local aiPath = nil

    -- In an AI-driven exhibition the player car is enrolled in the live race
    -- field, but vehicle roster refreshes can replace aiVehIds with the
    -- flowgraph's opponent-only list. Keep the player's AI under the same
    -- stuck recovery watchdog even after those refreshes.
    local watchdogIds = self.aiVehIds
    if self:isAllAi() and self.playerVehicleId then
      local playerEnrolled = false
      for _, id in ipairs(watchdogIds) do
        if id == self.playerVehicleId then playerEnrolled = true; break end
      end
      if not playerEnrolled then
        watchdogIds = {}
        for _, id in ipairs(self.aiVehIds) do watchdogIds[#watchdogIds+1] = id end
        watchdogIds[#watchdogIds+1] = self.playerVehicleId
      end
    end

    for _, id in ipairs(watchdogIds) do

      local veh = be:getObjectByID(id)

      if veh and not self.retirements[id] then

        local p = veh:getPosition()

        local s = self.stuckState[id]

        if s then

          local moved = math.sqrt(p:squaredDistance(s.pos and vec3(s.pos.x, s.pos.y, s.pos.z) or p))

          local pits=self.sessionFlow and self.sessionFlow.pits
          local pit=pits and pits.byId[id]
          if self.sessionFlow and self.sessionFlow.weekend and self.sessionFlow.weekend.global=='red' then
            s.still,s.attempts=0,0
          elseif pit and pit.visit and (pit.phase=='SERVICE' or pit.phase=='RELEASE' or
            pit.phase=='STOP_GO' or pit.phase=='BLUE') then
            -- A directed stationary hold is not a recovery attempt.
            s.still,s.attempts=0,0
          elseif moved > 1.5 then

            -- recovered (or racing normally): reset tracker

            s.pos = { x = p.x, y = p.y, z = p.z }

            s.still = 0

            s.attempts = 0

            s.everMoved = true

          else

            s.still = (s.still or 0) + 0.5

            -- The vehicle runs its own reverse/forward recovery cycles. While
            -- they are active, they replace the 10 s and 20 s relaunch steps:
            -- send no extra plan or steering commands into the car. The
            -- attempts are consumed so they do not fire together when the
            -- grace ends; the 30 s retirement ask still goes through.
            local recoveryGrace = self.recoveryGrace and self.recoveryGrace[id] or 0
            if recoveryGrace > 0 then
              recoveryGrace = math.max(0, recoveryGrace - 0.5)
              self.recoveryGrace[id] = recoveryGrace
              if s.everMoved then
                local passed = s.still > 20 and 2 or (s.still > 10 and 1 or 0)
                if passed > (s.attempts or 0) then s.attempts = passed end
              end
            end

            local relaunch = nil

            if s.everMoved and s.still > 10 and (s.attempts or 0) == 0 then

              s.attempts = 1

              relaunch = 1

            elseif s.everMoved and s.still > 20 and (s.attempts or 0) == 1 then

              s.attempts = 2

              relaunch = 2

            elseif s.everMoved and s.still > 30 and (s.attempts or 0) >= 2 then

              -- Give the vehicle controller the final say if traffic is holding it.
              s.still = 9
              veh:queueLuaCommand('if ai and ai.requestGt3RecoveryRetirement then ai.requestGt3RecoveryRetirement() end')

            end

            if relaunch then

              local tuning = getSectorTuning(self.lastNode[id] or 0, self.gt3FlatOutAggressionTrial)

              if relaunch == 1 then

                -- fresh native plan from the vehicle's current position

                aiPath = aiPath or self:getRaceAiPath()

                local pathPayload = aiPath and serialize(aiPath) or nil

                if pathPayload then

                  veh:queueLuaCommand(string.format([[

                    electrics.values.parkingbrake = 0

                    electrics.values.brake = 0

                    if ai and not ai.gt3RetirementReason then

                      if ai.signalGo then ai.signalGo() end

                      ai.setRacing(true)

                      ai.driveUsingPath({ wpTargetList = %s, raceMode = 'on', avoidCars = 'on',

                        noOfLaps = 1, aggression = %.2f, safetyDistance = 0.5,

                        lateralOffsetRange = 0.15, lateralOffsetScale = 0.10, shortestPathBias = 0.7 })

                      ai.setSpeedProfileMode('Back')

                      ai.setSpeedMode('off')

                      ai.setSpeed(nil)

                      ai.setParameters({ turnForceCoef = %.2f, lookAheadKv = %.2f,

                        staticFrictionCoefMult = %.2f, throttleSkill = 1.0, brakeSkill = 1.0,

                        safetyDistance = 0.5, shortestPathBias = 0.7, understeerThrottleControl = 'off',

                        oversteerThrottleControl = 'on', throttleTcs = 'on' })

                    end

                  ]], pathPayload, tuning.agg, tuning.tf, tuning.kv, tuning.fric))

                  log('W', 'GT3-Governor', string.format('Watchdog: AI %d stuck (>4s no progress) at speed %.1f km/h - re-issued native plan', id, (veh:getVelocity():length() * 3.6)))

                end

              else

                -- hard reset: drop racing state, release brakes, let the plan restart from standstill

                veh:queueLuaCommand([[

                  if ai and ai.gt3RetirementReason then return end

                  if ai then

                    ai.setRacing(false)

                    ai.setSpeed(nil)

                    ai.setSpeedMode('normal')

                  end

                  electrics.values.parkingbrake = 0

                  electrics.values.brake = 0

                  controller.setFreeze(0)

                  if controller.mainController then controller.mainController.setFreeze(0) end

                ]])

                veh:queueLuaCommand(string.format([[

                  if ai and not ai.gt3RetirementReason then

                    if ai.signalGo then ai.signalGo() end

                    ai.setRacing(true)

                    ai.setSpeedProfileMode('Back')

                    ai.setSpeedMode('off')

                    ai.setSpeed(nil)

                    ai.setParameters({ turnForceCoef = %.2f, lookAheadKv = %.2f,

                      staticFrictionCoefMult = %.2f, throttleSkill = 1.0, brakeSkill = 1.0,

                      safetyDistance = 0.5, shortestPathBias = 0.7, understeerThrottleControl = 'off',

                      oversteerThrottleControl = 'on', throttleTcs = 'on' })

                  end

                ]], tuning.tf, tuning.kv, tuning.fric))

                log('W', 'GT3-Governor', string.format('Watchdog: AI %d still pinned - cycling racing state (reset attempt %d)', id, s.attempts))

              end

            end

          end

        else

          self.stuckState[id] = { pos = { x = p.x, y = p.y, z = p.z }, still = 0, attempts = 0 }

        end

      end

    end

  end



  -- Active Racing: Dynamic Sector Governor for all AI opponents

  self:updateRacecraft()



  local totalNodes = #self.cachedNodes

  for _, id in ipairs(self.aiVehIds) do

    local veh = be:getObjectByID(id)

    if veh then

      local vehPos = veh:getPosition()

      local lastN = self.lastNode[id] or 0



      -- Windowed search along track nodes

      local bestNode = nil

      local bestDist = math.huge

      local searchStart = math.max(0, lastN - 2)

      local searchEnd = math.min(totalNodes - 1, lastN + 12)



      if lastN > totalNodes - 10 then

        searchEnd = totalNodes - 1

      end



      for idx = searchStart, searchEnd do

        local node = self.cachedNodes[idx + 1]

        if node then

          local dist = vehPos:squaredDistance(node.pos)

          if dist < bestDist then

            bestDist = dist

            bestNode = node

          end

        end

      end



      -- Track loop wrap-around check (at start/finish line)

      if lastN > totalNodes - 15 then

        for idx = 0, 10 do

          local node = self.cachedNodes[idx + 1]

          if node then

            local dist = vehPos:squaredDistance(node.pos)

            if dist < bestDist then

              bestDist = dist

              bestNode = node

            end

          end

        end

      end



      if bestNode and bestNode.id ~= self.lastNode[id] then

        self.lastNode[id] = bestNode.id

        local tuning = getSectorTuning(bestNode.id, self.gt3FlatOutAggressionTrial)

        local agg = tuning.agg

        local tf = tuning.tf

        local fric = tuning.fric



        -- Dynamic curvature lookahead (Peregrinus method, GE-side port):

        -- look at the tightest bend inside the 120m window ahead of the car.

        -- Below PERE_CURV_THRESHOLD the hand-tuned sector kv stays authoritative;

        -- approaching real corners, the horizon compresses progressively.

        local kv = tuning.kv

        local kappaAhead = 0.0

        if self.nodeCurvFwd then

          kappaAhead = self.nodeCurvFwd[(bestNode.id % #self.cachedNodes) + 1] or 0.0

        end

        local kvDyn = kv

        local curvApplied = false

        if kappaAhead > PERE_CURV_THRESHOLD then

          local cornerWeight = math.min(1.0, kappaAhead / PERE_KV_SATURATE)

          local horizonShrink = PERE_KV_SHRINK_CAP + (1.0 - PERE_KV_SHRINK_CAP) * (1.0 - cornerWeight)

          kvDyn = math.max(tuning.kvFloor or PERE_KV_MIN, kv * horizonShrink)

          curvApplied = kvDyn < kv

        end

        -- Rate-limit (Peregrinus smooths lookahead changes; we clamp the kv step

        -- per node border crossing: tightens slower than it relaxes).

        local prevKv = self.activeKv[id] or kvDyn

        kvDyn = math.max(prevKv - PERE_KV_STEP_DOWN, math.min(prevKv + PERE_KV_STEP_UP, kvDyn))

        self.activeKv[id] = kvDyn

        kv = kvDyn



        local needsUpdate = (self.activeSafety[id] ~= tuning.safety) or

                            (self.activeAggression[id] ~= agg) or

                            (self.activeTurnForce[id] ~= tf) or

                            (self.activeFrictionMult[id] ~= fric) or

                            (math.abs(self.activeKv[id] - prevKv) > 1e-4)



        -- Racecraft: dynamically adjust aggression/safety based on battle context.

        local rc = self.racecraftState[id]

        local rAgg, rTf, rSafety = agg, tf, tuning.safety or 0.5

        if rc then

          rAgg, rTf, rSafety = self:applyRacecraftModifiers(agg, tf, rSafety, rc)

        end

          -- Only re-issue if racecraft-modified values differ from last applied

          local rNeedsUpdate = needsUpdate or

                               (self.activeRcAgg[id] or 0) ~= rAgg or

                               (self.activeRcTf[id] or 0) ~= rTf or

                               (self.activeRcSafety[id] or 0) ~= rSafety

          if rNeedsUpdate then

            self.activeSafety[id] = rSafety

            self.activeAggression[id] = rAgg

            self.activeTurnForce[id] = rTf

            self.activeFrictionMult[id] = fric

            self.activeRcAgg[id] = rAgg

            self.activeRcTf[id] = rTf

            self.activeRcSafety[id] = rSafety



            -- Update native AI parameters in vehicle Lua (never call setMode!)

            local cmd = string.format([[

              if ai then

                ai.setAggression(%.2f)

                ai.setParameters({

                  turnForceCoef = %.2f,

                  lookAheadKv = %.2f,

                  staticFrictionCoefMult = %.2f,

                  throttleSkill = 1.0,

                  brakeSkill = 1.0,

                  safetyDistance = %.2f,

                  shortestPathBias = 0.7,

                  understeerThrottleControl = 'off',

                  oversteerThrottleControl = 'on',

                  throttleTcs = 'on'

                })

              end

            ]], rAgg, rTf, kvDyn, fric, rSafety)

            veh:queueLuaCommand(cmd .. clearanceCommand(tuning,rAgg,rTf,self.vehicleRosterMap[id]))



          local speedKmh = veh:getVelocity():length() * 3.6

          if curvApplied then

            if DIAGNOSTICS_ENABLED then log('I', 'GT3-Governor', string.format('[Node %03d] AI %d -> %s | Spd: %5.1f km/h | Agg: %.2f | TF: %.2f | Fric: %.2f | Kv: %.2f <- curv-tightened (K: %.4f)',

              bestNode.id, id, tuning.name, speedKmh, agg, tf, fric, kv, kappaAhead)) end

          else

            if DIAGNOSTICS_ENABLED then log('I', 'GT3-Governor', string.format('[Node %03d] AI %d -> %s | Spd: %5.1f km/h | Agg: %.2f | TF: %.2f | Fric: %.2f | Kv: %.2f',

              bestNode.id, id, tuning.name, speedKmh, agg, tf, fric, kv)) end

          end

        end

      end

    end

  end

end



function C:onStop()

  if self.sessionFlow then
    self.sessionFlow:stop()
    self.sessionFlow = nil
  end
  self:restoreValidationSpawnGroup()
  self:stopFullTelemetry('mission_stopped')

  for _, id in ipairs(self.aiVehIds or {}) do

    local veh = be:getObjectByID(id)

    if veh then veh:queueLuaCommand('if ai then if ai.endGt3TireSession then ai.endGt3TireSession() end; ai.setParameters({gt3RaceEnabled = false}) end') end

  end

  log('I', 'GT3-Governor', '=== GT3 Mission Stopped ===')

  self:resetState()

end



-- Timing sectors per lap. Equal thirds of the lap distance: the HUD shows

-- S1/S2/S3 columns and the tower progress bar, so no corner mapping needed.

local SECTOR_COUNT = 3



-- Seconds needed to cover `metres` at the following car's ground speed. Used

-- for broadcast gaps/intervals; a stopped car reports a large but finite gap

-- instead of dividing by zero.

local function gapSeconds(metres, followKph)

  if not metres or metres <= 0 then return 0 end

  local speed = math.max(5, (followKph or 0) / 3.6)

  return math.min(999, metres / speed)

end



-- Build a race-state payload for the GT3RaceControl UI: positions, laps,

-- gaps, driver names and car numbers for every competing vehicle.

-- Vehicles push their recovery state here (gt3RaceControl.reportRecovery).

-- A short grace window tells the stuck watchdog that the car is working

-- itself free, so the watchdog must not re-issue plans or reset its state.

-- Compact evidence survives the engine log cap. Only transitions
-- are recorded and every run owns its own list.
function C:noteHazard(id,kind,value)
  local run=self.sessionFlow and self.sessionFlow.overhaulRun
  if not run or not self.raceActive or not id then return end
  local data=run.data
  data.hazards=data.hazards or {}
  if #data.hazards>=256 then
    data.hazardsDropped=(data.hazardsDropped or 0)+1
    return
  end
  local veh=be:getObjectByID(id)
  local p=veh and veh:getPosition()
  data.hazards[#data.hazards+1]={id=id,sec=self.raceClock or 0,kind=kind,value=value,
    x=p and p.x,y=p and p.y,z=p and p.z}
end

function C:noteRecovery(id,phase)
  if phase then self:noteHazard(id,'recovery',phase) end

  if not id then return end

  self.recoveryGrace = self.recoveryGrace or {}

  self.recoveryGrace[id] = 1.5

end

function C:retireAi(id, reason)
  if not self.raceActive or not self.retirements or self.retirements[id] then return end
  if id==self.playerVehicleId and not self:isAllAi() then return end
  local registered=false
  for _, racer in ipairs(self.aiVehIds or {}) do
    if racer==id then registered=true;break end
  end
  if not registered then return end
  local veh=be:getObjectByID(id)
  if not veh then return end
  local timingNode=self.sessionFlow and self.sessionFlow.timingNode
  local race=(timingNode and timingNode.race) or (self.mission and self.mission.race)
  local state=race and race.states and race.states[id]
  if state and state.complete then return end
  local progress,lap
  if self.progressTracker then progress,lap=self.progressTracker:update(id,veh:getPosition()) end
  local lapCount=self.mission and self.mission.missionTypeData and self.mission.missionTypeData.lapCount
  if lap and lapCount and lap>lapCount then return end
  self.retirements[id]={reason=reason,progress=progress,lap=lap}
  if state then
    state.isDNF=true
    state.complete=not timingNode or id~=self.playerVehicleId
    state.active=false
    state.requestRecover=nil
    state.endTime=race.time
    state.placement=#self.aiVehIds
  end
  self:noteHazard(id,'dnf',reason)
  local cleared=self:clearRetiredCar(veh)
  self:noteHazard(id,'parked',cleared)
  self.retirements[id].cleared=cleared
  -- Retirement removes a competitor, never a physical obstacle. Each
  -- driver verifies the actual pose before dropping a parked target.
  for _,peerId in ipairs(self.aiVehIds) do
    if peerId~=id and not self.retirements[peerId] then
      local peer=be:getObjectByID(peerId)
      if peer then peer:queueLuaCommand(string.format(
        'if ai and ai.noteGt3Retirement then ai.noteGt3Retirement(%d) end',id)) end
    end
  end
  log('I','GT3-Recovery',string.format('car=%d t=%.2f value=%s reason=retirement_clearance',
    id,self.raceClock or 0,tostring(cleared)))
  log('I','GT3-Governor',string.format('AI %d DNF (%s)',id,tostring(reason)))
end

-- One entry per car-to-car touch, from the always-on probe in gt3SessionFlow.
-- Pairs are already debounced there, so this is a plain append and count.
function C:recordContact(id, otherId, speedKph)
  id, otherId = tonumber(id), tonumber(otherId)
  if not id or not otherId then return end
  self.contacts = self.contacts or {}
  self.contactCount = (self.contactCount or 0) + 1
  local timing = self.timing and self.timing[id]
  -- The probe logs the single GT3-Contact line; this only counts.
  self.contacts[#self.contacts + 1] = {a=id, b=otherId, speedKph=tonumber(speedKph) or 0,
    raceTime=self.raceClock or 0, lap=timing and timing.lap or nil}
end

-- A DNF car must not remain as a permanent chicane for the cars still racing.
-- Keep the vehicle and its result record, but move it just beyond the surveyed
-- road edge and freeze its controls there. The road-edge sample is local to
-- the wreck, so this works around the full circuit without a fixed tow point.
function C:clearRetiredCar(veh)
  if not veh then return false end
  local model=self.surfaceModelData or jsonReadFile(SURFACE_MODEL_PATH)
  local stations=model and model.stations
  if not stations or #stations==0 then return false end
  self.surfaceModelData=model
  local pos=veh:getPosition()
  local nearest,bestDistance
  for _,row in ipairs(stations) do
    local c=row.center
    local dx,dy,dz=pos.x-c[1],pos.y-c[2],pos.z-c[3]
    local distance=dx*dx+dy*dy+dz*dz
    if not bestDistance or distance<bestDistance then nearest,bestDistance=row,distance end
  end
  if not nearest or not nearest.left or not nearest.up or not nearest.preferredTangent
    or not nearest.roadLow or not nearest.roadHigh then return false end
  local left=vec3(nearest.left[1],nearest.left[2],nearest.left[3])
  local center=vec3(nearest.center[1],nearest.center[2],nearest.center[3])
  local up=vec3(nearest.up[1],nearest.up[2],nearest.up[3])
  local tangent=vec3(nearest.preferredTangent[1],nearest.preferredTangent[2],nearest.preferredTangent[3])
  local halfWidth=(veh.getInitialWidth and veh:getInitialWidth() or 2.23)*.5
  local currentOffset=(pos-center):dot(left)
  local clear=halfWidth+2.0
  local positive=nearest.roadHigh+clear
  local negative=nearest.roadLow-clear
  local rotation=quatFromDir(tangent,up)*quat(0,0,-1,0)
  local offsets=math.abs(positive-currentOffset)<=math.abs(negative-currentOffset)
    and {positive,negative} or {negative,positive}
  local cleared=false
  for _,offset in ipairs(offsets) do
    local target=center+left*offset+up*.4
    local ok=pcall(spawn.safeTeleport,veh,target,rotation,true,nil,false,true,true)
    if ok then
      local landed=veh:getPosition()
      local landedOffset=(landed-center):dot(left)
      local heading=veh:getDirectionVector()
      local extent=halfWidth+math.abs(left:dot(heading))*(veh.getInitialLength and veh:getInitialLength() or 4.71)*.5
      if landedOffset>nearest.roadHigh+extent+.75
        or landedOffset<nearest.roadLow-extent-.75 then cleared=true;break end
    end
  end
  if not cleared then return false end
  veh:queueLuaCommand([[if ai then
    if ai.setRacing then ai.setRacing(false) end
    if ai.setMode then ai.setMode('disabled') end
  end
  if electrics and electrics.values then
    electrics.values.throttle=0; electrics.values.brake=1; electrics.values.parkingbrake=1
  end
  if controller then
    controller.setFreeze(1)
    if controller.mainController then controller.mainController.setFreeze(1) end
  end]])
  return true
end

function C:getRaceState()
  if self.sessionFlow and self.sessionFlow.phase=='FINISHED' and self.sessionFlow.finishedState then
    return self.sessionFlow.finishedState
  end

  if self.sessionFlow and self.sessionFlow.phase ~= 'RACING' and self.sessionFlow.phase ~= 'FINISHED' then
    -- The broadcast apps need a field before the green flag: without one they
    -- show AWAITING RACE FEED through the whole pull-out and formation. Build
    -- the same grid the garage card shows, with the player in the chosen slot
    -- and the AI filling the rest. Nothing here is a race result: the rows are
    -- the parked grid, so lap and gap stay zero until the green flag.
    local sf = self.sessionFlow
    local ids = sf.ids or {}
    local roster = self.vehicleRosterMap or {}
    local playerId = self.playerVehicleId
    local gridSize = #ids
    local totalLaps = (self.mission and self.mission.missionTypeData and self.mission.missionTypeData.lapCount) or 3
    if gridSize < 1 then
      return {vehicles={}, raceActive=false, state='grid', sessionPhase=sf.phase,
        sessionFormat=sf.eventFormat, totalLaps=totalLaps,
        contacts=self.contacts or {}, contactCount=self.contactCount or 0}
    end
    local playerSlot = math.max(1, math.min(gridSize, tonumber(sf.gridSlot) or 1))
    local free = {}
    for pos = 1, gridSize do
      if pos ~= playerSlot then free[#free + 1] = pos end
    end
    local nextFree = 1
    local rows = {}
    for _, id in ipairs(ids) do
      local veh = be:getObjectByID(id)
      if veh then
        local pos
        if id == playerId then
          pos = playerSlot
        else
          pos = free[nextFree] or gridSize
          nextFree = nextFree + 1
        end
        local entry = roster[id] or {}
        local vel = veh:getVelocity()
        rows[#rows + 1] = {
          id = id,
          isPlayer = id == playerId,
          aiControlled = id ~= playerId,
          driverName = entry.driverName or ('Car ' .. id),
          carNumber = entry.carNumber or tostring(id),
          position = pos,
                     lap = nil,
           lapRaw = nil,
          speed = vel:length() * 3.6,
          status = 'grid',
          contacts = 0,
          gapToLeader = 0,
          interval = 0,
        }
      end
    end
    table.sort(rows, function(a, b) return (a.position or gridSize + 1) < (b.position or gridSize + 1) end)
    return {vehicles=rows, raceActive=false, state='grid', sessionPhase=sf.phase, sessionFormat=sf.eventFormat,
      totalLaps=totalLaps, cars=#rows, contacts=self.contacts or {}, contactCount=self.contactCount or 0}
  end
  self:loadNodes()

  if not self.progressTracker then return {vehicles={},raceActive=self.raceActive or false} end

  local totalLaps = (self.mission and self.mission.missionTypeData and self.mission.missionTypeData.lapCount) or 3

  local now = self.raceClock or 0

  -- Contacts per car from the always-on probe list. The list is append-only
  -- and the probe already debounces a pair, so this is a plain count.
  local contactCounts = {}
  for _, c in ipairs(self.contacts or {}) do
    if c.a then contactCounts[c.a] = (contactCounts[c.a] or 0) + 1 end
    if c.b then contactCounts[c.b] = (contactCounts[c.b] or 0) + 1 end
  end



  -- Collect all competing vehicles (AI + player)

  local vehicles = {}

  local allIds = {}

  if self.playerVehicleId then allIds[#allIds+1] = self.playerVehicleId end

  for _, id in ipairs(self.aiVehIds or {}) do

    if id ~= self.playerVehicleId then allIds[#allIds+1] = id end

  end



  for _, id in ipairs(allIds) do

    local veh = be:getObjectByID(id)

    if veh then

      local pos = veh:getPosition()

      local vel = veh:getVelocity()

      local speedKmh = vel:length() * 3.6

      local lastN = self.lastNode[id] or 0

      local pit=self.sessionFlow and self.sessionFlow.pits
      local pitCar=pit and pit.byId[id]
      local weekend=self.sessionFlow and self.sessionFlow.weekend
      local entry=weekend and weekend.cars[id]
      local penalty=(pitCar and pitCar.record.penaltySec or 0)+(entry and entry.penalty or 0)
      local retirement=self.retirements and self.retirements[id]
      local progress,lap,discontinuity
      if retirement and retirement.progress then progress,lap=retirement.progress,retirement.lap
      else
        progress,lap,discontinuity=self.progressTracker:update(id,pos)
        -- The race-state sampler may see a recovery teleport before the
        -- per-frame governor. Consume that discontinuity here as well so it
        -- cannot disappear before lap timing gets a chance to rebase.
        local resetPending=self.timingDiscontinuities and self.timingDiscontinuities[id]
        if discontinuity or resetPending then
          self:recordTiming(id,progress,lap,true)
          if self.timingDiscontinuities then self.timingDiscontinuities[id]=nil end
        end
      end

      local rawLap = lap                 -- unclamped: > totalLaps means the car took the flag

      if lap > totalLaps then lap = totalLaps end

      local roster = self.vehicleRosterMap and self.vehicleRosterMap[id] or {}

      local rc = self.racecraftState[id] or {}

      local tm = (self.timing and self.timing[id]) or {}

      -- Stamp the finishing moment once, so the finish card can show the

      -- driver's own race time instead of the leader's session clock.

      if rawLap > totalLaps and tm.finishTime == nil then tm.finishTime = now end

      vehicles[#vehicles+1] = {

        id = id,

        isPlayer = (id == self.playerVehicleId),

        aiControlled = self:isAllAi() or id ~= self.playerVehicleId,

        driverName = roster.driverName or ('Car ' .. id),

        carNumber = roster.carNumber or tostring(id),
        driverStyle = DRIVER_STYLES[roster.driverStyle] and roster.driverStyle or 'qualifier',

        position = 0, -- filled after sort

        lap = lap,

        lapRaw = rawLap,

        finished = rawLap > totalLaps and not retirement,
        dnf = retirement~=nil,
        retirementReason = retirement and retirement.reason,
        obstructing = retirement and not retirement.cleared or nil,
        -- A request alone is still a racing car. Only a verified visit
        -- inside the separated lane is exempt from on-track yellows.
        inPit = pitCar and pitCar.visit and pitCar.pose and type(pitCar.s)=='number'
          and pitCar.s>=pitLane.entry
          and pitCar.s<=pitLane.limitOut or nil,

        lastLap = tm.lastLap,

        bestLap = tm.bestLap,

        bestLapNo = tm.bestLapNo,

        lastLapNo = tm.lastLapNo,

        -- Current-lap sectors, filled live by recordTiming. The previous lap

        -- is published separately; showing lastLap's sectors as "current"

        -- left laps 2 and 3 of a sprint displaying lap 1's splits.

        sectors = tm.sectors,

        lastSectors = tm.lastSectors,

        sectorBest = tm.sectorBest,
        -- Fastest-lap trace for the live delta (player reference used by the HUD).
        referenceTrace = not tm.invalidLap and tm.referenceTrace or nil,
        referenceLapTime = not tm.invalidLap and tm.referenceLapTime or nil,
        referenceLapNo = not tm.invalidLap and tm.referenceLapNo or nil,
        sectorCrossing = tm.sectorCrossing,

        lapStart = tm.lapStart,

        totalTime = tm.finishTime and tm.finishTime+penalty,
        pitPenaltySec=penalty,

        currentSector = tm.sector,

        lapElapsed = tm.lapStart and math.max(0, now - tm.lapStart) or nil,

        lapFrac = (function()

          local length = self.progressTracker and self.progressTracker.length or 0

          if length <= 0 then return nil end

          local f = (progress / length) - (lap - 1)

          if f < 0 then f = 0 elseif f > 1 then f = 1 end

          return f

        end)(),

        lastNode = lastN,

        progress = progress,

        speed = speedKmh,

        x = pos and pos.x or 0,

        y = pos and pos.y or 0,

        z = pos and pos.z or 0,

        contacts = contactCounts[id] or 0,
        status = retirement and 'dnf' or (self.raceActive and 'racing' or 'grid'),

        drafting = rc.drafting or false,

        defending = rc.defending or false,

        attacking = rc.attacking or false,

        blueFlag = rc.blueFlag or false,

        battle = rc.battle or false,

        gapAhead = rc.gapAhead or 0,

        gapBehind = rc.gapBehind or 0,

      }

    end

  end



  -- Preserve the standard order unless this session has outstanding pit time.
  local adjusted=false
  for _,v in ipairs(vehicles) do if v.pitPenaltySec>0 then adjusted=true;break end end

  table.sort(vehicles, function(a, b)
    if a.dnf~=b.dnf then return not a.dnf end
    if adjusted then
      if a.finished~=b.finished then return a.finished end
      if a.finished and a.totalTime and b.totalTime and a.totalTime~=b.totalTime then return a.totalTime<b.totalTime end
    end
    return a.progress>b.progress
  end)


  if self.sessionFlow and self.sessionFlow.weekend then
    require('gt3/raceWeekend').classify(self.sessionFlow,vehicles)
  end
  local leaderProgress = vehicles[1] and vehicles[1].progress or 0

  for i, v in ipairs(vehicles) do

    v.position = i

    v.gapToLeader = i == 1 and 0 or math.max(0, (leaderProgress - v.progress) / math.max(5, v.speed / 3.6))

    -- Real-time interval to the car directly ahead (broadcast "Int" column).

    if i == 1 then

      v.interval = 0

    else

      local ahead = vehicles[i - 1]

      local metres = ahead.progress - v.progress

      v.interval = gapSeconds(metres, v.speed)

    end

  end



  local focusedId = be.getPlayerVehicleID and be:getPlayerVehicleID(0) or nil

  local focusedPresent = false

  for _, v in ipairs(vehicles) do if v.id == focusedId then focusedPresent = true; break end end

  if not focusedPresent then

    focusedId = nil

    for _, v in ipairs(vehicles) do if v.isPlayer then focusedId = v.id; break end end

  end



  local leader = vehicles[1]

  local leaderLap = leader and leader.lap or 1

  local leaderFinished = leader and leader.finished or false

  local state = 'grid'

  if self.raceActive then

    state = not self.sessionFlow and leaderFinished and 'finished' or 'racing'

  elseif (self.raceClock or 0) > 1 then

    state = 'finished'

  end



  return {

    vehicles = vehicles,

    focusedVehicleId = focusedId,

    raceTime = now,

    totalLaps = totalLaps,

    raceActive = self.raceActive or false,
    rollingStart = self.sessionFlow ~= nil,
    courseFlag=self.sessionFlow and self.sessionFlow.weekend and self.sessionFlow.weekend.global,
    sessionFormat = self.sessionFlow and self.sessionFlow.eventFormat or 'race',

    -- broadcast session block (see gt3RaceControl.lua / docs/UI.md)

    state = state,

    leaderLap = leaderLap,

    leaderFinished = leaderFinished,

    sectorCount = SECTOR_COUNT,

    sectorFracs = { 0, 1 / SECTOR_COUNT, (SECTOR_COUNT - 1) / SECTOR_COUNT },

    cars = #vehicles,

    -- Car-to-car touches, from the always-on contact probe. The health panel
    -- and the gate counter read these; they do not depend on diagnostics.
    contacts = self.contacts or {},

    contactCount = self.contactCount or 0,

  }

end



-- Compute time gap (seconds) between two cars based on progress difference.

-- Progress is measured along the closed course in metres, including lap wraps.

local function progressToTimeGap(progressBehind, progressAhead, speedKph)

  -- Inverted order (car behind reports higher progress than the one ahead, e.g.
  -- during a lap transition) produces a meaningless negative or zero gap.
  -- Return math.huge so the latch treats this as "no car ahead", which lets it
  -- naturally arm on the next valid reading instead of snapping to 0 and
  -- immediately releasing the attack or defend flag.
  if progressAhead <= progressBehind then return math.huge end

  local metersAhead = progressAhead - progressBehind

  local speed = speedKph / 3.6

  if speed < 5 then return math.huge end

  return metersAhead / speed

end



-- ============================================================================

-- Lap & sector timing (broadcast HUD)

-- ----------------------------------------------------------------------------

-- Timing only OBSERVES the progress tracker; it never touches AI parameters.

-- A lap is timed from finish-line crossing to finish-line crossing of the

-- shared progress tracker, so the HUD reports exactly the lap boundary the

-- governor uses for positions. Sectors are equal thirds of the lap distance.

-- Discontinuities (reset / recovery teleport) rebase the current lap instead

-- of recording a bogus 2-second lap.

-- ============================================================================



local function recordSector(t, now)
  if t.invalidLap then return end
  local elapsed = now - t.sectorStart
  if elapsed <= 3 or elapsed >= 900 then return end
  local sector = t.sector
  local previousBest = t.sectorBest[sector]
  t.sectors[sector] = elapsed
  t.sectorCrossing = {lap=t.lap, sector=sector, time=elapsed, previousBest=previousBest, at=now}
  if not previousBest or elapsed < previousBest then t.sectorBest[sector] = elapsed end
end

function C:recordTiming(id, progress, lap, discontinuity)

  if self.sessionFlow and progress < 0 and not discontinuity then return end
  local tracker = self.progressTracker

  if not tracker or not tracker.length or tracker.length <= 0 then return end

  local now = self.raceClock or 0

  local t = self.timing[id]

  if not t then
    if id == self.playerVehicleId and self.sessionFlow then self.sessionFlow:sampleFuel(lap) end

    -- First sight of the car: start its clock now; the grid lap is untimed.

    self.timing[id] = {

      lap = lap, lapStart = now, sector = 1, sectorStart = now,

      sectors = {}, sectorBest = {}, lapNo = lap, invalidLap = discontinuity == true,

      -- Player reference-lap trace for the live delta. Sampled at 0.5 s while
      -- the lap runs, then kept when that lap becomes the fastest.
      traceSamples = {}, traceSampleAt = nil,

      referenceTrace = nil, referenceLapTime = nil, referenceLapNo = nil,

    }

    return

  end

  if discontinuity then
    -- A recovery can land in the same lap, so lap-number changes alone cannot
    -- detect it. Rebase all live timing on the recovered position and mark
    -- this lap invalid; only the next complete lap may update sectors or PBs.
    local frac = (progress / tracker.length) - (lap - 1)
    t.lap, t.lapStart = lap, now
    t.sector = frac >= (SECTOR_COUNT - 1) / SECTOR_COUNT and SECTOR_COUNT
      or (frac >= 1 / SECTOR_COUNT and 2 or 1)
    t.sectorStart = now
    t.sectors = {}
    t.traceSamples, t.traceSampleAt = {}, nil
    t.sectorCrossing = nil
    t.invalidLap = true
    return
  end



  if lap ~= t.lap then

    if lap > t.lap then

      local lapTime = now - (t.lapStart or now)

      -- Nordschleife laps run 6-12 minutes. Anything outside 30 s .. 30 min is

      -- a teleport / pit reset, not a lap.

      if not t.invalidLap and lapTime > 30 and lapTime < 1800 then

        if t.sector == SECTOR_COUNT then recordSector(t, now) end

        if not t.invalidLap and id == self.playerVehicleId and self.sessionFlow and t.sector == SECTOR_COUNT then
          self.sessionFlow:sampleFuel(lap)
        end
        t.lastLap = lapTime

        t.lastLapNo = t.lap

        -- Close the trace with the exact crossing sample so the UI can compute
        -- a delta right up to the line.
        local trace = t.traceSamples or {}

        trace[#trace + 1] = { f = 1, t = lapTime }

        t.traceSamples = trace

        if not t.bestLap or lapTime < t.bestLap then

          t.bestLap = lapTime

          t.bestLapNo = t.lap

          -- The fastest lap becomes the live-delta reference until it is beaten.

          t.referenceTrace = trace

          t.referenceLapTime = lapTime

          t.referenceLapNo = t.lap

        end

        t.lastSectors = { t.sectors[1], t.sectors[2], t.sectors[3] }

      end

      t.lapStart = now

      t.sector = 1

      t.sectorStart = now

      t.sectors = {}

      t.traceSamples = {}

      t.traceSampleAt = nil

      t.invalidLap = false

    else

      -- Backwards jump (reset to an earlier lap): rebase silently.

      t.lapStart = now

      t.sector = 1

      t.sectorStart = now

      t.sectors = {}

      t.traceSamples = {}

      t.traceSampleAt = nil

      t.invalidLap = true

    end

    t.lap = lap

    return

  end



  -- Sector boundaries inside the current lap, from the shared progress metre.

  local frac = (progress / tracker.length) - (lap - 1)

  local sec = 1

  if frac >= (SECTOR_COUNT - 1) / SECTOR_COUNT then sec = SECTOR_COUNT

  elseif frac >= 1 / SECTOR_COUNT then sec = 2 end

  if sec > t.sector then

    if sec == t.sector + 1 then recordSector(t, now) end

    t.sector = sec

    t.sectorStart = now

  elseif sec < t.sector then

    t.sector = sec

    t.sectorStart = now

  end

  if t.invalidLap then return end

  -- Live delta sampling: about two points a second, plus the first point of
  -- each lap, so the reference trace always starts at the line.
  if not t.traceSampleAt or now - t.traceSampleAt >= 0.5 then

    t.traceSampleAt = now

    local samples = t.traceSamples

    if not samples then samples = {}; t.traceSamples = samples end

    local elapsed = now - (t.lapStart or now)

    if elapsed > 0 and (frac > 0 or #samples == 0) then

      samples[#samples + 1] = { f = frac, t = elapsed }

    end

  end

end



-- Racecraft detection: drafting, defending, attacking, blue flag.

-- Called every frame from onUpdate during the race.

-- Arm a battle flag early and hold it until the gap clearly opens. A 1.0 s
-- trigger only satisfies once the attacker is already inside a second, and it
-- chatters as the gap breathes by a few metres, so the AI never commits to a
-- pass and never gets the attack pace it needs to finish one.
-- Arm early enough to build a run before the following controller starts
-- matching the leader's speed. Keep the intent alive through small gap swings
-- so a pass does not repeatedly start and cancel at race speed.
local ATTACK_ARM_GAP = 2.1
local ATTACK_HOLD_GAP = 3.2
local ATTACK_HOLD_SECONDS = 2.6
function C:updateRacecraft()

  if not self.progressTracker then return end

  self.racecraftState = {}

  local attackHold = self.racecraftAttackHold
  if not attackHold then attackHold = {}; self.racecraftAttackHold = attackHold end
  local now = self.raceClock or 0

  local vehicles = {}

  local allIds = {}

  if self.playerVehicleId then allIds[#allIds+1] = self.playerVehicleId end

  for _, id in ipairs(self.aiVehIds or {}) do

    if id ~= self.playerVehicleId then allIds[#allIds+1] = id end

  end



  for _, id in ipairs(allIds) do

    local veh = be:getObjectByID(id)

    if veh and not self.retirements[id] then

      local pos = veh:getPosition()

      local progress,lap,discontinuity=self.progressTracker:update(id,pos)

      local vel = veh:getVelocity()
      local speedKph = vel:length() * 3.6
      local dir = veh:getDirectionVector()
      local up = veh:getDirectionVectorUp()

      local resetPending=self.timingDiscontinuities and self.timingDiscontinuities[id]
      self:recordTiming(id, progress, lap, discontinuity or resetPending)
      if resetPending and self.timingDiscontinuities then self.timingDiscontinuities[id]=nil end

      vehicles[#vehicles+1] = {

        id = id, progress = progress, lap = lap, speed = speedKph,
        pos = pos, vel = vel, width = 2.23, length = 4.71,
        dir = dir, up = up,

        isPlayer = (id == self.playerVehicleId),

      }

    end

  end



  table.sort(vehicles, function(a, b) return a.progress > b.progress end)



  local raceControl=extensions and extensions.gt3RaceControl
  local yellow=raceControl and raceControl.getLocalYellowSector and raceControl.getLocalYellowSector()
  local yellowPosition=raceControl and raceControl.getLocalYellowPosition and raceControl.getLocalYellowPosition()
  local trackLength=self.progressTracker and self.progressTracker.length or 0
  for i, v in ipairs(vehicles) do

    local rc = {

      drafting = false, defending = false, attacking = false,

      blueFlag = false, battle = false,

      gapAhead = math.huge, gapBehind = math.huge,

    }
    if yellow and trackLength>0 then
      local fraction=math.max(0,math.min(1,v.progress/trackLength-(v.lap-1)))
      if yellowPosition then
        local distance=((yellowPosition-fraction+.5)%1-.5)*trackLength
        rc.localYellow=distance>=-60 and distance<=600
        if rc.localYellow then rc.yellowDistance=math.floor(distance/10)*10 end
      else
        rc.localYellow=math.min(3,math.floor(fraction*3)+1)==yellow
      end
    end



    local ego = {pos = v.pos + v.dir * (v.length*.5), dirVec = v.dir, rightVec = v.dir:cross(v.up),
      upVec = v.up, vel = v.vel, speed = v.vel:dot(v.dir), width = v.width, length = v.length}

    -- Car ahead

    if i > 1 then

      local ahead = vehicles[i-1]

      rc.gapAhead = progressToTimeGap(v.progress, ahead.progress, v.speed)

      if rc.gapAhead < 2.0 then rc.drafting = true end

      local metresAhead = ahead.progress - v.progress
      local score=racecraft.trafficThreat(ego,ahead)
      local hold=attackHold[v.id]
      if hold and now>hold.expires then attackHold[v.id]=nil;hold=nil end
      -- A caught car at equal pace must still arm the attack: the flag
      -- supplies the attack pace and the offset-lane search. Relying on
      -- closing speed alone makes the follower keep matching the leader.
      -- The metre window has to cover the hold gap in time, not in metres:
      -- 3.2 s at 200 km/h is 178 m, so a fixed 140 m cap drops the flag on
      -- exactly the fastest sections, where the pass is easiest to complete.
      local windowM = math.max(140, v.speed / 3.6 * ATTACK_HOLD_GAP + 10)
      local armed = metresAhead<windowM and (rc.gapAhead<ATTACK_ARM_GAP
        or (metresAhead<100 and score>=racecraft.THREAT_SCORE)
        or (hold and rc.gapAhead<ATTACK_HOLD_GAP))
      if armed then
        rc.battle = true
        rc.attacking = true
        attackHold[v.id] = {expires=now+ATTACK_HOLD_SECONDS}
      end

    end



    -- Car behind

    if i < #vehicles then

      local behind = vehicles[i+1]

      rc.gapBehind = progressToTimeGap(behind.progress, v.progress, behind.speed)

      if racecraft.defenseThreat(ego,behind)>=racecraft.THREAT_SCORE then
        rc.battle = true
        rc.defending = true
      end

    end



    -- Blue flag: being lapped (leader is >= 1 lap ahead)

    -- Must only trigger if the race has actually progressed past lap 1

    -- and the leader is approaching from behind within 50m.

    if i > 1 and (self.raceClock or 0) > 120 and v.lap > 1 and vehicles[1].lap - v.lap >= 1 then

      local ldr = vehicles[1]

      local tracker = self.progressTracker

      if tracker and tracker.length and tracker.length > 0 then

        local distBehind = (v.progress - ldr.progress) % tracker.length

        if distBehind > (tracker.length - 50) or distBehind < 50 then

          rc.blueFlag = true

        end

      end

    end



    local wk=self.sessionFlow and self.sessionFlow.weekend
    local entry=wk and wk.cars[v.id]
    if entry then
      rc.blueFlag=entry.flag=='blue'
      if entry.flag=='red' or entry.flag=='fcy' or entry.flag=='yellow' then
        rc.localYellow=true;rc.yellowDistance=0
      end
    end
    self.racecraftState[v.id] = rc

  end

  self:publishRacecraftIntent()

end



function C:publishRacecraftIntent()

  for _,id in ipairs(self.aiVehIds or {}) do

    local rc=self.racecraftState[id] or {}

    local attack=rc.attacking==true and not rc.blueFlag

    local defend=rc.defending==true and not rc.blueFlag

    local blue=rc.blueFlag==true
    local yellow=rc.localYellow==true
    local distance=rc.yellowDistance

    local key=tostring(attack)..':'..tostring(defend)..':'..tostring(blue)..':'..tostring(yellow)..':'..tostring(distance)

    if self.activeRcIntent[id]~=key then

      local veh=be:getObjectByID(id)

      if veh and veh.queueLuaCommand then

        veh:queueLuaCommand(string.format('if ai and ai.setParameters then ai.setParameters({gt3RacecraftAttack=%s,gt3RacecraftDefend=%s,gt3RacecraftBlueFlag=%s,gt3RacecraftLocalYellow=%s,gt3RacecraftYellowDistanceM=%s}) end',
          tostring(attack),tostring(defend),tostring(blue),tostring(yellow),tostring(distance or false)))

        self.activeRcIntent[id]=key

      end

    end

  end

end



-- Apply racecraft modifiers to base sector tuning values.

-- Returns modified aggression, turnForce, safetyDistance.

function C:applyRacecraftModifiers(agg, tf, safety, rc)

  if not rc then return agg, tf, safety end



  -- Traffic proximity changes passing decisions, not available tyre force.
  -- Sector demand and tyre limits are calibrated per sector in SECTOR_TUNINGS;
  -- battle flags (gt3RacecraftAttack / gt3RacecraftDefend) handle passing logic,
  -- slingshot speed, following limits, and lane holding inside nativeAi/nativeRacecraft.

  -- Blue flag: yield to faster lapping car

  if rc.blueFlag then

    agg = agg * 0.60

    safety = safety * 1.50

  end



  -- Clamp to sane ranges

  agg = math.min(math.max(agg, 0.8), 2.0)

  tf = math.min(math.max(tf, 1.0), 3.0)

  safety = math.min(math.max(safety, 0.2), 2.0)



  return agg, tf, safety

end



return function(...)

  local o = {}

  setmetatable(o, C)

  C.__index = C

  if o.init then

    o:init(...)

  end

  return o

end

