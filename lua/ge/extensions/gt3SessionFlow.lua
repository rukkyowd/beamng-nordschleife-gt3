-- Mission-local garage and rolling start. The flowgraph owns official results.
local surface = require('gt3/nativeSurface650')
local pitDirector = require('gt3/pitDirector')
local schedule = require('gt3/pitSchedule')
local weekend=require('gt3/raceWeekend')
local function weekendCall(s,method,...)
  local ok,result=pcall(weekend[method],s,...)
  if ok then return result end
  local message=tostring(result)
  if message~=s.weekError then
    log('E','GT3-Series','car=0 t=0 value='..message..' reason='..method)
    s.weekError=message
  end
  if s.weekend then s.weekend.report.error=message end
end
local bayDoor = require('gt3/bayDoor')
-- The bay is spawned by the session on the first garage tick: the aiRace flow's
-- prefab node does not run before the garage in this mission (checked live), so
-- the flag route left the garage without a bay.
local bayPrefab = '/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/deco_bay_v2.prefab'
local M = {}
local C = {}
C.__index = C

-- Measurement is optional. A missing module or a failed observer must never
-- interrupt garage setup, change a control command or prevent a race finishing.
local loaded, report = pcall(require,'gt3/overhaulReport')
local function observe(session,event,...)
  if event~='begin' and not session.overhaulRun then return end
  local ok, err = loaded, report
  if loaded then ok,err=pcall(report[event],session,...) end
  if not ok then
    session.overhaulRun=nil
    log('E','GT3-Perf',string.format('car=%s t=%.3f value=%s reason=observer_%s',
      tostring(session.script.playerVehicleId),session.elapsed or 0,tostring(err),event))
  end
end

