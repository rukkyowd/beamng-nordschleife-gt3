-- ============================================================================
-- Civetta Scintilla GT3 Nordschleife Racecraft Governor
-- 100% Stock GT3 Physics with Full BeamNG Native AI Driving Engine
-- ============================================================================

local C = {}
local COAST_CALIBRATION=(jsonReadFile and jsonReadFile("/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Rehearsal/coast_calibration.json")) or {}
local SURFACE_MODEL_PATH='/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Rehearsal/surface_model.json'
-- FULL EXPERIMENTAL baseline (mirrors 001-Scintilla, user decision 2026-11-10,
-- revised same day): both the surveyed racing line AND the experimental force
-- model are active.
local SURFACE_LINE_ENABLED=true
local SURFACE_FORCE_ENABLED=true
-- AI-vs-AI exhibition: the flowgraph spawns ONE ai racer (racerCount=1) plus a
-- player vehicle that nothing drives, so it parks on the grid forever. The
-- governor therefore drives the player's scintilla with the same native AI
-- engine as the enrolled racers.
local ALL_AI_MODE=true

-- Real-world GT3 aerodynamic & mechanical grip sector calibrations across all 1039 pathnodes (dense plan)
-- Auto-generated curvature sectors for gheo_nordschleife_2026
-- (46 segments @ 20m plan; hand-tune like the Nordschleife table as needed)
local SECTOR_TUNINGS = {
  { from = 0, to = 18, name = "Fast Sweeps A.0", agg = 1.18, tf = 1.85, kv = 0.65, fric = 1.02, paceGain = 1.0 },
  { from = 19, to = 28, name = "Flowing Curves A.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 29, to = 37, name = "Fast Sweeps B.0", agg = 1.18, tf = 1.85, kv = 0.65, fric = 1.02, paceGain = 1.0 },
  { from = 38, to = 51, name = "Flowing Curves B.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 52, to = 106, name = "Braking & Corners A.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 107, to = 113, name = "Flowing Curves C.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 114, to = 156, name = "Braking & Corners B.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 157, to = 164, name = "Fast Sweeps C.0", agg = 1.18, tf = 1.85, kv = 0.65, fric = 1.02, paceGain = 1.0 },
  { from = 165, to = 175, name = "Flowing Curves D.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 176, to = 182, name = "Fast Sweeps D.0", agg = 1.18, tf = 1.85, kv = 0.65, fric = 1.02, paceGain = 1.0 },
  { from = 183, to = 197, name = "Braking & Corners C.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 198, to = 214, name = "Flowing Curves E.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 215, to = 241, name = "Fast Sweeps A.0", agg = 1.15, tf = 2.0, kv = 0.62, fric = 1.03, paceGain = 1.03 },
  { from = 242, to = 258, name = "Flowing Curves F.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 259, to = 276, name = "Braking & Corners D.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 277, to = 286, name = "Braking & Corners E.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 287, to = 314, name = "Flowing Curves G.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 315, to = 341, name = "Braking & Corners F.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 342, to = 365, name = "Flowing Curves H.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 366, to = 454, name = "Braking & Corners G.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 455, to = 463, name = "Flowing Curves I.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 464, to = 484, name = "Braking & Corners H.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 485, to = 500, name = "Fast Sweeps B.0", agg = 1.15, tf = 2.0, kv = 0.62, fric = 1.03, paceGain = 1.03 },
  { from = 501, to = 534, name = "Braking & Corners I.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 535, to = 560, name = "Flowing Curves J.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 561, to = 569, name = "Braking & Corners J.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 570, to = 582, name = "Flowing Curves K.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 583, to = 609, name = "Flowing Curves L.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 610, to = 622, name = "Braking & Corners K.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 623, to = 631, name = "Flowing Curves M.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 632, to = 645, name = "Braking & Corners L.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 646, to = 660, name = "Braking & Corners M.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 661, to = 667, name = "Flowing Curves N.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 668, to = 693, name = "Braking & Corners N.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 694, to = 733, name = "Braking & Corners O.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 734, to = 819, name = "Braking & Corners P.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 820, to = 831, name = "Braking & Corners Q.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 832, to = 853, name = "Braking & Corners R.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 854, to = 866, name = "Flowing Curves O.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 867, to = 882, name = "Braking & Corners S.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 883, to = 894, name = "Flowing Curves P.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 895, to = 925, name = "Braking & Corners T.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 926, to = 932, name = "Flowing Curves Q.0", agg = 1.12, tf = 1.95, kv = 0.6, fric = 1.01, paceGain = 1.03 },
  { from = 933, to = 958, name = "Braking & Corners U.0", agg = 1.03, tf = 1.9, kv = 0.56, fric = 0.95, paceGain = 1.03 },
  { from = 959, to = 966, name = "Fast Sweeps C.0", agg = 1.15, tf = 2.0, kv = 0.62, fric = 1.03, paceGain = 1.03 },
  { from = 967, to = 1039, name = "Fast Sweeps E.0", agg = 1.18, tf = 1.85, kv = 0.65, fric = 1.02, paceGain = 1.0 }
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
      ai.setParameters({gt3RaceEnabled = true, gt3RoadEdgeClearance = %.2f, gt3ExitPace = %s, gt3CornerPaceGain = %.3f})
      if not ai.gt3NativeRaceVersion then
        log('W', 'GT3-Native', 'Road guard unavailable: reload vehicle Lua after restarting the mission')
      end
    end
    if ai and ai.setSafetyDistance then ai.setSafetyDistance(%.2f) end
    if ai and ai.setLateralOffsetRange then ai.setLateralOffsetRange(0.15) end
    if ai and ai.setLateralOffsetScale then ai.setLateralOffsetScale(0.10) end
  ]], tuning.clearance, tostring(tuning.exitPace == true), tuning.paceGain or 1, tuning.safety)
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
  self.surfaceModelContext=nil
end

function C:loadSurfaceModelContext()
  if self.surfaceModelContext then return self.surfaceModelContext end
  local model=jsonReadFile(SURFACE_MODEL_PATH)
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
  for _,id in ipairs(ids) do
    local veh=be:getObjectByID(id)
    if veh then
      local config={runId=self.fullTelemetryRunId,mission=manifest.mission,level=manifest.level,sampleHz=25,outputRoot=FS:getUserPath(),
        role=(id==self.playerVehicleId and not ALL_AI_MODE) and 'player' or 'ai',nodes=nodes,sectors=SECTOR_TUNINGS,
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
    if pId and tonumber(pId) and tonumber(pId) > 0 then
      self.playerVehicleId = tonumber(pId)
    end
  end

  -- 3. AI-vs-AI mode: the player's vehicle is driven by the same native AI
  -- engine as the enrolled racers (copy the roster; never mutate the
  -- flowgraph's transitionStack table).
  if ALL_AI_MODE and self.playerVehicleId then
    local roster=self.aiVehIds or {}
    for _,id in ipairs(roster) do if id==self.playerVehicleId then return end end
    roster[#roster+1]=self.playerVehicleId
    self.aiVehIds=roster
  end

  -- Never infer a partial grid from vehicles while asynchronous spawning is in
  -- progress, or enroll ambient vehicles as mission racers.
end

-- Loads 3D track pathnode geometry from race.race.json for sector tracking
function C:loadNodes()
  if self.cachedNodes then return end
  local data = jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Rehearsal/race.race.json')
  if not data or not data.pathnodes then
    data = jsonReadFile('mods/unpacked/scintillagt3races/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Rehearsal/race.race.json')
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
  local raceJson = jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Rehearsal/race.race.json')
  if not raceJson then
    raceJson = jsonReadFile('mods/unpacked/scintillagt3races/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Rehearsal/race.race.json')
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
        -- GT3 tire blankets at the green flag. The tire mod's applied grip is
        -- ~0.605 cold vs ~0.944 at operating temperature, and the physics
        -- friction getter does not reflect it, so the first corner would
        -- otherwise be driven on cold-tire grip. This uses only the tire
        -- mod's supported per-wheel preheat; no grip settings are altered.
        local okKts, kts = pcall(function() return extensions and extensions.luukstyrethermalsandwear end)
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
      local surfaceContext=deepcopy(self:loadSurfaceModelContext())
      surfaceContext.widthM=veh.getInitialWidth and veh:getInitialWidth();surfaceContext.lengthM=veh.getInitialLength and veh:getInitialLength()
      veh:queueLuaCommand('if ai.loadGt3SurfaceModel then local ok=ai.loadGt3SurfaceModel('..serialize(SURFACE_MODEL_PATH)..','..serialize(coastModel)..','..serialize(coastConfig)..','..serialize(surfaceContext)..'); ai.setParameters({gt3SurfaceLineEnabled=ok and '..tostring(SURFACE_LINE_ENABLED)..',gt3SurfaceForceEnabled=ok and '..tostring(SURFACE_FORCE_ENABLED)..'}) end')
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
        -- Startup ownership guard (mirrors 001-Scintilla): re-issue the
        -- mission's sector values when a native rebuild rewrites them.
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
        ]], guardTuning.agg, guardTuning.tf))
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
