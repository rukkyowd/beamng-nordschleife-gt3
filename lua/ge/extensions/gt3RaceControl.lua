-- Mission governor refresh and live verification entry point.
-- This extension never enrolls ambient vehicles or starts an external AI driver.
local M = {}
local targetMission = 'gheo_nordschleife_2026/aiRace/001-Scintilla'
local feedPreferencePath = 'settings/gt3-race-control.json'
local function readFeedEnabledPreference()
  if not jsonReadFile then return true end
  local ok, saved = pcall(jsonReadFile, feedPreferencePath)
  return not (ok and type(saved) == 'table' and saved.enabled == false)
end
local feedEnabled = readFeedEnabledPreference()

local function refreshMission()
  if not gameplay_missions_missionManager or not gameplay_missions_missions then
    log('I', 'GT3-Live', 'Mission services not ready')
    return
  end
  local id = gameplay_missions_missionManager.getForegroundMissionId()
  if not id or id:lower() ~= targetMission:lower() then
    log('I', 'GT3-Live', 'No matching active GT3 mission: ' .. tostring(id))
    return
  end
  local mission = gameplay_missions_missions.getMissionById(id)
  if not mission or not mission.script then return end
  local telemetryWasSuppressed=mission.script.fullTelemetrySuppressed
  if mission.script.stopFullTelemetry then mission.script:stopFullTelemetry('governor_refresh') end
  local path = '/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua'
  local chunk, err = loadfile(path)
  if not chunk then log('E', 'GT3-Live', tostring(err)); return end
  local factory = chunk()
  package.loaded[mission.missionFolder .. "/script"] = factory
  local updated = factory({mission=mission})
  -- Retain route, race state and authoritative participant IDs. The new methods
  -- take effect immediately; driving-module replacement waits for the next launch.
  for key,value in pairs(mission.script) do updated[key]=value end
  mission.script = updated
  if updated.startFullTelemetry then
    for _,vehicleId in ipairs(updated.aiVehIds or {}) do
      if vehicleId~=updated.playerVehicleId then
        local veh=be:getObjectByID(vehicleId)
        if veh then veh:queueLuaCommand('extensions.unload("gt3FullTelemetry")') end
      end
    end
    local human=updated.playerVehicleId and be:getObjectByID(updated.playerVehicleId)
    if human then human:queueLuaCommand('extensions.unload("gt3FullTelemetry")') end
  end
  -- Begin a diagnostic segment when hot-reloading during an ongoing race.
  -- A clean race restart creates its own run ID and loads new native AI code.
  if updated.raceActive and not telemetryWasSuppressed and updated.startFullTelemetry and not updated.fullTelemetryIds then
    updated:startFullTelemetry()
  end
  for _, id in ipairs(updated.aiVehIds or {}) do
    if id ~= updated.playerVehicleId then
      local veh = be:getObjectByID(id)
      if veh then
        veh:queueLuaCommand([[
          if ai and ai.gt3NativeRaceVersion then
            package.loaded['gt3/nativeRoadGuard'] = nil
            ai._gt3RoadGuard = require('gt3/nativeRoadGuard')
          end
        ]])
      end
    end
  end
  log('I', 'GT3-Live', 'Governor refreshed; restart challenge to load mission-owned native AI')
  return mission
end

M.onExtensionLoaded = refreshMission
M.setEnabled = function(enabled) if enabled then refreshMission() end end

-- Publish GT3RaceState to the UI apps (v3 broadcast contract).
-- The mission script's getRaceState() returns the v2 shape (vehicles[] etc.);
-- this bridge translates it into the v3 payload the split UI apps consume:
-- session / standings / flags / playerId / player.draft / events / vehicles.

local NODE_COUNT = 1268   -- pathnodes in race.race.json
local PUBLISH_HZ = 5
local publishAccum = 0
-- Moving races publish at 5 Hz. Parked and staged fields are sampled at 2 Hz,
-- with broadcasts skipped while the values remain unchanged. If the user has
-- paused the feed, an idle garage only needs a 1 Hz mission probe; active races
-- keep the 5 Hz local-yellow safety monitor even with UI broadcasts disabled.
local IDLE_HZ = 2
local DISABLED_IDLE_HZ = 1
local lastFeedSig, lastFeedAt, broadcastCount = nil, 0, 0
-- Explicit publisher requests (for example, from the developer console) share
-- the scheduled poll gate, so they cannot duplicate an onUpdate snapshot.
local lastRequestedPublishAt = -math.huge
local noMissionProbeUntil = 0
local lastMissionScript = nil
local lastStatePollAt = -math.huge
local feedPaused = false
local layoutCheckAt = -math.huge
local pilotClock,pilotGeneration,pilotRequestSerial=0,0,0
local pilotScript,pilotRaceTime=nil,nil
local pilotCache,pilotRequests={},{}
local pilotTelemetryClients={}

function M.receivePilotTelemetry(generation,requestId,id,snapshot)
  if generation~=pilotGeneration or not pilotRequests[id] or pilotRequests[id].id~=requestId or type(snapshot)~='table' then return end
  -- Timestamp the request, not its eventual reply: a delayed callback must
  -- never make old controls look fresh after a stalled vehicle VM.
  local requested=pilotRequests[id].time
  if pilotClock-requested>1 then return end
  pilotCache[id]={time=requested,snapshot=snapshot}
  pilotRequests[id]=nil
end