local fuelHistory
local fuelFile = "settings/gt3-scintilla-fuel.json"
local intentFile = "settings/gt3-session-intent.json"
local intentVersion = 2
local cameraModes = {cockpit=true, pit=true, trackside=true, gantry=true, chase=true, drone=true, frame=true}
local driverModes = {ai=true, human=true}
local racecraftPresets = {patient=true, clean=true, assertive=true}
local skillPresets = {club=true, sport=true, pro=true}
local raceLapChoices = {[1]=true, [2]=true, [3]=true, [5]=true}
local opponentCountChoices = {[1]=true, [3]=true, [6]=true, [9]=true, [12]=true}
local pace = 110 / 3.6
-- The roll is a straight-line speed, but the formation still has to drive the
-- lane it is given. A fixed 110 km/h carried the field into the last bend at a
-- speed the corner cannot take, so the pace is capped by the roll's tightest
-- corner. 8.5 m/s^2 is about a GT3's dry lateral limit with the pack's margin.
local formationLateralG = 8.5
-- Keep the start roll at a believable GT3 formation speed even when a noisy
-- survey sample in the approach curve reports an unrealistically low limit.
-- The roll still slows for a genuinely tighter surveyed corner above this floor.
local formationMinPace = 85 / 3.6
-- The car the mission puts in the player slot. A menu or test start can leave
-- the player's last freeroam car there; the garage would tune and launch a car
-- the field does not run, and its setup card would compare against that car's
-- own base values.
local missionCarConfig = 'sro_gt3_winnabet'
-- A replace spawns the new car on a later frame. Wait this long before a retry,
-- so one slow spawn is not read as a failed swap.
local carSwapWait = 3
-- The launch: the car pulls out of its pit box before the grid teleport. Only
-- this roll is new; the teleport, the formation and the countdown are the same
-- sequence as before, and the start cover hides the cut at the end of the roll.
local launchSeconds = 3.8
local launchCutLead = .3
local launchSpeed = 3.4
-- The unfreeze is a queued vehicle command, so it can land after the roll has
-- begun (a stall, a respawn, a `hold` that was queued before the start). The
-- car is nudged on a repeating schedule until it is actually rolling, and the
-- cut waits for the car's own release report (or this timeout), so a late
-- unfreeze still gets its whole pull-out instead of a frozen shot.
local launchPushDelay = .15
-- Short enough that the drag between nudges cannot bleed the roll down: the
-- live trace at .35 s sagged from 3.2 to 2.0 m/s, which reads as a hesitation.
local launchPushInterval = .2
local launchReleaseWait = 1.5
local launchMoved = .8
-- The roll is driven, not pushed: a light throttle pulls the car out of the box
-- in first (arcade lets the gearbox find the gear from rest) and the dash shows
-- the gear and the speed. A car that will not pull away is stuck on something
-- the throttle cannot fix; after this many drive copies the launch nudges it.
local launchThrottle = .2
local launchStuckAttempts = 4
-- The box opens across the pit lane. The car drives out straight for this far,
-- then turns onto the lane heading (the box's right) instead of the wall.
local launchSteerAt = 6.5
-- The map doorway plane must stay at or behind launchSteerAt minus the car's
-- rear overhang (2.355 m) = 4.145 m. It is 2.85 m ahead, so the rear face
-- crosses at 5.20 m, 1.30 m before the turn; keep this budget next to the turn.
-- World bearing of the GP pit lane from aiRoad_G4 at the bay exit.
local launchLaneYaw = 224.773538
local launchStallGrace = 1.2
local countdownSeconds = 5
-- A fallback full mission reload can take longer on a modest system; leave
-- enough time before surfacing a retry instead of mistaking slow loading for a
-- failed return.
local returnTimeoutSeconds = 30
-- Release the field on the GP pit straight before the timing line.
local greenDistance = 190
local setupLimits = {
  fuel={1,120}, bias={50,68}, tc={0,10}, abs={0,12},
  frontPressure={18,36}, rearPressure={18,36}, wing={2,12}
}
local tuneKeys = {frontPressure='$tirepressure_F', rearPressure='$tirepressure_R', wing='$spoiler_angle_R'}
-- Tyres belong to Kagoni's Tyre Simulation. The config pins one tyre part, and
-- KTS overlays the compound the car runs: the slick family, whose four variants
-- all keep profile.id == 'race', so the planner's peak-budget contract
-- (modelCurveProfile == 'race') holds for every compound. The garage names the
-- compound and the launch preheat and writes both through KTS's own setters; it
-- never touches tyre physics or invents a value the car does not have.
local compounds = {supersoft=true, soft=true, medium=true, hard=true}
local preheatModes = {quick=true, soaked=true, cold=true}
local preheatLimits = {60, 200}
-- `soaked` without a temperature is the shipped launch soak: fronts above the
-- working window, rears on the per-profile default. That is the calibrated
-- gain, so it is the garage's default; a stored temperature means the card
-- asked for an explicit target.
local defaultPreheat = {mode='soaked'}
local hold = [[
  controller.setFreeze(true)
  for _, axis in ipairs({'steering','throttle','brake','parkingbrake'}) do
    input.setAllowedInputSource(axis,'ai',true)
  end
  if ai and ai.setGt3LaunchDrive then ai.setGt3LaunchDrive() end
  if ai and ai.setGt3LaunchGuide then ai.setGt3LaunchGuide() end
  input.event('steering',0,'FILTER_AI',nil,nil,nil,'ai')
  input.event('throttle',0,'FILTER_AI',nil,nil,nil,'ai')
  input.event('parkingbrake',1,'FILTER_AI',nil,nil,nil,'ai')
]]
-- The click wakes the car early: unfreeze it and turn the engine over while
-- the garage finishes the apply. The brake is left alone, so it cannot roll.
local launchWake = [[
  controller.setFreeze(false)
  if electrics and electrics.setIgnitionLevel then
    local running = electrics.values.engineRunning
    if running ~= 1 and running ~= true then electrics.setIgnitionLevel(3) end
  end
]]
local release = [[
  controller.setFreeze(false)
  -- A hold that did not land leaves the pedals owned by another source. The
  -- release restores the AI allowance before any throttle is applied.
  for _, axis in ipairs({'steering','throttle','brake','parkingbrake'}) do
    input.setAllowedInputSource(axis,'ai',true)
  end
  input.event('parkingbrake',0,'FILTER_AI',nil,nil,nil,'ai')
  -- A stopped engine has no drive in arcade. Crank it here, before the
  -- throttle, so the roll never spends its clock turning the starter.
  if electrics and electrics.setIgnitionLevel then
    local running = electrics.values.engineRunning
    if running ~= 1 and running ~= true then electrics.setIgnitionLevel(3) end
  end
]]

-- The launch's copy of the release reports back from the car's own VM, so the
-- session knows the unfreeze has actually run and not just been queued. It
-- also drives: arcade lets the gearbox find first from rest, and the throttle
-- is light enough to pull away instead of lighting the rears.
local launchDrive = release..[[
  local main=controller.mainController
  if main then
    if gt3LaunchGearboxMode==nil then gt3LaunchGearboxMode=electrics.values.gearboxMode end
    -- A setup reload respawns the car in neutral. Arcade will not pull away
    -- from rest until it sees drive, so engage first explicitly, then hand
    -- the box back to arcade once a gear is in. Set each value once: a copy
    -- lands every 200 ms and resetting the controller would drop a shift that
    -- is still in progress.
    local gearbox=powertrain.getDevice('gearbox')
    local mode=main.getGearboxMode and main.getGearboxMode() or main.gearboxBehavior
      or electrics.values.gearboxMode
    if gearbox and gearbox.setGearIndex and gearbox.gearIndex==0 then
      if mode~='realistic' and main.setGearboxMode then main.setGearboxMode('realistic') end
      if gearbox.targetGearIndex~=1 then gearbox:setGearIndex(1) end
    elseif mode~='arcade' and main.setGearboxMode then
      main.setGearboxMode('arcade')
    end
  end
  if ai then
    -- The car's per-frame driver only runs while the AI is active, and the
    -- launch branch in it drives out, steers onto the lane and lifts. A
    -- leftover `stop` or `disabled` mode otherwise leaves the throttle with
    -- no per-frame driver, so any garage mode is slept for the shot.
    if gt3LaunchAiMode==nil then gt3LaunchAiMode=ai.mode or 'disabled' end
    if ai.setMode and ai.mode~='manual' then ai.setMode('manual') end
    if ai.setGt3LaunchDrive then ai.setGt3LaunchDrive(%.2f) end
%s  end
  obj:queueGameEngineLua('extensions.gt3SessionFlow.launchReleased(%d,%d)')
]]
-- The cut takes the throttle away on the car itself and puts the gearbox mode
-- back before `hold` or the formation command can save or read it.
local launchStop = [[
  if ai then
    if ai.setGt3LaunchDrive then ai.setGt3LaunchDrive() end
    if ai.setGt3LaunchGuide then ai.setGt3LaunchGuide() end
    if gt3LaunchAiMode and ai.setMode then ai.setMode(gt3LaunchAiMode) end
  end
  gt3LaunchAiMode=nil
  input.event('steering',0,'FILTER_AI',nil,nil,nil,'ai')
  input.event('throttle',0,'FILTER_AI',nil,nil,nil,'ai')
  local main=controller.mainController
  if gt3LaunchGearboxMode and main and main.setGearboxMode then main.setGearboxMode(gt3LaunchGearboxMode) end
  gt3LaunchGearboxMode=nil
]]

local unlock = [[
  for _, axis in ipairs({'steering','throttle','brake','parkingbrake'}) do
    input.setAllowedInputSource(axis,nil)
  end
]]

local nextSession = 0
local recentLog = {}
local setCameraMode

-- Bounded in-memory log so a bug report can carry what just happened without
-- grepping the whole beamng.log.
local function record(level, message)
  recentLog[#recentLog+1] = string.format('[%.2f] %s', os.clock(), tostring(message))
  if #recentLog > 200 then table.remove(recentLog,1) end
  log(level,'GT3-Session',message)
end

-- jsonReadFile raises when the file is not there yet, and both records start
-- out missing. A garage that cannot read its own notes must still open.
local function readJson(path)
  local ok, data = pcall(jsonReadFile, path)
  if not ok then return nil end
  return data
end

-- The garage's remembered state: setup, grid slot, camera and who drives. It
-- outlives the session object, so a retry, a restart or a finish/reopen comes
-- back to what the driver built instead of the car's stock config.
local function sanitiseSetup(values)
  local out = {}
  if type(values) ~= 'table' then return out end
  for key, range in pairs(setupLimits) do
    local value = values[key]
    if type(value) == 'number' and value == value and value >= range[1] and value <= range[2] then
      out[key] = math.floor(value + .5)
    end
  end
  return out
end

function M.readIntent()
  local intent = {setup={}, camera='pit', driverMode='human', driverProfile=true, aiRacecraft='clean', aiSkill='pro',
    raceDiagnostics=false,
    eventFormat='race', raceLaps=5, opponentCount=3,
    compound='medium', preheatMode=defaultPreheat.mode, preheatTemp=defaultPreheat.temp,
    compoundChosen=false}
  local raw = readJson(intentFile)
  if type(raw) ~= 'table' or (raw.version ~= 1 and raw.version ~= intentVersion) then return intent end
  intent.setup = sanitiseSetup(raw.setup)
  if type(raw.gridSlot) == 'number' and raw.gridSlot >= 1 then
    intent.gridSlot = math.floor(raw.gridSlot)
  end
  if cameraModes[raw.camera] then intent.camera = raw.camera end
  if driverModes[raw.driverMode] then intent.driverMode = raw.driverMode end
  if type(raw.driverProfile)=='boolean' then intent.driverProfile=raw.driverProfile end
  if type(raw.raceDiagnostics)=='boolean' then intent.raceDiagnostics=raw.raceDiagnostics end
  if racecraftPresets[raw.aiRacecraft] then intent.aiRacecraft=raw.aiRacecraft end
  if skillPresets[raw.aiSkill] then intent.aiSkill=raw.aiSkill end
  if raw.eventFormat == 'qualifying' then intent.eventFormat='qualifying' end
  if raceLapChoices[raw.raceLaps] then intent.raceLaps=raw.raceLaps end
  intent.pitStops=schedule.clean(raw.pitStops,5)
  if raceLapChoices[raw.raceLapsBeforeQualifying] then intent.raceLapsBeforeQualifying=raw.raceLapsBeforeQualifying end
  if opponentCountChoices[raw.opponentCount] then intent.opponentCount=raw.opponentCount end
  if compounds[raw.compound] then intent.compound = raw.compound end
  if preheatModes[raw.preheatMode] then intent.preheatMode = raw.preheatMode end
  local preheatTemp = tonumber(raw.preheatTemp)
  if preheatTemp and preheatTemp >= preheatLimits[1] and preheatTemp <= preheatLimits[2] then
    intent.preheatTemp = math.floor(preheatTemp + .5)
  end
  -- `tyreChosen` was the single flag in the first cut; keep reading it so an
  -- upgrade cannot let the KTS readback overwrite a compound already saved.
  if raw.compoundChosen == true or raw.tyreChosen == true then intent.compoundChosen = true end
  if type(raw.lastRun) == 'table' then intent.lastRun = raw.lastRun end
  if type(raw.history) == 'table' then intent.history = raw.history end
  return intent
end

function M.writeIntent(intent)
  intent = intent or {}
  local out = {
    version = intentVersion, setup = sanitiseSetup(intent.setup),
    gridSlot = intent.gridSlot, camera = intent.camera,
    driverMode = intent.driverMode, driverProfile = intent.driverProfile == true,
    raceDiagnostics = intent.raceDiagnostics == true,
    aiRacecraft = racecraftPresets[intent.aiRacecraft] and intent.aiRacecraft or 'clean',
    aiSkill = skillPresets[intent.aiSkill] and intent.aiSkill or 'pro',
    eventFormat = intent.eventFormat == 'qualifying' and 'qualifying' or 'race',
    raceLaps = raceLapChoices[intent.raceLaps] and intent.raceLaps or 5,
    pitStops=schedule.clean(intent.pitStops,5),
    raceLapsBeforeQualifying = raceLapChoices[intent.raceLapsBeforeQualifying] and intent.raceLapsBeforeQualifying or nil,
    opponentCount = opponentCountChoices[intent.opponentCount] and intent.opponentCount or 3,
    compound = intent.compoundChosen == true and intent.compound or nil,
    preheatMode = intent.preheatMode,
    preheatTemp = intent.preheatTemp, compoundChosen = intent.compoundChosen == true,
    lastRun = intent.lastRun, history = intent.history,
    updatedAt = os.time and os.time() or 0,
  }
  local ok, err = pcall(jsonWriteFile, intentFile, out)
  if not ok then record('W','session intent not saved: '..tostring(err)) end
  return ok
end

-- The record holds effective values. Only fields that differ from the car's own
-- config become garage changes, so a remembered setup does not force a config
-- reload on every start.
function M.intentChanges(setup, intent)
  local changes = {}
  if type(setup) ~= 'table' or type(intent) ~= 'table' or type(intent.setup) ~= 'table' then return changes end
  for key, value in pairs(intent.setup) do
    if setupLimits[key] and setup[key] ~= value then changes[key] = value end
  end
  return changes
end

local function switchFreeCamera()
  if commands and commands.setFreeCamera and pcall(commands.setFreeCamera) then return true end
  return pcall(core_camera.setByName,0,'free',false)
end

function M.new(missionScript)
  nextSession = nextSession + 1
  return setmetatable({script=missionScript, token=nextSession, phase='GARAGE_WARMUP',
    changes={}, elapsed=0, gearReady={}, wheelsReady={}, camera='pit', cameraMisses=0,
    driverMode='human', driverProfile=false, history={},
    compound='medium', preheatMode=defaultPreheat.mode, preheatTemp=defaultPreheat.temp,
    compoundChosen=false}, C)
end

local function alignTimingCheckpoints(path,enablePit)
  local ids = path.config.linearPathnodes
  local count = #ids
  if ids[count] == ids[1] then count = count-1 end
  local nodes = path.pathnodes.objects
  for index=1,count do
    local previous = nodes[ids[(index-2)%count+1]]
    local following = nodes[ids[index%count+1]]
    -- Keep each timing plane aligned with the loaded route in both directions.
    local checkpoint=nodes[ids[index]]
    checkpoint:setNormal(following.pos-previous.pos)
    -- Include the parallel pit lane and its apron in the original timing
    -- planes. A car must still cross every plane in the correct direction.
    local p=checkpoint.pos
    if enablePit and (index<=11 or index>count-30) and p.x< -285 and p.x> -815 and p.y< -2150 then
      checkpoint.radius=math.max(checkpoint.radius or 0,27)
    end
  end
end

function C:patchGraph()
  local manager = self.script.mission.mgr
  local graphs = manager.graphs
  local nodes = {}
  for _, graph in pairs(graphs) do
    if graph.name == 'Start Screen' then nodes.start = graph.nodes[7107795] end
    if graph.name == 'Spawn Vehicles' then nodes.spawn = graph.nodes[162] end
    if graph.name == 'Countdown' then nodes.countdown = graph.nodes[29] end
    if graph.name == 'Race' then
      nodes.race = graph.nodes[237]
      nodes.ai = graph.nodes[78]
    end
  end
  assert(nodes.start and nodes.start.startFromUi and nodes.countdown and
    nodes.race and nodes.race.pinInLocal.rolling and nodes.ai, 'Unsupported aiRace flowgraph')
  self.timingNode=nodes.race
  self.graphWork = {}
  local _, templates
  if manager.getAvailableNodeTemplates then _, templates = manager:getAvailableNodeTemplates() end
  local function wrap(node, key, wrapper)
    -- Node instances can outlive a mission session. Start from the stock
    -- template even if the reused instance still carries a session wrapper.
    local template = templates and templates[node.nodeType]
    local original = template and template.node[key] or node[key]
    local callback = function(n, ...)
      return wrapper(n, original, ...)
    end
    self.graphWork[#self.graphWork+1] = {node, key, original, callback}
    node[key] = callback
  end
  wrap(nodes.start, 'work', function(node)
    if node.pinIn.reset.value then node:onNodeReset() end
    local flow = node.pinIn.flow.value
    if flow and not node.done then node:startFromUi() end
    node.pinOut.build.value = false
    node.pinOut.flow.value = flow and node.done
  end)
  if self.script.soloSession then
    assert(nodes.spawn and nodes.spawn.nodeType == 'gameplay/traffic/trafficSpawnGroup',
      'Unsupported aiRace solo vehicle spawner')
    wrap(nodes.spawn, 'work', function(node, original, ...)
      local pending = node.state == 0 or node.pinIn.reset.value
      assert(not node.pinIn.flow.value or node.pinIn.quantity.value == 0,
        'Solo session must not spawn opponents')
      original(node, ...)
      -- The stock zero-quantity branch advances flow without notifying the
      -- placement node. Supply the empty roster and the same one-shot signal
      -- as a completed group so it places the supplied car in slot 1.
      node.pinOut.vehicleIds.value = node.vehicleIds
      if pending and node.state == 3 then node.pinOut.loaded.value = true end
    end)
  end
  wrap(nodes.countdown, 'work', function(node)
    local flow = node.pinIn.flow.value
    node.pinOut.flow.value = flow
    node.pinOut.finished.value = flow
    node.pinOut.ongoing.value = false
  end)
  local timingPath, timingRoute
  local function prepareTimingPath(path)
    if path == timingPath then return end
    -- The broadcast HUD owns timing for this route. The stock race start reads
    -- this flag and skips loading the Lap Times app and rebuilding its static
    -- stream on the green flag frame.
    path.gt3TimingOwned = true
    alignTimingCheckpoints(path,(self.raceLaps or 1)>1)
    path:autoConfig()
    timingRoute = {path:getAiPath()}
    timingPath = path
  end
  -- One race start per session. The stock race node's start is its one-off work
  -- (route config, a state table and corner frame per car, each car's first
  -- next-pathnode search), so the session runs it while the field is rolling and
  -- the green flag only releases the cars.
  local function startTiming(node, original, ...)
    local path = node.pinIn.pathData.value
    if not path or not node.pinIn.flow.value then return false end
    prepareTimingPath(path)
    local rolling, automatic = rawget(node.pinIn,'rolling'), rawget(node.pinIn,'autoStartAI')
    rawset(node.pinIn,'rolling',{value=true})
    rawset(node.pinIn,'autoStartAI',{value=false})
    local previousRoute = path.gt3PreparedTimingRoute
    path.gt3PreparedTimingRoute = timingRoute
    local ok, err = pcall(original,node,...)
    path.gt3PreparedTimingRoute = previousRoute
    rawset(node.pinIn,'rolling',rolling)
    rawset(node.pinIn,'autoStartAI',automatic)
    if not ok then error(err,0) end
    if not node.started then return false end
    -- Put the clock and every car's start state back where startRace leaves
    -- them, so the official race still begins when the cars are released.
    if node.race and node.race.prepareForGreen then node.race:prepareForGreen() end
    return true
  end
  wrap(nodes.race, 'work', function(node, original, ...)
    local path = node.pinIn.pathData.value
    if self.phase ~= 'RACING' then
      -- The stock route build does a map search for each checkpoint pair.
      -- Prepare it as soon as the graph loads the path in the garage.
      if path then prepareTimingPath(path) end
      if node.pinIn.reset.value then node.started = false end
      -- The field rolls for a full countdown before it is released, so pay for
      -- the race start there instead of on the green frame.
      if self.phase == 'ROLLING_COUNTDOWN' and not node.started and path then
        startTiming(node, original, ...)
      end
      node.pinOut.active.value = false
      node.pinOut.flow.value = false
      node.pinOut.complete.value = false
      node.pinOut.raceData.value = nil
      return
    end
    if node.pinIn.reset.value then node.started = false end
    if not node.started then
      -- No countdown ran (or the graph reset mid-race): start in place.
      startTiming(node, original, ...)
      return
    end
    local race=node.race
    local primary=race and race.states[self.script.playerVehicleId]
    if not (primary and primary.isDNF) then return original(node, ...) end
    -- The stock node reads a finished lap on its completion path. A DNF can
    -- have no lap history, so advance timing first and publish its end ourselves.
    primary.complete=false
    original(node, ...)
    for _,state in pairs(race.states) do
      if not state.isDNF and state.active then return end
    end
    primary.complete=true
    node.pinOut.time.value=primary.endTime or race.time
    node.pinOut.complete.value=true
  end)
  -- The mission governor already configures opponents for their assigned roles.
  wrap(nodes.ai, 'workOnce', function() end)
end

function C:getFuelRate()
  if not fuelHistory then
    fuelHistory = {}
    for _, used in ipairs(readJson(fuelFile) or {}) do
      if type(used)=='number' and used>=.5 and used<=35 and #fuelHistory<6 then
        fuelHistory[#fuelHistory+1]=used
      end
    end
  end
  if #fuelHistory<2 then return nil end
  local total=0
  for _, used in ipairs(fuelHistory) do total=total+used end
  return total/#fuelHistory
end

function C:sampleFuel(lap)
  local player=be:getObjectByID(self.script.playerVehicleId)
  if not player then return end
  player:queueLuaCommand(string.format([[
    local fuel=electrics.values.fuelVolume
    if type(fuel)=='number' and fuel>=0 then
      obj:queueGameEngineLua('extensions.gt3SessionFlow.receiveFuel(%d,%d,'..fuel..')')
    end
  ]],self.token,lap))
end

function C:broadcast()
  local fuelRate=self:getFuelRate()
  local field = {}
  local roster = self.script.vehicleRosterMap or {}
  for _, id in ipairs(self.ids or {}) do
    local car = be:getObjectByID(id)
    if car then
      local entry = roster[id] or {}
      local kmh=car:getVelocity():length()*3.6
      -- Newly spawned vehicles can report uninitialized velocity while paused.
      local speed=kmh>=0 and kmh<1000 and math.floor(kmh+.5) or 0
      local seat=self.garageSlots and self.garageSlots[id]
      local errorM=seat and self.phase=='GARAGE_WARMUP' and car:getPosition():distance(seat.pos) or nil
      field[#field+1] = {
        box=seat and seat.slot or 1, boxError=errorM, parked=errorM and errorM<1 and speed<2 or false,
        id=id, player=id == self.script.playerVehicleId, number=entry.carNumber,
        name=entry.driverName, style=entry.driverStyle,
        speed=speed, state=speed>=15 and "moving" or speed>=2 and "slow" or "stopped",
      }
    end
  end
  local fieldOpponentCount = 0
  for _, car in ipairs(field) do
    if not car.player then fieldOpponentCount = fieldOpponentCount + 1 end
  end
  -- The garage card's bay block. Broadcast scalars only: the shutter's rest
  -- position is a vector and must not cross the bridge.
  local bay = bayDoor.status()
  local bayPayload = bay and {found = bay.found == true, state = bay.state, t = bay.t,
    open = bay.open == true, count = bay.count, span = bay.span} or nil
  local warmupSeated=0
  for _,entry in ipairs(field) do if entry.parked then warmupSeated=warmupSeated+1 end end
  local geared, total, minKmh, maxKmh = 0, #(self.ids or {}), nil, nil
  for _, car in ipairs(field) do
    if self.gearReady[car.id] then geared = geared + 1 end
    minKmh = minKmh and math.min(minKmh, car.speed) or car.speed
    maxKmh = maxKmh and math.max(maxKmh, car.speed) or car.speed
  end
  guihooks.trigger('GT3SessionFlow', {
    token=self.token, phase=self.phase, setup=self.setup, gridSize=self.ids and #self.ids,
    weekend=(self.phase=='GARAGE_WARMUP' or self.phase=='FINISHED') and weekendCall(self,'view') or nil,
    raceDiagnostics=self.raceDiagnostics == true,
    fieldOpponentCount=fieldOpponentCount,
    gridSlot=self.gridSlot, bay=bayPayload, warmupSeated=warmupSeated,
    pitPlan=self.pitPlan,pitRequested=self.pitRequested==true,pitStops=self.pitStops,
    warmupTotal=#(self.warmupGrid or {}), lights=self.lights or 0, green=self.green == true,
    countdown=self.phase=='ROLLING_COUNTDOWN' and self.stable and not self.formationLost
      and math.max(0,countdownSeconds-self.elapsed) or nil,
    countdownDuration=countdownSeconds, formationLost=self.formationLost==true,
    blockers=self.blockers, cameraRestore=self.drivingCamera, cameraDip=self.cameraDip == true,
    error=self.error, eventError=self.eventError, waiting=self.waiting == true,
    retrying=self.retrying == true, returning=self.returning == true,
    rebuildingEvent=self.rebuildingEvent == true,
    trackside=self.trackside == true,
    -- The cover hides the grid teleport only. A start click must not raise it:
    -- the pit roll is the shot, and a black screen over it looks like a fault.
    startCover=not self.error and not self.halted and (self.launchCut == true
      or (self.phase == 'STAGING_ROLLING' and not self.prepared)),
    launchCut=self.launchCut == true,
    camera=self.camera or (self.trackside and 'trackside' or 'pit'),
    cameraAngle=self.cameraAngle or 1,
    ready=self.ready == true, edited=next(self.changes) ~= nil, field=field, baseSetup=self.baseSetup,
    pace=pace*3.6, distance=self.distanceToLine, followCar=self.followCar,
    fuelRate=fuelRate, fuelSamples=#fuelHistory,
    tyres={available=self.tyresAvailable==true, compound=self.compound or 'medium',
      preheatMode=self.preheatMode or defaultPreheat.mode, preheatTemp=self.preheatTemp},
    driverMode=(self.phase=='STAGING_ROLLING' or self.phase=='ROLLING_COUNTDOWN') and 'ai' or (self.driverMode or 'human'), driverChoice=self.driverMode or 'human',
    intent={gridSlot=self.gridSlot, camera=self.camera, driverMode=self.driverMode,
      driverProfile=self.driverProfile == true, aiRacecraft=self.aiRacecraft or 'clean',
      aiSkill=self.aiSkill or 'pro',
      eventFormat=self.eventFormat or 'race', raceLaps=self.raceLaps or 5,
      raceLapsBeforeQualifying=self.raceLapsBeforeQualifying, opponentCount=self.opponentCount or 3},
    lastRun=self.lastRun, history=self.history or {},
    staging={prepared=self.prepared == true, halted=self.halted == true, geared=geared,
      total=total, minKmh=minKmh, maxKmh=maxKmh},
  })
end

-- Use the map author's 24h cones, barriers and decals. Track them with the
-- flowgraph so collision refresh and teardown follow the mission lifetime.
local layoutPrefab = '/gameplay/missions/gheo_nordschleife_2026/timeTrial/003-24hourTT/mainPrefab.prefab.json'
local function loadLayout(session)
  local mgr = session.script.mission.mgr
  local id = mgr.gt3Layout24h
  if not (id and scenetree.findObjectById(id)) then
    local group = assert(spawnPrefab(Sim.getUniqueName('gt3_gp24h'), layoutPrefab,
      '0 0 0', '0 0 1 0', '1 1 1', true), 'The map 24h layout prefab is missing')
    group.canSave = false
    scenetree.MissionGroup:add(group)
    id = group:getID()
    mgr.modules.prefab:addPrefab(id)
    mgr.gt3Layout24h = id
  end
  session.layoutId, session.layoutPrefab = id, layoutPrefab
end

function C:park(player)
  local pit = scenetree.findObject('SpawnSphere_Pits')
  assert(pit, 'The level has no GP pit spawn point')
  -- Centre the car between the GP pit jambs, half a metre left of the map marker.
  self.pitPoint = vec3(pit:getPosition()) + vec3(0.35283977, 0.35426557, 0)
  spawn.safeTeleport(player, self.pitPoint, quat(pit:getRotation()) * quat(0,0,1,0))
  player:queueLuaCommand(hold..'electrics.setIgnitionLevel(2)')
  core_camera.setByName(0,'orbit',false)
end

-- The car has two setups: the one it was built with (baseVars) and the one it
-- is running (setup, base plus changes). The card compares against the first,
-- so the payload carries both. Comparing against the card's own first payload
-- made every row look unchanged while the engine said the setup was edited.
local function setupFromVars(vars)
  vars = vars or {}
  return {
    fuel=(vars['$fuel_L'] or 20)+(vars['$fuel_R'] or 20),
    bias=math.floor((vars['$brakebias'] or .58)*100+.5),
    tc=vars['$tc_speeddiff'] or 7, abs=vars['$abs_slipratiotarget'] or 6,
    frontPressure=vars[tuneKeys.frontPressure] or 29, rearPressure=vars[tuneKeys.rearPressure] or 29,
    wing=vars[tuneKeys.wing] or 8,
  }
end

function C:readSetup(player)
  local data = core_vehicle_manager.getVehicleData(player:getID())
  if not data or not data.config then return end
  local vars = data.config.vars or {}
  -- Keep the untouched config so a reset can put the car back, now that the
  -- garage applies its own setup before the start.
  self.baseVars = self.baseVars or deepcopy(vars)
  self.baseSetup = setupFromVars(self.baseVars)
  self.setup = setupFromVars(vars)
  for key, value in pairs(self.changes) do self.setup[key] = value end
end

-- Setup fields that live in the vehicle config only take effect through a
-- reload. The garage pays for that reload once the last slider settles, so a
-- start does not have to wait behind it.
function C:pendingSetupVars()
  local vars, pending = {}, false
  for key, var in pairs(tuneKeys) do
    local value = self.changes[key]
    if value ~= nil and (self.appliedVars or {})[key] ~= value then
      vars[var], pending = value, true
    end
  end
  return vars, pending
end

function C:applySetupReload()
  local player = be:getObjectByID(self.script.playerVehicleId)
  if not player then return false end
  local vars, pending = self:pendingSetupVars()
  self.setupDirty, self.setupIdle = false, 0
  if not pending then return false end
  local data = core_vehicle_manager.getVehicleData(player:getID())
  local merged = deepcopy(data and data.config and data.config.vars or {})
  for key, value in pairs(vars) do merged[key] = value end
  local ok, err = pcall(core_vehicle_partmgmt.setConfigVars, merged, true)
  if not ok then record('E', tostring(err)); return false end
  self.appliedVars = deepcopy(self.changes)
  self.spawnAge = 0
  -- The card says "Applying setup..." while the car reloads, and the rail holds
  -- a camera click instead of dropping it: M.setCamera queues it in
  -- pendingCamera and the garage update seats it once the new car spawns.
  self.waiting, self.garageReload, self.reloadSeen, self.reloadWait = true, true, false, 0
  self.reloadPending = true
  -- One apply can seat more than one queued click (a click may arrive between
  -- the respawn and the first seat); the log line is per apply, not per seat.
  self.reloadSeatLogged = nil
  self.gearRestored, self.gearRestoreAt = false, nil
  self:broadcast()
  return true
end

-- A setup reload respawns the car in neutral. Put it back in first as soon as
-- the new car exists, so the garage never shows N. The launch keeps its own
-- recovery as the fallback for a reload that lands later.
function C:restoreGarageGear(player)
  if not player or not player.queueLuaCommand then return end
  player:queueLuaCommand([[
    local main=controller.mainController
    local gearbox=powertrain.getDevice('gearbox')
    if gearbox and gearbox.setGearIndex and gearbox.gearIndex==0 and gearbox.targetGearIndex==nil then
      local mode=main and (main.getGearboxMode and main.getGearboxMode() or main.gearboxBehavior)
      if mode~='realistic' and main and main.setGearboxMode then main.setGearboxMode('realistic') end
      gearbox:setGearIndex(1)
    end
  ]])
end

function C:restoreBaseSetup()
  if not self.baseVars or not self.appliedVars then return end
  local player = be:getObjectByID(self.script.playerVehicleId)
  if not player then return end
  if pcall(core_vehicle_partmgmt.setConfigVars, deepcopy(self.baseVars), true) then
    self.appliedVars, self.setupDirty, self.spawnAge = nil, false, 0
    self.gearRestored, self.gearRestoreAt = false, nil
  end
end

-- Read the car's config name from the live object. getField is the engine's
-- own source; partConfig is the fallback for older builds and the test rig.
local function carConfigName(car)
  local path
  local ok, value = pcall(function() return car:getField('partConfig','') end)
  if ok and type(value) == 'string' and value ~= '' then path = value end
  if not path then
    local partConfig = car.partConfig
    path = type(partConfig) == 'table' and partConfig.configName or partConfig
  end
  if type(path) ~= 'string' then return nil end
  return path:match('([^/\\]+)%.pc$') or path:match('([^/\\]+)$')
end

-- Returns the player car when it is the mission car. A wrong car is replaced
-- and the garage re-enters on a later frame, where the new car is read back
-- before it is used. A swap that does not stick stops the start with a reason
-- instead of tuning and launching the wrong car.
function C:missionCar(player)
  local config = carConfigName(player)
  if not config then
    -- No readable config is not proof of the wrong car. Say so once and tune
    -- what is there; a real player car always reports its config path.
    if not self.carConfigUnknown then
      self.carConfigUnknown = true
      record('W', 'garage player car has no readable config; the car is not verified')
    end
    return player
  end
  self.carConfigUnknown = nil
  if config == missionCarConfig then
    if self.carSwap then
      self.carSwap = nil
      -- The old car's base setup is not this car's base setup.
      self.baseVars, self.baseSetup, self.appliedVars = nil, nil, nil
      self.setupDirty, self.setupIdle, self.applied = nil, nil, false
      self.spawnAge = 0
      self.gearRestored, self.gearRestoreAt = false, nil
      record('I', 'garage player car verified as '..missionCarConfig)
    end
    return player
  end
  local swap = self.carSwap
  if swap and (os.clock() - swap.at) < carSwapWait then return nil end
  if swap and swap.tries >= 2 then
    self.error = string.format('The player slot holds %s, not %s. Restart the mission.',
      tostring(config), missionCarConfig)
    record('E', self.error)
    return nil
  end
  if not (core_vehicles and core_vehicles.replaceVehicle) then
    self.error = 'The vehicle manager cannot replace the player car. Restart the mission.'
    record('E', self.error)
    return nil
  end
  self.carSwap = {tries=(swap and swap.tries or 0) + 1, at=os.clock()}
  local ok, result = pcall(core_vehicles.replaceVehicle, 'scintilla',
    {config='vehicles/scintilla/'..missionCarConfig..'.pc'}, player)
  record('I', string.format('garage player car %s -> %s try %d ok=%s result=%s',
    tostring(config), missionCarConfig, self.carSwap.tries, tostring(ok), tostring(result)))
  -- The car spawns on a later frame; enter() runs again and reads it back.
  self.enterRequested = true
  return nil
end

function C:enter(transData)
  self.enterRequested = true
  if self.warmupDelay and self.warmupDelay>0 then return end
  if self.waiting then return end
  if self.ids and self.phase == 'FINISHED' then
    -- A restart that lands straight back in the Race state must not inherit
    -- the previous attempt's finished grid.
    self.ids, self.slots, self.gridSlot = nil, nil, nil
    self.changes, self.gearReady, self.wheelsReady = {}, {}, {}
    self.applied, self.reloadPending, self.reloadSeen, self.stable = false, false, false, false
    self.gearRestored, self.gearRestoreAt = false, nil
    self.phase, self.ready, self.error = 'GARAGE_WARMUP', false, nil
    self.launchStarted = nil
    self:resetLaunch()
    self.camera, self.trackside = 'pit', false
    self.cameraMisses, self.cameraFault = 0, false
    self.halted, self.setupDirty, self.setupIdle = nil, nil, nil
    self.baseVars, self.baseSetup, self.appliedVars = nil, nil, nil
    self.carSwap, self.rollAttempts, self.gearRollLogged = nil, nil, nil
    self.warmupDirector = nil
  end
  if self.ids or self.error then return end
  -- A new mission spawns a new prefab; the old handle points at a deleted
  -- object, so the garage spawns or reuses the bay. A reused shutter is closed
  -- from its captured rest pose; a fresh spawn captures the authored pose
  -- before any lift.
  bayDoor.ensure(bayPrefab)
  local script = self.script
  script:updateVehicleIds(transData)
  local playerId = script.playerVehicleId
  local player = playerId and be:getObjectByID(playerId)
  if not player and self.carSwap and be.getPlayerVehicle then
    -- A replace normally reuses the object. If the game made a new one, adopt
    -- it once while the swap is pending instead of stalling the garage.
    local ok, vehicle = pcall(function() return be:getPlayerVehicle(0) end)
    if ok and vehicle and vehicle.getID then
      player, playerId = vehicle, vehicle:getID()
      script.playerVehicleId = playerId
      record('I', 'garage player car object is now '..tostring(playerId))
    end
  end
  if not player then return end
  player = self:missionCar(player)
  if not player then
    if self.error then self:broadcast() end
    return
  end
  local ids = {playerId}
  local added = {[playerId]=true}
  for _, id in ipairs(script.aiVehIds or {}) do
    if not added[id] then
      ids[#ids+1] = id
      added[id] = true
    end
  end
  if not script.soloSession and #ids == 1 then return end
  if not script.cachedNodes or #script.cachedNodes == 0 then
    -- A restart clears the cached route before the warm-up is re-entered.
    if script.loadNodes then script:loadNodes() end
  end
  if not script.cachedNodes or #script.cachedNodes == 0 then
    self.error = 'The mission route is not loaded. Restart the session.'
    return
  end
  local ok, err = xpcall(function()
    loadLayout(self)
    assert(not script.soloSession or #ids == 1, 'Solo session received an unexpected opponent')
    self.ids = ids
    -- Default to the slot the race file gives the player, so the card, the
    -- grid and the rolling start agree on where the player sits. A short field
    -- clamps it, so a 3-car field cannot keep slot 6 from the file.
    local fileSlot = script.playerGridSlot and script:playerGridSlot()
    self.gridSlot = math.max(1, math.min(#self.ids, fileSlot or math.ceil(#self.ids/2)))
    -- The remembered garage state wins over the stock slot and camera.
    self.intent = M.readIntent()
    if self.intent.gridSlot then
      self.gridSlot = math.max(1, math.min(#self.ids, self.intent.gridSlot))
    end
    self.driverMode = self.intent.driverMode or 'human'
    self.driverProfile = self.intent.driverProfile == true
    self.raceDiagnostics = self.intent.raceDiagnostics == true
    script.raceDiagnostics = self.raceDiagnostics
    self.aiRacecraft = racecraftPresets[self.intent.aiRacecraft] and self.intent.aiRacecraft or 'clean'
    self.aiSkill = skillPresets[self.intent.aiSkill] and self.intent.aiSkill or 'pro'
    self.eventFormat = script.soloSession and 'qualifying' or 'race'
    self.raceLapsBeforeQualifying = raceLapChoices[self.intent.raceLapsBeforeQualifying]
      and self.intent.raceLapsBeforeQualifying or nil
    self.raceLaps = self.eventFormat == 'qualifying' and 1
      or (raceLapChoices[self.intent.raceLaps] and self.intent.raceLaps or 5)
    self.opponentCount = opponentCountChoices[self.intent.opponentCount] and self.intent.opponentCount or 3
    self.pitStops=schedule.clean(self.intent.pitStops,self.raceLaps)
    self.pitPlan=self.pitStops[1]
    self.lastRun = self.intent.lastRun
    self.history = self.intent.history or {}
    self.compound = self.intent.compound or 'medium'
    self.preheatMode = self.intent.preheatMode or defaultPreheat.mode
    self.preheatTemp = self.intent.preheatTemp
    self.compoundChosen = self.intent.compoundChosen == true
    local context = script:loadSurfaceModelContext()
    local model = jsonReadFile(script.mission.missionFolder..'/surface_model.json')
    assert(model and context.mapVerified, 'The surveyed Nordschleife surface is unavailable')
    context = deepcopy(context)
    context.widthM, context.lengthM = model.vehicle.widthM, model.vehicle.lengthM
    assert(surface.configure(model, model.vehicleModel, model.vehicleConfig, context), surface.error)
    local start = surface.projectPreferred(script.cachedNodes[1].pos)
    assert(start and start.distanceM < 5, 'Start line is outside the surveyed surface')
    -- Use the verified survey as the formation authority. Loose user-folder
    -- race files can shadow the packaged route and omit its optional anchor.
    self.startStation = start.s
    self.layoutName, self.routeLengthM = model.layout, model.lengthM
    self.formationDistanceM = model.formationDistanceM
    self.formationStation = (start.s - self.formationDistanceM) % model.lengthM
    -- Park opponents in their own surveyed service boxes. Box 1 and
    -- the doorway are kept clear for the player's roll onto pit lane.
    self.warmupGrid={}
    self.garageSlots={}
    self.verifySeats=.75
    script.playerStartIndex=self.gridSlot
    local lane=require('gt3/pitLane')
    for _,id in ipairs(self.ids) do
      if id~=playerId then
        local index=#self.warmupGrid+2
        local station=lane.box(index)
        local x,y,z=lane.point(station,lane.boxSide)
        local x2,y2,z2=lane.point(station+1,lane.boxSide)
        local dir=vec3(x2-x,y2-y,z2-z)
        dir:normalize()
        local seat={id=id,pos=vec3(x,y,z+.22),dir=dir,slot=index,
          rot=quatFromDir(dir,vec3(0,0,1))}
        self.warmupGrid[#self.warmupGrid+1]=seat
        self.garageSlots[id]=seat
      end
    end
    self:park(player)
    self:readSetup(player)
    -- Ask the car what KTS has on it before the card draws, so the garage and
    -- the tyre menu show the same compound instead of the garage guessing.
    self:requestTyres(player)
    for key, value in pairs(M.intentChanges(self.setup, self.intent)) do
      self.changes[key] = value
    end
    if next(self.changes) then self:readSetup(player) end
    script:launchRaceChecked(transData, 'warmup')
    for _,seat in ipairs(self.warmupGrid) do
      local car=be:getObjectByID(seat.id)
      if car then car:queueLuaCommand(hold) end
    end
    if script.setRacecraftPreset then script:setRacecraftPreset(self.aiRacecraft) end
    self.ready = true
    -- The garage always opens in the cockpit, whatever camera was remembered:
    -- the two screens are the menu. A build without the driver camera keeps
    -- the pit box.
    pcall(setCameraMode, self, 'cockpit')
  end, debug.traceback)
  if not ok then
    self.error = tostring(err):match('^[^\n]+')
    record('E',err)
  end
  self:broadcast()
end

local function applyParkedSetup(car, setup)
  if car and setup then
    car:queueLuaCommand('local aids=controller.getController("gt3DriverAids"); if aids then aids.applyGarageSetup('..serialize(setup)..') end')
  end
end

function C:changeSetup(key, value)
  local range = setupLimits[key]
  if not self.ready or self.phase ~= 'GARAGE_WARMUP' or self.waiting or not range
    or type(value) ~= 'number' or value ~= value or value < range[1] or value > range[2] then return false end
  self.changes[key] = math.floor(value+.5)
  self.setup[key] = self.changes[key]
  if tuneKeys[key] then self.setupDirty, self.setupIdle = true, 0 end
  if not tuneKeys[key] then
    applyParkedSetup(be:getObjectByID(self.script.playerVehicleId),{[key]=self.setup[key]})
  end
  self:saveIntent()
  return true
end

-- KTS owns the compound, the profile and the preheat. The garage reads them
-- from the car and writes them through the mod's own setters, so the card and
-- the tyre menu cannot disagree about what is fitted.
function C:requestTyres(player)
  player = player or be:getObjectByID(self.script.playerVehicleId)
  if not player or not player.queueLuaCommand then return end
  player:queueLuaCommand(string.format([[
    local k=extensions and rawget(extensions,'luukstyrethermalsandwear')
    local out={available=k~=nil}
    if k then
      out.compound=k.getSlickCompoundPreset and k.getSlickCompoundPreset() or nil
      out.profile=k.getTyreProfilePreset and k.getTyreProfilePreset() or nil
      local ok,snapshot=pcall(function() return k.forzaRewindCaptureState and k.forzaRewindCaptureState() end)
      local first=nil
      if ok and type(snapshot)=='table' then
        for _,tyre in pairs(snapshot.tyreData or {}) do first=first or tyre end
      end
      out.preheatMode=first and first.preheat_mode_last_applied or nil
      out.preheatTemp=first and first.preheat_target_c_last_applied or nil
    end
    obj:queueGameEngineLua('extensions.gt3SessionFlow.receiveTyres(%d,'..serialize(out)..')')
  ]], self.token))
end

-- The compound applies live: KTS rebuilds its grip state on the next refresh,
-- so a change on the card is on the car before the start. The preheat is not
-- applied here; grid placement re-seats every car's tyres, so the launch is the
-- only authority on it and reads this choice instead of hard-coding a soak.
function C:applyTyres()
  local player = be:getObjectByID(self.script.playerVehicleId)
  if not player or not player.queueLuaCommand then return end
  player:queueLuaCommand(string.format([[
    local k=extensions and rawget(extensions,'luukstyrethermalsandwear')
    if k and k.setSlickCompoundPreset then k.setSlickCompoundPreset(%s) end
  ]], serialize(self.compound or 'medium')))
end

function C:setTyres(compoundId, mode, temp)
  if not self.ready or self.phase ~= 'GARAGE_WARMUP' or self.waiting then return false end
  if compoundId ~= nil and not compounds[compoundId] then return false end
  if mode ~= nil and not preheatModes[mode] then return false end
  -- 'auto' is the card asking for the per-wheel default target again, which is
  -- a real choice and must be able to clear a stored temperature.
  local clearTemp = temp == 'auto'
  if clearTemp then temp = nil end
  if temp ~= nil then
    temp = tonumber(temp)
    if not temp or temp < preheatLimits[1] or temp > preheatLimits[2] then return false end
    temp = math.floor(temp + .5)
  end
  local changed = false
  local compoundChanged = compoundId ~= nil and compoundId ~= self.compound
  if compoundChanged then self.compound, changed = compoundId, true end
  if mode and mode ~= self.preheatMode then self.preheatMode, changed = mode, true end
  if clearTemp and self.preheatTemp ~= nil then self.preheatTemp, changed = nil, true end
  if temp and temp ~= self.preheatTemp then self.preheatTemp, changed = temp, true end
  if not changed then
    -- A click that matches the card must not claim a saved choice: the card's
    -- compound may still be its placeholder, so the KTS readback has to win.
    return true
  end
  -- Only the compound is a fitted state the car can report back, so only a real
  -- compound change hands it to the garage.
  if compoundChanged then
    self.compoundChosen = true
    self:applyTyres()
  end
  self:saveIntent()
  self:broadcast()
  record('I', string.format('tyres %s / preheat %s%s', tostring(self.compound), tostring(self.preheatMode),
    self.preheatTemp and (' '..self.preheatTemp..'C') or ' (per-wheel)'))
  return true
end

function C:selectGrid(gridSlot)
  if not self.ready or self.phase ~= 'GARAGE_WARMUP' or self.waiting then return end
  if type(gridSlot) == 'number' and gridSlot >= 1 and gridSlot <= #self.ids then
    self.gridSlot = math.floor(gridSlot)
    self:saveIntent()
  end
end

function C:requestStart(gridSlot, laps, opponents, skill, format, lapsBeforeQualifying)
  if self.phase ~= 'GARAGE_WARMUP' or not self.ready or self.waiting then return false end
  if format ~= nil then
    format = format == 'qualifying' and 'qualifying' or format == 'race' and 'race' or nil
    laps, opponents = tonumber(laps), tonumber(opponents)
    if not format or not raceLapChoices[laps] or not opponentCountChoices[opponents] or not skillPresets[skill] then
      self.eventError = 'Race choices could not be read. Select them again before starting.'
      self:broadcast()
      return false
    end
    local eventLaps = format == 'qualifying' and 1 or laps
    if format ~= self.eventFormat or eventLaps ~= self.raceLaps or skill ~= self.aiSkill then
      self.eventError = 'Apply the changed race length, format, or AI skill before starting.'
      self:broadcast()
      return false
    end
    local liveOpponents = 0
    for _, id in ipairs(self.ids or {}) do
      if id ~= self.script.playerVehicleId then liveOpponents = liveOpponents + 1 end
    end
    local expectedOpponents = format == 'qualifying' and 0 or opponents
    if liveOpponents ~= expectedOpponents then
      self.eventError = string.format('The current field has %d AI opponents. Apply event settings to build the selected %d-AI field before starting.',
        liveOpponents, expectedOpponents)
      self:broadcast()
      return false
    end
    -- If the selected count already matches the loaded field, starting is safe
    -- without another mission reload. Save that choice so the next visit opens
    -- on the actual field size instead of an older, unapplied preference.
    self.opponentCount = opponents
    self.raceLapsBeforeQualifying = format == 'qualifying' and
      (raceLapChoices[tonumber(lapsBeforeQualifying)] and tonumber(lapsBeforeQualifying) or self.raceLapsBeforeQualifying) or nil
    self.eventError = nil
    self:saveIntent()
  end
  local liveOpponents = math.max(0, #(self.ids or {}) - 1)
  local expectedOpponents = self.eventFormat == 'qualifying' and 0 or (self.opponentCount or 3)
  if liveOpponents ~= expectedOpponents then
    self.eventError = string.format('The current field has %d AI opponents. Apply event settings to build the selected %d-AI field before starting.',
      liveOpponents, expectedOpponents)
    self:broadcast()
    return false
  end
  self:selectGrid(gridSlot)
  -- Stamp the tyres the run is about to use. The garage reopens in
  -- GARAGE_WARMUP before the finish is recorded, so reading the live choice at
  -- record time could credit the run with the next run's compound.
  self.runTyres = {compound=self.compound, preheatMode=self.preheatMode, preheatTemp=self.preheatTemp}
  self.drivingCamera = core_camera.getActiveCamName and core_camera.getActiveCamName(0) or 'orbit'
  if self.camera ~= 'pit' or self.drivingCamera == 'free' or self.drivingCamera == 'chaseDrone' then self.drivingCamera = 'orbit' end
  -- The garage shot stays up until the launch seats the cockpit. Switching the
  -- camera here would show a stray orbit frame now that the click is not black.
  self.rearmed, self.blockers, self.cameraDip, self.halted = false, nil, false, nil
  self.error = nil
  -- Stop the garage warm-up before the player rolls out: every AI car returns
  -- to its own box, held and clear of the bay doorway and pit lane.
  self.waiting = true
  pcall(function() require('gt3/warmupDirector').pause(self,'warmup_start') end)
  -- The starter gets the request's head start, not the first drive copy.
  local player = be:getObjectByID(self.script.playerVehicleId)
  if player then player:queueLuaCommand(launchWake) end
  self.requestAge = 0
  self.applied = false
  observe(self,'begin')
  weekendCall(self,'setup')
  if simTimeAuthority and simTimeAuthority.getPause() then simTimeAuthority.pause(false) end
  self:broadcast()
  return true
end

-- One owner for the launch state: a retry and a garage restart both clear it
-- here, so no clock, counter or acknowledgment can leak between attempts. The
-- attempt number is what makes an in-flight acknowledgment from an earlier
-- attempt identifiable and inert.
function C:resetLaunch()
  bayDoor.lower()
  self.launchLaneYaw = nil
  self.launchAge, self.launchRoll = 0, nil
  self.launchCut, self.cutAt, self.cutAge = false, nil, nil
  self.launchReleased, self.launchPushes, self.launchPushAge = false, 0, 0
  self.launchReleases, self.launchMoved, self.launchBoosted = 0, false, false
  self.pendingFormation = nil
  self.launchAttempt = (self.launchAttempt or 0) + 1
end

-- The garage's pit box is off the surveyed route, so this is a short roll
-- rather than an AI lap: unfreeze the car, drive it out of the box, turn it
-- onto the pit lane, and let the stock in-car camera ride with it. The start
-- cover never comes up for the click: the roll stays visible and the cover
-- returns only at the cut, where it hides the grid teleport.
function C:beginLaunch(player)
  self.launchStarted = true
  self.phase = 'LAUNCH'
  -- `launchAge` is the shot's clock; `launchRoll` only starts once the car has
  -- reported its unfreeze, so a late release cannot eat into the roll.
  self:resetLaunch()
  self.waiting = false
  bayDoor.lift()
  -- The box opens across the lane, so the roll leaves straight and then turns
  -- onto the lane's heading; driving straight would meet the pit wall. The
  -- target is fixed here, before anything else in the shot can fail.
  self.launchLaneYaw = launchLaneYaw
  -- The pull-out is shown the way the driver sees it: the stock in-car camera
  -- rides with the car, so nothing has to be positioned per frame and the
  -- cockpit, wheel and mirrors all move with the roll. The whole garage card is
  -- unmounted outside GARAGE_WARMUP, so the shot is not covered.
  self.camera = 'cockpit'
  -- The garage showcase holds through the click and the wait. Hand it to the
  -- recorded driving camera in this same tick, then seat the cockpit, so the
  -- first rendered frame of the launch is the cockpit and never a stray orbit.
  if self.garagePit and core_camera and core_camera.setByName then
    pcall(core_camera.setByName, 0, self.drivingCamera or 'orbit', false)
  end
  self.garagePit = nil
  -- The launch owns the shot. A Trackside, Chase or followed-car camera left
  -- live would keep updateTrackside running and move the view off the cockpit
  -- on the first frame.
  self.trackside, self.revealCamera, self.followCar = false, false, nil
  self.cameraCar = self.script.playerVehicleId
  self.cameraPosition, self.cameraAim, self.cameraFocus = nil, nil, nil
  if not self:seatCockpitCamera() then
    -- No driver camera on this build or car: keep the garage's external shot
    -- rather than leaving the launch on whatever camera was active. This is
    -- the same frame shot setCameraMode('frame') builds.
    self.camera, self.cameraAngle, self.garagePit = 'frame', 1, true
    switchFreeCamera()
  end
  record('I', 'launch roll from the pit box')
  self:broadcast()
end

-- The stock 'driver' camera is the cockpit. The garage opens in it and the
-- launch seats it: the garage draws its two screens over the driver's view.
-- A silent no-op would leave the view on the orbit camera, so the mode is read
-- back after it is set; a build that does not switch is caught by the readback
-- and the garage falls back to the pit box (the launch to the frame shot).
function C:seatCockpitCamera()
  if not (core_camera and core_camera.setByName) then return false end
  pcall(function() if commands and commands.setGameCamera then commands.setGameCamera() end end)
  if not pcall(core_camera.setByName, 0, 'driver', false) then return false end
  if not core_camera.getActiveCamName then return true end
  local ok, active = pcall(core_camera.getActiveCamName, 0)
  return ok and active == 'driver'
end

-- A grid reset can leave BeamNG's native AI stopped until its first physics
-- Every copy of the drive is queued to the car, and every copy reports back.
-- Re-sending it with each interval is what recovers a `hold` or a reset that
-- lands after the first copy had already been read.
function C:queueLaunchDrive(player)
  self.launchReleases = (self.launchReleases or 0) + 1
  -- A copy without a lane heading drives straight out rather than steering to
  -- a default: the guide is only ever sent with a real target.
  local guide = ''
  if self.launchLaneYaw then
    guide = string.format('    if ai.setGt3LaunchGuide then ai.setGt3LaunchGuide(%.2f, %.1f) end\n',
      self.launchLaneYaw, launchSteerAt)
  end
  player:queueLuaCommand(string.format(launchDrive, launchThrottle, guide,
    self.token, self.launchAttempt or 0))
end

-- The cut is when the throttle goes away: the body is still moving, so the
-- car coasts for the cut lead and is held at the grid by `hold`.
function C:stopLaunchDrive(player)
  if not player then return end
  pcall(function() player:queueLuaCommand(launchStop) end)
end

function C:releaseConfirmed(attempt)
  if self.phase ~= 'LAUNCH' or attempt ~= self.launchAttempt then return end
  self.launchReleased = true
end

function C:launchPush(player, speed)
  local dir = player:getDirectionVector()
  player:applyClusterVelocityScaleAdd(player:getRefNodeId(), 0,
    dir.x*speed, dir.y*speed, dir.z*speed)
end

function C:updateLaunch(dt, realDt)
  bayDoor.update(dt)
  local door=bayDoor.status()
  if door and door.found and door.state=='opening' then return end
  self.launchAge = (self.launchAge or 0) + dt
  local player = be:getObjectByID(self.script.playerVehicleId)
  if not player then
    -- Never hold the start on a missing car: the grid teleport is next anyway.
    -- The cut is cleared first, or the cover would stay up for the whole race.
    self.launchCut = false
    local ok, err = pcall(self.stage, self)
    if not ok then
      self.phase, self.error, self.launchStarted = 'GARAGE_WARMUP', tostring(err), false
      if not pcall(setCameraMode, self, (self.intent and self.intent.camera) or 'pit') then
        self.camera, self.garagePit = 'pit', nil
      end
      record('E', tostring(err))
      self:broadcast()
    end
    return
  end
  self:updateTrackside(dt)
  local speed = player:getVelocity():length()
  -- Pull away on a schedule from the request, not from the release report: the
  -- report can be slow, and the car should already be moving when the roll
  -- clock starts. Each copy carries another release and the throttle, so a
  -- late freeze is undone by a copy that lands after it.
  if not self.cutAt and self.launchAge >= launchPushDelay then
    self.launchPushAge = (self.launchPushAge or 0) + dt
    local first = (self.launchPushes or 0) == 0
    if first or self.launchPushAge >= launchPushInterval then
      self.launchPushAge = 0
      self.launchPushes = (self.launchPushes or 0) + 1
      if self.launchPushes >= launchStuckAttempts and speed < .4 and not self.launchMoved and not self.launchBoosted then
        -- The throttle has had its chance and the car has not moved: nudge it,
        -- harder after the first try, so a blocked box cannot hang the start.
        if not self.launchBoosted then record('W', 'launch: the car is not pulling away, nudging it') end
        self:launchPush(player, self.launchBoosted and launchSpeed * 1.8 or launchSpeed)
        self.launchBoosted = true
      end
      self:queueLaunchDrive(player)
    end
  end
  if not self.launchMoved and player:getVelocity():length() >= launchMoved then
    self.launchMoved = true
  end
  -- The roll clock starts when the car reports the release: a release that
  -- lands late gets the whole roll instead of spending it frozen. A report that
  -- never arrives falls back to this timeout so the start cannot hang.
  if not self.launchRoll then
    -- The roll clock is motion, not queue time: a starter that catches late
    -- must not eat the pull-out. The timeout keeps a dead car from hanging.
    local released = self.launchReleased or self.launchAge >= launchReleaseWait
    if released and (self.launchMoved or self.launchAge >= launchReleaseWait) then
      self.launchRoll = 0
      if not self.launchReleased then
        record('W', 'launch: no release report from the car, rolling on the timeout')
      elseif not self.launchMoved then
        record('W', 'launch: released but not moving, rolling on the timeout')
      end
    end
  end
  if self.launchRoll then
    self.launchRoll = self.launchRoll + dt
    -- The cut is what hides the grid teleport, so it must not arrive while the
    -- car has not moved at all: wait one grace period, then cut regardless.
    local travelled=self.pitPoint and player:getPosition():distance(self.pitPoint)
    local rolledOut = self.launchRoll >= launchSeconds and self.launchMoved
      and (not travelled or travelled>=launchSteerAt+1)
    if not self.cutAt and rolledOut then
      self.cutAt = self.launchAge
      self.cutAge = 0
      self.launchCut = true
      self:stopLaunchDrive(player)
      bayDoor.lower()
      observe(self,'launchExit',player)
      record('I', string.format('launch cut at %.0f km/h after %.1f s', speed*3.6,
        self.launchRoll))
      self:broadcast()
      return
    elseif not self.cutAt and self.launchRoll >= launchSeconds + launchStallGrace then
      -- A car that has not moved at all is not a rolling start. Do not cut to
      -- the grid: return to the garage with a retry, so the failure is visible
      -- instead of starting the race from the grid.
      self.phase = 'GARAGE_WARMUP'
      self.error = 'The car did not pull away. Retry the start.'
      self.launchStarted = false
      self:stopLaunchDrive(player)
      bayDoor.lower()
      if not pcall(setCameraMode, self, (self.intent and self.intent.camera) or 'pit') then
        self.camera, self.garagePit = 'pit', nil
      end
      record('W', 'launch: the car did not pull away, returning to the garage')
      self:broadcast()
      return
    end
  end
  -- The cut lead is wall time: a 3 fps stall must not let the teleport land
  -- before the black has rendered.
  if self.cutAt then
    self.cutAge = (self.cutAge or 0) + (realDt or dt)
    if self.cutAge >= launchCutLead then
      self.launchCut = false
      local ok, err = pcall(self.stage, self)
      if not ok then
        -- stage() can throw before it changes phase, so put the garage back.
        self.phase, self.error, self.launchStarted = 'GARAGE_WARMUP', tostring(err), false
        self.launchCut = false
        self:stopLaunchDrive(be:getObjectByID(self.script.playerVehicleId))
        -- Put the card back on the camera it had, not the launch's frame shot.
        if not pcall(setCameraMode, self, (self.intent and self.intent.camera) or 'pit') then
          self.camera, self.garagePit = 'pit', nil
        end
        record('E', tostring(err))
        self:broadcast()
      end
    end
  end
end

function C:onVehicleSpawned(id)
  if id ~= self.script.playerVehicleId or self.phase ~= 'GARAGE_WARMUP' then return end
  self.spawnAge = 0
  local player = be:getObjectByID(id)
  if player then player:queueLuaCommand(hold) end
end

function C:gearConfirmed(id)
  if self.phase == 'STAGING_ROLLING' then self.gearReady[id] = true end
end

-- Slowest corner of the roll section, written as a straight-line pace. The
-- old fixed 110 km/h ignored the track and put the field in the fence.
function C:surveyFormationPace()
  local limit, step = pace, 5
  -- Survey the actual back row, including the stagger on even grids.
  local last = math.max(0, #(self.ids or {}) - 1)
  local depth = math.floor(last / 2) * surface.profile.gridRowPitchM
    + (last % 2) * surface.profile.gridStaggerM
  local from = (self.formationStation - depth) % surface.profile.lengthM
  local to = (self.startStation + 20) % surface.profile.lengthM
  local total = (to - from) % surface.profile.lengthM
  local at = 0
  while at <= total do
    local station = (from + at) % surface.profile.lengthM
    local a = surface.sampleAtStation(station - step)
    local b = surface.sampleAtStation(station)
    local c = surface.sampleAtStation(station + step)
    if a and b and c and not (a.junction or b.junction or c.junction) then
      local h1 = math.atan2(b.center[2] - a.center[2], b.center[1] - a.center[1])
      local h2 = math.atan2(c.center[2] - b.center[2], c.center[1] - b.center[1])
      local turn = math.abs(((h2 - h1 + math.pi) % (2 * math.pi)) - math.pi)
      local chord = math.sqrt((c.center[1] - a.center[1]) ^ 2 + (c.center[2] - a.center[2]) ^ 2)
      if chord > step and turn > 1e-4 then
        local speed = math.sqrt(formationLateralG * chord / turn)
        if speed < limit then limit = speed end
      end
    end
    at = at + step
  end
  return math.max(formationMinPace, limit)
end

function C:stage()
  local script = self.script
  local playerId = script.playerVehicleId
  -- One pace for the whole roll: the push, the formation cap and the settle
  -- window all read it, so a slow corner cannot leave the field unsettled.
  self.formationPaceMps = self:surveyFormationPace()
  record('I', string.format('formation pace %.0f km/h over %d m of roll',
    self.formationPaceMps * 3.6, self.formationDistanceM))
  local opponents = {}
  for _, id in ipairs(self.ids) do
    if id ~= playerId then opponents[#opponents+1] = id end
  end
  -- The player takes the slot the garage picked, and the AI fill the rest in
  -- order: the same rule the warm-up seating uses.
  local playerSlot = math.max(1, math.min(#opponents + 1, self.gridSlot or (#opponents + 1)))
  table.insert(opponents,playerSlot,playerId)
  -- One grid definition: the race file's start slots, the same list the
  -- warm-up seating and the launch guard read.
  local grid = script.gridSlots and script:gridSlots() or {}
  assert(#grid >= #opponents, 'The race file has fewer grid slots than racers')
  local slots = {}
  self.startOrder = {}
  for index, id in ipairs(opponents) do
    -- The grid is the only place a car's starting position exists; the
    -- finishing classification reads it back from here.
    self.startOrder[id] = index
    local car = assert(be:getObjectByID(id),'A grid participant is missing')
    local entry = grid[index]
    local point, dir, up, rotation = script:gridSlotTransform(entry)
    -- The formation holds a lane, so read it back from the slot instead of
    -- rebuilding the grid's lateral offsets here.
    local frame = surface.projectPreferred(point)
    local lane = frame and (point - vec3(frame.center)):dot(vec3(frame.left)) or 0
    slots[index] = {id=id, car=car, point=point, lane=lane, dir=dir, up=up, rotation=rotation,
      leader=opponents[index-2]}
  end
  if self.camera and self.camera ~= 'pit' then
    commands.setGameCamera()
    core_camera.setByName(0,'orbit',false)
    -- The free camera is gone, so the garage shot is over with it. Leaving
    -- `camera` on trackside made the payload claim a shot that was not running
    -- and swallowed the next click on that button as a no-op.
    self.camera, self.trackside = 'pit', false
    self.cameraPosition, self.cameraAim, self.cameraFocus = nil, nil, nil
    self.cameraStation, self.followCar = nil, nil
  end
  -- The launch parks the free camera on the car; the staging/formation shots
  -- must not inherit that garage flag, whatever camera the card had chosen.
  self.garagePit = nil
  self.slots = slots
  self.phase = 'STAGING_ROLLING'
  self.rollingVisible, self.cameraDip, self.revealCamera = false, false, false
  self.prepared, self.settledFor, self.distanceToLine, self.stable = false, 0, nil, false
  self.rollingElapsed, self.unsettledFor, self.formationLost = 0, 0, false
  self.wheelsReady, self.lights = {}, 0
  self.elapsed, self.stageAge = 0, 0
  self.gearReady = {}
  self.rollAttempts = (self.rollAttempts or 0) + 1
  self.gearRollLogged = nil
  self.rearmAge = 0
  self.waiting = false
  self.pendingCamera, self.garageReload, self.reloadWait = nil, nil, nil
  self.reloadSeatLogged = nil
  script.playerStartIndex = self.gridSlot
  script:updateVehicleIds()
  for _, slot in ipairs(slots) do
    slot.car:queueLuaCommand(hold)
    -- The race file's slot already sits a little above the road surface.
    local pos = slot.point
    local rot = slot.rotation
    map.safeTeleport(slot.id,pos.x,pos.y,pos.z,rot.x,rot.y,rot.z,rot.w,true,nil,false,true,true)
    -- safeTeleport queues a vehicle reset. Configure the driver only after it.
  end
  self:broadcast()
end

function C:armFormationSlot(slot)
    local command = hold..string.format([[
      local main=controller.mainController
      if main.getGearboxMode and gt3PreviousGearboxMode == nil then gt3PreviousGearboxMode=main.getGearboxMode() end
      -- The formation is driven by the car's own planner. The player's car is
      -- normally disabled here (the launch restored its human AI mode), so the
      -- arm must wake the planner before the pace is set; a disabled planner
      -- never reports its wheels and never drives. The engine stays off while
      -- the car is held at rest; the start lights it after the push has the
      -- wheels turning. The roll runs in arcade, so the box shifts itself.
      if ai and ai.setParameters then ai.setParameters({gt3StandaloneSoloEnabled=true}) end
      if ai and ai.setSpeedMode then ai.setSpeedMode('off') end
      if ai and ai.setMode and ai.mode ~= 'manual' then ai.setMode('manual') end
      if ai.setGt3SessionPace and ai.setGt3SessionPace('formation', %.8f, %.2f, %s, %d, nil, %d) then
        controller.mainController.setGearboxMode('arcade')
      end
    ]],self.formationPaceMps or pace,slot.lane,tostring(slot.leader),self.token,self.rollAttempts or 1)
    -- A launch spread over frames keeps one packet per car; the hold and pace
    -- command rides at the end of it, after that car's AI path.
    if self.script.queueLaunchCommand and self.script:queueLaunchCommand(slot.id, command) then return end
    slot.car:queueLuaCommand(command)
end

function C:prepareRolling()
  observe(self,'grid')
  for _, slot in ipairs(self.slots) do
    local position, forward = slot.car:getPosition(), slot.car:getDirectionVector()
    assert((position-slot.point):length() < 5 and forward:dot(slot.dir) > .95,
      'A car could not be placed at its surveyed grid slot')
  end
  self.script:launchRaceChecked(nil, 'formation', self.slots)
  for _, slot in ipairs(self.slots) do self:armFormationSlot(slot) end
  self.prepared = true
end

function C:greenFlag()
  self.phase = 'RACING'
  self.cameraDip, self.revealCamera = false, false
  self.camera = 'pit'
  self.garagePit = nil
  self.green = true
  self.elapsed = 0
  self.lights = 0
  -- Ownership returns here and nowhere else. With the garage choice on
  -- "AI drives" the stamp stays where the launch left it and the exhibition
  -- branch below keeps the car under the governor exactly as before.
  if (self.driverMode or 'human') == 'human' and self.script.setPlayerDriver then
    self.script:setPlayerDriver('human')
  end
  for index, slot in ipairs(self.slots) do
    local stopPace = 'if ai and ai.setGt3SessionPace then ai.setGt3SessionPace() end; '
    local human = slot.id == self.script.playerVehicleId and not (self.script.isAllAi and self.script:isAllAi())
    local command
    if human then
      command = stopPace..'if ai then ai.setMode("disabled") end; '..
        'if gt3PreviousGearboxMode then controller.mainController.setGearboxMode(gt3PreviousGearboxMode) end; '..release..unlock
    else
      local runId=self.overhaulRun and self.overhaulRun.data.runId or ''
      local startRace = string.format('if ai and ai.setGt3SessionPace then ai.setGt3SessionPace(nil, %.2f, nil,nil,nil,nil,nil,%q) end; ', .75+index*.25,runId)
      command = startRace..release..'controller.mainController.setGearboxMode("arcade")'
    end
    -- Releasing a full field also wakes vehicle controllers and changes their
    -- gearbox state. Sending every command on the green frame recreates the
    -- same VM burst that the staged launch queue avoids during formation.
    if self.script.queueLaunchPacket then
      self.script:queueLaunchPacket(slot.car,{command})
    else
      slot.car:queueLuaCommand(command)
    end
  end
  local radio = extensions.gt3CrewChief
  if radio and radio.onRollingCountdown then radio.onRollingCountdown(0) end
  self.script:startRollingTiming()
  if (self.raceLaps or 1)>1 then pitDirector.begin(self) end
  observe(self,'green')
  weekendCall(self,'green')
  self:broadcast()
end

-- Surveyed trackside camera. It stands 60 m ahead of the car, off the road
-- centre, and holds that station until the car is 120 m past it; then it cuts
-- to the next station ahead. 9 m lateral and 3.2 m up is a broadcast-style
-- shoulder position, not a chase.
local stationLeadM = 60
local stationMaxTrailM = 120
local stationLateralM = 9
local stationHeightM = 3.2
local stationWindowM = 12
-- Measured in game: a 60 m chord from the car is blocked on most of the
-- Nordschleife (crests and roadside trees). The station steps back toward the
-- car until the shot can see it, so the camera keeps its shoulder position
-- instead of being dragged onto the road by the occlusion pull-in.
local stationLeadsM = {stationLeadM, 45, 30, 20}
local parkedLeadsM = {20, 14, 10}
-- The pit box and pit lane sit off the surveyed route. A station for a car that
-- far off the line frames a stretch of track the car is not on.
local stationOnLineM = 15
-- Motion eases as `1 - exp(-dt * k)`, which settles in the same wall-clock time
-- at 4 Hz and at 120 Hz. A fixed per-frame fraction does not: at 4 Hz it is
-- already 1, so the shot snapped.
local cameraEaseRate = 6
local cameraAimRate = 10
local chaseEaseRate = 12

local function ease(from, to, dt, rate)
  if not from or not to then return to end
  return from + (to - from) * (1 - math.exp(-math.max(0, dt or 0) * rate))
end

-- Where the camera is right now, so a mode switch flies from the live view
-- instead of cutting. This build answers with no argument; a camera id raises,
-- so the no-argument call is the documented one. It answers while the stock
-- driver camera is active too: the position and forward are the driver's eye
-- and view direction, so leaving the cockpit starts exactly where the player
-- looked. Builds without the reader keep the hard cut.
-- Fallback eye for a build that cannot report the driver camera pose: the
-- authored seat point, .35 m left of centre, .1 m forward and 1.12 m up. Only
-- the fly's start uses it; the cockpit itself stays the stock driver camera.
local SEAT_SIDE, SEAT_FORWARD, SEAT_UP = .35, .1, 1.12
local function cockpitEye(session)
  local id = session.script and session.script.playerVehicleId
  local car = id and be and be.getObjectByID and be:getObjectByID(id)
  if not car then return nil end
  local pos = car:getPosition()
  local heading = car:getDirectionVector()
  local side = heading:cross(vec3(0,0,1))
  local eye = pos - side * SEAT_SIDE + heading * SEAT_FORWARD + vec3(0,0,SEAT_UP)
  return eye, eye + heading * 20
end

local function liveCameraPosition()
  if not (core_camera and core_camera.getPosition) then return nil end
  local ok, position = pcall(core_camera.getPosition)
  if not (ok and position and position.x ~= nil) then
    ok, position = pcall(core_camera.getPosition, 0)
  end
  if ok and position and position.x ~= nil and position.y ~= nil and position.z ~= nil then
    return vec3(position.x, position.y, position.z)
  end
end

local function liveCameraAim(position)
  if not (position and core_camera and core_camera.getForward) then return nil end
  local ok, forward = pcall(core_camera.getForward)
  if ok and forward and forward.x and forward.y and forward.z then
    return position + vec3(forward.x, forward.y, forward.z) * 20
  end
end

-- The camera belongs on the outside of the bend. The survey's frame does not
-- publish a signed corner direction the planner trusts, so this reads the
-- centre drift over a short window: the centre moves toward `left` when the
-- road turns left. On a straight it stands on the wider shoulder.
local function stationSide(frame, station, length)
  local before = surface.sampleAtStation((station - stationWindowM) % length)
  local after = surface.sampleAtStation((station + stationWindowM) % length)
  local side = vec3(frame.left):normalized()
  local bend = before and after and (vec3(after.center) - vec3(before.center)):dot(side) or 0
  if math.abs(bend) > 1 then
    if bend > 0 then side = side * -1 end
  elseif (frame.roadHigh or 0) < -(frame.roadLow or 0) then
    side = side * -1
  end
  return side
end

-- The first station ahead whose sightline to the car is clear, else the
-- nearest one. Only runs when the camera cuts, so the extra ray casts cost
-- nothing per frame.
function C:pickStation(carS, leads, length, target)
  local focus = target + vec3(0,0,1.7)
  local fallback
  for _, lead in ipairs(leads) do
    local station = (carS + lead) % length
    local frame = surface.sampleAtStation(station)
    if frame then
      fallback = fallback or station
      local up = vec3(frame.up):normalized()
      local position = vec3(frame.center) + stationSide(frame, station, length) * stationLateralM + up * stationHeightM
      local ok, obstruction = pcall(castRay, focus, position, true, false)
      if not (ok and obstruction and obstruction.pt) then return station end
    end
  end
  return fallback
end

-- Returns the station shot's position and focus, or nil when the car is not on
-- the surveyed surface. A station change also drops the smoothing seed so the
-- cut is a cut, not a camera flying through the scenery.
function C:stationShot(target, speed)
  local length = surface.profile and surface.profile.lengthM or 0
  local projected = surface.project and surface.project(target)
  local carS = projected and projected.s
  if not carS or length <= 0 then return nil end
  if (projected.distanceM or 0) > stationOnLineM then return nil end
  -- A parked car is framed from close by; the 60 m approach is for a car that
  -- will actually drive past the camera.
  local parked = (speed or 0) < 3
  local station = self.cameraStation
  local ahead = station and ((carS - station) % length) or nil
  if not station or (ahead and ahead > stationMaxTrailM and ahead < length * .5) then
    station = self:pickStation(carS, parked and parkedLeadsM or stationLeadsM, length, target)
    if not station then return nil end
    self.cameraStation = station
    if self.cameraSeed then
      -- The first station after a mode switch keeps the seeded blend, so the
      -- switch still flies in. A later hand-off is a deliberate cut.
      self.cameraSeed = nil
    else
      self.cameraPosition, self.cameraAim = nil, nil
    end
  end
  local frame = surface.sampleAtStation(station)
  if not frame then return nil end
  local side = stationSide(frame, station, length)
  local up = vec3(frame.up):normalized()
  local position = vec3(frame.center) + side * stationLateralM + up * stationHeightM
  return position, target + vec3(0,0,1.7)
end

function C:updateTrackside(dt)
  if not self.trackside and not self.revealCamera and not self.garagePit and self.camera ~= 'frame' then return end
  local playerId = self.script.playerVehicleId
  local showcase = self.camera == 'frame' or self.garagePit == true
  -- The showcase camera always frames the player's car, whatever car the
  -- trackside shot was following.
  local cameraId = showcase and playerId or (self.followCar or self.cameraCar)
  local car = cameraId and be:getObjectByID(cameraId)
  local speed = car and car:getVelocity():length() or 0
  -- The garage is about the player's own car. A parked field still reports a
  -- few mm/s of jitter, and "the fastest moving car" used to pick an AI car
  -- waiting at the grid two kilometres away instead.
  local garage = self.phase == 'GARAGE_WARMUP' and not self.followCar
  if garage or not car or (not self.followCar and self.camera ~= 'frame' and speed < 3) then
    local best = 0
    if not garage then
      for _, id in ipairs(self.ids or {}) do
        if id ~= playerId then
          local other = be:getObjectByID(id)
          local otherSpeed = other and other:getVelocity():length()
          if otherSpeed and otherSpeed > math.max(best, 3) then car, self.cameraCar, best = other, id, otherSpeed end
        end
      end
    end
    if best == 0 then
      -- Warm-up cars sit in their boxes, so frame the player's own car
      -- instead of leaving the free camera where the orbit camera left it.
      self.cameraCar = playerId
      car = playerId and be:getObjectByID(playerId)
    end
  end
  if not car then return end
  local target = car:getPosition()
  local heading = car:getDirectionVector()
  local side = heading:cross(vec3(0,0,1))
  -- The trackside fallback: a low rear three-quarter on the parked car.
  local parkedPose = target-heading*6.5+side*4+vec3(0,0,2.2)
  local parkedAim = target+vec3(0,0,1.0)
  -- The wide pit box: nearly centre and higher than the fallback, but inside
  -- the bay ceiling (the door top is 3.54 m over the car), so both tyre stacks
  -- clear the car. The card sits on the right, so the car and its bay stay in
  -- the left of the frame.
  local widePose = target-heading*6.2+side*.8+vec3(0,0,3.0)
  local wideAim = target+vec3(0,0,.9)
  local focus = target+vec3(0,0,showcase and .9 or 1.7)
  local aim = showcase and focus or target+heading*7
  local position
  if self.camera == 'trackside' then
    local stationPosition, stationFocus = self:stationShot(target, speed)
    if stationPosition then position, focus, aim = stationPosition, stationFocus, stationFocus end
  end
  if not position and self.camera == 'trackside' and self.phase == 'GARAGE_WARMUP' then
    -- The pit box is off the surveyed route, so there is no station to stand
    -- at. A low three-quarter from the pit wall frames the car; the generic 6 m
    -- fallback climbed into the garage roof and the occlusion ray then pulled
    -- it to 4 m, framing the windscreen from above.
    position = parkedPose
    focus, aim = parkedAim, parkedAim
  end
  if not position then
    position = target-heading*11+side*3+vec3(0,0,6)
    if self.camera == "chase" then
      -- Pull back with speed so a fast car does not fill the frame.
      position = target-heading*math.min(14,8+(speed or 0)*.12)+vec3(0,0,3)
    elseif showcase then
      -- The garage shots. The pit box is the wide rear three-quarter that
      -- shows the whole car and the bay; the Detail angles are the four
      -- authored close shots chosen from the rail (`cameraAngle`).
      local angle = self.cameraAngle or 1
      -- `garagePit` also carries the launch's no-cockpit fallback, which is a
      -- Detail shot (`camera == 'frame'`). Only the pit mode gets the wide pose.
      if self.garagePit and self.camera == 'pit' then
        position = widePose
        focus, aim = wideAim, wideAim
      elseif angle == 2 then
        position = target-heading*4.5+side*3.4+vec3(0,0,1.5)     -- rear three-quarter
      elseif angle == 3 then
        position = target-heading*6.2+side*.5+vec3(0,0,1.55)     -- rear wing
      elseif angle == 4 then
        position = target+heading*.8+side*2.0+vec3(0,0,.7)       -- front wheel
      else
        -- The shut door is 2.85 m ahead of the car, so the front three-quarter
        -- stays inside the bay; 2.2 m forward and 2.4 m to the side is the
        -- widest shot that clears the doorway.
        position = target+heading*2.2+side*2.4+vec3(0,0,1.35)    -- front three-quarter
      end
    end
  end
  position = ease(self.cameraPosition, position, dt, self.camera == 'chase' and chaseEaseRate or cameraEaseRate)
  -- Easing the aim as well as the position keeps a pan smooth between the 4 Hz
  -- payload frames instead of stepping the view four times a second.
  aim = ease(self.cameraAim, aim, dt, cameraAimRate)
  local ok, obstruction = pcall(castRay,focus,position,true,false)
  -- The showcase angles are authored inside the pit box; a ray from the car
  -- centre hits the car or a bay wall and drags the shot into the bodywork.
  if not showcase and ok and obstruction and obstruction.pt then
    position = obstruction.pt+(focus-obstruction.pt):normalized()*.4
  end
  self.cameraPosition, self.cameraFocus, self.cameraAim = position, focus, aim
  local rotation = quatFromDir((aim-position):normalized(),vec3(0,0,1))
  -- setPosRot only moves the global free camera. If the switch never engaged,
  -- the view would silently freeze, so retry and then say so once.
  local camName = core_camera.getActiveCamName and core_camera.getActiveCamName()
  if camName and camName ~= 'free' then
    self.cameraMisses = (self.cameraMisses or 0) + 1
    if self.cameraMisses <= 3 then
      switchFreeCamera()
    elseif not self.cameraFault then
      self.cameraFault = true
      record('E','Trackside camera did not engage; the vehicle camera is still active')
    end
  end
  if not pcall(core_camera.setPosRot,0,position.x,position.y,position.z,rotation.x,rotation.y,rotation.z,rotation.w) then
    pcall(core_camera.setPosition,0,position)
    pcall(core_camera.setRotation,0,rotation)
  end
end

function C:updateDistance()
  local lead = self.slots and self.slots[1]
  local frame = lead and surface.project(lead.car:getPosition())
  if not frame then self.distanceToLine=nil; return end
  local distance = (self.startStation-frame.s)%surface.profile.lengthM
  self.distanceToLine = math.floor(distance+.5)
end

-- The starter is a pulse: level 3 cranks a stopped engine and the car drops
-- back to 2 when it catches. Every exit from the formation must release it,
-- or a stopped car can keep cranking under a failure card.
local function stopStarter(slots)
  for _, slot in ipairs(slots or {}) do
    if slot.car then
      pcall(function()
        slot.car:queueLuaCommand('if electrics and electrics.values.ignitionLevel == 3 then electrics.setIgnitionLevel(2) end')
      end)
    end
  end
end

function C:rolloutFailed(reason, isBlocked, gearOnly)
  if not self.rearmed then
    self.rearmed = true
    if gearOnly then
      self.elapsed=0
      for _, slot in ipairs(self.slots) do
        if isBlocked(slot) then self:armFormationSlot(slot) end
      end
      return
    end
    local ok = pcall(self.stage,self)
    if ok then return end
  end
  self.blockers = {}
  for index, slot in ipairs(self.slots or {}) do
    if not isBlocked or isBlocked(slot) then
      local card = (self.script.vehicleRosterMap or {})[slot.id] or {}
      local text = reason
      self.blockers[#self.blockers+1] = {id=slot.id,slot=index,number=card.carNumber,reason=text}
    end
    slot.car:queueLuaCommand('if ai then ai.setMode("disabled") end; '..hold)
  end
  self.phase, self.error, self.gearReady = 'STAGING_ROLLING', nil, {}
  self.halted = true
  -- A stopped rollout must not leave the view on an empty station. The card is
  -- about the player's car, so put the camera back on it without republishing
  -- the card from inside this failure.
  self.revealCamera, self.camera, self.garagePit, self.trackside = false, 'pit', nil, false
  if commands and commands.setGameCamera then pcall(commands.setGameCamera) end
  if core_camera and core_camera.setByName then pcall(core_camera.setByName, 0, 'orbit', false) end
  stopStarter(self.slots)
  self:broadcast()
end

function C:update(dt,dtReal,dtRaw)
  local uiDt = dtReal or dt
  if self.verifySeats and self.phase=='GARAGE_WARMUP' and not self.waiting then
    self.verifySeats=self.verifySeats-uiDt
    if self.verifySeats<=0 then
      self.verifySeats=nil
      for id,seat in pairs(self.garageSlots) do
        local car=be:getObjectByID(id)
        if car and car:getPosition():distance(seat.pos)>1.5 then
          local a,b=seat.pos,seat.rot
          record('W','Retrying pit box '..seat.slot..' for car '..id)
          map.safeTeleport(id,a.x,a.y,a.z,b.x,b.y,b.z,b.w,true,nil,false,true,true)
          car:queueLuaCommand('controller.setFreeze(true)')
        end
      end
    end
  end
  if self.phase=='GARAGE_WARMUP' and self.ready then
    local wd=require('gt3/warmupDirector')
    if self.waiting then
      if self.warmupDirector then
        local ok,err=pcall(wd.pause,self,'warmup_wait')
        if not ok then log('E','GT3-Garage','warmup pause failed: '..tostring(err)) end
      end
    else
      if not self.warmupDirector and self.eventFormat~='qualifying'
        and self.warmupGrid and #self.warmupGrid>0 then
        local ok,err=pcall(wd.start,self)
        if not ok then log('E','GT3-Garage','warmup start failed: '..tostring(err)) end
      end
      if self.warmupDirector then
        local ok,err=pcall(wd.update,self,dt)
        if not ok then
          log('E','GT3-Garage','warmup update failed: '..tostring(err))
          pcall(wd.pause,self,'warmup_error')
        end
      end
    end
  end
  observe(self,'update',dtRaw or uiDt,dt)
  if self.phase=='RACING' then weekendCall(self,'update',dt) end
  if self.pits and self.phase=='RACING' then
    local ok,err=pcall(pitDirector.update,self,dt)
    if not ok then
      log('E','GT3-Pit',string.format('car=%d t=%.3f value=%s reason=disabled',self.script.playerVehicleId,self.elapsed,tostring(err)))
      pitDirector.finish(self)
    end
  end
  -- A dropped frame is a wall gap the simulated clock does not follow: the
  -- countdown is timed on dt, so a stretch of 3 fps stretches the lamps with it.
  -- Name the phase here so a stall in the start sequence can be found in the log.
  self.slowAge = (self.slowAge or 0) + uiDt
  if uiDt > .25 and self.slowAge >= .5 then
    self.slowAge = 0
    record('W', string.format('slow frame %.2fs (sim %.3fs) in %s', uiDt, dt, tostring(self.phase)))
  end
  if self.phase ~= 'FINISHED' then self.elapsed = self.elapsed + dt end
  if self.phase == 'STAGING_ROLLING' then self.stageAge = (self.stageAge or 0) + dt end
  -- The cockpit door click sets a short dip; clear it so the overlay cannot
  -- sit over the garage after the camera change.
  if self.cameraDip then
    self.cameraDipAge = (self.cameraDipAge or 0) + uiDt
    if self.cameraDipAge >= .6 then self.cameraDip, self.cameraDipAge = false, nil end
  end
  self.publishAge = (self.publishAge or 0) + uiDt
  -- Mission Manager owns the fade and rebuild once an event setting is
  -- applied. Do not keep publishing or advancing the old garage session while
  -- it tears that mission down and starts the replacement.
  if self.rebuildingEvent then return end
  -- The race-control feed owns live standings and timing once the start goes
  -- green. Keep the richer Garage/session payload at 4 Hz while it drives the
  -- warm-up and rolling formation, then stop sending an identical full-field
  -- snapshot every 250 ms during the race. Phase changes still broadcast at
  -- their transition sites (greenFlag, finish, return/retry).
  if self.phase ~= 'RACING' and self.phase ~= 'FINISHED' and self.publishAge >= .25 then
    self.publishAge=0
    self:broadcast()
  end
  if self.phase == 'FINISHED' then
    self.finishWait=(self.finishWait or 0)+uiDt
    if self.returning then
      self.returnWait=(self.returnWait or 0)+uiDt
      if self.returnWait>=returnTimeoutSeconds then
        self.returning, self.waiting, self.returnWait = false, false, nil
        self.error='Returning to Garage timed out. Retry the return.'
        self:broadcast()
        record('E',self.error)
      end
    elseif self.finishWait>=4 and not self.returnAutoAttempted then
      self.returnAutoAttempted=true
      M.returnToGarage(self.token)
    end
    return
  end
  self.spawnAge = (self.spawnAge or 1) + dt
  if self.phase == 'GARAGE_WARMUP' then
    if not self.ready then
      self.warmupDelay=math.max(0,(self.warmupDelay or 0)-dt)
      if self.enterRequested then self:enter() end
      return
    end
    local player = be:getObjectByID(self.script.playerVehicleId)
    bayDoor.bind()
    if not player then return end
    -- A setup reload is not the start: keep the garage up, stand the camera on
    -- the old car until the respawn lands, then seat whatever was clicked.
    if self.garageReload then
      self.reloadWait = (self.reloadWait or 0) + dt
      local timedOut = not self.reloadSeen and self.reloadWait > 6
      if not self.reloadSeen and not timedOut then return end
      self.garageReload, self.reloadPending, self.reloadSeen, self.reloadWait = nil, false, false, nil
      self.waiting = false
      if timedOut then
        self.error = 'Tuning reload timed out. Check the setup and try again.'
        -- A warning, not an error: the card carries the message and the click is
        -- still seated, so the session is usable.
        record('W','garage reload timed out')
      end
      self:broadcast()
    end
    if self.pendingCamera and not self.waiting then
      local mode = self.pendingCamera
      self.pendingCamera = nil
      if not self.reloadSeatLogged then
        self.reloadSeatLogged = true
        record('I','held camera '..mode..' seated after the garage apply')
      end
      setCameraMode(self, mode)
    end
    self:updateTrackside(dt)
    if self.spawnAge >= .3 then
      self:readSetup(player)
      -- Retry a few times in case the new car's powertrain is not ready on
      -- the first frame. The launch keeps its own recovery as the fallback.
      if self.gearRestored ~= true and self.spawnAge >= (self.gearRestoreAt or .3) then
        self:restoreGarageGear(player)
        self.gearRestoreAt = (self.gearRestoreAt or .3) + .7
        if self.gearRestoreAt > 2.1 then self.gearRestored = true end
      end
    end
    if not self.waiting then
      if self.setupDirty then
        self.setupIdle = (self.setupIdle or 0) + dt
        if self.setupIdle >= 1 and self.spawnAge >= .5 then self:applySetupReload() end
      end
      return
    end
    self.requestAge = (self.requestAge or 0) + dt
    -- Give the garage card a moment to show the apply before a reload. The
    -- black cover is for the grid teleport only, not for this wait.
    if self.requestAge < .30 then return end
    if self.reloadPending and self.spawnAge < .3 then return end
    if self.reloadPending then
      if not self.reloadSeen and self.requestAge < 5 then return end
      self.reloadPending = false
      if not self.reloadSeen then
        self.waiting = false
        self.error = 'Tuning reload timed out. Check the setup and try again.'
        self:broadcast()
        return
      end
    end
    if self.spawnAge < .3 then return end
    if not self.applied then
      local vars = self:pendingSetupVars()
      self.applied = true
      if next(vars) then
        local data = core_vehicle_manager.getVehicleData(player:getID())
        local merged = deepcopy(data and data.config and data.config.vars or {})
        for key, value in pairs(vars) do merged[key] = value end
        self.reloadPending = true
        self.reloadSeen = false
        self.requestAge = 0
        local ok, err = pcall(core_vehicle_partmgmt.setConfigVars, merged, true)
        if ok then self.appliedVars = deepcopy(self.changes) end
        if not ok then
          self.reloadPending, self.waiting = false, false
          self.error = "Unable to apply the garage setup. Try again."
          record("E",tostring(err))
          self:broadcast()
        end
        return
      end
    end
    if not self.launchStarted then
      self:beginLaunch(player)
      return
    end
    local ok, err = pcall(self.stage,self)
    if not ok then
      self.waiting = false
      record('E',tostring(err))
      if self.phase == 'STAGING_ROLLING' then
        self:rolloutFailed('Could not place the rolling grid')
      else
        self.error = tostring(err)
        self:broadcast()
      end
    end
  elseif self.phase == 'LAUNCH' then
    self:updateLaunch(dt, uiDt)
  elseif self.phase == 'STAGING_ROLLING' then
    if self.error or self.halted then return end
    if self.pendingFormation then
      local pending = self.pendingFormation
      pending.age = pending.age + (dtReal or dt)
      local waiting = false
      for _, slot in ipairs(self.slots) do
        if not pending.pushed[slot.id] then
          if pending.released[slot.id] or pending.age >= .8 then
            local velocity = slot.dir*(self.formationPaceMps or pace)
            slot.car:applyClusterVelocityScaleAdd(slot.car:getRefNodeId(),0,velocity.x,velocity.y,velocity.z)
            if slot.id == self.script.playerVehicleId then
              slot.car:queueLuaCommand('local aids=controller.getController("gt3DriverAids"); if aids then aids.applyGarageSetup('..serialize(self.changes)..') end')
            end
            -- Level 2 only switches the ignition on. A stopped engine needs
            -- level 3, the starter; the car drops back to 2 by itself when the
            -- engine catches. A running engine is left alone.
            slot.car:queueLuaCommand([[if electrics and electrics.setIgnitionLevel then
              local running = electrics.values.engineRunning
              if running ~= 1 and running ~= true then electrics.setIgnitionLevel(3) end
            end]])
            pending.pushed[slot.id] = true
          else
            waiting = true
          end
        end
      end
      if waiting then return end
      self.pendingFormation = nil
      self.rollingVisible = true
      self.phase = 'ROLLING_COUNTDOWN'
      self.elapsed = 0
      self.starterAge, self.starterStopped = 0, false
      if commands and core_camera then
        -- The reveal is the station camera, not the old 11 m trailing shot:
        -- it frames the player's car as the pack rolls through the station.
        self.revealCamera=true
        self.camera='trackside'
        self.cameraCar=self.script.playerVehicleId
        self.cameraStation,self.cameraSeed,self.cameraPosition=nil,nil,nil
        switchFreeCamera()
      end
      local radio = extensions.gt3CrewChief
      if radio and radio.onRollingCountdown then radio.onRollingCountdown(nil) end
      self:broadcast()
      return
    end
    if self.elapsed < .35 then return end
    if not self.prepared then
      local ok, err = pcall(self.prepareRolling,self)
      if not ok then
        record('E',tostring(err))
        self:rolloutFailed('Grid placement or formation control failed')
        return
      end
    end
    -- A vehicle reset can drop the formation arm command. Re-send it to the
    -- cars that have not confirmed ready; the native AI settles the gearbox
    -- on the next tick and the rollout rolls instead of timing out.
    self.rearmAge = (self.rearmAge or 0) + dt
    if self.rearmAge >= .75 then
      self.rearmAge = 0
      local missing = false
      for _, slot in ipairs(self.slots) do
        if not self.gearReady[slot.id] then missing = true; break end
      end
      if missing then
        for _, slot in ipairs(self.slots) do
          if not self.gearReady[slot.id] then self:armFormationSlot(slot) end
        end
      end
    end
    local allReady = true
    for _, id in ipairs(self.ids) do allReady = allReady and self.gearReady[id] == true end
    if allReady then
      -- The launch goes out one car per frame, so the countdown frame does not
      -- boot six AI stacks at once. The pack cannot go until the last car has
      -- its path and its formation hold.
      if self.script.launchPackets and #self.script.launchPackets > 0 then return end
      if not self.gearRollLogged then
        self.gearRollLogged = true
        record('I', string.format('formation confirmed on attempt %d, field ready to roll (%.1f s)',
          self.rollAttempts or 1, self.stageAge or 0))
      end
      -- Unfreeze first. A velocity add on a frozen car is thrown away, and the
      -- field then starts the roll from rest with the engine off: wait for the
      -- release to run, push the field, then start the engine as it spins.
      for _, slot in ipairs(self.slots) do
        slot.car:queueLuaCommand(release..string.format(
          "obj:queueGameEngineLua('extensions.gt3SessionFlow.formationReleased(%d,%d)')",
          self.token, slot.id))
      end
      self.pendingFormation = {age = 0, released = {}, pushed = {}}
    elseif self.elapsed > 5 and not self.error then
      self:rolloutFailed('The field was not ready to roll',function(slot) return not self.gearReady[slot.id] end,true)
    end
  elseif self.phase == 'ROLLING_COUNTDOWN' then
    -- The starter is a pulse, not a held key. The car drops 3 -> 2 when the
    -- engine catches; if it does not catch, stop it after three seconds.
    if not self.starterStopped then
      self.starterAge = (self.starterAge or 0) + uiDt
      if self.starterAge >= 3 then
        self.starterStopped = true
        stopStarter(self.slots)
      end
    end
    self.rollingElapsed=(self.rollingElapsed or 0)+dt
    self:updateDistance()
    if self.revealCamera then self:updateTrackside(dt) end
    local rollKmh=(self.formationPaceMps or pace)*3.6
    local function outOfFormation(slot)
      local kmh=slot.car:getVelocity():length()*3.6
      -- The window follows the formation pace: a fixed 95-122 km/h never
      -- settles when the track needs a slower roll.
      return not self.wheelsReady[slot.id] or kmh<rollKmh*.85 or kmh>rollKmh*1.15
    end
    local stable=true
    for _,slot in ipairs(self.slots) do
      if outOfFormation(slot) then stable=false;break end
    end
    if self.stable and not stable then
      self.elapsed=math.max(0,self.elapsed-dt)
      self.unsettledFor=(self.unsettledFor or 0)+dt
      if self.unsettledFor>=.40 then
        self.stable,self.formationLost,self.lights=false,true,0
        self.settledFor,self.elapsed=0,0
        local radio=extensions.gt3CrewChief
        if radio and radio.onRollingCountdown then radio.onRollingCountdown(nil) end
        self:broadcast()
      end
      return
    end
    self.unsettledFor=0
    if not self.stable then
      self.settledFor = stable and (self.settledFor or 0)+dt or 0
      if not self.rollingVisible and self.settledFor >= .10 then
        self.rollingVisible = true
        self:broadcast()
      end
      local rollPace=self.formationPaceMps or pace
      local atCountdown = self.distanceToLine and self.distanceToLine <= rollPace*countdownSeconds+greenDistance
      if self.settledFor < 1.5 or not atCountdown then
        -- A slower roll needs more time to reach the countdown zone, so the
        -- stall timeout follows the pace instead of a fixed 13 s.
        if self.rollingElapsed>=math.max(13,self.formationDistanceM/rollPace+6) or (self.formationLost and self.distanceToLine and self.distanceToLine<greenDistance+rollPace*countdownSeconds-20) then
          local blocked
          if not stable then blocked=outOfFormation end
          self:rolloutFailed('Formation speed did not settle in the start zone',blocked)
        end
        return
      end
      self.stable,self.formationLost = true,false
      self.elapsed = 0
    end
    local lights = math.min(countdownSeconds, math.floor(self.elapsed)+1)
    if self.elapsed >= countdownSeconds then
      self:greenFlag()
    elseif lights > (self.lights or 0) then
      self.lights = lights
      if lights == countdownSeconds and self.drivingCamera and core_camera then
        self.revealCamera=false
        self.camera='pit'
        self.cameraDip=true
        if commands and commands.setGameCamera then commands.setGameCamera() end
        core_camera.setByName(0,self.drivingCamera,false)
      end
      local radio = extensions.gt3CrewChief
      if radio and radio.onRollingCountdown then radio.onRollingCountdown(6-lights) end
      self:broadcast()
    end
  elseif self.phase == 'RACING' and self.green and self.elapsed >= 1.5 then
    self.green = false
    self:broadcast()
  end
end

function C:saveIntent()
  local intent = self.intent or M.readIntent()
  if self.setup then intent.setup = self.setup end
  intent.gridSlot = self.gridSlot or intent.gridSlot
  intent.camera = self.camera or intent.camera
  intent.driverMode = self.driverMode or intent.driverMode
  intent.driverProfile = self.driverProfile == true
  intent.raceDiagnostics = self.raceDiagnostics == true
  intent.aiRacecraft = racecraftPresets[self.aiRacecraft] and self.aiRacecraft or 'clean'
  intent.aiSkill = skillPresets[self.aiSkill] and self.aiSkill or 'pro'
  intent.eventFormat = self.eventFormat == 'qualifying' and 'qualifying' or 'race'
  intent.raceLaps = raceLapChoices[self.raceLaps] and self.raceLaps or 5
  if self.pitStops and self.eventFormat~='qualifying' then intent.pitStops=schedule.clean(self.pitStops,intent.raceLaps) end
  intent.raceLapsBeforeQualifying = raceLapChoices[self.raceLapsBeforeQualifying]
    and self.raceLapsBeforeQualifying or nil
  intent.opponentCount = opponentCountChoices[self.opponentCount] and self.opponentCount or 3
  -- A compound the card has not chosen is a placeholder; persisting it would
  -- let it win over the car's own KTS compound on the next open.
  if self.compoundChosen then intent.compound = self.compound end
  intent.preheatMode = self.preheatMode or intent.preheatMode
  intent.preheatTemp = self.preheatTemp
  intent.compoundChosen = self.compoundChosen == true
  intent.lastRun = self.lastRun or intent.lastRun
  if self.history then intent.history = self.history end
  self.intent = intent
  M.writeIntent(intent)
end

-- The garage control. Refused once a start is being applied or the car has left
-- the garage: ownership cannot change mid-roll.
function C:setDriverMode(mode)
  if not driverModes[mode] then return false end
  if self.phase ~= 'GARAGE_WARMUP' or self.waiting then return false end
  self.driverMode = mode
  self:saveIntent()
  self:broadcast()
  record('I','driver choice '..mode)
  return true
end

function C:setRacecraftPreset(preset)
  if not racecraftPresets[preset] or self.phase ~= 'GARAGE_WARMUP' or self.waiting then return false end
  if self.aiRacecraft == preset then return true end
  self.aiRacecraft = preset
  if self.script.setRacecraftPreset then self.script:setRacecraftPreset(preset) end
  self:saveIntent()
  self:broadcast()
  record('I','AI racecraft preset '..preset)
  return true
end

function C:setRaceDiagnostics(enabled)
  if self.phase ~= 'GARAGE_WARMUP' or self.waiting then return false end
  self.raceDiagnostics = enabled == true
  self.script.raceDiagnostics = self.raceDiagnostics
  local command=string.format('if ai and ai.setParameters then ai.setParameters({gt3RaceDebugCapture=%s}) end',
    tostring(self.raceDiagnostics))
  for _,id in ipairs(self.ids or {}) do
    local car=be:getObjectByID(id)
    if car then car:queueLuaCommand(command) end
  end
  self:saveIntent()
  self:broadcast()
  record('I','racecraft diagnostics '..(self.raceDiagnostics and 'enabled' or 'disabled'))
  return true
end

function C:applyEventSettings(laps, opponents, skill, format)
  laps, opponents = tonumber(laps), tonumber(opponents)
  format = format == 'qualifying' and 'qualifying' or format == 'race' and 'race' or nil
  if not format or not raceLapChoices[laps] or not opponentCountChoices[opponents] or not skillPresets[skill]
      or self.phase ~= 'GARAGE_WARMUP' or self.waiting then return false end
  local eventLaps = format == 'qualifying' and 1 or laps
  local liveOpponents = 0
  for _, id in ipairs(self.ids or {}) do
    if id ~= self.script.playerVehicleId then liveOpponents = liveOpponents + 1 end
  end
  local expectedOpponents = format == 'qualifying' and 0 or opponents
  local fieldNeedsRebuild = liveOpponents ~= expectedOpponents
  if eventLaps == self.raceLaps and opponents == self.opponentCount and skill == self.aiSkill
      and format == self.eventFormat and not fieldNeedsRebuild then return true end
  local previous = {laps=self.raceLaps, lapsBeforeQualifying=self.raceLapsBeforeQualifying,
    opponents=self.opponentCount, skill=self.aiSkill, format=self.eventFormat}
  if format == 'qualifying' then
    self.raceLapsBeforeQualifying = laps
  else
    self.raceLapsBeforeQualifying = nil
  end
  self.eventFormat = format
  self.raceLaps, self.opponentCount, self.aiSkill = eventLaps, opponents, skill
  self.eventError = nil
  self:saveIntent()
  local mission = self.script.mission
  local settings = deepcopy(mission.lastUserSettings or {})
  settings.gt3RaceLaps, settings.gt3OpponentCount, settings.gt3AiSkill = eventLaps, opponents, skill
  settings.gt3SessionFormat = format
  settings.gt3SoloSession = format == 'qualifying'
  -- Feed the standard aiRace variables through Mission Manager before it
  -- constructs the flowgraph and spawns its vehicle group.
  settings.lapCount = eventLaps
  local fieldCount = format == 'qualifying' and 0 or opponents
  settings.racerCount = fieldCount
  self.waiting, self.rebuildingEvent = true, true
  self.requestAge = 0
  self:broadcast()
  if format == 'qualifying' then
    record('I', 'rebuilding event: solo qualifying, one timed lap, rolling start')
  else
    record('I', string.format('rebuilding event: %d laps, %d opponents, %s skill, rolling start', eventLaps, opponents, skill))
  end
  local ok, result = pcall(gameplay_missions_missionManager.startFromWithinMission, mission, settings, false)
  if not ok or result == false then
    self.waiting, self.rebuildingEvent = false, false
    self.raceLaps, self.raceLapsBeforeQualifying = previous.laps, previous.lapsBeforeQualifying
    self.opponentCount, self.aiSkill, self.eventFormat = previous.opponents, previous.skill, previous.format
    self:saveIntent()
    self.eventError = tostring(ok and 'Mission manager refused to rebuild the event' or result):match('^[^\n]+')
    self:broadcast()
    record('E', self.eventError)
    return false
  end
  return true
end

function C:finish(stateName)
  weekendCall(self,'close',true)
  pcall(function() require('gt3/warmupDirector').stop(self) end)
  pitDirector.finish(self)
  observe(self,'finish',stateName=='Fail Screen' and 'failed' or 'finished')
  self.phase = 'FINISHED'
  self.finishWait = 0
  self.returnAutoAttempted = false
  self.green = false
  self:broadcast()
end

function C:stop()
  weekendCall(self,'close',false)
  pcall(function() require('gt3/warmupDirector').stop(self) end)
  pitDirector.finish(self)
  observe(self,'finish','stopped')
  if self.revealCamera or self.garagePit or (self.camera and self.camera ~= 'pit') then
    pcall(function() if commands and commands.setGameCamera then commands.setGameCamera() end end)
    pcall(core_camera.setByName,0,'orbit',false)
  end
  bayDoor.lower()
  bayDoor.despawn()
  stopStarter(self.slots)
  self.trackside, self.camera = false, 'pit'
  self.garagePit = nil
  self.pendingCamera, self.followCar, self.cameraStation = nil, nil, nil
  self.garageReload, self.reloadWait = nil, nil
  self.reloadSeatLogged = nil
  self.cameraSeed, self.cameraAngle = nil, nil
  if self.graphWork then
    for _, wrapper in ipairs(self.graphWork) do
      local node, key, original, callback = unpack(wrapper,1,4)
      if node[key] == callback then node[key] = original end
    end
  end
  for _, id in ipairs(self.ids or {}) do
    local car = be:getObjectByID(id)
    if car then
      car:queueLuaCommand(launchStop..'if ai and ai.setGt3SessionPace then ai.setGt3SessionPace(); ai.setMode("disabled") end; '..unlock..release)
    end
  end
  guihooks.trigger('GT3SessionFlow', {})
end

local function active(token)
  local id = gameplay_missions_missionManager.getForegroundMissionId()
  local mission = id and gameplay_missions_missions.getMissionById(id)
  local session = mission and mission.script and mission.script.sessionFlow
  return session and (not token or session.token == token) and session or nil
end

function M.weekendSettings(token,...)
  local s=active(token)
  if s then weekendCall(s,'configure',...) end
end
function M.weekendReply(token,id,value)
  local s=active(token)
  if s then weekendCall(s,'reply',id,value) end
end
function M.replayChunk(token,index,n,export)
  local s=active(token)
  if s then weekendCall(s,'replay',index,n,export) end
end
local function weatherChanged(loaded)
  local s=active()
  if s and s.weekend then require('gt3/gt3WeatherBridge').refresh(s.weekend.weather,loaded) end
end
function M.onMkdwExtensionFullyLoaded() weatherChanged(true) end
function M.onMkdwWeatherEventSet() weatherChanged(false) end
function M.onMkdwWeatherEventSetInstant() weatherChanged(false) end
function M.pitReply(run,id,kind,data)
  pitDirector.reply(active(),run,id,kind,data)
end

function M.pitSchedule(token,laps,text)
  local s=active(token)
  if s then pitDirector.schedule(s,laps,text) end
end

function M.pitPlan(token,enabled,litres,compound,repair)
  local s=active(token)
  if s then pitDirector.request(s,enabled,litres,compound,repair) end
end

function M.publishState()
  local session = active()
  if session then session:broadcast() end
end

function M.changeSetup(token, key, value)
  local session = active(token)
  if session then session:changeSetup(key,value) end
end

function M.startRace(token, slot, laps, opponents, skill, format, lapsBeforeQualifying)
  local session = active(token)
  if session then session:requestStart(slot, laps, opponents, skill, format, lapsBeforeQualifying) end
end

function M.selectGrid(token, slot)
  local session = active(token)
  if session then session:selectGrid(slot) end
end

function M.setDriverMode(token, mode)
  local session = active(token)
  if session then return session:setDriverMode(mode) end
  return false
end

function M.setRacecraftPreset(token, preset)
  local session = active(token)
  if session then return session:setRacecraftPreset(preset) end
  return false
end

function M.setRaceDiagnostics(token, enabled)
  local session = active(token)
  if session then return session:setRaceDiagnostics(enabled) end
  return false
end

function M.applyEventSettings(token, laps, opponents, skill, format)
  local session = active(token)
  if session then return session:applyEventSettings(laps, opponents, skill, format) end
  return false
end

function M.setTyres(token, compoundId, mode, temp)
  local session = active(token)
  if not session then return false end
  return session:setTyres(compoundId, mode, temp)
end

-- The card sends one field per click. Passing the untouched fields again would
-- let a preheat click write the compound the card has not read back yet.
function M.setCompound(token, compoundId)
  local session = active(token)
  if not session then return false end
  return session:setTyres(compoundId, nil, nil)
end

function M.setPreheatMode(token, mode)
  local session = active(token)
  if not session then return false end
  return session:setTyres(nil, mode, nil)
end

function M.setPreheatTemp(token, temp)
  local session = active(token)
  if not session then return false end
  return session:setTyres(nil, nil, temp)
end

-- The KTS tyre menu is the other surface for the same choice. Until the garage
-- has saved a choice of its own, whatever the mod has on the car wins, so the
-- launch never overrides a preheat or compound set there.
function M.receiveTyres(token, data)
  local session = active(token)
  if not session or type(data) ~= 'table' then return end
  session.tyresAvailable = data.available == true
  -- Only the compound is adopted, and only until the card saves one. The
  -- preheat is the launch's own decision: the calibrated soak is the default,
  -- and the card is where it changes, so a value left in the KTS panel must not
  -- quietly cost the measured gain.
  if not session.compoundChosen and compounds[data.compound] then
    session.compound = data.compound
  end
  session:broadcast()
end

function M.resetSetup(token)
  local session = active(token)
  if not session or not session.ready or session.phase ~= 'GARAGE_WARMUP' or session.waiting then return end
  session.changes = {}
  if session.restoreBaseSetup then session:restoreBaseSetup() end
  local car = be:getObjectByID(session.script.playerVehicleId)
  if car then
    session:readSetup(car)
    applyParkedSetup(car,session.setup)
  end
  session:saveIntent()
  session:broadcast()
end

function setCameraMode(session, mode)
  local fromCockpit = session.camera == 'cockpit'
  if mode ~= 'trackside' and mode ~= 'drone' and mode ~= 'gantry'
    and mode ~= 'chase' and mode ~= 'frame' and mode ~= 'cockpit' then mode = 'pit' end
  session.camera = mode
  session.garagePit = nil
  session.trackside = mode == 'trackside' or mode == 'chase'
  -- Fly from the live view into the new shot; the hard cut is the fallback
  -- when the build exposes no pose. In the cockpit the reader gives the real
  -- driver eye and view direction, so the pull-out starts exactly where the
  -- player was looking. A build without the reader falls back to the authored
  -- seat point instead of cutting. The card slides in while the view pulls back.
  local from, aim = liveCameraPosition(), nil
  if fromCockpit then
    if from then
      aim = liveCameraAim(from)
    else
      from, aim = cockpitEye(session)
    end
  end
  session.cameraPosition = from
  session.cameraSeed = from ~= nil
  session.cameraAim, session.cameraFocus = aim, nil
  session.cameraStation = nil
  session.cameraMisses, session.cameraFault = 0, false
  -- The pit box is the neutral view: it also releases a followed car, so the
  -- target cannot outlive the shot that needed it.
  if mode == 'pit' then session.followCar = nil end
  if mode == 'gantry' then
    local frame=surface.sampleAtStation(session.startStation-14)
    local target=vec3(frame.center)
    local pos=target+vec3(frame.left)*6+vec3(frame.up)*5
    local rotation=quatFromDir((target-vec3(frame.tangent)*22-pos):normalized(),vec3(frame.up))
    switchFreeCamera()
    core_camera.setPosRot(0,pos.x,pos.y,pos.z,rotation.x,rotation.y,rotation.z,rotation.w)
  elseif session.trackside then
    switchFreeCamera()
    session:updateTrackside(0)
    record('I','camera trackside')
  elseif mode == 'drone' then
    -- The external fpv_cam_drone mod registers the chaseDrone camera mode.
    pcall(function() if commands and commands.setGameCamera then commands.setGameCamera() end end)
    local ok = pcall(core_camera.setByName,0,'chaseDrone',false)
    if ok and core_camera.getActiveCamName(0) == 'chaseDrone' then
      record('I','camera drone (FPV Cam)')
    else
      session.camera = 'pit'
      core_camera.setByName(0,'orbit',false)
      record('W','camera drone unavailable')
      if ui_message then ui_message('Drone camera unavailable. Enable the FPV Cam mod.',5,'gt3') end
    end
  elseif mode == 'cockpit' then
    -- The garage opens in the driver's eye. The cockpit is the stock 'driver'
    -- camera, not a free-camera pose; the two screens are drawn over it and the
    -- car is still, so no per-frame camera work is needed.
    session.trackside, session.followCar = false, nil
    if not session:seatCockpitCamera() then
      session.camera, session.garagePit = 'pit', true
      switchFreeCamera()
      session:updateTrackside(0)
      record('W','cockpit camera unavailable; pit box seated')
    end
    record('I','camera cockpit')
  elseif mode == 'frame' then
    -- The showcase camera. The angle set is live; every angle is authored to
    -- stay inside the pit bay. It must still be a real shot: a whitelisted
    -- mode that silently stays on the orbit camera is worse than no mode.
    switchFreeCamera()
    session:updateTrackside(0)
    record('I','camera frame')
  else
    if session.phase == 'GARAGE_WARMUP' then
      -- The stock orbit always centres the car, which parks it under the
      -- garage card. The pit box therefore uses the free camera. A click made
      -- before the car is ready is kept and seated again when the garage opens.
      session.garagePit = true
      switchFreeCamera()
      session:updateTrackside(0)
      record('I','camera pit box (garage three-quarter)')
    else
      pcall(function() if commands and commands.setGameCamera then commands.setGameCamera() end end)
      pcall(core_camera.setByName,0,'orbit',false)
      record('I','camera pit box')
    end
  end
  session:saveIntent()
  session:broadcast()
end

local function setTrackside(session, enabled)
  setCameraMode(session, enabled and 'trackside' or 'pit')
end

-- The car reports that its release has run. The formation pushes that car on
-- the report, so a slow frame cannot leave the push on a frozen car.
function M.formationReleased(token, id)
  local session = active(token)
  if not session or session.phase ~= 'STAGING_ROLLING' or not session.pendingFormation then return false end
  session.pendingFormation.released[id] = true
  return true
end

function M.openTuning(token)
  local session = active(token)
  if not session or not session.ready or session.phase ~= 'GARAGE_WARMUP' or session.waiting then return end
  if session.camera ~= 'pit' then setTrackside(session,false) end
  -- ui_router owns the native tuning page; never let a missing router turn
  -- the garage button into a silent no-op.
  local router = extensions.ui_router
  if router and router.navigate then
    for _, route in ipairs({'menu.vehicleconfig.tuning','menu.vehicleconfig'}) do
      local ok, result = pcall(router.navigate,route)
      if ok and result and result.success then
        log('I','GT3-Session','native tuning -> '..route)
        return
      end
    end
  end
  if ui_message then ui_message('Open the tuning menu from the vehicle config app.',6,'gt3') end
end

function M.setCamera(token, mode)
  local session = active(token)
  if not session or session.phase ~= 'GARAGE_WARMUP' then return false end
  if type(mode) == 'boolean' then mode = mode and 'trackside' or 'pit' end
  if type(mode) ~= 'string' or not cameraModes[mode] then return false end
  -- The pit box and the showcase angles do not need the session: the rail is
  -- live while the garage is still preparing, the rest wait for the car.
  if not session.ready and mode ~= 'pit' and mode ~= 'frame' then return false end
  if session.waiting then
    -- The garage is applying a setup or placing the grid. Keep the last click
    -- and seat it when the camera can move again instead of dropping it.
    session.pendingCamera = mode
    return true
  end
  -- A mode name alone is not proof the shot is running: the garage can open
  -- on the orbit camera while the car is still loading, with `camera` already
  -- 'pit'. A pit click must then seat the shot instead of no-op.
  if (session.camera or 'pit') == mode and not session.cameraFault
    and (mode ~= 'pit' or session.garagePit) then return true end
  session.pendingCamera = nil
  setCameraMode(session, mode)
  return true
end

-- Camera targets. The target is a car id, the player's own id, or nil for
-- automatic (the fastest moving car, or the player when the field is parked).
-- Choosing a target never changes the shot on its own; from the pit box it
-- opens the trackside camera, the one mode where the target is the point.
local function followTarget(session, id)
  if id ~= nil then
    local known = false
    for _, candidate in ipairs(session.ids or {}) do
      if candidate == id then known = true break end
    end
    if not known then return false end
  end
  session.followCar = id
  if (session.camera or 'pit') == 'pit' then
    setCameraMode(session, 'trackside')
  else
    session:broadcast()
  end
  return true
end

-- Framing angles are 1..4; the rail shows the control only in `frame`.
function M.setCameraAngle(token, angle)
  local session = active(token)
  if not session or session.phase ~= 'GARAGE_WARMUP' then return false end
  angle = math.floor(tonumber(angle) or 0)
  if angle < 1 or angle > 4 then return false end
  if session.cameraAngle == angle then return true end
  session.cameraAngle = angle
  if session.camera == 'frame' and not session.waiting then
    -- Re-seat the shot so the new angle is in the same frame as the click;
    -- the mode switch eases from the current pose.
    setCameraMode(session, 'frame')
  else
    session:broadcast()
  end
  return true
end

function M.followCar(token,id)
  local session=active(token)
  if not session or not session.ready or session.waiting or session.phase~='GARAGE_WARMUP' then return false end
  return followTarget(session,id)
end

-- Next cycles through the field, skipping the player's car, and wraps.
function M.followNext(token)
  local session = active(token)
  if not session or not session.ready or session.waiting or session.phase ~= 'GARAGE_WARMUP' then return false end
  local ids, playerId = session.ids or {}, session.script.playerVehicleId
  if #ids == 0 then return false end
  local index = 0
  for i, id in ipairs(ids) do if id == session.followCar then index = i end end
  for step = 1, #ids do
    local candidate = ids[(index + step - 1) % #ids + 1]
    if candidate ~= playerId then return followTarget(session, candidate) end
  end
  return false
end

-- Leader is the car furthest along the surveyed lap from the start line. It is
-- chosen when asked and then sticks like any other target.
function M.followLeader(token)
  local session = active(token)
  if not session or not session.ready or session.waiting or session.phase ~= 'GARAGE_WARMUP'
    or not session.startStation then return false end
  local length = surface.profile and surface.profile.lengthM or 0
  local bestId, bestProgress = nil, -math.huge
  for _, id in ipairs(session.ids or {}) do
    local car = be:getObjectByID(id)
    local frame = car and car.getPosition and surface.project(car:getPosition())
    if frame and frame.s then
      local progress = length > 0 and ((frame.s - session.startStation) % length) or frame.s
      if progress > bestProgress then bestId, bestProgress = id, progress end
    end
  end
  if not bestId then return false end
  return followTarget(session, bestId)
end

function M.receiveFuel(token,lap,liters)
  local session=active(token)
  if not session or session.phase~='RACING' or type(liters)~='number' then return end
  local previous=session.fuelAtLine
  session.fuelAtLine={lap=lap,liters=liters}
  if not previous or lap~=previous.lap+1 then return end
  local filled=session.pits and session.pits.refuelled or 0
  if session.pits then session.pits.refuelled=0 end
  local used=previous.liters+filled-liters
  if used<.5 or used>35 then return end
  session.fuelUsed=(session.fuelUsed or 0)+used
  session:getFuelRate()
  fuelHistory[#fuelHistory+1]=used
  if #fuelHistory>6 then table.remove(fuelHistory,1) end
  local saved, err = pcall(jsonWriteFile, fuelFile, fuelHistory)
  if not saved then record('W','fuel history not saved: '..tostring(err)) end
end

function M.dumpLog()
  local text = table.concat(recentLog,'\n')
  local path = 'settings/gt3-session-log.txt'
  local ok = pcall(function()
    local file = io.open(path,'w')
    if not file then error('cannot open '..path) end
    file:write(text..'\n')
    file:close()
  end)
  if ok then
    log('I','GT3-Session','log dumped to '..path)
    return path
  end
  log('I','GT3-Session','log dump:\n'..text)
  return text
end

function M.setDriverProfile(enabled,token)
  local session=active(token)
  if not session or type(enabled)~='boolean' or session.driverProfile==enabled then return end
  session.driverProfile=enabled
  session:saveIntent()
  session:broadcast()
end

function M.toggleDriverProfile(token)
  local session=active(token)
  if session then M.setDriverProfile(not session.driverProfile,token) end
end

local historyKeys = {'track','driver','bestLap','fuelUsed','compound','preheatMode','preheatTemp',
  'eventFormat','raceLaps','opponentCount','aiSkill','aiRacecraft','gridSlot','gridSize','aiFieldSignature','setup'}

-- Persisted run history can outlive a roster/config change. The same count and
-- skill preset can therefore refer to a different field after a mod update.
-- Include the actual cars/styles in their rolling order, with the player's slot
-- marked, so a previous-run delta only compares like fields.
local function raceFieldSignature(session)
  local script=session.script
  local roster=script and script.vehicleRosterMap or {}
  local entries={}
  for id,position in pairs(session.startOrder or {}) do
    if type(position)=='number' then entries[#entries+1]={id=id,position=position} end
  end
  if #entries==0 then
    for position,id in ipairs(session.ids or {}) do entries[#entries+1]={id=id,position=position} end
  end
  if #entries==0 then return nil end
  table.sort(entries,function(a,b) return a.position<b.position end)
  local parts={}
  for _,entry in ipairs(entries) do
    if script and entry.id==script.playerVehicleId then
      parts[#parts+1]='P'
    else
      local driver=roster[entry.id]
      if type(driver)~='table' then return nil end
      parts[#parts+1]=table.concat({'AI',tostring(driver.carNumber or '?'),
        tostring(driver.driverStyle or '?'),tostring(driver.config or '?')},':')
    end
  end
  return table.concat(parts,'|')
end

-- History exists for one job: the personal best and the versus-previous line.
local function compactRun(summary)
  local out={}
  for _,key in ipairs(historyKeys) do out[key]=summary[key] end
  return out
end

function M.recordRun(summary)
  local session=active()
  if not session or type(summary)~='table' then return end
  session.history=session.history or {}
  local previous=session.lastRun
  -- The tyre stamp comes from the start, not from the live choice (see
  -- requestStart): the garage may already hold a different compound by the time
  -- the finish is recorded.
  local tyres=session.runTyres or {compound=session.compound, preheatMode=session.preheatMode, preheatTemp=session.preheatTemp}
  summary.compound, summary.preheatMode, summary.preheatTemp = tyres.compound, tyres.preheatMode, tyres.preheatTemp
  summary.eventFormat = session.eventFormat == 'qualifying' and 'qualifying' or 'race'
  summary.raceLaps = session.raceLaps or 5
  summary.opponentCount = session.ids and math.max(0, #session.ids - 1) or session.opponentCount or 3
  summary.aiSkill = skillPresets[session.aiSkill] and session.aiSkill or 'pro'
  summary.aiRacecraft = racecraftPresets[session.aiRacecraft] and session.aiRacecraft or 'clean'
  if summary.eventFormat == 'race' then summary.aiFieldSignature=raceFieldSignature(session) end
  session.runTyres=nil
  -- A personal best is a human lap at this track. AI runs are recorded and
  -- compared, but they can never set the number the garage calls your best.
  if summary.bestLap and summary.driver=='human' then
    local pb=summary.bestLap
    local function consider(run)
      if type(run)~='table' or run.driver~='human' or not run.bestLap or run.bestLap>=pb then return end
      if run.track and run.track~=summary.track then return end
      -- A lap on another compound is a different car; it must never set the
      -- number the garage calls your best, or the versus-previous delta.
      if (run.compound or 'medium') ~= (summary.compound or 'medium') then return end
      pb=run.bestLap
    end
    consider(previous)
    for _,run in ipairs(session.history) do consider(run) end
    summary.personalBest=pb
    summary.isPersonalBest=summary.bestLap<=pb+1e-6
  end
  -- History holds earlier runs; lastRun stays separate so the garage can say
  -- "versus previous" without comparing a run with itself.
  if type(previous)=='table' then table.insert(session.history,1,compactRun(previous)) end
  while #session.history>12 do table.remove(session.history) end
  session.lastRun=summary
  session:saveIntent()
end

function M.returnToGarage(token)
  local session=active(token)
  if not session or session.phase~='FINISHED' or session.returning then return end
  session.returnAutoAttempted=true
  session.returning=true
  session.returnWait=0
  session.error=nil
  local script=session.script
  session:broadcast()
  if script.returnToGarage then
    local ok, returned=pcall(script.returnToGarage,script)
    if ok and returned then return end
  end
  local mission=script.mission
  session.waiting=true
  session:broadcast()
  local ok, result = pcall(gameplay_missions_missionManager.startFromWithinMission,
    mission, deepcopy(mission.lastUserSettings or {}), false)
  if not ok or result == false then
    session.returning, session.waiting, session.returnWait = false, false, nil
    session.error = tostring(ok and 'Mission manager refused to return to the Garage' or result):match('^[^\n]+')
    session:broadcast()
    record('E', session.error)
    return false
  end
  return true
end

function M.retryRollout(token)
  local session=active(token)
  if not session or not session.blockers or session.phase~='STAGING_ROLLING' then return end
  session.error, session.blockers, session.rearmed, session.halted=nil,nil,false,nil
  local ok=pcall(session.stage,session)
  if not ok then session:rolloutFailed('Could not reset the grid') end
end

function M.retry(token)
  local session = active(token)
  if not session or not session.error or session.phase == 'STAGING_ROLLING' or session.phase == 'RACING' or session.retrying then return end
  session.retrying = true
  session.waiting = true
  session.error = nil
  session:broadcast()
  local mission = session.script.mission
  local ok, result = pcall(gameplay_missions_missionManager.startFromWithinMission,
    mission, deepcopy(mission.lastUserSettings or {}), false)
  if not ok or result == false then
    session.retrying, session.waiting = false, false
    session.error = tostring(ok and 'Mission manager refused to restart the session' or result):match('^[^\n]+')
    session:broadcast()
    record('E', session.error)
    return false
  end
  return true
end

function M.gearConfirmed(token, id)
  local session = active(token)
  if session then session:gearConfirmed(id) end
end

-- The vehicle VM cannot write the game log, so the battle layer sends one
-- short line here every few seconds while a car is racing: the mode it chose,
-- the car it is fighting, and the gate that held a pass back.
-- Planner cost, one line per car every 10 s. Only a build with the cost
-- measurement on sends it. The step count shows the planner's real rate, so
-- the 30 Hz gate can be checked against the wall clock.
function M.costProbe(id, count, meanMs, worstMs, window)
  log('I','GT3-Cost',string.format('car %s steps %s mean %.2f ms worst %.2f ms in %.1f s (%.0f/s)',
    tostring(id), tostring(count), tonumber(meanMs) or 0, tonumber(worstMs) or 0,
    tonumber(window) or 0, (tonumber(count) or 0) / math.max(.1, tonumber(window) or 0)))
end

function M.racecraftProbe(id, line)
  if line==nil then return end
  log('I','GT3-Racecraft','car '..tostring(id)..' '..tostring(line))
end

function M.gapProbe(runId,id,samples,anyMin,traffic)
  local session=active()
  if session then observe(session,'gaps',runId,id,samples,anyMin,traffic) end
end

-- The car reports a new touch from its battle layer. This is always on: the
-- health panel and the race gate read it with race diagnostics off. Both cars
-- in a pair report the same touch, so the pair is debounced here for 2 s.
local contactPairAt={}
function M.contactProbe(id, otherId, speedKph)
  id, otherId = tonumber(id), tonumber(otherId)
  if not id or not otherId or id==otherId then return end
  local now=os.clock()
  local key=id<otherId and (id..':'..otherId) or (otherId..':'..id)
  local last=contactPairAt[key]
  if last and now-last<2 then return end
  contactPairAt[key]=now
  speedKph=tonumber(speedKph) or 0
  log('I','GT3-Contact',string.format('car %d hit %d at %.0f km/h',id,otherId,speedKph))
  local session=active()
  local script=session and session.script
  if session then
    observe(session,'contact',id,otherId,speedKph)
    weekendCall(session,'contact',id,otherId)
    pitDirector.contact(session,id,otherId,speedKph)
  end
  if script and script.recordContact then script:recordContact(id,otherId,speedKph) end
end

-- The car calls this from its own Lua VM once the queued release has run.
function M.launchReleased(token, attempt)
  local session = active(token)
  if session then session:releaseConfirmed(attempt) end
end

function M.wheelsConfirmed(token,id,attempt)
  local session = active(token)
  if not session or not session.wheelsReady then return end
  -- The field is pushed while the session is still STAGING_ROLLING, so a
  -- correct report can arrive before the countdown phase. Accept either phase,
  -- but reject a report from an earlier grid attempt.
  attempt = tonumber(attempt)
  if attempt and session.rollAttempts and attempt ~= session.rollAttempts then return end
  session.wheelsReady[id] = true
end

function M.onVehicleSpawned(id)
  local session = active()
  if session then
    session:onVehicleSpawned(id)
    if id == session.script.playerVehicleId and session.reloadPending then session.reloadSeen = true end
  end
end

return M
