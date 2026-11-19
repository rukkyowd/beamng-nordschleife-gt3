-- Mission governor refresh and live verification entry point.
-- This extension never enrolls ambient vehicles or starts an external AI driver.
local M = {}
local targetMission = 'gheo_nordschleife_2026/aiRace/001-Scintilla'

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

local NODE_COUNT = 1039   -- pathnodes in race.race.json
local PUBLISH_HZ = 10
local publishAccum = 0
local pilotClock,pilotGeneration,pilotRequestSerial=0,0,0
local pilotScript,pilotRaceTime=nil,nil
local pilotCache,pilotRequests={},{}

function M.receivePilotTelemetry(generation,requestId,id,snapshot)
  if generation~=pilotGeneration or not pilotRequests[id] or pilotRequests[id].id~=requestId or type(snapshot)~='table' then return end
  -- Timestamp the request, not its eventual reply: a delayed callback must
  -- never make old controls look fresh after a stalled vehicle VM.
  local requested=pilotRequests[id].time
  if pilotClock-requested>1 then return end
  pilotCache[id]={time=requested,snapshot=snapshot}
  pilotRequests[id]=nil
end

local function updatePilotTelemetry(script,state)
  local raceTime=state.raceTime or 0
  if pilotScript~=script or (pilotRaceTime and raceTime<pilotRaceTime) then
    pilotGeneration=pilotGeneration+1;pilotCache={};pilotRequests={};pilotScript=script
  end
  pilotRaceTime=raceTime
  for _,v in ipairs(state.vehicles or {}) do
    if v.aiControlled==true or not v.isPlayer then
      local vehicle=be and be:getObjectByID(v.id)
      if vehicle and (not pilotRequests[v.id] or pilotClock-pilotRequests[v.id].time>1) then
        pilotRequestSerial=pilotRequestSerial+1
        pilotRequests[v.id]={time=pilotClock,id=pilotRequestSerial}
        vehicle:queueLuaCommand(string.format([[local snapshot=ai and ai.getPilotTelemetry and ai.getPilotTelemetry();if snapshot then obj:queueGameEngineLua('if extensions.gt3RaceControl then extensions.gt3RaceControl.receivePilotTelemetry(%d,%d,'..obj:getID()..','..serialize(snapshot)..') end') end]],pilotGeneration,pilotRequestSerial))
      end
    end
  end
end
local bridgePrev = { lap = nil, active = nil, eventKey = nil, ticker = nil }

local function trackLabel()
  return 'NORDSCHLEIFE'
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

local function pushEvent(list, key, text, kind)
  if seenEvents[key] then return end
  seenEvents[key] = true
  eventSeq = eventSeq + 1
  list[#list + 1] = { t = eventSeq, type = kind or 'race', text = text }
end

local function resetEvents()
  seenEvents, eventSeq = {}, 0
  bridgePrev.flTime = nil
  bridgePrev.lap = nil
  bridgePrev.pos = {}
end

local function carTag(no, name)
  return string.format('#%s %s', tostring(no or '--'), name or 'CAR')
end

local function buildEvents(state, standings)
  local events = {}
  local active = state.raceActive and true or false
  local totalLaps = state.totalLaps or 3
  local leader = standings[1]
  local playerV = nil
  for _, c in ipairs(standings) do if c.isPlayer then playerV = c; break end end

  if bridgePrev.active == nil then bridgePrev.active = active end
  if active and not bridgePrev.active then
    resetEvents()
    pushEvent(events, 'green', 'GREEN FLAG \226\128\148 GT3 FIELD UNLEASHED', 'green')
  elseif not active and bridgePrev.active then
    pushEvent(events, 'chequered', 'CHEQUERED FLAG \226\128\148 SESSION COMPLETE', 'finish')
  end
  bridgePrev.active = active

  -- Lap messaging follows the PLAYER's lap. `leader.lap` is the broadcast
  -- header; using it here told a lap-down driver "final lap" a lap early.
  local lap = (playerV and playerV.lap) or (leader and leader.lap) or nil
  if active and lap and bridgePrev.lap and lap > bridgePrev.lap then
    if totalLaps and lap >= totalLaps then
      pushEvent(events, 'final:' .. tostring(lap), 'FINAL LAP \226\128\148 PUSH TO THE LINE', 'race')
    else
      pushEvent(events, 'lap:' .. tostring(lap), string.format('LAP %d OF %d \226\128\148 GREEN', lap, totalLaps), 'race')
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
        string.format('FASTEST LAP \226\128\148 %s  %d:%06.3f', carTag(fastestCar.no, fastestCar.name), mins, secs), 'fastest')
      bridgePrev.flTime = fastestTime
    end
  end

  -- player position changes keep the text feed in step with the wipes
  if playerV then
    local prevPos = bridgePrev.pos[playerV.id]
    if prevPos and playerV.pos and playerV.pos ~= prevPos then
      local up = playerV.pos < prevPos
      pushEvent(events, string.format('pos:%d:%d', playerV.pos, prevPos),
        string.format('POSITION \226\128\148 %s P%d', up and 'UP TO' or 'DOWN TO', playerV.pos), 'battle')
    end
    bridgePrev.pos[playerV.id] = playerV.pos
  end

  -- blue flag: the leader is a lap or more up the road, race is past lap 1
  if active and (state.raceTime or 0) > 90 and playerV and leader and (playerV.lap or 0) > 1 and (leader.lap or 0) > 1 and leader.lap - playerV.lap >= 1 then
    pushEvent(events, 'blue:' .. tostring(playerV.lap), 'BLUE FLAG \226\128\148 LET THE LEADER THROUGH', 'flag')
  end

  return events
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
    standings[#standings + 1] = {
      id = v.id,
      pos = v.position or i,
      no = v2no or no,
      name = name,
      gap = v.gapToLeader or 0,
      interval = v.interval or 0,
      lap = v.lap,
      lapFrac = v.lapFrac,
      node = v.lastNode,
      lastLap = v.lastLap,
      bestLap = v.bestLap,
      bestLapNo = v.bestLapNo,
      sectors = v.sectors,
      lastSectors = v.lastSectors,
      sectorBest = v.sectorBest,
      lapElapsed = v.lapElapsed,
      totalTime = v.totalTime,
      finished = v.finished or nil,
      inPit = v.inPit or nil,
      -- `false or nil` was nil, so the blue-flag chip could never light; keep
      -- the field only when the mission actually reports a blue flag.
      blueFlag = v.blueFlag == true or nil,
      isPlayer = v.isPlayer and true or nil,
    }
  end

  local fastest = nil
  for _, c in ipairs(standings) do
    if c.bestLap and c.bestLap > 0 and (not fastest or c.bestLap < fastest.time) then
      fastest = { id = c.id, no = c.no, name = c.name, time = c.bestLap, lap = c.bestLapNo }
    end
  end

  local stateName = state.state or (state.raceActive and 'racing' or 'grid')
  local leaderLap = state.leaderLap or (standings[1] and standings[1].lap) or 1
  local session = {
    track = trackLabel(),
    series = 'GT3',
    name = 'RACE 01',
    lap = leaderLap,
    laps = totalLaps,
    sessionTime = state.raceTime or 0,
    state = stateName,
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
      pos = playerV.position,
      lap = playerV.lap,
      lastLap = playerV.lastLap,
      bestLap = playerV.bestLap,
      interval = playerV.interval,
      gapLeader = playerV.gapToLeader,
      draft = {
        state = st,
        gap = gap,
        level = st == 'slipstream' and 1
          or (st == 'approaching' and math.max(0.2, math.min(0.9, 1 - (gap or DRAFT_WINDOW) / DRAFT_WINDOW)) or 0.1),
      },
    }
  end

  local flags
  if stateName == 'racing' then flags = { session = 'green' }
  elseif stateName == 'finished' then flags = { session = 'cheq' }
  end

  return {
    version = 4,
    session = session,
    playerId = playerId,
    standings = standings,
    fastestLap = fastest,
    flags = flags,
    events = buildEvents(state, standings),
    focusedVehicleId = focusedId,
    vehicles = pilotVehicles,
    player = player,
  }