-- Only the focused car and the cars directly ahead/behind it need pilot
-- telemetry. Asking every AI car every second put three dozen Lua commands in
-- the queue each tick; the panel only ever draws those three.
local function focusedPilotIds(state)
  local vehicles=state.vehicles or {}
  local byId,byPos={},{}
  for i,v in ipairs(vehicles) do
    byId[v.id]=v
    local pos=v.position or i
    if not byPos[pos] then byPos[pos]=v.id end
  end
  local focus=state.focusedVehicleId
  if not focus or not byId[focus] then
    for _,v in ipairs(vehicles) do if v.isPlayer then focus=v.id;break end end
  end
  if not focus or not byId[focus] then focus=vehicles[1] and vehicles[1].id end
  if not focus then return {} end
  local ids,seen={},{}
  local function add(id)
    if id and not seen[id] then seen[id]=true;ids[#ids+1]=id end
  end
  add(focus)
  local pos=byId[focus].position or 1
  add(byPos[pos-1])
  add(byPos[pos+1])
  return ids
end

local function updatePilotTelemetry(script,state)
  if next(pilotTelemetryClients)==nil then return end
  local raceTime=state.raceTime or 0
  if pilotScript~=script or (pilotRaceTime and raceTime<pilotRaceTime) then
    pilotGeneration=pilotGeneration+1;pilotCache={};pilotRequests={};pilotScript=script
  end
  pilotRaceTime=raceTime
  if not state.raceActive or state.state=='finished' then return end
  local aiById={}
  for _,v in ipairs(state.vehicles or {}) do
    if v.aiControlled==true or not v.isPlayer then aiById[v.id]=true end
  end
  for _,id in ipairs(focusedPilotIds(state)) do
    if aiById[id] then
      local vehicle=be and be:getObjectByID(id)
      if vehicle and (not pilotRequests[id] or pilotClock-pilotRequests[id].time>1) then
        pilotRequestSerial=pilotRequestSerial+1
        pilotRequests[id]={time=pilotClock,id=pilotRequestSerial}
        pcall(vehicle.queueLuaCommand,vehicle,string.format([[local snapshot=ai and ai.getPilotTelemetry and ai.getPilotTelemetry();if snapshot then obj:queueGameEngineLua('if extensions.gt3RaceControl then extensions.gt3RaceControl.receivePilotTelemetry(%d,%d,'..obj:getID()..','..serialize(snapshot)..') end') end]],pilotGeneration,pilotRequestSerial))
      end
    end
  end
end

-- Detailed plan and actuator snapshots are only needed while a pilot panel is
-- open. Track each UI client independently so closing one panel cannot silence
-- another panel that is still displaying the diagnostics.
function M.setPilotTelemetryClient(client,enabled)
  if type(client)~='string' or #client<1 or #client>96 then return false end
  local wasEnabled=pilotTelemetryClients[client]==true
  if enabled==true then
    pilotTelemetryClients[client]=true
  else
    pilotTelemetryClients[client]=nil
  end
  if wasEnabled and next(pilotTelemetryClients)==nil then
    pilotGeneration=pilotGeneration+1
    pilotCache,pilotRequests={},{}
  end
  return true
end

local function trackLabel()
  return 'NORDSCHLEIFE 24H'
end

local function up(s) return string.upper(tostring(s or '')) end

-- Broadcast-style car identity: the mission roster usually has no carNumber,
-- so the tower falls back to raw vehicle IDs (38204 and friends). Assign
-- numbers from a classic GT3 pool in first-seen order; stable for the session.
local CAR_NO_POOL = { 7, 46, 24, 88, 17, 63, 51, 9, 20, 33, 71, 55, 12, 99, 31, 77, 3, 65 }
local carNoByVid, vidOrder = {}, {}
local function carIdentity(vid)
  if not vid then return nil, nil end
  if not carNoByVid[vid] then
    vidOrder[#vidOrder + 1] = vid
    local slot = #vidOrder
    carNoByVid[vid] = CAR_NO_POOL[((slot - 1) % #CAR_NO_POOL) + 1]
  end
  local order = 1
  for i, id in ipairs(vidOrder) do
    if id == vid then order = i; break end
  end
  return carNoByVid[vid], order
end

-- ============================================================================
-- Broadcast event feed
-- ----------------------------------------------------------------------------
-- Deduplicated event queue. Apps use the newest entry: the ticker holds it for
-- a few seconds, the event overlay turns certain kinds into full-screen wipes.
-- ============================================================================
local bridgePrev = { lap = nil, active = nil, state = nil, flTime = nil, pos = {} }
local seenEvents, eventSeq = {}, 0

-- Local yellow: a car is stopped on track when it is under 8 km/h while the
-- race is running, it has not taken the flag and race time is past the start
-- grace period. It must stay stopped for 3 s before race control calls it, and
-- the yellow clears 5 s after every watched car is above 15 km/h or has gone.
local YELLOW_STOP_KPH = 8
local YELLOW_CLEAR_KPH = 15
local YELLOW_STOP_HOLD_S = 3
local YELLOW_CLEAR_HOLD_S = 5
local YELLOW_MIN_RACE_TIME_S = 15
-- A car that cannot move again (in a barrier, on its roof) never reaches the
-- clear threshold, so the field would crawl at 24 km/h for the rest of the
-- session. Race control ends its own yellow after this long and the cars pass
-- the obstacle on their own.
local YELLOW_MAX_S = 45

local function resetYellow()
  bridgePrev.yellow = {
    active = false,
    stoppedSince = {},   -- id -> race time it first dropped below 8 km/h
    stoppedEp = {},      -- id -> number of separate stop episodes
    served = {},        -- a timed-out stop must clear before it can trigger again
    watch = {},          -- ids that keep the current yellow alive
    clearSince = nil,
    sector = nil,
    text = nil,
    episode = 0,
    lastRaceTime = nil,
    startedAt = nil,
  }
end
resetYellow()

function M.getLocalYellowSector()
  local yellow=bridgePrev.yellow
  return yellow.active and yellow.sector or nil
end

function M.getLocalYellowPosition()
  local yellow=bridgePrev.yellow
  return yellow.active and yellow.lapFrac or nil
end

local function callMissionScript(method,...)
  local missionId=gameplay_missions_missionManager.getForegroundMissionId()
  if missionId~=targetMission then return end
  local mission=missionId and gameplay_missions_missions.getMissionById(missionId)
  local script=mission and mission.script
  if script and script[method] then script[method](script,...) end
end

function M.reportRetirement(id, reason)
  callMissionScript('retireAi',id,reason)
end

-- A pinned vehicle runs its own reverse/forward pedal cycles in nativeRaceHealth.
-- It reports that it is recovering so the mission stuck watchdog stays out of
-- the way while the cycles are running.
function M.reportRecovery(id,phase)
  callMissionScript('noteRecovery',id,phase)
end

local function pushEvent(list, key, text, kind, lap)
  if seenEvents[key] then return end
  if key == 'green' and bridgePrev.sessionFormat == 'qualifying' then
    text = 'QUALIFYING GREEN - SOLO TIMED LAP'
  end
  seenEvents[key] = true
  eventSeq = eventSeq + 1
  list[#list + 1] = { t = eventSeq, type = kind or 'race', text = text, key = key, lap = lap }
end

local function resetEvents()
  seenEvents, eventSeq = {}, 0
  bridgePrev.flTime = nil
  bridgePrev.lap = nil
  bridgePrev.pos = {}
  resetYellow()
end

local function carTag(no, name)
  return string.format('#%s %s', tostring(no or '--'), name or 'CAR')
end

local function yellowSector(lapFrac)
  if type(lapFrac) ~= 'number' then return nil end
  local n = math.floor(lapFrac * 3) + 1
  if n < 1 then n = 1 elseif n > 3 then n = 3 end
  return n
end

-- Ending a yellow always goes through here, so the watch list, the sector and
-- the green event cannot drift apart.
local function endYellow(events, text, playerLap)
  local y = bridgePrev.yellow
  local episode = y.episode
  callMissionScript('noteHazard',y.trigger,'green',next(y.watch) and 'time_limit' or 'track_clear')
  log('I','GT3-Flag',string.format('car=%s t=%.2f value=green reason=%s',
    tostring(y.trigger),y.lastRaceTime or 0, next(y.watch) and 'time_limit' or 'track_clear'))
  y.active = false
  y.sector = nil
  y.lapFrac = nil
  y.text = nil
  y.watch = {}
  y.clearSince = nil
  y.startedAt = nil
  pushEvent(events, string.format('green:yellow:%d', episode), text, 'green', playerLap)
end

-- Drive the local-yellow state machine from the publisher so the mission stays
-- untouched. Keys carry the car's stop episode, so a repeat yellow is emitted
-- only after that car has moved and stopped again.
local function updateYellow(state, standings, stateName, speedById, playerLap, events)
  local y = bridgePrev.yellow
  local raceTime = state.raceTime or 0
  if y.lastRaceTime and raceTime < y.lastRaceTime then resetYellow(); y = bridgePrev.yellow end
  y.lastRaceTime = raceTime

  local canFlag = stateName == 'racing' and raceTime > YELLOW_MIN_RACE_TIME_S
  local stopped = {}
  if canFlag then
    for _, c in ipairs(standings) do
      local speed = speedById[c.id]
      if not speed or c.inPit or speed > YELLOW_CLEAR_KPH then y.served[c.id]=nil end
      if speed and not c.inPit and (not c.dnf or c.obstructing) and not c.finished
        and not y.served[c.id] and speed < YELLOW_STOP_KPH then
        stopped[c.id] = true
      end
    end
  end

  local triggered = nil
  local car
  for _, row in ipairs(standings) do
    local id=row.id
    if stopped[id] then
      if not y.stoppedSince[id] then
        y.stoppedSince[id] = raceTime
        y.stoppedEp[id] = (y.stoppedEp[id] or 0) + 1
      end
      if not triggered and (not y.active or not y.watch[id])
          and raceTime - y.stoppedSince[id] >= YELLOW_STOP_HOLD_S then
        triggered = id
        car = row
      end
    end
  end
  for id in pairs(y.stoppedSince) do
    if not stopped[id] then y.stoppedSince[id] = nil end
  end

  if not y.active and triggered then
    y.episode = y.episode + 1
    y.active = true
    y.clearSince = nil
    y.startedAt = raceTime
    y.watch = {}
    y.watch[triggered] = true
    y.trigger=triggered
    callMissionScript('noteHazard',triggered,'yellow','track_stop')
    log('I','GT3-Flag',string.format('car=%s t=%.2f value=yellow reason=track_stop',tostring(triggered),raceTime))
    y.sector = yellowSector(car and car.lapFrac)
    y.lapFrac = car and car.lapFrac
    y.text = car and car.isPlayer and 'PLAYER CAR STOPPED'
      or string.format('#%s %s STOPPED', tostring(car and car.no or '--'), (car and car.name) or 'CAR')
    if y.sector then y.text = y.text .. ' \194\183 SECTOR ' .. tostring(y.sector) end
    pushEvent(events, string.format('yellow:%s:%d', tostring(triggered), y.stoppedEp[triggered] or 0),
      'YELLOW FLAG \226\128\148 ' .. y.text, 'yellow', playerLap)
  end

  if y.active then
    if not canFlag then
      -- Never call a local yellow once the race is over or back on the grid.
      resetYellow()
    else
      -- A new incident joins the watch list only after the same stop grace
      -- period as the first one. A car that has taken the flag or left the race
      -- cannot hold it: it may be parked at walking pace in the pits.
      if triggered and not y.watch[triggered] then
        y.watch[triggered] = true
        callMissionScript('noteHazard',triggered,'yellow','additional_stop')
        y.startedAt = raceTime
        y.clearSince = nil
        local incident = car and car.isPlayer and 'PLAYER CAR STOPPED'
          or string.format('#%s %s STOPPED', tostring(car and car.no or '--'), (car and car.name) or 'CAR')
        local episode = y.stoppedEp[triggered] or 0
        pushEvent(events, string.format('yellow:%s:%d', tostring(triggered), episode),
          'YELLOW FLAG - ' .. incident .. ' DURING LOCAL YELLOW', 'yellow', playerLap)
      end
      local finished = {}
      for _, c in ipairs(standings) do
        if c.inPit or c.finished or (c.dnf and not c.obstructing) then finished[c.id]=true end
      end
      local stillSlow = false
      for id in pairs(y.watch) do
        local speed = speedById[id]
        if not speed or finished[id] then
          y.watch[id] = nil          -- gone from the race, or already finished
        elseif speed > YELLOW_CLEAR_KPH then
          y.watch[id] = nil          -- moving again
        else
          stillSlow = true
        end
      end
      if stillSlow and raceTime - (y.startedAt or raceTime) < YELLOW_MAX_S then
        y.clearSince = nil
      elseif stillSlow then
        for id in pairs(y.watch) do y.served[id]=true end
        endYellow(events, 'GREEN FLAG \226\128\148 YELLOW TIME LIMIT', playerLap)
      else
        y.clearSince = y.clearSince or raceTime
        if raceTime - y.clearSince >= YELLOW_CLEAR_HOLD_S then
          endYellow(events, 'GREEN FLAG \226\128\148 TRACK CLEAR', playerLap)
        end
      end
    end
  end
end

local function buildEvents(state, standings, stateName, speedById)
  bridgePrev.sessionFormat = state.sessionFormat
  local events = {}
  local active = state.raceActive and true or false
  local totalLaps = state.totalLaps or 3
  local leader = standings[1]
  local playerV = nil
  for _, c in ipairs(standings) do if c.isPlayer then playerV = c; break end end

  -- Lap messaging follows the PLAYER's lap. `leader.lap` is the broadcast
  -- header; using it here told a lap-down driver "final lap" a lap early.
  local lap = (playerV and playerV.lap) or (leader and leader.lap) or nil

  if bridgePrev.active == nil then bridgePrev.active = active end
  if active and not bridgePrev.active then
    resetEvents()
    pushEvent(events, 'green', 'GREEN FLAG \226\128\148 GT3 FIELD UNLEASHED', 'green', lap)
  elseif stateName == 'finished' and bridgePrev.active then
    pushEvent(events, 'chequered', 'CHEQUERED FLAG \226\128\148 SESSION COMPLETE', 'finish', lap)
  end
  bridgePrev.active = active

  updateYellow(state, standings, stateName, speedById, lap, events)

  if active and lap and bridgePrev.lap and lap > bridgePrev.lap then
    if totalLaps and lap >= totalLaps then
      pushEvent(events, 'final:' .. tostring(lap), 'FINAL LAP \226\128\148 PUSH TO THE LINE', 'race', lap)
    else
      pushEvent(events, 'lap:' .. tostring(lap), string.format('LAP %d OF %d \226\128\148 GREEN', lap, totalLaps), 'race', lap)
    end
  end
  bridgePrev.lap = lap

  -- session fastest lap improves
  local fastestCar, fastestTime = nil, nil
  for _, c in ipairs(standings) do
    if c.bestLap and c.bestLap > 0 and (not fastestTime or c.bestLap < fastestTime) then
      fastestCar, fastestTime = c, c.bestLap
    end
  end
  if fastestCar and fastestTime then
    if not bridgePrev.flTime or fastestTime < bridgePrev.flTime - 0.001 then
      local mins = math.floor(fastestTime / 60)
      local secs = fastestTime - mins * 60
      pushEvent(events, string.format('fl:%.3f', fastestTime),
        string.format('FASTEST LAP \226\128\148 %s  %d:%06.3f', carTag(fastestCar.no, fastestCar.name), mins, secs), 'fastest', lap)
      bridgePrev.flTime = fastestTime
    end
  end

  -- player position changes keep the text feed in step with the wipes
  if playerV then
    local prevPos = bridgePrev.pos[playerV.id]
    if prevPos and playerV.pos and playerV.pos ~= prevPos then
      local up = playerV.pos < prevPos
      pushEvent(events, string.format('pos:%d:%d', playerV.pos, prevPos),
        string.format('POSITION \226\128\148 %s P%d', up and 'UP TO' or 'DOWN TO', playerV.pos), 'battle', lap)
    end
    bridgePrev.pos[playerV.id] = playerV.pos
  end

  -- blue flag: the leader is a lap or more up the road, race is past lap 1
  if active and (state.raceTime or 0) > 90 and playerV and leader and (playerV.lap or 0) > 1 and (leader.lap or 0) > 1 and leader.lap - playerV.lap >= 1 then
    pushEvent(events, 'blue:' .. tostring(playerV.lap), 'BLUE FLAG \226\128\148 LET THE LEADER THROUGH', 'flag', playerV.lap)
  end

  return events
end

-- When the shared UI feed is disabled, keep race-event and local-yellow state
-- current without constructing the much larger v4 standings/pilot payload.
-- This lets the local caution logic continue to protect the field while the
-- player has paused the broadcast apps.
local function updateEventsWithoutPayload(state)
  local standings, speedById = {}, {}
  for i, v in ipairs(state.vehicles or {}) do
    local no, order = carIdentity(v.id)
    local v2no = tonumber(v.carNumber)
    if v2no ~= nil and tostring(v2no) == tostring(v.id) then v2no = nil end
    local name = (v.driverName and v.driverName ~= ('Car ' .. tostring(v.id))) and v.driverName
      or ('GT3 ' .. string.format('%02d', order or 1))
    standings[#standings + 1] = {
      id=v.id, isPlayer=v.isPlayer == true, no=v2no or no, name=name,
      pos=not v.dnf and (v.position or i) or nil, lap=v.lap, lapFrac=v.lapFrac,
      bestLap=v.bestLap, dnf=v.dnf == true, finished=v.finished == true,
      inPit=v.inPit, obstructing=v.obstructing,
    }
    speedById[v.id] = v.speed
  end
  local stateName = state.state or (state.raceActive and 'racing' or 'grid')
  buildEvents(state, standings, stateName, speedById)
end

-- The fastest-lap trace is ~900 samples, so serializing it into every 5 Hz
-- payload costs more than the whole rest of the row. Send it when the reference
-- lap changes, plus a 5 s keepalive so a reloaded UI recovers it; GT3Timing
-- caches it by (referenceLapNo, referenceLapTime) and keeps using its copy.
local traceSentKey, traceSentAt = nil, -math.huge
local function referenceTraceFor(v)
  if not v.isPlayer or not v.referenceTrace then traceSentKey = nil; return nil end
  local key = tostring(v.referenceLapNo) .. ':' .. tostring(v.referenceLapTime)
  if key ~= traceSentKey or pilotClock - traceSentAt >= 5 then
    traceSentKey, traceSentAt = key, pilotClock
    return v.referenceTrace
  end
  return nil
end

-- ============================================================================
-- v4 payload
-- ----------------------------------------------------------------------------
-- session / standings / flags / playerId / player / events / vehicles / fastestLap
-- Every timing field is optional: apps print an em dash when it is missing.
-- ============================================================================
local function buildV4(state)
  local vehicles = state.vehicles or {}
  local totalLaps = state.totalLaps or 3
  local stateName = state.state or (state.raceActive and 'racing' or 'grid')
  local grid = stateName == 'grid'
  local playerV, playerId
  local standings = {}

  for i, v in ipairs(vehicles) do
    if v.isPlayer and not playerId then playerId = v.id; playerV = v end
    local no, order = carIdentity(v.id)
    -- The v2 payload fills carNumber with raw vehicle IDs when the roster map
    -- is missing; treat that as "no number" and use the broadcast pool.
    local v2no = tonumber(v.carNumber)
    if v2no ~= nil and tostring(v2no) == tostring(v.id) then v2no = nil end
    local name = (v.driverName and v.driverName ~= ('Car ' .. tostring(v.id))) and v.driverName
      or ('GT3 ' .. string.format('%02d', order or 1))
    local gap, interval = v.gapToLeader, v.interval
    -- A parked grid has no gaps yet; leave them nil so the panels print an em
    -- dash instead of +0.000 for every car.
    if not grid then gap, interval = gap or 0, interval or 0 end
    standings[#standings + 1] = {
      id = v.id,
      pos = not v.dnf and (v.position or i) or nil,
      no = v2no or no,
      name = name,
      driverStyle = v.driverStyle,
      gap = gap,
      interval = interval,
      lap = v.lap,
      lapFrac = v.lapFrac,
      node = v.lastNode,
      lastLap = v.lastLap,
      bestLap = v.bestLap,
      bestLapNo = v.bestLapNo,
      sectors = v.sectors,
      lastSectors = v.lastSectors,
      sectorBest = v.sectorBest,
      sectorCrossing = v.sectorCrossing,
      lastLapNo = v.lastLapNo,
      lapElapsed = v.lapElapsed,
      totalTime = v.totalTime,
      finished = v.finished == true,
      dnf = v.dnf == true,
      -- A crash or rollover is a retirement, not a disqualification; only an
      -- explicit dq from the race state is reported as DSQ.
      dq = v.dq == true,
      retirementReason = v.retirementReason,
      -- Fastest-lap trace for the live delta, only attached to the player row
      -- and only when the reference lap changed (see referenceTraceFor).
      referenceTrace = referenceTraceFor(v),
      referenceLapTime = v.isPlayer and v.referenceLapTime or nil,
      referenceLapNo = v.isPlayer and v.referenceLapNo or nil,
      aiControlled = v.aiControlled == true,
      inPit = v.inPit or nil, obstructing = v.obstructing or nil,
      raceClass=v.raceClass,classPos=v.classPos,weekFlag=v.weekFlag,damageLoss=v.damageLoss,
      penaltySeconds=v.pitPenaltySec,
      -- `false or nil` was nil, so the blue-flag chip could never light; keep
      -- the field only when the mission actually reports a blue flag.
      blueFlag = v.blueFlag == true or nil,
      isPlayer = v.isPlayer and true or nil,
      -- Per-car touches from the mission's always-on probe. The health panel
      -- needs them on every broadcast, with race diagnostics off.
      contacts = v.contacts and v.contacts > 0 and v.contacts or nil,
    }
  end

  local fastest = nil
  for _, c in ipairs(standings) do
    if c.bestLap and c.bestLap > 0 and (not fastest or c.bestLap < fastest.time) then
      fastest = { id = c.id, no = c.no, name = c.name, time = c.bestLap, lap = c.bestLapNo }
    end
  end

  local leaderLap
  if not grid then leaderLap = state.leaderLap or (standings[1] and standings[1].lap) or 1 end
  local sessionFinished = stateName == 'finished'
  -- The player's own finish time, not the leader's session clock. A finished
  -- player without a stamped totalTime falls back to the session time.
  local finishTime = playerV and playerV.totalTime
  if finishTime == nil and sessionFinished then finishTime = state.raceTime or 0 end
  local session = {
    track = trackLabel(),
    series = 'GT3',
    lap = leaderLap,
    laps = totalLaps,
    sessionTime = state.raceTime or 0,
    state = stateName,
    finishTime = finishTime,
    finished = sessionFinished,
    green = stateName == 'racing',
    format = state.sessionFormat == 'qualifying' and 'qualifying' or 'race',
    name = state.sessionFormat == 'qualifying' and 'QUALIFYING' or 'RACE 01',
    rollingStart = state.rollingStart == true,
    phase = state.sessionPhase,
    aiMode = playerV ~= nil and playerV.aiControlled == true,
    cars = state.cars or #vehicles,
    nodeCount = NODE_COUNT,
    sectorCount = state.sectorCount or 3,
    sectorFracs = state.sectorFracs or { 0, 1 / 3, 2 / 3 },
  }

  -- Camera/player identity is independent of who controls the car.
  local focusedId = state.focusedVehicleId
  local pilotVehicles = {}
  for _, v in ipairs(vehicles) do
    if v.aiControlled == true or not v.isPlayer then
      local pno, porder = carIdentity(v.id)
      local v2no = tonumber(v.carNumber)
      if v2no ~= nil and tostring(v2no) == tostring(v.id) then v2no = nil end
      pilotVehicles[#pilotVehicles + 1] = {
        id = v.id,
        isPlayer = v.isPlayer and true or nil,
        aiControlled = v.aiControlled,
        no = v2no or pno,
        name = (v.driverName and v.driverName ~= ('Car ' .. tostring(v.id))) and v.driverName
          or ('GT3 ' .. string.format('%02d', porder or 1)),
        pos = v.position,
        lap = v.lap,
        gap = v.gapToLeader,
        interval = v.interval,
        lastLap = v.lastLap,
        bestLap = v.bestLap,
        speed = (v.speed or 0) / 3.6,   -- getRaceState reports km/h; the panel expects m/s
        phase = v.status,
        status = (v.attacking and 'ATTACKING' or v.defending and 'DEFENDING' or v.drafting and 'DRAFTING' or nil),
      }
      local cached=pilotCache[v.id]
      if cached and pilotClock-cached.time<=1 then
        local row=pilotVehicles[#pilotVehicles]
        row.plan=cached.snapshot.plan;row.actuator=cached.snapshot.actuator
      end
    end
  end

  -- player draft meter + timing summary
  local player = nil
  if playerV then
    local gap = tonumber(playerV.gapAhead)
    -- The real slipstream window is under ~2 s (mission racecraft uses 2.0).
    -- Labelling everything within 30 s "CLOSING" lit the meter for most of a
    -- 3-lap race, so the window and the bar scale now match the physics.
    local DRAFT_WINDOW = 2.5
    local st = playerV.drafting and 'slipstream' or ((gap and gap > 0 and gap <= DRAFT_WINDOW) and 'approaching' or 'clean air')
    player = {
      id = playerId,
      pos = not playerV.dnf and playerV.position or nil,
      lap = playerV.lap,
      lastLap = playerV.lastLap,
      bestLap = playerV.bestLap,
      interval = playerV.interval,
      gapLeader = playerV.gapToLeader,
      lapElapsed = playerV.lapElapsed,
      lapFrac = playerV.lapFrac,
      -- The fastest-lap trace already rides on the player's standings row
      -- (the timing panel reads it there); keeping a second copy here just
      -- serialized the same array twice on every broadcast.
      referenceLapTime = playerV.referenceLapTime,
      referenceLapNo = playerV.referenceLapNo,
      lastSectors = playerV.lastSectors,
      sectorBest = playerV.sectorBest,
      aiControlled = playerV.aiControlled == true,
      finished = playerV.finished == true,
      totalTime = playerV.totalTime,
      draft = {
        state = st,
        gap = gap,
        level = st == 'slipstream' and 1
          or (st == 'approaching' and math.max(0.2, math.min(0.9, 1 - (gap or DRAFT_WINDOW) / DRAFT_WINDOW)) or 0.1),
      },
    }
  end

  local speedById = {}
  for _, v in ipairs(vehicles) do speedById[v.id] = v.speed end
  local events = buildEvents(state, standings, stateName, speedById)
  local localYellow = bridgePrev.yellow

  local flags
  if stateName == 'finished' then
    flags = { session = 'cheq' }
  elseif stateName == 'racing' then
    if state.courseFlag=='red' then
      flags={session='red',text='Stop safely and hold'}
    elseif state.courseFlag=='fcy' then
      flags={session='yellow',fullCourse=true,text='Full course yellow · 80 km/h'}
    elseif localYellow and localYellow.active then
      flags = { session = 'yellow', ['local'] = true, sector = localYellow.sector, text = localYellow.text }
    else
      flags = { session = 'green' }
    end
  elseif stateName == 'grid' then
    flags = { session = 'grid' }
  end

  return {
    version = 4,
    contactCount = state.contactCount or 0,
    session = session,
    playerId = playerId,
    standings = standings,
    fastestLap = fastest,
    flags = flags,
    events = events,
    focusedVehicleId = focusedId,
    vehicles = pilotVehicles,
    player = player,
  }
end

-- Force the broadcast layout while the mission is foreground. The core aiRace
-- flow ships a ui/setUILayout node that hardcodes 'timeTrialMission' (and even
-- re-applies it on client post-start), so we re-assert our own layout until it
-- sticks, then leave the user in control of the editor.
-- Use the mission layout so a previously saved generic aiRace layout cannot
-- hide broadcast apps or override their packaged dimensions.
local LAYOUT_KEY = 'aiRaceMission'
local COMPACT_LAYOUT_KEY = 'aiRaceMissionCompact'
local layoutState = { mission = nil, attempts = 0, lastTry = 0, compact = false }

-- Any aiRaceMission* layout is ours: the compact reflow and any user-saved
-- mission variant must not be overridden by the enforcement loop.
local function isOurLayout(key)
  return type(key) == 'string' and key:sub(1, #LAYOUT_KEY) == LAYOUT_KEY
end

local function desiredLayoutKey()
  local id=gameplay_missions_missionManager.getForegroundMissionId()
  local mission=id and gameplay_missions_missions.getMissionById(id)
  local session=mission and mission.script and mission.script.sessionFlow
  if session and session.driverProfile then return 'aiRaceMissionDriver' end
  return layoutState.compact and COMPACT_LAYOUT_KEY or LAYOUT_KEY
end

-- Packaged base/compact layouts must match the current viewport; any other
-- aiRaceMission* variant belongs to the user, so leave it alone.
local function layoutSettled(key)
  if not isOurLayout(key) then return false end
  if key == LAYOUT_KEY or key == COMPACT_LAYOUT_KEY or key == 'aiRaceMissionDriver' then return key == desiredLayoutKey() end
  return true
end

-- Called by the full-screen UI overlay with the actual viewport height. Short
-- screens (720p / 900p) get the compact reflow instead of overlapping stacks.
function M.setDriverProfile(enabled)
  if extensions.gt3SessionFlow and extensions.gt3SessionFlow.setDriverProfile then
    extensions.gt3SessionFlow.setDriverProfile(enabled)
  end
end

function M.setCompactLayout(compact)
  compact = compact == true
  if layoutState.compact == compact then return end
  layoutState.compact = compact
  layoutState.attempts = 0
  layoutState.lastTry = 0
  log('I', 'GT3-Live', 'compact layout ' .. (compact and 'enabled' or 'disabled'))
end

local function currentLayoutKey()
  if not extensions.ui_appLayouts or not extensions.ui_appLayouts.getCurrentLayout then return nil end
  local ok, lay = pcall(extensions.ui_appLayouts.getCurrentLayout)
  if not ok or type(lay) ~= 'table' then return nil end
  if type(lay.type) == 'string' and lay.type ~= '' then return lay.type end
  return lay.filename and lay.filename:match('([^/\\]+)%.uilayout%.json$') or nil
end

local function enforceLayout()
  if not extensions.ui_appLayouts or not extensions.ui_appLayouts.setUsedLayout then return end
  local key = desiredLayoutKey()
  local ok = pcall(extensions.ui_appLayouts.setUsedLayout, key)
  -- setUsedLayout only warns for an unknown layout name, so report what took:
  -- a layout whose "type" does not match its name leaves the HUD without apps.
  log('I', 'GT3-Live', 'broadcast layout apply (' .. key .. '): ' .. tostring(ok) ..
    ' now ' .. tostring(currentLayoutKey()))
end

-- Fetch the foreground GT3 mission's race state, re-arming the layout fight.
local function missionState(force)
  local now = os.clock()
  if not force and now < noMissionProbeUntil then return nil end
  if not gameplay_missions_missionManager or not gameplay_missions_missions then
    noMissionProbeUntil = now + 1
    return nil
  end
  local id = gameplay_missions_missionManager.getForegroundMissionId()
  if not id or id:lower() ~= targetMission:lower() then
    noMissionProbeUntil = now + 1
    lastMissionScript = nil
    if layoutState.mission ~= nil then
      local compact = layoutState.compact
      layoutState = { mission = nil, attempts = 0, lastTry = 0, compact = compact }
    end
    return nil
  end
  noMissionProbeUntil = 0
  -- Re-arm the layout fight when a (re)start of the mission is detected.
  if layoutState.mission ~= id then
    local compact = layoutState.compact
    layoutState = { mission = id, attempts = 0, lastTry = 0, compact = compact }
  end
  -- Mission manager does not manage this mission; bail before publishing.
  local mission = gameplay_missions_missions.getMissionById(id)
  if not mission or not mission.script or not mission.script.getRaceState then
    lastMissionScript = nil
    return nil
  end
  lastMissionScript = mission.script
  local ok, state = pcall(function() return mission.script:getRaceState() end)
  if not ok or not state then return nil end
  return state, mission
end

-- Cheap change detector for the idle feed: everything the panels draw is in
-- here. Quantize progress to half-metre steps on the 24h lap.
local function stateSignature(state)
  local parts = {}
  local vehicles = state.vehicles or {}
  for i, v in ipairs(vehicles) do
    parts[i] = string.format('%d|%d|%d|%d|%.1f', v.id or 0, v.position or 0, v.lap or 0,
      math.floor((v.lapFrac or 0) * 50738), v.gapToLeader or 0)
  end
  local yellow = bridgePrev.yellow
  parts[#parts + 1] = table.concat({
    tostring(state.state), tostring(state.raceActive), tostring(state.totalLaps),
    tostring(state.sessionPhase), tostring(state.sessionFormat), tostring(state.rollingStart), tostring(state.finished),
    tostring(state.focusedVehicleId), tostring(state.cars or #vehicles),
    (yellow and yellow.active) and ('y' .. tostring(yellow.sector)) or 'g',
  }, ':')
  return table.concat(parts, ';')
end

local function emitPayload(state)
  local started = os.clock()
  local ok, payload = pcall(buildV4, state)
  if not ok or not payload then return nil end
  guihooks.trigger('GT3RaceState', payload)
  broadcastCount = broadcastCount + 1
  if broadcastCount % 60 == 0 then
    log('D', 'GT3-Live', string.format('payload ms=%.2f standings=%d',
      (os.clock() - started) * 1000, #(payload.standings or {})))
  end
  return payload
end

local retirementLabels = {
  severe_crash_damage='crash damage', rollover='rollover',
  aero_attachment_failure='aero damage', wheel_failure='wheel or tyre failure',
  engine_failure='engine failure', recovery_no_progress='could not recover',
}

local function captureClassification(data, startOrder)
  local finishers, remaining = {}, {}
  for _, car in ipairs(data.standings) do
    local status = car.dq and 'DSQ' or car.dnf and 'DNF' or car.finished and 'Finished' or 'Unfinished'
    local row = {
      no=car.no, name=car.name, status=status, bestLap=car.bestLap,
      raceClass=car.raceClass,classPos=car.classPos,penaltySeconds=car.penaltySeconds,
      driverStyle=car.driverStyle,
      isPlayer=car.isPlayer or car.id==data.playerId,
      fastest=data.fastestLap and data.fastestLap.id==car.id or nil,
      startPos=startOrder and startOrder[car.id] or nil,
      lap=car.lap, lapFrac=car.lapFrac,
      ai=car.aiControlled or nil,
      reason=car.dnf and (retirementLabels[car.retirementReason] or car.retirementReason) or nil,
    }
    if status=='Finished' then
      row.order = car.pos
      row.time = car.totalTime
      finishers[#finishers+1] = row
    else
      remaining[#remaining+1] = row
    end
  end
  table.sort(finishers,function(a,b)
    local aTime,bTime = a.time or math.huge,b.time or math.huge
    if aTime~=bTime then return aTime<bTime end
    return a.order<b.order
  end)
  local leaderTime = finishers[1] and finishers[1].time
  local playerPosition
  for position,row in ipairs(finishers) do
    row.pos = position
    row.gap = leaderTime and row.time and row.time-leaderTime
    row.order,row.time = nil,nil
    if row.isPlayer then playerPosition = position end
  end
  -- Cars still running are ordered by how far they got, not by the order the
  -- race state happened to list them.
  table.sort(remaining,function(a,b)
    local aLap,bLap = a.lap or 0,b.lap or 0
    if aLap ~= bLap then return aLap > bLap end
    return (a.lapFrac or 0) > (b.lapFrac or 0)
  end)
  for _,row in ipairs(remaining) do
    row.lapFrac=nil
    finishers[#finishers+1] = row
  end
  return finishers,playerPosition
end

function M.captureRun(script)
  local session=script.sessionFlow
  if not session then return end
  local data=buildV4(script:getRaceState())
  local classification,playerPosition=captureClassification(data, session.startOrder)
  for _, row in ipairs(data.standings or {}) do
    if row.isPlayer or row.id==data.playerId then
      local deltas={}
      for index, value in pairs(row.sectorBest or {}) do
        local fastest=value
        for _, car in ipairs(data.standings) do
          local other=car.sectorBest and car.sectorBest[index]
          if other and other>0 then fastest=math.min(fastest,other) end
        end
        deltas[index]=value-fastest
      end
      extensions.gt3SessionFlow.recordRun({
        gridSlot=session.gridSlot,finishPos=playerPosition,bestLap=row.bestLap,lastLap=row.lastLap,
        track=data.session.track,gridSize=#(data.standings or {}),
        driver=data.session.aiMode and 'ai' or 'human',
        classification=classification,
        dq=row.dq,dnf=row.dnf,
        sectors=deltas,laps=row.lap,fuelUsed=session.fuelUsed,setup=deepcopy(session.setup or {})
      })
      return
    end
  end
end

function M.publish()
  if not feedEnabled then return nil end
  local now = os.clock()
  local requestInterval = feedPaused and 1 or
    (lastMissionScript and lastMissionScript.raceActive == true and (1 / PUBLISH_HZ) or (1 / IDLE_HZ))
  -- App wake requests share the update loop's poll gate. Without this second
  -- check, opening a HUD beside a scheduled tick builds and broadcasts the
  -- same full standings payload twice.
  if now - lastRequestedPublishAt < requestInterval or now - lastStatePollAt < requestInterval then return nil end
  lastRequestedPublishAt = now
  local state, mission = missionState(true)
  if not state then return nil end
  lastStatePollAt = os.clock()
  updatePilotTelemetry(mission.script, state)
  local payload = emitPayload(state)
  if payload then lastFeedSig, lastFeedAt = stateSignature(state), os.clock() end
  return payload
end

-- The events app pauses the feed while the game window is hidden.
function M.setFeedPaused(paused)
  feedPaused = paused == true
  return feedPaused
end

function M.publishFeedPreference()
  if guihooks and guihooks.trigger then
    guihooks.trigger('GT3RaceControlFeedPreference', {enabled = feedEnabled})
  end
  return feedEnabled
end

-- A garage switch can silence the shared race-control feed without touching
-- the race controller, session flow, or the rolling-start procedure.
function M.setFeedEnabled(enabled)
  local nextEnabled = enabled == true
  if feedEnabled == nextEnabled then return feedEnabled end
  feedEnabled = nextEnabled
  if jsonWriteFile then pcall(jsonWriteFile, feedPreferencePath, {enabled = feedEnabled}, true) end
  if feedEnabled then
    lastStatePollAt, lastRequestedPublishAt = -math.huge, -math.huge
    lastFeedSig, lastFeedAt = nil, 0
    noMissionProbeUntil = 0
  else
    -- Discard in-flight snapshots so a reply from before the pause cannot be
    -- mistaken for current pilot data after the feed is re-enabled.
    pilotGeneration = pilotGeneration + 1
    pilotCache, pilotRequests = {}, {}
  end
  M.publishFeedPreference()
  return feedEnabled
end

-- Build the full race state at the rate the UI actually needs: 5 Hz in a race,
-- 2 Hz while staged, and 1 Hz while the UI is hidden. The apps' stale watchdog
-- is 1.5 s, so even the hidden interval remains within its liveness window.
local function publishFeed()
  local now = os.clock()
  local racing = lastMissionScript and lastMissionScript.raceActive == true
  local interval = (feedPaused or (not feedEnabled and not racing)) and (1 / DISABLED_IDLE_HZ) or
    (racing and (1 / PUBLISH_HZ) or (1 / IDLE_HZ))
  if now - lastStatePollAt < interval then return nil end
  lastStatePollAt = now
  local state, mission = missionState()
  if not state then return nil end
  if not feedEnabled then
    -- Keep local-yellow and event episode state current while skipping pilot
    -- snapshots, full standings shaping, and every UI broadcast.
    if state.raceActive then pcall(updateEventsWithoutPayload, state) else resetYellow() end
    return nil
  end
  local sig = stateSignature(state)
  local now = os.clock()
  local idleInterval = feedPaused and 1 or (1 / IDLE_HZ)
  if sig == lastFeedSig and now - lastFeedAt < idleInterval then return nil end
  updatePilotTelemetry(mission.script, state)
  local payload = emitPayload(state)
  if payload then lastFeedSig, lastFeedAt = sig, now end
  return payload
end

-- The update hook runs at the active cadence; publishFeed cheaply skips state
-- construction between polls and missionState backs off when no event is active.
function M.onUpdate(dt)
  pilotClock=pilotClock+math.max(0,dt or 0)
  publishAccum = publishAccum + dt
  if publishAccum < 1 / PUBLISH_HZ then return end
  publishAccum = 0
  publishFeed()

  -- Layout enforcement: check ~1 Hz while our mission is foreground and the current
  -- layout isn't ours (the flowgraph may re-assert timeTrialMission for a few
  -- seconds after the loading screen); after 25 tries it degrades to a slow
  -- 5 s retry so a stubborn override still gets corrected.
  local now = os.clock()
  if layoutState.mission and now - layoutCheckAt >= 1 then
    layoutCheckAt = now
    if layoutSettled(currentLayoutKey()) then
      layoutState.attempts = 25 -- settled; stop enforcement until next mission start
    else
      local slow = layoutState.attempts >= 25
      if now - layoutState.lastTry >= (slow and 5 or 1) then
        layoutState.lastTry = now
        layoutState.attempts = layoutState.attempts + 1
        enforceLayout()
      end
    end
  end
end

return M
