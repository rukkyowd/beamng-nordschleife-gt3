-- ============================================================================

-- Civetta Scintilla GT3 Nordschleife Racecraft Governor

-- 100% Stock GT3 Physics with Full BeamNG Native AI Driving Engine

-- ============================================================================



local C = {}

local raceProgress=require('gt3/raceProgress')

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

local BRAKE_SLEW_ENABLED=false

local BRAKE_TORQUE_SCALING_ENABLED=false

local BRAKE_TRAIL_FADE_ENABLED=false

-- AI-vs-AI exhibition: when true, the native AI engine drives the player's

-- scintilla too. When false, the human player drives their own car against

-- the AI opponents.

local ALL_AI_MODE=true



-- Real-world GT3 aerodynamic & mechanical grip sector calibrations across all 1039 pathnodes (dense plan)

local SECTOR_TUNINGS = {

  -- T13: the 14-17 m steering sightline let the front corner touch the merge

  -- barrier at low slip. A ~8-10 m sightline tracks the bend before contact.

  { from =    0, to =   14, name = "T13 Straight Launch",           agg = 1.22, tf = 1.90, kv = 0.35, fric = 1.04, appliedAgg = 1.40, appliedTf = 2.05, kvFloor = 0.30, paceGain = 1.08 },

  { from =   15, to =   27, name = "Nordkehre T1",                  agg = 1.04, tf = 1.95, kv = 0.62, fric = 0.96, appliedAgg = 1.22, appliedTf = 1.95, kvFloor = 0.60, paceGain = 1.00 },

  { from =   28, to =   77, name = "Hatzenbach S-Curves",           agg = 1.10, tf = 2.00, kv = 0.54, fric = 0.98, appliedAgg = 1.36, appliedTf = 2.15, kvFloor = 0.54, paceGain = 1.08, clearance = 0.55, safety = 1.10 },

  { from =   78, to =   92, name = "Hocheichen Bridge",             agg = 1.12, tf = 1.95, kv = 0.58, fric = 1.01, appliedAgg = 1.36, appliedTf = 2.15, kvFloor = 0.56, paceGain = 1.08, clearance = 0.45, safety = 1.05 },

  { from =   93, to =  117, name = "Quiddelbacher Crest",           agg = 1.08, tf = 1.85, kv = 0.60, fric = 0.98, paceGain = 1.04 },

  { from =  118, to =  152, name = "Flugplatz Fast Sweeps",         agg = 1.20, tf = 2.05, kv = 0.60, fric = 1.05, appliedAgg = 1.46, appliedTf = 2.20, kvFloor = 0.58, paceGain = 1.08, clearance = 0.50 },

  { from =  153, to =  177, name = "Kottenborn",                    agg = 1.14, tf = 2.00, kv = 0.60, fric = 1.02, paceGain = 1.08 },

  { from =  178, to =  197, name = "Schwedenkreuz Blind Sweep",     agg = 1.16, tf = 2.02, kv = 0.62, fric = 1.04, appliedAgg = 1.36, appliedTf = 2.14, kvFloor = 0.58, paceGain = 1.06 },

  { from =  198, to =  207, name = "Aremberg Heavy Braking",        agg = 1.06, tf = 1.92, kv = 0.56, fric = 0.98, appliedAgg = 1.20, appliedTf = 2.05, kvFloor = 0.54, paceGain = 1.00, clearance = 0.55, safety = 1.15 },

  { from =  208, to =  232, name = "Aremberg Exit Chute",           agg = 1.14, tf = 1.95, kv = 0.58, fric = 1.02, paceGain = 1.08 },

  { from =  233, to =  252, name = "Poststrasse Plunge",            agg = 1.14, tf = 2.00, kv = 0.60, fric = 1.02, appliedAgg = 1.40, appliedTf = 2.15, paceGain = 1.12 },

  { from =  253, to =  272, name = "Fuchsroehre Compression Dip",   agg = 1.10, tf = 1.98, kv = 0.58, fric = 1.00, appliedAgg = 1.30, appliedTf = 2.08, kvFloor = 0.56, paceGain = 1.04, clearance = 0.45, safety = 1.15 },

  { from =  273, to =  302, name = "Fuchsroehre Uphill Power",      agg = 1.20, tf = 2.05, kv = 0.60, fric = 1.04, appliedAgg = 1.60, appliedTf = 2.22, kvFloor = 0.58, paceGain = 1.08 },

  { from =  303, to =  311, name = "Adenauer Forst Approach",       agg = 1.08, tf = 1.96, kv = 0.56, fric = 1.01, appliedAgg = 1.25, appliedTf = 2.10, paceGain = 1.02, clearance = 0.55, safety = 1.15 },

  { from =  312, to =  326, name = "Adenauer Forst Downhill",       agg = 1.14, tf = 2.05, kv = 0.58, fric = 1.02, appliedAgg = 1.35, appliedTf = 2.15, kvFloor = 0.56, paceGain = 1.04, clearance = 0.55, safety = 1.15 },

  { from =  327, to =  331, name = "Adenauer Forst Braking",        agg = 1.02, tf = 2.05, kv = 0.46, fric = 0.98, appliedAgg = 1.05, appliedTf = 2.15, kvFloor = 0.44, paceGain = 0.82, clearance = 0.60, safety = 1.30 },

  { from =  332, to =  336, name = "Adenauer Forst Chicane Apex",   agg = 1.02, tf = 2.05, kv = 0.44, fric = 0.98, appliedAgg = 1.05, appliedTf = 2.28, kvFloor = 0.44, paceGain = 0.70, clearance = 0.65, safety = 1.30 },

  { from =  337, to =  362, name = "Metzgesfeld Flowing Curves",    agg = 1.10, tf = 1.95, kv = 0.58, fric = 0.99, appliedAgg = 1.42, appliedTf = 2.15, kvFloor = 0.58, paceGain = 1.08, clearance = 0.50 },

  { from =  363, to =  410, name = "Kallenhard Triple Right",       agg = 1.06, tf = 1.95, kv = 0.63, fric = 0.97, appliedAgg = 1.30, appliedTf = 2.05, kvFloor = 0.60, paceGain = 1.04 },

  { from =  411, to =  432, name = "Wehrseifen Hairpin",            agg = 1.02, tf = 1.90, kv = 0.54, fric = 0.96, appliedAgg = 1.14, appliedTf = 2.05, kvFloor = 0.46, paceGain = 1.04, clearance = 0.60, safety = 1.15 },

  { from =  433, to =  452, name = "Breidscheid Bridge",            agg = 1.08, tf = 1.90, kv = 0.58, fric = 0.98, paceGain = 1.06 },

  { from =  453, to =  472, name = "Ex-Muehle Uphill Climb",        agg = 1.16, tf = 1.95, kv = 0.58, fric = 1.03, appliedAgg = 1.44, appliedTf = 2.20, paceGain = 1.08 },

  { from =  473, to =  497, name = "Lauda-Linksknick Full Throttle",agg = 1.20, tf = 2.00, kv = 0.62, fric = 1.04, paceGain = 1.08 },

  { from =  498, to =  522, name = "Bergwerk Blind Right",          agg = 1.10, tf = 1.95, kv = 0.56, fric = 1.00, paceGain = 1.08 },

  { from =  523, to =  585, name = "Kesselchen 3km Uphill Power",   agg = 1.20, tf = 1.95, kv = 0.64, fric = 1.05, appliedAgg = 1.60, appliedTf = 2.22, paceGain = 1.12 },

  { from =  586, to =  602, name = "Kesselchen S-Curve Apex",       agg = 1.06, tf = 2.00, kv = 0.54, fric = 1.00, appliedAgg = 1.18, appliedTf = 2.05, kvFloor = 0.52, paceGain = 0.98, clearance = 0.55, safety = 1.20 },

  { from =  603, to =  630, name = "Mutkurve Fast Blind Sweep",     agg = 1.12, tf = 2.00, kv = 0.65, fric = 1.06, appliedAgg = 1.44, appliedTf = 2.22, kvFloor = 0.60, paceGain = 1.06 },

  { from =  631, to =  655, name = "Klostertal S-Curves",           agg = 1.14, tf = 2.00, kv = 0.58, fric = 1.03, paceGain = 1.08 },

  { from =  656, to =  677, name = "Steilstrecke Braking",          agg = 1.12, tf = 1.90, kv = 0.56, fric = 1.01, appliedAgg = 1.25, appliedTf = 2.15, kvFloor = 0.54, paceGain = 1.04, clearance = 0.50 },

  { from =  678, to =  702, name = "Caracciola-Karussell Banked",   agg = 1.06, tf = 1.85, kv = 0.55, fric = 1.00, paceGain = 1.00 },

  { from =  703, to =  725, name = "Hohe Acht Apex",                agg = 1.10, tf = 1.95, kv = 0.58, fric = 1.02, appliedAgg = 1.32, appliedTf = 2.12, kvFloor = 0.58, paceGain = 1.06, clearance = 0.50 },

  { from =  726, to =  740, name = "Hedwigshoehe Crest Flow",       agg = 1.12, tf = 1.95, kv = 0.60, fric = 1.00, appliedAgg = 1.32, appliedTf = 2.12, kvFloor = 0.56, paceGain = 1.04, clearance = 0.50 },

  { from =  741, to =  767, name = "Wippermann Curb Chicane",       agg = 1.12, tf = 1.98, kv = 0.58, fric = 1.02, appliedAgg = 1.38, appliedTf = 2.05, kvFloor = 0.56, paceGain = 1.04, clearance = 0.60, safety = 1.05 },

  { from =  768, to =  787, name = "Eschbach Downhill",             agg = 1.12, tf = 2.00, kv = 0.58, fric = 1.02, appliedAgg = 1.28, appliedTf = 2.05, kvFloor = 0.56, paceGain = 1.00, clearance = 0.60, safety = 1.15 },

  { from =  788, to =  817, name = "Bruennchen Double Rights",      agg = 1.10, tf = 1.95, kv = 0.58, fric = 1.02, appliedAgg = 1.25, appliedTf = 2.10, kvFloor = 0.56, paceGain = 1.05, clearance = 0.50 },

  { from =  818, to =  840, name = "Eiskurve Off-Camber",           agg = 1.06, tf = 1.92, kv = 0.62, fric = 0.98, appliedAgg = 1.24, appliedTf = 1.95, kvFloor = 0.58, paceGain = 1.04 },

  { from =  841, to =  857, name = "Pflanzgarten 1 Fast",          agg = 1.16, tf = 2.02, kv = 0.60, fric = 1.04, appliedAgg = 1.28, appliedTf = 2.05, kvFloor = 0.58, paceGain = 1.04, clearance = 0.50, safety = 1.10 },

  { from =  858, to =  877, name = "Sprunghuegel Airborne Jump",    agg = 1.08, tf = 1.95, kv = 0.58, fric = 1.00, appliedAgg = 1.15, appliedTf = 2.05, kvFloor = 0.54, paceGain = 0.98, clearance = 0.55, safety = 1.15 },

  { from =  878, to =  902, name = "Pflanzgarten 2 Technical",      agg = 1.12, tf = 2.05, kv = 0.64, fric = 1.04, appliedAgg = 1.44, appliedTf = 2.18, kvFloor = 0.60, paceGain = 1.08 },

  { from =  903, to =  927, name = "Schwalbenschwanz Uphill",       agg = 1.14, tf = 2.00, kv = 0.60, fric = 1.03, appliedAgg = 1.48, paceGain = 1.08 },

  { from =  928, to =  947, name = "Kleines Karussell Banked",      agg = 1.03, tf = 1.85, kv = 0.55, fric = 0.96, appliedAgg = 1.15, appliedTf = 2.05, paceGain = 1.00 },

  { from =  948, to =  972, name = "Galgenkopf Launch Sweeper",     agg = 1.16, tf = 2.05, kv = 0.60, fric = 1.03, appliedAgg = 1.65, appliedTf = 2.25, paceGain = 1.08 },

  { from =  973, to = 1007, name = "Doettinger Hoehe Straight",     agg = 1.20, tf = 1.95, kv = 0.66, fric = 1.02, appliedAgg = 1.65, appliedTf = 2.25, paceGain = 1.08 },

  { from = 1008, to = 1018, name = "Antoniusbuche",                 agg = 1.16, tf = 1.95, kv = 0.62, fric = 1.03, appliedAgg = 1.48, paceGain = 1.08 },

  { from = 1019, to = 1032, name = "Tiergarten 290km/h Braking",    agg = 1.06, tf = 1.95, kv = 0.58, fric = 0.98, appliedAgg = 1.10, appliedTf = 2.05, kvFloor = 0.52, paceGain = 1.00, clearance = 0.45, safety = 1.15 },

  { from = 1033, to = 1038, name = "Hohenrain Final Chicane",       agg = 1.04, tf = 1.98, kv = 0.52, fric = 0.98, appliedAgg = 1.12, appliedTf = 2.05, kvFloor = 0.52, clearance = 0.60, safety = 1.30 }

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



local function getSectorTuning(nodeIdx)

  local source

  for _, sec in ipairs(SECTOR_TUNINGS) do

    if nodeIdx >= sec.from and nodeIdx <= sec.to then source = sec; break end

  end

  source = source or {name = "Unknown sector", agg = 1.08, tf = 1.95, kv = 0.60, fric = 1.0}

  local elevated = source.name:find('Jump')

  local flatOut = (nodeIdx >= 93 and nodeIdx <= 117) or (nodeIdx >= 274 and nodeIdx <= 298) or (nodeIdx >= 523 and nodeIdx <= 590) or (nodeIdx >= 948 and nodeIdx <= 1007)

  local curbZone = source.name:find('Chicane') or source.name:find('S%-Curves')

    or source.name:find('Karussell') or source.name:find('Wippermann')

  return {

    name = source.name,

    exitPace = nodeIdx >= 15,

    paceGain = source.paceGain or 1,

    agg = source.appliedAgg or (flatOut and 1.65 or math.min(1.50, source.agg + (elevated and 0.04 or 0.28))),

    tf = source.appliedTf or (source.tf + (elevated and 0 or 0.25)),

    kvFloor = source.kvFloor or PERE_KV_MIN,

    kv = source.kv,

    -- Native AI still measures surface/tire grip; avoid the old 1.85-2x overrides.

    fric = elevated and source.fric or math.min(1.08, source.fric + 0.06),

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

  if ai.gt3NativeRaceVersion ~= 650042 then

    if ai.endGt3TireSession then ai.endGt3TireSession() end

    ai.setMode('disabled')

    for k in pairs(package.loaded) do

      if type(k)=='string' and k:find('^gt3/') then package.loaded[k]=nil end

    end

    local ok, native = pcall(require, 'gt3/nativeAi')

    if not ok or type(native) ~= 'table' or native.gt3NativeRaceVersion ~= 650042 then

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

local function clearanceCommand(tuning, sessionAgg, sessionTf)

  return string.format([[

    if ai then

      ai.setParameters({gt3SessionAggression=%.4f,gt3SessionTurnForce=%.4f})

      ai.setParameters({gt3RaceEnabled = true, gt3RoadEdgeClearance = %.2f, gt3ExitPace = %s, gt3CornerPaceGain = %.3f, gt3SurfaceGripReserve = 1.00, gt3ExitLatVelMult = 0.09, gt3ExitLatGGate = 1.4, gt3StabilitySlipDeg = 6.0, gt3StabilitySeverityRad = 8.0, gt3CrestLoadReserve = 0.5, gt3OpeningLineRepairEnabled = true, gt3LineTrackingEnabled = true, gt3SurfaceCornerBudgetEnabled = true, gt3FrontVelocityConnectionEnabled = true, gt3TirePeakBudgetEnabled = true, gt3NativePowerPaceEnabled = true, gt3ClearAirPaceEnabled = true, gt3BrakeSlewEnabled = false, gt3BrakeTorqueScalingEnabled = false, gt3BrakeTrailFadeEnabled = false, understeerThrottleControl = 'off', oversteerThrottleControl = 'on', underSteerBrakeControl = 'off'})

      if not ai.gt3NativeRaceVersion then

        log('W', 'GT3-Native', 'Road guard unavailable: reload vehicle Lua after restarting the mission')

      end

    end

    if ai and ai.setSafetyDistance then ai.setSafetyDistance(%.2f) end

    if ai and ai.setLateralOffsetRange then ai.setLateralOffsetRange(0.15) end

    if ai and ai.setLateralOffsetScale then ai.setLateralOffsetScale(0.10) end

  ]], sessionAgg or tuning.agg, sessionTf or tuning.tf, tuning.clearance, tostring(tuning.exitPace == true), tuning.paceGain or 1, tuning.safety)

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

  self.raceActive = false

  self.playerVehicleId = nil

  self.aiVehIds = nil

  self.lastNode = {}

  self.stuckState = {}

  self.watchdogTimer = 0

  self.launchError = nil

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

  self.playerStartIndex = math.max(1, math.floor(tonumber(self.mission and self.mission.missionTypeData and self.mission.missionTypeData.playerStartIndex) or 1))

  self.vehicleRosterMap = {}

  self.racecraftState = {}

  -- Per-car lap / sector timing for the broadcast HUD. Filled by recordTiming()

  -- from the per-frame progress tracker; never drives the governor itself.

  self.timing = {}

  self.activeRcAgg = {}

  self.activeRcTf = {}

  self.activeRcSafety = {}

  self.activeRcIntent = {}

end



function C:loadSurfaceModelContext()

  local model=jsonReadFile(SURFACE_MODEL_PATH)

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

  for _,id in ipairs(self.aiVehIds or {}) do

    if id~=self.playerVehicleId and fullCount < 6 then

      fullHzCars[id]=true; fullCount=fullCount+1

    end

  end

  for _,id in ipairs(ids) do

    local veh=be:getObjectByID(id)

    if veh then

      local sampleHz = fullHzCars[id] and 25 or 5

      local config={runId=self.fullTelemetryRunId,mission=manifest.mission,level=manifest.level,sampleHz=sampleHz,outputRoot=FS:getUserPath(),

        role=(id==self.playerVehicleId and not ALL_AI_MODE) and 'player' or 'ai',nodes=nodes,sectors=SECTOR_TUNINGS,

        vehicleConfig=veh.getField and veh:getField('partConfig',''),vehicleModel=veh.getJBeamFilename and veh:getJBeamFilename()}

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

  if not self.fullTelemetryIds then self:startFullTelemetry() end

  self.fullTelemetryClock=(self.fullTelemetryClock or 0)+(dtSim or 0)

  if (self.fullTelemetryContextAt or -1)+0.04>self.fullTelemetryClock then return end

  self.fullTelemetryContextAt=self.fullTelemetryClock

  for _,id in ipairs(self.fullTelemetryIds or {}) do

    local veh=be:getObjectByID(id)

    if veh then

      local n=self.lastNode[id] or 0; local tuning=getSectorTuning(n)

      local k=self.nodeCurvFwd and self.nodeCurvFwd[n+1]

      local context={missionSimTime=self.fullTelemetryClock,govAgg=self.activeAggression[id],govTf=self.activeTurnForce[id],govKv=self.activeKv[id],

        govFric=self.activeFrictionMult[id],govSafety=self.activeSafety[id],govClearance=(ALL_AI_MODE or id~=self.playerVehicleId) and tuning.clearance or nil,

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

  if ALL_AI_MODE and self.playerVehicleId then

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

      return {driverName=string.format('GT3 %02d',slot),carNumber=number}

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

  -- A restart must not inherit the previous attempt's clock. getRaceState()

  -- reports 'finished' whenever the clock is beyond a second, so a stale clock

  -- painted CHEQUERED over the grid on the second run.

  self.raceClock = 0

  self.raceStartTime = 0

  -- Fresh attempt, fresh timing: old lap/sector/finish times must not survive.

  self.timing = {}

  self:updateVehicleIds(transData)

  if not self.aiVehIds or #self.aiVehIds == 0 then return end



  for _, id in ipairs(self.aiVehIds) do

    if ALL_AI_MODE or id ~= self.playerVehicleId then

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



function C:launchRaceChecked(transData)

  self:updateVehicleIds(transData)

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

  for _,id in ipairs(self.aiVehIds) do

    local veh=assert(be:getObjectByID(id),'Grid participant missing: '..tostring(id))

    if start and veh.getPosition then

      local position=veh:getPosition()

      local allowance=math.max(150,#self.aiVehIds*12+50)

      assert(position and position:squaredDistance(start.pos)<=allowance*allowance,'Grid participant is outside the starting grid: '..tostring(id))

    end

  end

  self.raceActive = true

  self.raceStartTime = os.clock()

  self.raceClock = 0

  self.fullTelemetrySuppressed=false

  self.fullTelemetryClock=0; self.fullTelemetryContextAt=nil



  log('I', 'GT3-Governor', string.format('=== GREEN FLAG! Unleashing %d GT3 AI Opponents ===', #self.aiVehIds))

  ui_message('GREEN FLAG! GT3 Racers Unleashed', 5, 'gt3')



  local aiPath = self:getRaceAiPath()

  local pathPayload = aiPath and serialize(aiPath) or nil

  local totalLaps = (self.mission and self.mission.missionTypeData and self.mission.missionTypeData.lapCount) or 3



  for _, id in ipairs(self.aiVehIds) do

    local veh = be:getObjectByID(id)

    if veh then

      self.lastNode[id] = 0

      self.stuckState[id] = nil

      local initTuning = getSectorTuning(0)

      self.activeSafety[id] = initTuning.safety

      self.activeAggression[id] = initTuning.agg

      self.activeTurnForce[id] = initTuning.tf

      self.activeFrictionMult[id] = initTuning.fric

      self.activeKv[id] = initTuning.kv



      -- 1. Unfreeze gearbox, release all brakes, configure GT3 powertrain & safety assists

      veh:queueLuaCommand(NATIVE_BOOTSTRAP .. [[

        controller.setFreeze(0)

        if controller.mainController then controller.mainController.setFreeze(0) end

        electrics.values.parkingbrake = 0

        electrics.values.brake = 0

        electrics.values.throttle = 0

        if ai.beginGt3TireSession then ai.beginGt3TireSession() end

        -- GT3 tire blankets at the green flag. The tire mod's applied grip is

        -- ~0.605 cold vs ~0.944 at operating temperature, and the physics

        -- friction getter does not reflect it, so the first corner would

        -- otherwise be driven on cold-tire grip. This uses only the tire

        -- mod's supported per-wheel preheat; no grip settings are altered.

        local okKts, kts = pcall(function() return extensions and rawget(extensions,'luukstyrethermalsandwear') end)

        if okKts and kts and kts.preheatTyres then

          kts.preheatTyres('soaked')

          log('I', 'GT3-Governor', 'Tire preheat applied at launch (operating temperature, tire-blanket equivalent)')

        else

          log('W', 'GT3-Governor', 'Tire preheat unavailable; launching on cold tires')

        end

        if controller and controller.getControllerSafe('gt3TractionControl') then

          controller.getControllerSafe('gt3TractionControl').setLevel(1)

        end

        if controller and controller.getControllerSafe('gt3PitLimiter') then

          controller.getControllerSafe('gt3PitLimiter').enabled = false

        end

      ]])



      -- 2. Unleash Peregrinus-enhanced racing AI engine

      local launchCmd

      if pathPayload then

        launchCmd = string.format([[

          if ai then

            ai.signalGo()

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

              throttleSkill = 0.98,

              brakeSkill = 0.98,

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

            ai.signalGo()

            ai.setRacing(true)

            ai.setAggression(%.2f)

            ai.setSpeedProfileMode('Back')

            ai.setSpeedMode('off')

            ai.setSpeed(nil)

            ai.setParameters({

              turnForceCoef = %.2f,

              lookAheadKv = %.2f,

              staticFrictionCoefMult = %.2f,

              throttleSkill = 0.98,

              brakeSkill = 0.98,

              safetyDistance = 0.5,

              shortestPathBias = 0.7,

              understeerThrottleControl = 'off',

              oversteerThrottleControl = 'on',

              throttleTcs = 'on'

            })

          end

        ]], initTuning.agg, initTuning.tf, initTuning.kv, initTuning.fric)

      end

      veh:queueLuaCommand(NATIVE_BOOTSTRAP .. launchCmd .. clearanceCommand(initTuning))

      local coastModel=veh.getJBeamFilename and veh:getJBeamFilename() or ''

      local coastConfig=veh.getField and veh:getField('partConfig','') or ''

      veh:queueLuaCommand('if ai.setGt3CoastCalibration then ai.setGt3CoastCalibration('..serialize(COAST_CALIBRATION)..','..serialize(coastModel)..','..serialize(coastConfig)..') end')

      local surfaceContext=deepcopy(self:loadSurfaceModelContext())

      surfaceContext.widthM=veh.getInitialWidth and veh:getInitialWidth();surfaceContext.lengthM=veh.getInitialLength and veh:getInitialLength()

      veh:queueLuaCommand('if ai.loadGt3SurfaceModel then local ok=ai.loadGt3SurfaceModel('..serialize(SURFACE_MODEL_PATH)..','..serialize(coastModel)..','..serialize(coastConfig)..','..serialize(surfaceContext)..'); ai.setParameters({gt3SurfaceLineEnabled=ok and '..tostring(SURFACE_LINE_ENABLED)..',gt3SurfaceForceEnabled=ok and '..tostring(SURFACE_FORCE_ENABLED)..',gt3OpeningLineRepairEnabled=ok and '..tostring(OPENING_LINE_REPAIR_ENABLED)..',gt3LineTrackingEnabled='..tostring(LINE_TRACKING_ENABLED)..',gt3SurfaceCornerBudgetEnabled='..tostring(SURFACE_CORNER_BUDGET_ENABLED)..',gt3FrontVelocityConnectionEnabled='..tostring(FRONT_VELOCITY_CONNECTION_ENABLED)..',gt3TirePeakBudgetEnabled='..tostring(TIRE_PEAK_BUDGET_ENABLED)..',gt3NativePowerPaceEnabled='..tostring(NATIVE_POWER_PACE_ENABLED)..',gt3ClearAirPaceEnabled='..tostring(CLEAR_AIR_PACE_ENABLED)..',gt3BrakeSlewEnabled='..tostring(BRAKE_SLEW_ENABLED)..',gt3BrakeTorqueScalingEnabled='..tostring(BRAKE_TORQUE_SCALING_ENABLED)..',gt3BrakeTrailFadeEnabled='..tostring(BRAKE_TRAIL_FADE_ENABLED)..',gt3StabilitySlipDeg=6.0,gt3StabilitySeverityRad=8.0,gt3SurfaceGripReserve=1.00}) end')

      local previewNodes={}

      self:loadNodes()

      for _,node in ipairs(self.cachedNodes or {}) do previewNodes[#previewNodes+1]={node.pos.x,node.pos.y,node.pos.z} end

      veh:queueLuaCommand('if ai and ai.setGt3Track then ai.setGt3Track('..serialize(previewNodes)..') end')

      -- v3.4.12: declare the proven-crash kink zones by world position so

      -- crestCaps applies horizontal caps ONLY here (raw 3-point curvature

      -- over-reads ordinary bends and cost the capped lap ~90 s). Zone pace

      -- scales the cap (pace^2): Flugplatz crest-following kinks 1.42 (the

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

      local zoneSpecs={{id=119,r=280,pace=1.42},{id=552,r=180,pace=1.38},{id=315,r=160,pace=1.0},{id=366,r=85,pace=1.0},{id=266,r=155,pace=1.22}}

      local zones={}

      for _,zs in ipairs(zoneSpecs) do

        local cn=self.cachedNodes and self.cachedNodes[zs.id+1]

        if cn then zones[#zones+1]={x=cn.pos.x,y=cn.pos.y,r=zs.r,pace=zs.pace} end

      end

      veh:queueLuaCommand('if ai and ai.setParameters then ai.setParameters({gt3KinkZones='..serialize(zones)..'}) end')

    end

  end

end



-- Flowgraph State Lifecycle Hooks

function C:onFlowgraphStateStarted(stateName, state, transData)

  log('I', 'GT3-Governor', 'Flowgraph state started: ' .. tostring(stateName))

  transData=transData or (state and state.transitionStack)

  self:updateVehicleIds(transData)



  if stateName == 'Race' then

    self:startRaceLaunch(transData)

  elseif stateName == 'Countdown' or stateName == 'Start Screen' or stateName == 'Setup' or stateName == 'Spawn Vehicles' or stateName == 'Fade Transition' then

    self.launchError = nil

    self:stageGrid(transData)

  elseif stateName == 'Finish Screen' or stateName == 'Fail Screen' then

    self:stageGrid(transData)

  end

end



function C:onStart()

  self:stopFullTelemetry('mission_start_reset')

  self:resetState()

  self:updateVehicleIds()

  self:loadNodes()

  self:getRaceAiPath()

  self:stageGrid()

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



-- Handles vehicle reset/recovery during race

function C:onVehicleReset(id)

  self:updateVehicleIds()

  if self.playerVehicleId and id == self.playerVehicleId and not ALL_AI_MODE then

    -- Player vehicle: never touch controls (except in ALL_AI_MODE, where the

    -- governor drives it like any other racer)

    return

  end



  if self.raceActive and self.aiVehIds then

    for _, aiId in ipairs(self.aiVehIds) do

      if id == aiId then

        local veh = be:getObjectByID(id)

        if veh then

          local curN = self.lastNode[id] or 0

          local tuning = getSectorTuning(curN)

          veh:queueLuaCommand(NATIVE_BOOTSTRAP .. string.format([[

            controller.setFreeze(0)

            if controller.mainController then controller.mainController.setFreeze(0) end

            electrics.values.parkingbrake = 0

            electrics.values.brake = 0

            if ai then

              ai.signalGo()

              ai.setRacing(true)

              ai.setAggression(%.2f)

              ai.setSpeedProfileMode('Back')

              ai.setSpeedMode('off')

              ai.setSpeed(nil)

              ai.setParameters({

                turnForceCoef = %.2f,

                lookAheadKv = %.2f,

                staticFrictionCoefMult = %.2f,

                throttleSkill = 0.98,

                brakeSkill = 0.98,

                safetyDistance = 0.5,

                shortestPathBias = 0.7,

                understeerThrottleControl = 'off',

                oversteerThrottleControl = 'on',

                throttleTcs = 'on'

              })

            end

          ]], tuning.agg, tuning.tf, tuning.kv, tuning.fric) .. clearanceCommand(tuning))

        end

        break

      end

    end

  end

end



function C:onUpdate(dtReal, dtSim, dtRaw)

  if self.raceActive then self.raceClock=(self.raceClock or 0)+(dtSim or 0) end

  if self.launchError then self:stageGrid(); return end

  self:updateFullTelemetry(dtSim)

  if not self.cachedNodes or #self.cachedNodes == 0 then

    self:loadNodes()

    if not self.cachedNodes then return end

  end



  self:updateVehicleIds()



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

        if ALL_AI_MODE or id ~= self.playerVehicleId then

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

        local guardTuning = getSectorTuning(self.lastNode[id] or 0)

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



  -- STUCK WATCHDOG: a wedged or spun AI must never deadlock the race. Detects

  -- vehicles making no progress during the race and re-issues the native launch

  -- (fresh plan), escalating to a hard control reset if still pinned.

  self.watchdogTimer = (self.watchdogTimer or 0) + (dtSim or 0.02)

  if self.watchdogTimer >= 0.5 then

    self.watchdogTimer = 0

    local aiPath = nil

    for _, id in ipairs(self.aiVehIds) do

      local veh = be:getObjectByID(id)

      if veh then

        local p = veh:getPosition()

        local s = self.stuckState[id]

        if s then

          local moved = math.sqrt(p:squaredDistance(s.pos and vec3(s.pos.x, s.pos.y, s.pos.z) or p))

          if moved > 1.5 then

            -- recovered (or racing normally): reset tracker

            s.pos = { x = p.x, y = p.y, z = p.z }

            s.still = 0

            s.attempts = 0

            s.everMoved = true

          else

            s.still = (s.still or 0) + 0.5

            local relaunch = nil

            if s.everMoved and s.still > 4 and (s.attempts or 0) == 0 then

              s.attempts = 1

              relaunch = 1

            elseif s.everMoved and s.still > 9 and (s.attempts or 0) == 1 then

              s.attempts = 2

              relaunch = 2

            elseif s.everMoved and s.still > 16 and (s.attempts or 0) >= 2 then

              -- keep nudging every 7s so a permanent wedge can at least wake

              s.still = 9

              relaunch = 2

            end

            if relaunch then

              local tuning = getSectorTuning(self.lastNode[id] or 0)

              if relaunch == 1 then

                -- fresh native plan from the vehicle's current position

                aiPath = aiPath or self:getRaceAiPath()

                local pathPayload = aiPath and serialize(aiPath) or nil

                if pathPayload then

                  veh:queueLuaCommand(string.format([[

                    electrics.values.parkingbrake = 0

                    electrics.values.brake = 0

                    if ai and not ai.gt3RetirementReason then

                      ai.signalGo()

                      ai.setRacing(true)

                      ai.driveUsingPath({ wpTargetList = %s, raceMode = 'on', avoidCars = 'on',

                        noOfLaps = 1, aggression = %.2f, safetyDistance = 0.5,

                        lateralOffsetRange = 0.15, lateralOffsetScale = 0.10, shortestPathBias = 0.7 })

                      ai.setSpeedProfileMode('Back')

                      ai.setSpeedMode('off')

                      ai.setSpeed(nil)

                      ai.setParameters({ turnForceCoef = %.2f, lookAheadKv = %.2f,

                        staticFrictionCoefMult = %.2f, throttleSkill = 0.98, brakeSkill = 0.98,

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

                    ai.signalGo()

                    ai.setRacing(true)

                    ai.setSpeedProfileMode('Back')

                    ai.setSpeedMode('off')

                    ai.setSpeed(nil)

                    ai.setParameters({ turnForceCoef = %.2f, lookAheadKv = %.2f,

                      staticFrictionCoefMult = %.2f, throttleSkill = 0.98, brakeSkill = 0.98,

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

        local tuning = getSectorTuning(bestNode.id)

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

                  throttleSkill = 0.98,

                  brakeSkill = 0.98,

                  safetyDistance = %.2f,

                  shortestPathBias = 0.7,

                  understeerThrottleControl = 'off',

                  oversteerThrottleControl = 'on',

                  throttleTcs = 'on'

                })

              end

            ]], rAgg, rTf, kvDyn, fric, rSafety)

            veh:queueLuaCommand(cmd .. clearanceCommand(tuning,rAgg,rTf))



          local speedKmh = veh:getVelocity():length() * 3.6

          if curvApplied then

            log('I', 'GT3-Governor', string.format('[Node %03d] AI %d -> %s | Spd: %5.1f km/h | Agg: %.2f | TF: %.2f | Fric: %.2f | Kv: %.2f <- curv-tightened (K: %.4f)',

              bestNode.id, id, tuning.name, speedKmh, agg, tf, fric, kv, kappaAhead))

          else

            log('I', 'GT3-Governor', string.format('[Node %03d] AI %d -> %s | Spd: %5.1f km/h | Agg: %.2f | TF: %.2f | Fric: %.2f | Kv: %.2f',

              bestNode.id, id, tuning.name, speedKmh, agg, tf, fric, kv))

          end

        end

      end

    end

  end

end



function C:onStop()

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

function C:getRaceState()

  self:loadNodes()

  if not self.progressTracker then return {vehicles={},raceActive=self.raceActive or false} end

  local totalLaps = (self.mission and self.mission.missionTypeData and self.mission.missionTypeData.lapCount) or 3

  local now = self.raceClock or 0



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

      local progress,lap=self.progressTracker:update(id,pos)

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

        aiControlled = ALL_AI_MODE or id ~= self.playerVehicleId,

        driverName = roster.driverName or ('Car ' .. id),

        carNumber = roster.carNumber or tostring(id),

        position = 0, -- filled after sort

        lap = lap,

        lapRaw = rawLap,

        finished = rawLap > totalLaps,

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

        lapStart = tm.lapStart,

        totalTime = tm.finishTime,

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

        status = self.raceActive and 'racing' or 'grid',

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



  -- Sort by progress (descending = leader first), assign positions

  table.sort(vehicles, function(a, b) return a.progress > b.progress end)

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



  local focusedId = be:getPlayerVehicleID(0)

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

    state = leaderFinished and 'finished' or 'racing'

  elseif (self.raceClock or 0) > 1 then

    state = 'finished'

  end



  return {

    vehicles = vehicles,

    focusedVehicleId = focusedId,

    raceTime = now,

    totalLaps = totalLaps,

    raceActive = self.raceActive or false,

    -- broadcast session block (see gt3RaceControl.lua / docs/UI.md)

    state = state,

    leaderLap = leaderLap,

    leaderFinished = leaderFinished,

    sectorCount = SECTOR_COUNT,

    sectorFracs = { 0, 1 / SECTOR_COUNT, (SECTOR_COUNT - 1) / SECTOR_COUNT },

    cars = #vehicles,

  }

end



-- Compute time gap (seconds) between two cars based on progress difference.

-- Progress is measured along the closed course in metres, including lap wraps.

local function progressToTimeGap(progressBehind, progressAhead, speedKph)

  if progressAhead <= progressBehind then return 0 end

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



function C:recordTiming(id, progress, lap)

  local tracker = self.progressTracker

  if not tracker or not tracker.length or tracker.length <= 0 then return end

  local now = self.raceClock or 0

  local t = self.timing[id]

  if not t then

    -- First sight of the car: start its clock now; the grid lap is untimed.

    self.timing[id] = {

      lap = lap, lapStart = now, sector = 1, sectorStart = now,

      sectors = {}, sectorBest = {}, lapNo = lap,

    }

    return

  end



  if lap ~= t.lap then

    if lap > t.lap then

      local lapTime = now - (t.lapStart or now)

      -- Nordschleife laps run 6-12 minutes. Anything outside 30 s .. 30 min is

      -- a teleport / pit reset, not a lap.

      if lapTime > 30 and lapTime < 1800 then

        t.lastLap = lapTime

        t.lastLapNo = t.lap

        if not t.bestLap or lapTime < t.bestLap then

          t.bestLap = lapTime

          t.bestLapNo = t.lap

        end

        t.lastSectors = { t.sectors[1], t.sectors[2], t.sectors[3] }

      end

      t.lapStart = now

      t.sector = 1

      t.sectorStart = now

      t.sectors = {}

    else

      -- Backwards jump (reset to an earlier lap): rebase silently.

      t.lapStart = now

      t.sector = 1

      t.sectorStart = now

      t.sectors = {}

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

    local sectorTime = now - (t.sectorStart or now)

    if sectorTime > 3 and sectorTime < 900 then

      t.sectors[t.sector] = sectorTime

      local best = t.sectorBest[t.sector]

      if not best or sectorTime < best then t.sectorBest[t.sector] = sectorTime end

    end

    t.sector = sec

    t.sectorStart = now

  elseif sec < t.sector then

    t.sector = sec

    t.sectorStart = now

  end

end



-- Racecraft detection: drafting, defending, attacking, blue flag.

-- Called every frame from onUpdate during the race.

function C:updateRacecraft()

  if not self.progressTracker then return end

  self.racecraftState = {}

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

      local progress,lap=self.progressTracker:update(id,pos)

      local speedKph = veh:getVelocity():length() * 3.6

      self:recordTiming(id, progress, lap)

      vehicles[#vehicles+1] = {

        id = id, progress = progress, lap = lap, speed = speedKph,

        isPlayer = (id == self.playerVehicleId),

      }

    end

  end



  table.sort(vehicles, function(a, b) return a.progress > b.progress end)



  for i, v in ipairs(vehicles) do

    local rc = {

      drafting = false, defending = false, attacking = false,

      blueFlag = false, battle = false,

      gapAhead = math.huge, gapBehind = math.huge,

    }



    -- Car ahead

    if i > 1 then

      local ahead = vehicles[i-1]

      rc.gapAhead = progressToTimeGap(v.progress, ahead.progress, v.speed)

      if rc.gapAhead < 2.0 then rc.drafting = true end

      if rc.gapAhead < 1.0 then

        rc.battle = true

        rc.attacking = true

      end

    end



    -- Car behind

    if i < #vehicles then

      local behind = vehicles[i+1]

      rc.gapBehind = progressToTimeGap(behind.progress, v.progress, behind.speed)

      if rc.gapBehind < 1.0 then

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



    self.racecraftState[v.id] = rc

  end

  self:publishRacecraftIntent()

end



function C:publishRacecraftIntent()

  for _,id in ipairs(self.aiVehIds or {}) do

    local rc=self.racecraftState[id] or {}

    local attack=rc.attacking==true and not rc.blueFlag

    local defend=rc.defending==true and not rc.blueFlag

    local key=tostring(attack)..':'..tostring(defend)

    if self.activeRcIntent[id]~=key then

      local veh=be:getObjectByID(id)

      if veh and veh.queueLuaCommand then

        veh:queueLuaCommand('if ai and ai.setParameters then ai.setParameters({gt3RacecraftAttack='..tostring(attack)..',gt3RacecraftDefend='..tostring(defend)..'}) end')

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

  -- A defending car previously received +15% aggression and 30% less safety;

  -- a drafting attacker stacked +10% and +5%. Those uncalibrated overrides

  -- exceeded the calibrated sector demand in failing paired-car runs.

  -- Native avoidance and slipstream physics remain responsible for the pass.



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

