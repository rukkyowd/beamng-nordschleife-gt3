-- ============================================================================
-- Civetta Scintilla GT3 Nordschleife Racecraft Governor
-- 100% Stock GT3 Physics with Full BeamNG Native AI Driving Engine
-- ============================================================================

local C = {}
local COAST_CALIBRATION=(jsonReadFile and jsonReadFile("/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/coast_calibration.json")) or {}

-- Real-world GT3 aerodynamic & mechanical grip sector calibrations across all 1039 pathnodes (dense plan)
local SECTOR_TUNINGS = {
  { from =    0, to =   14, name = "T13 Straight Launch",           agg = 1.18, tf = 1.85, kv = 0.65, fric = 1.02, appliedAgg = 1.28, appliedTf = 1.90, kvFloor = 0.60, paceGain = 1.00 },
  { from =   15, to =   27, name = "Nordkehre T1",                  agg = 1.04, tf = 1.95, kv = 0.62, fric = 0.96, appliedAgg = 1.22, appliedTf = 1.95, kvFloor = 0.60, paceGain = 1.00 },
  { from =   28, to =   77, name = "Hatzenbach S-Curves",           agg = 1.08, tf = 2.00, kv = 0.58, fric = 0.98, paceGain = 1.03 },
  { from =   78, to =   92, name = "Hocheichen Bridge",             agg = 1.06, tf = 1.90, kv = 0.58, fric = 0.97, paceGain = 1.03 },
  { from =   93, to =  117, name = "Quiddelbacher Crest",           agg = 1.05, tf = 1.80, kv = 0.62, fric = 0.95, paceGain = 1.00 },
  { from =  118, to =  152, name = "Flugplatz Fast Sweeps",         agg = 1.15, tf = 2.05, kv = 0.60, fric = 1.03, paceGain = 1.03 },
  { from =  153, to =  177, name = "Kottenborn",                    agg = 1.14, tf = 2.00, kv = 0.60, fric = 1.02, paceGain = 1.03 },
  { from =  178, to =  210, name = "Schwedenkreuz Blind Sweep",     agg = 1.12, tf = 1.95, kv = 0.62, fric = 1.02, paceGain = 1.03 },
  { from =  211, to =  232, name = "Aremberg Heavy Braking",        agg = 1.03, tf = 1.90, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from =  233, to =  252, name = "Poststrasse Plunge",            agg = 1.14, tf = 2.00, kv = 0.60, fric = 1.02, paceGain = 1.03 },
  { from =  253, to =  302, name = "Fuchsroehre Compression Dip",   agg = 1.16, tf = 2.05, kv = 0.60, fric = 1.04, paceGain = 1.00 },
  { from =  303, to =  332, name = "Adenauer Forst Chicane",        agg = 1.02, tf = 1.90, kv = 0.55, fric = 0.95, paceGain = 1.03 },
  { from =  333, to =  362, name = "Metzgesfeld Flowing Curves",    agg = 1.10, tf = 1.95, kv = 0.58, fric = 0.99, appliedAgg = 1.42, paceGain = 1.03 },
  { from =  363, to =  410, name = "Kallenhard Triple Right",       agg = 1.06, tf = 1.95, kv = 0.63, fric = 0.97, appliedAgg = 1.26, appliedTf = 2.00, kvFloor = 0.60, paceGain = 1.00 },
  { from =  411, to =  432, name = "Wehrseifen Hairpin",            agg = 1.02, tf = 1.90, kv = 0.55, fric = 0.94, paceGain = 1.03 },
  { from =  433, to =  452, name = "Breidscheid Bridge",            agg = 1.08, tf = 1.90, kv = 0.58, fric = 0.98, paceGain = 1.03 },
  { from =  453, to =  472, name = "Ex-Muehle Uphill Climb",        agg = 1.10, tf = 1.95, kv = 0.58, fric = 1.00, paceGain = 1.03 },
  { from =  473, to =  497, name = "Lauda-Linksknick Full Throttle",agg = 1.15, tf = 2.00, kv = 0.62, fric = 1.03, paceGain = 1.00 },
  { from =  498, to =  522, name = "Bergwerk Blind Right",          agg = 1.04, tf = 1.90, kv = 0.56, fric = 0.96, paceGain = 1.03 },
  { from =  523, to =  602, name = "Kesselchen 3km Uphill Power",   agg = 1.18, tf = 1.95, kv = 0.64, fric = 1.04, paceGain = 1.00 },
  { from =  603, to =  630, name = "Mutkurve Fast Blind Sweep",     agg = 1.12, tf = 2.00, kv = 0.65, fric = 1.03, appliedAgg = 1.32, appliedTf = 2.10, kvFloor = 0.60, paceGain = 1.00 },
  { from =  631, to =  657, name = "Klostertal S-Curves",           agg = 1.10, tf = 2.00, kv = 0.58, fric = 1.00, paceGain = 1.03 },
  { from =  658, to =  677, name = "Steilstrecke Braking",          agg = 1.04, tf = 1.90, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from =  678, to =  702, name = "Caracciola-Karussell Banked",   agg = 1.02, tf = 1.85, kv = 0.55, fric = 0.96, paceGain = 1.00 },
  { from =  703, to =  725, name = "Hohe Acht Apex",                agg = 1.06, tf = 1.95, kv = 0.58, fric = 0.97, paceGain = 1.03 },
  { from =  726, to =  742, name = "Hedwigshoehe Crest Flow",       agg = 1.10, tf = 1.95, kv = 0.60, fric = 1.00, paceGain = 1.00 },
  { from =  743, to =  767, name = "Wippermann Curb Chicane",       agg = 1.06, tf = 1.95, kv = 0.58, fric = 0.97, paceGain = 1.03 },
  { from =  768, to =  787, name = "Eschbach Downhill",             agg = 1.08, tf = 1.95, kv = 0.58, fric = 0.98, paceGain = 1.00 },
  { from =  788, to =  817, name = "Bruennchen Double Rights",      agg = 1.05, tf = 1.95, kv = 0.58, fric = 0.97, paceGain = 1.03 },
  { from =  818, to =  840, name = "Eiskurve Off-Camber",           agg = 1.04, tf = 1.90, kv = 0.64, fric = 0.96, appliedAgg = 1.24, appliedTf = 1.95, kvFloor = 0.60, paceGain = 1.03 },
  { from =  841, to =  860, name = "Pflanzgarten 1 Fast",          agg = 1.10, tf = 2.00, kv = 0.60, fric = 1.00, paceGain = 1.03 },
  { from =  861, to =  877, name = "Sprunghuegel Airborne Jump",    agg = 1.02, tf = 1.80, kv = 0.64, fric = 0.93, paceGain = 1.00 },
  { from =  878, to =  902, name = "Pflanzgarten 2 Technical",      agg = 1.08, tf = 2.00, kv = 0.64, fric = 0.98, appliedAgg = 1.30, appliedTf = 2.05, kvFloor = 0.60, paceGain = 1.03 },
  { from =  903, to =  927, name = "Schwalbenschwanz Uphill",       agg = 1.12, tf = 2.00, kv = 0.60, fric = 1.02, appliedAgg = 1.44, paceGain = 1.03 },
  { from =  928, to =  947, name = "Kleines Karussell Banked",      agg = 1.03, tf = 1.85, kv = 0.55, fric = 0.96, paceGain = 1.00 },
  { from =  948, to =  972, name = "Galgenkopf Launch Sweeper",     agg = 1.14, tf = 2.05, kv = 0.60, fric = 1.02, appliedAgg = 1.46, paceGain = 1.00 },
  { from =  973, to = 1007, name = "Doettinger Hoehe Straight",     agg = 1.18, tf = 1.85, kv = 0.66, fric = 1.02, paceGain = 1.03 },
  { from = 1008, to = 1022, name = "Antoniusbuche",                 agg = 1.16, tf = 1.95, kv = 0.62, fric = 1.03, appliedAgg = 1.48, paceGain = 1.03 },
  { from = 1023, to = 1032, name = "Tiergarten 290km/h Braking",    agg = 1.03, tf = 1.90, kv = 0.58, fric = 0.95, paceGain = 1.03 },
  { from = 1033, to = 1038, name = "Hohenrain Final Chicane",       agg = 1.02, tf = 1.85, kv = 0.55, fric = 0.94 }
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
  local flatOut = (nodeIdx >= 93 and nodeIdx <= 117) or (nodeIdx >= 973 and nodeIdx <= 1007)
  local curbZone = source.name:find('Chicane') or source.name:find('S%-Curves')
    or source.name:find('Karussell') or source.name:find('Wippermann')
  return {
    name = source.name,
    exitPace = nodeIdx >= 15,
    paceGain = source.paceGain or 1,
    brakingReserve = .75, -- validated braking budget; coast feasibility handles avoidable braking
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
  if not ai.gt3NativeRaceVersion then
    local ok, native = pcall(require, 'gt3/nativeAi')
    if not ok or type(native) ~= 'table' or not native.gt3NativeRaceVersion then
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
local function clearanceCommand(tuning)
  return string.format([[
    if ai then
      ai.setParameters({gt3RaceEnabled = true, gt3LineModelEnabled = true, gt3RoadEdgeClearance = %.2f, gt3ExitPace = %s, gt3CornerPaceGain = %.3f, gt3BrakingPaceReserve = %.3f})
      if not ai.gt3NativeRaceVersion then
        log('W', 'GT3-Native', 'Road guard unavailable: reload vehicle Lua after restarting the mission')
      end
    end
    if ai and ai.setSafetyDistance then ai.setSafetyDistance(%.2f) end
    if ai and ai.setLateralOffsetRange then ai.setLateralOffsetRange(0.15) end
    if ai and ai.setLateralOffsetScale then ai.setLateralOffsetScale(0.10) end
  ]], tuning.clearance, tostring(tuning.exitPace == true), tuning.paceGain or 1, tuning.brakingReserve or .75, tuning.safety)
end

function C:init(args)
  -- Native MCP level loading can precede freeroam dependency initialization.
  if extensions and extensions.load then extensions.load("core_multiSpawn");extensions.load("gameplay_seatOccupants") end
  self.mission = args and args.mission
  self:resetState()
end

function C:resetState()
  self.raceActive = false
  self.playerVehicleId = nil
  self.aiVehIds = nil
  self.lastNode = {}
  self.activeAggression = {}
  self.activeTurnForce = {}
  self.activeFrictionMult = {}
  self.activeKv = {}
  self.activeSafety = {}
  self.cachedNodes = nil
  self.cachedAiPath = nil
  self.stagedHoldTimer = 0
  self.raceStartTime = 0
  self.traceTimer = 0
  self.fullTelemetryIds = nil
  self.fullTelemetrySuppressed = false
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
  for _,id in ipairs(ids) do
    local veh=be:getObjectByID(id)
    if veh then
      local config={runId=self.fullTelemetryRunId,mission=manifest.mission,level=manifest.level,sampleHz=25,outputRoot=FS:getUserPath(),
        role=id==self.playerVehicleId and 'player' or 'ai',nodes=nodes,sectors=SECTOR_TUNINGS,
        vehicleConfig=veh.getField and veh:getField('partConfig',''),vehicleModel=veh.getJBeamFilename and veh:getJBeamFilename()}
      veh:queueLuaCommand('extensions.load("gt3FullTelemetry"); if extensions.gt3FullTelemetry then extensions.gt3FullTelemetry.start('..serialize(config)..') end')
      self.fullTelemetryIds[#self.fullTelemetryIds+1]=id
      manifest.vehicles[#manifest.vehicles+1]={id=id,role=config.role,model=config.vehicleModel,config=config.vehicleConfig}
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
        govFric=self.activeFrictionMult[id],govSafety=self.activeSafety[id],govClearance=id~=self.playerVehicleId and tuning.clearance or nil,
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
        self.aiVehIds=stack.aiVehIds
      end
    end
  end
  -- 1. Direct transition payload
  if transData and transData.aiVehIds and #transData.aiVehIds > 0 then
    self.aiVehIds = transData.aiVehIds
  end

  -- 2. Authoritative player ID from flowgraph variables
  if self.mission and self.mission.mgr and self.mission.mgr.variables then
    local pId = self.mission.mgr.variables:get('playerId')
    if pId and tonumber(pId) and tonumber(pId) > 0 then
      self.playerVehicleId = tonumber(pId)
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
    local ap = racePath:getAiPath()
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
  self:updateVehicleIds(transData)
  if not self.aiVehIds or #self.aiVehIds == 0 then return end

  for _, id in ipairs(self.aiVehIds) do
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
  log('I', 'GT3-Governor', string.format('Grid staged: %d AI opponents locked motionless on grid.', #self.aiVehIds))
end

-- GREEN FLAG: Unfreezes opponents and launches full native AI driving engine at max GT3 race pace
function C:startRaceLaunch(transData)
  self:updateVehicleIds(transData)
  if not self.aiVehIds or #self.aiVehIds == 0 then
    log('W', 'GT3-Governor', 'startRaceLaunch: aiVehIds not ready yet, deferring launch.')
    return
  end
  if self.raceActive then return end
  self.raceActive = true
  self.raceStartTime = os.clock()
  self.fullTelemetrySuppressed=false
  self.fullTelemetryClock=0; self.fullTelemetryContextAt=nil

  log('I', 'GT3-Governor', string.format('=== GREEN FLAG! Unleashing %d GT3 AI Opponents ===', #self.aiVehIds))
  ui_message('GREEN FLAG! GT3 Racers Unleashed', 5, 'gt3')

  local aiPath = self:getRaceAiPath()
  local pathPayload = aiPath and serialize(aiPath) or nil

  for _, id in ipairs(self.aiVehIds) do
    local veh = be:getObjectByID(id)
    if veh then
      self.lastNode[id] = 0
      local initTuning = getSectorTuning(0)
      self.activeSafety[id] = initTuning.safety
      self.activeAggression[id] = initTuning.agg
      self.activeTurnForce[id] = initTuning.tf
      self.activeFrictionMult[id] = initTuning.fric
      self.activeKv[id] = initTuning.kv

      -- 1. Unfreeze gearbox, release all brakes, configure GT3 powertrain & safety assists
      veh:queueLuaCommand([[
        controller.setFreeze(0)
        if controller.mainController then controller.mainController.setFreeze(0) end
        electrics.values.parkingbrake = 0
        electrics.values.brake = 0
        electrics.values.throttle = 0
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
              noOfLaps = 1,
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
              understeerThrottleControl = 'on',
              oversteerThrottleControl = 'on',
              throttleTcs = 'on'
            })
          end
        ]], pathPayload, initTuning.agg, initTuning.tf, initTuning.kv, initTuning.fric)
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
              understeerThrottleControl = 'on',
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
      local previewNodes={}
      self:loadNodes()
      for _,node in ipairs(self.cachedNodes or {}) do previewNodes[#previewNodes+1]={node.pos.x,node.pos.y,node.pos.z} end
      veh:queueLuaCommand('if ai and ai.setGt3Track then ai.setGt3Track('..serialize(previewNodes)..') end')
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
  log('I', 'GT3-Governor', '=== GT3 Mission Started - Opponents Staged ===')
end

-- Handles vehicle reset/recovery during race
function C:onVehicleReset(id)
  self:updateVehicleIds()
  if self.playerVehicleId and id == self.playerVehicleId then
    -- Player vehicle: never touch controls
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
                understeerThrottleControl = 'on',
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
    return
  end

  self.traceTimer = self.traceTimer + (dtSim or 0.02)
  if self.traceTimer >= 2 then
    self.traceTimer = 0
    for _, id in ipairs(self.aiVehIds) do
      local veh = be:getObjectByID(id)
      if veh then
        veh:queueLuaCommand([[
          if ai and ai.getGt3Diagnostics then
            local d = ai.getGt3Diagnostics()
            if d then
              log('I', 'GT3-NativeTrace', string.format(
                'speed=%.1f target=%.1f geometry=%.1f traffic=%.1f curve=%.5f crest=%.5f grip=%.2f correction=%.2f reserve=%.2f clearance=%.2f mode=%s throttle=%.2f brake=%.2f rawThrottle=%.2f rawBrake=%.2f x=%.2f y=%.2f z=%.2f lateralG=%.2f',
                (d.speed or 0)*3.6, (d.targetSpeed or 0)*3.6,
                (d.geometryTargetSpeed or 0)*3.6, (d.trafficTargetSpeed or 0)*3.6,
                d.curvature or 0, d.verticalCurvature or 0, d.measuredGrip or 0,
                d.targetCorrection or 0, d.roadReserve or -999, d.bodyClearance or -999, tostring(ai.speedMode),
                electrics.values.throttle or 0, electrics.values.brake or 0,
                d.rawThrottle or -1, d.rawBrake or -1, d.x or 0, d.y or 0, d.z or 0, d.lateralG or 0))
            end
          end
        ]])
      end
    end
  end

  -- Active Racing: Dynamic Sector Governor for all AI opponents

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

        if needsUpdate then
          self.activeSafety[id] = tuning.safety
          self.activeAggression[id] = agg
          self.activeTurnForce[id] = tf
          self.activeFrictionMult[id] = fric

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
                safetyDistance = 0.5,
                shortestPathBias = 0.7,
                understeerThrottleControl = 'on',
                oversteerThrottleControl = 'on',
                throttleTcs = 'on'
              })
            end
          ]], agg, tf, kv, fric)
          veh:queueLuaCommand(cmd .. clearanceCommand(tuning))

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
    if veh then veh:queueLuaCommand('if ai then ai.setParameters({gt3RaceEnabled = false}) end') end
  end
  log('I', 'GT3-Governor', '=== GT3 Mission Stopped ===')
  self:resetState()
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