end

-- Force the broadcast layout while the mission is foreground. The core aiRace
-- flow ships a ui/setUILayout node that hardcodes 'timeTrialMission' (and even
-- re-applies it on client post-start), so we re-assert our own layout until it
-- sticks, then leave the user in control of the editor.
local LAYOUT_KEY = 'aiRace'
local layoutState = { mission = nil, attempts = 0, lastTry = 0 }

local function currentLayoutKey()
  if not extensions.ui_appLayouts or not extensions.ui_appLayouts.getCurrentLayout then return nil end
  local ok, lay = pcall(extensions.ui_appLayouts.getCurrentLayout)
  if not ok or type(lay) ~= 'table' then return nil end
  if type(lay.type) == 'string' and lay.type ~= '' then return lay.type end
  return lay.filename and lay.filename:match('([^/\\]+)%.uilayout%.json$') or nil
end

local function enforceLayout()
  if not extensions.ui_appLayouts or not extensions.ui_appLayouts.setUsedLayout then return end
  local ok = pcall(extensions.ui_appLayouts.setUsedLayout, LAYOUT_KEY)
  log('I', 'GT3-Live', 'broadcast layout apply (' .. LAYOUT_KEY .. '): ' .. tostring(ok))
end

function M.publish()
  if not gameplay_missions_missionManager or not gameplay_missions_missions then return end
  local id = gameplay_missions_missionManager.getForegroundMissionId()
  if not id or id:lower() ~= targetMission:lower() then
    if layoutState.mission ~= nil then layoutState = { mission = nil, attempts = 0, lastTry = 0 } end
    return
  end
  -- Re-arm the layout fight when a (re)start of the mission is detected.
  if layoutState.mission ~= id then
    layoutState = { mission = id, attempts = 0, lastTry = 0 }
  end
  -- Mission manager does not manage this mission; bail before publishing.
  local mission = gameplay_missions_missions.getMissionById(id)
  if not mission or not mission.script or not mission.script.getRaceState then return end
  local ok, state = pcall(function() return mission.script:getRaceState() end)
  if ok and state then
    updatePilotTelemetry(mission.script,state)
    local ok2, payload = pcall(buildV4, state)
    if ok2 and payload then
      guihooks.trigger('GT3RaceState', payload)
      return payload
    end
  end
  return nil
end

-- Continuous feed for the UI apps (~10 Hz) while a GT3 mission is foreground.
function M.onUpdate(dt)
  pilotClock=pilotClock+math.max(0,dt or 0)
  publishAccum = publishAccum + dt
  if publishAccum < 1 / PUBLISH_HZ then return end
  publishAccum = 0
  M.publish()

  -- Layout enforcement: ~1 Hz while our mission is foreground and the current
  -- layout isn't ours (the flowgraph may re-assert timeTrialMission for a few
  -- seconds after the loading screen); after 25 tries it degrades to a slow
  -- 5 s retry so a stubborn override still gets corrected.
  if layoutState.mission then
    if currentLayoutKey() == LAYOUT_KEY then
      layoutState.attempts = 25 -- settled; stop fast checks until next mission start
    else
      local now = os.clock()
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
