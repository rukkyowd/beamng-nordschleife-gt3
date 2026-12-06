-- Mission-local garage and rolling start. The flowgraph owns official results.
local surface = require('gt3/nativeSurface650')
local M = {}
local C = {}
C.__index = C

local fuelHistory
local fuelFile = "settings/gt3-scintilla-fuel.json"
local intentFile = "settings/gt3-session-intent.json"
local intentVersion = 1
local cameraModes = {pit=true, trackside=true, gantry=true, chase=true, drone=true, frame=true}
local driverModes = {ai=true, human=true}
local pace = 110 / 3.6
local countdownSeconds = 5
-- Clear the gantry on the wide approach, before the final Tiergarten bend.
local greenDistance = 190
local setupLimits = {
  fuel={1,120}, bias={50,68}, tc={0,10}, abs={0,12},
  frontPressure={18,36}, rearPressure={18,36}, wing={2,12}
}
local tuneKeys = {frontPressure='$tirepressure_F', rearPressure='$tirepressure_R', wing='$spoiler_angle_R'}
local hold = [[
  controller.setFreeze(1)
  for _, axis in ipairs({'steering','throttle','brake','parkingbrake'}) do
    input.setAllowedInputSource(axis,'ai',true)
  end
  input.event('parkingbrake',1,'FILTER_AI',nil,nil,nil,'ai')
]]
local release = [[
  controller.setFreeze(0)
  input.event('parkingbrake',0,'FILTER_AI',nil,nil,nil,'ai')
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
  local intent = {setup={}, camera='pit', driverMode='human', driverProfile=true}
  local raw = readJson(intentFile)
  if type(raw) ~= 'table' or raw.version ~= intentVersion then return intent end
  intent.setup = sanitiseSetup(raw.setup)
  if type(raw.gridSlot) == 'number' and raw.gridSlot >= 1 then
    intent.gridSlot = math.floor(raw.gridSlot)
  end
  if cameraModes[raw.camera] then intent.camera = raw.camera end
  if driverModes[raw.driverMode] then intent.driverMode = raw.driverMode end
  if type(raw.driverProfile)=='boolean' then intent.driverProfile=raw.driverProfile end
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
    driverMode='human', driverProfile=false, history={}}, C)
end

local function alignTimingCheckpoints(path)
  local ids = path.config.linearPathnodes
  local count = #ids
  if ids[count] == ids[1] then count = count-1 end
  local nodes = path.pathnodes.objects
  for index=1,count do
    local previous = nodes[ids[(index-2)%count+1]]
    local following = nodes[ids[index%count+1]]
    -- The authored normals point across the road. BeamNG treats them as the
    -- direction of the timing plane, which must face along the route.
    nodes[ids[index]]:setNormal(following.pos-previous.pos)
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
    alignTimingCheckpoints(path)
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
      field[#field+1] = {
        id=id, player=id == self.script.playerVehicleId, number=entry.carNumber,
        name=entry.driverName, speed=speed, state=speed>=15 and "moving" or speed>=2 and "slow" or "stopped",
      }
    end
  end
  local geared, total, minKmh, maxKmh = 0, #(self.ids or {}), nil, nil
  for _, car in ipairs(field) do
    if self.gearReady[car.id] then geared = geared + 1 end
    minKmh = minKmh and math.min(minKmh, car.speed) or car.speed
    maxKmh = maxKmh and math.max(maxKmh, car.speed) or car.speed
  end
  guihooks.trigger('GT3SessionFlow', {
    token=self.token, phase=self.phase, setup=self.setup, gridSize=self.ids and #self.ids,
    gridSlot=self.gridSlot, lights=self.lights or 0, green=self.green == true,
    countdown=self.phase=='ROLLING_COUNTDOWN' and self.stable and not self.formationLost
      and math.max(0,countdownSeconds-self.elapsed) or nil,
    countdownDuration=countdownSeconds, formationLost=self.formationLost==true,
    blockers=self.blockers, cameraRestore=self.drivingCamera, cameraDip=self.cameraDip == true,
    error=self.error, waiting=self.waiting == true, trackside=self.trackside == true,
    startCover=not self.error and not self.halted and ((self.waiting == true and not self.garageReload)
      or (self.phase == 'STAGING_ROLLING' and not self.prepared)),
    camera=self.camera or (self.trackside and 'trackside' or 'pit'),
    cameraAngle=self.cameraAngle or 1,
    ready=self.ready == true, edited=next(self.changes) ~= nil, field=field, baseSetup=self.baseSetup,
    pace=pace*3.6, distance=self.distanceToLine, followCar=self.followCar,
    fuelRate=fuelRate, fuelSamples=#fuelHistory,
    driverMode=(self.phase=='STAGING_ROLLING' or self.phase=='ROLLING_COUNTDOWN') and 'ai' or (self.driverMode or 'human'), driverChoice=self.driverMode or 'human',
    intent={gridSlot=self.gridSlot, camera=self.camera, driverMode=self.driverMode,
      driverProfile=self.driverProfile == true},
    lastRun=self.lastRun, history=self.history or {},
    staging={prepared=self.prepared == true, halted=self.halted == true, geared=geared,
      total=total, minKmh=minKmh, maxKmh=maxKmh},
  })
end

function C:park(player)
  local pit = scenetree.findObject('SpawnSphere_Pits')
  assert(pit, 'The level has no GP pit spawn point')
  spawn.safeTeleport(player, vec3(pit:getPosition()), quat(pit:getRotation()) * quat(0,0,1,0))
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
  self:broadcast()
  return true
end

function C:restoreBaseSetup()
  if not self.baseVars or not self.appliedVars then return end
  local player = be:getObjectByID(self.script.playerVehicleId)
  if not player then return end
  if pcall(core_vehicle_partmgmt.setConfigVars, deepcopy(self.baseVars), true) then
    self.appliedVars, self.setupDirty, self.spawnAge = nil, false, 0
  end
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
    self.phase, self.ready, self.error = 'GARAGE_WARMUP', false, nil
    self.camera, self.trackside = 'pit', false
    self.cameraMisses, self.cameraFault = 0, false
    self.halted, self.setupDirty, self.setupIdle = nil, nil, nil
    self.baseVars, self.appliedVars = nil, nil
  end
  if self.ids or self.error then return end
  local script = self.script
  script:updateVehicleIds(transData)
  local playerId = script.playerVehicleId
  local player = playerId and be:getObjectByID(playerId)
  if not player then return end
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
    assert(not script.soloSession or #ids == 1, 'Solo session received an unexpected opponent')
    self.ids = ids
    self.gridSlot = math.ceil(#self.ids/2)
    -- The remembered garage state wins over the stock slot and camera.
    self.intent = M.readIntent()
    if self.intent.gridSlot then
      self.gridSlot = math.max(1, math.min(#self.ids, self.intent.gridSlot))
    end
    self.driverMode = self.intent.driverMode or 'human'
    self.driverProfile = self.intent.driverProfile == true
    self.lastRun = self.intent.lastRun
    self.history = self.intent.history or {}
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
    self.formationStation = (start.s - 400) % model.lengthM
    self.warmupGrid={}
    for _, id in ipairs(self.ids) do
      local car=id~=playerId and be:getObjectByID(id)
      if car and car.getPosition and car.getDirectionVectorUp then
        self.warmupGrid[#self.warmupGrid+1]={id=id,pos=car:getPosition(),rot=quatFromDir(car:getDirectionVector(),car:getDirectionVectorUp())}
      end
    end
    self:park(player)
    self:readSetup(player)
    for key, value in pairs(M.intentChanges(self.setup, self.intent)) do
      self.changes[key] = value
    end
    if next(self.changes) then self:readSetup(player) end
    script:launchRaceChecked(transData, 'warmup')
    self.ready = true
    pcall(setCameraMode, self, self.intent.camera or 'pit')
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

function C:selectGrid(gridSlot)
  if not self.ready or self.phase ~= 'GARAGE_WARMUP' or self.waiting then return end
  if type(gridSlot) == 'number' and gridSlot >= 1 and gridSlot <= #self.ids then
    self.gridSlot = math.floor(gridSlot)
    self:saveIntent()
  end
end

function C:requestStart(gridSlot)
  if self.phase ~= 'GARAGE_WARMUP' or not self.ready or self.waiting then return false end
  self:selectGrid(gridSlot)
  self.drivingCamera = core_camera.getActiveCamName and core_camera.getActiveCamName(0) or 'orbit'
  if self.camera ~= 'pit' or self.drivingCamera == 'free' or self.drivingCamera == 'chaseDrone' then self.drivingCamera = 'orbit' end
  -- The garage pit box parks the free camera on a three-quarter; once the
  -- start is requested the view has to go back to the driving camera, or the
  -- whole staging phase would still be looking at the empty box.
  if self.garagePit then
    self.garagePit = nil
    pcall(core_camera.setByName, 0, self.drivingCamera, false)
  end
  self.rearmed, self.blockers, self.cameraDip, self.halted = false, nil, false, nil
  self.error = nil
  self.waiting = true
  self.requestAge = 0
  self.applied = false
  if simTimeAuthority and simTimeAuthority.getPause() then simTimeAuthority.pause(false) end
  self:broadcast()
  return true
end

function C:onVehicleSpawned(id)
  if id ~= self.script.playerVehicleId or self.phase ~= 'GARAGE_WARMUP' then return end
  self.spawnAge = 0
  local player = be:getObjectByID(id)
  if player then player:queueLuaCommand(hold) end
end

function C:gearConfirmed(id, gear)
  if self.phase == 'STAGING_ROLLING' and gear == 3 then self.gearReady[id] = true end
end

function C:stage()
  local script = self.script
  local playerId = script.playerVehicleId
  local opponents = {}
  for _, id in ipairs(self.ids) do
    if id ~= playerId then opponents[#opponents+1] = id end
  end
  table.insert(opponents,self.gridSlot,playerId)
  local slots = {}
  self.startOrder = {}
  for index, id in ipairs(opponents) do
    -- The grid is the only place a car's starting position exists; the
    -- finishing classification reads it back from here.
    self.startOrder[id] = index
    local car = assert(be:getObjectByID(id),'A grid participant is missing')
    local lane = index % 2 == 1 and -2.2 or 2.2
    local station = self.formationStation - math.floor((index-1)/2)*14 - ((index-1)%2)*3
    local frame = surface.sampleAtStation(station)
    local center, lateral = vec3(frame.center), vec3(frame.left)
    local point = center + lateral*lane
    local halfWidth = car:getInitialWidth()*.5
    local roadOffset = (point-center):dot(vec3(frame.left))
    assert(not frame.junction and math.min(frame.roadHigh-roadOffset,roadOffset-frame.roadLow)>halfWidth+.15,
      'The surveyed grid slot has insufficient road clearance')
    local before, after = surface.sampleAtStation(station-4), surface.sampleAtStation(station+4)
    local dir = (vec3(after.center)-vec3(before.center)):normalized()
    local up = vec3(frame.up)
    slots[index] = {id=id, car=car, point=point, lane=lane, dir=dir, up=up,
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
  self.slots = slots
  self.phase = 'STAGING_ROLLING'
  self.rollingVisible, self.cameraDip, self.revealCamera = false, false, false
  self.prepared, self.settledFor, self.distanceToLine, self.stable = false, 0, nil, false
  self.rollingElapsed, self.unsettledFor, self.formationLost = 0, 0, false
  self.wheelsReady, self.lights = {}, 0
  self.elapsed = 0
  self.gearReady = {}
  self.waiting = false
  self.pendingCamera, self.garageReload, self.reloadWait = nil, nil, nil
  self.reloadSeatLogged = nil
  script.playerStartIndex = self.gridSlot
  script:updateVehicleIds()
  for _, slot in ipairs(slots) do
    slot.car:queueLuaCommand(hold)
    local pos = slot.point + slot.up*.25
    local rot = quatFromDir(slot.dir, slot.up)
    map.safeTeleport(slot.id,pos.x,pos.y,pos.z,rot.x,rot.y,rot.z,rot.w,true,nil,false,true,true)
    -- safeTeleport queues a vehicle reset. Configure the driver only after it.
  end
  self:broadcast()
end

function C:armFormationSlot(slot)
    local command = hold..string.format([[
      local main=controller.mainController
      if main.getGearboxMode and gt3PreviousGearboxMode == nil then gt3PreviousGearboxMode=main.getGearboxMode() end
      if ai.setGt3SessionPace and ai.setGt3SessionPace('formation', %.8f, %.2f, %s, %d) then
        controller.mainController.setGearboxMode('realistic')
      end
    ]],pace,slot.lane,tostring(slot.leader),self.token)
    -- A launch spread over frames keeps one packet per car; the hold and pace
    -- command rides at the end of it, after that car's AI path.
    if self.script.queueLaunchCommand and self.script:queueLaunchCommand(slot.id, command) then return end
    slot.car:queueLuaCommand(command)
end

function C:prepareRolling()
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
    if human then
      slot.car:queueLuaCommand(stopPace..'if ai then ai.setMode("disabled") end; '..
        'if gt3PreviousGearboxMode then controller.mainController.setGearboxMode(gt3PreviousGearboxMode) end; '..release..unlock)
    else
      local startRace = string.format('if ai and ai.setGt3SessionPace then ai.setGt3SessionPace(nil, %.2f) end; ', .75+index*.25)
      slot.car:queueLuaCommand(startRace..release..'controller.mainController.setGearboxMode("arcade")')
    end
  end
  local radio = extensions.gt3CrewChief
  if radio and radio.onRollingCountdown then radio.onRollingCountdown(0) end
  self.script:startRollingTiming()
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

-- Where the free camera is right now, so a mode switch flies from the live
-- view instead of cutting. This build answers with no argument; a camera id
-- raises, so the no-argument call is the documented one. Builds without the
-- reader keep the hard cut.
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
    position = target-heading*6.5+side*4+vec3(0,0,2.2)
    focus, aim = target+vec3(0,0,1), target+vec3(0,0,1)
  end
  if not position then
    position = target-heading*11+side*3+vec3(0,0,6)
    if self.camera == "chase" then
      -- Pull back with speed so a fast car does not fill the frame.
      position = target-heading*math.min(14,8+(speed or 0)*.12)+vec3(0,0,3)
    elseif showcase then
      -- Four authored angles for the garage showcase. The angle is chosen from
      -- the rail and arrives as `cameraAngle` in the payload.
      local angle = self.cameraAngle or 1
      if angle == 2 then
        position = target-heading*4.5+side*3.4+vec3(0,0,1.35)   -- rear three-quarter
      elseif angle == 3 then
        position = target-heading*6.2+side*.5+vec3(0,0,1.55)    -- rear wing
      elseif angle == 4 then
        position = target+heading*2.6+side*2.2+vec3(0,0,.7)     -- front wheel
      else
        position = target+heading*4.5+side*3.4+vec3(0,0,1.35)   -- front three-quarter
      end
    end
  end
  position = ease(self.cameraPosition, position, dt, self.camera == 'chase' and chaseEaseRate or cameraEaseRate)
  -- Easing the aim as well as the position keeps a pan smooth between the 4 Hz
  -- payload frames instead of stepping the view four times a second.
  aim = ease(self.cameraAim, aim, dt, cameraAimRate)
  local ok, obstruction = pcall(castRay,focus,position,true,false)
  if ok and obstruction and obstruction.pt then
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
      self.blockers[#self.blockers+1] = {id=slot.id,slot=index,number=card.carNumber,reason=reason}
    end
    slot.car:queueLuaCommand('if ai then ai.setMode("disabled") end; '..hold)
  end
  self.phase, self.error, self.gearReady = 'STAGING_ROLLING', nil, {}
  self.halted = true
  self:broadcast()
end

function C:update(dt,dtReal)
  local uiDt = dtReal or dt
  -- A dropped frame is a wall gap the simulated clock does not follow: the
  -- countdown is timed on dt, so a stretch of 3 fps stretches the lamps with it.
  -- Name the phase here so a stall in the start sequence can be found in the log.
  self.slowAge = (self.slowAge or 0) + uiDt
  if uiDt > .25 and self.slowAge >= .5 then
    self.slowAge = 0
    record('W', string.format('slow frame %.2fs (sim %.3fs) in %s', uiDt, dt, tostring(self.phase)))
  end
  if self.phase ~= 'FINISHED' then self.elapsed = self.elapsed + dt end
  self.publishAge = (self.publishAge or 0) + uiDt
  if self.publishAge >= .25 then self.publishAge=0; self:broadcast() end
  if self.phase == 'FINISHED' then
    self.finishWait=(self.finishWait or 0)+uiDt
    if self.finishWait>=12 then M.returnToGarage(self.token) end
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
    if self.spawnAge >= .3 then self:readSetup(player) end
    if not self.waiting then
      if self.setupDirty then
        self.setupIdle = (self.setupIdle or 0) + dt
        if self.setupIdle >= 1 and self.spawnAge >= .5 then self:applySetupReload() end
      end
      return
    end
    self.requestAge = self.requestAge + dt
    -- Give the HUD time to cover the view before a reload or teleport.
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
  elseif self.phase == 'STAGING_ROLLING' then
    if self.error or self.halted then return end
    if self.elapsed < .35 then return end
    if not self.prepared then
      local ok, err = pcall(self.prepareRolling,self)
      if not ok then
        record('E',tostring(err))
        self:rolloutFailed('Grid placement or formation control failed')
        return
      end
    end
    local allReady = true
    for _, id in ipairs(self.ids) do allReady = allReady and self.gearReady[id] == true end
    if allReady then
      -- The launch goes out one car per frame, so the countdown frame does not
      -- boot six AI stacks at once. The pack cannot go until the last car has
      -- its path and its formation hold.
      if self.script.launchPackets and #self.script.launchPackets > 0 then return end
      for _, slot in ipairs(self.slots) do
        local velocity = slot.dir*pace
        slot.car:applyClusterVelocityScaleAdd(slot.car:getRefNodeId(),0,velocity.x,velocity.y,velocity.z)
        if slot.id == self.script.playerVehicleId then
          slot.car:queueLuaCommand('local aids=controller.getController("gt3DriverAids"); if aids then aids.applyGarageSetup('..serialize(self.changes)..') end')
        end
        slot.car:queueLuaCommand(release)
      end
      self.rollingVisible = true
      self.phase = 'ROLLING_COUNTDOWN'
      self.elapsed = 0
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
    elseif self.elapsed > 5 and not self.error then
      self:rolloutFailed('Third gear was not confirmed',function(slot) return not self.gearReady[slot.id] end,true)
    end
  elseif self.phase == 'ROLLING_COUNTDOWN' then
    self.rollingElapsed=(self.rollingElapsed or 0)+dt
    self:updateDistance()
    if self.revealCamera then self:updateTrackside(dt) end
    local function outOfFormation(slot)
      local kmh=slot.car:getVelocity():length()*3.6
      return not self.wheelsReady[slot.id] or kmh<95 or kmh>122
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
      local atCountdown = self.distanceToLine and self.distanceToLine <= pace*countdownSeconds+greenDistance
      if self.settledFor < 1.5 or not atCountdown then
        if self.rollingElapsed>=13 or (self.formationLost and self.distanceToLine and self.distanceToLine<greenDistance+pace*countdownSeconds-20) then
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

function C:finish()
  self.phase = 'FINISHED'
  self.finishWait = 0
  self.green = false
  self:broadcast()
end

function C:stop()
  if self.revealCamera or self.garagePit or (self.camera and self.camera ~= 'pit') then
    pcall(function() if commands and commands.setGameCamera then commands.setGameCamera() end end)
    pcall(core_camera.setByName,0,'orbit',false)
  end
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
      car:queueLuaCommand('if ai and ai.setGt3SessionPace then ai.setGt3SessionPace(); ai.setMode("disabled") end; '..unlock..release)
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

function M.publishState()
  local session = active()
  if session then session:broadcast() end
end

function M.changeSetup(token, key, value)
  local session = active(token)
  if session then session:changeSetup(key,value) end
end

function M.startRace(token, slot)
  local session = active(token)
  if session then session:requestStart(slot) end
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
  if mode ~= 'trackside' and mode ~= 'drone' and mode ~= 'gantry'
    and mode ~= 'chase' and mode ~= 'frame' then mode = 'pit' end
  session.camera = mode
  session.garagePit = nil
  session.trackside = mode == 'trackside' or mode == 'chase'
  -- Fly from the live view into the new shot; the hard cut is the fallback
  -- when the build does not expose the free camera pose.
  session.cameraPosition = liveCameraPosition()
  session.cameraSeed = session.cameraPosition ~= nil
  session.cameraAim, session.cameraFocus = nil, nil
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
  elseif mode == 'frame' then
    -- The showcase camera. One fixed angle for now; the angle set and its
    -- control arrive with the framing task. It must still be a real shot:
    -- a whitelisted mode that silently stays on the orbit camera is worse
    -- than no mode at all.
    switchFreeCamera()
    session:updateTrackside(0)
    record('I','camera frame')
  else
    if session.phase == 'GARAGE_WARMUP' and session.ready then
      -- The stock orbit always centres the car, which parks it under the
      -- garage card. The pit box therefore uses the same front three-quarter
      -- pose the showcase camera already proves. The start handover still
      -- reads a 'free' active camera and falls back to orbit.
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
  if (session.camera or 'pit') == mode and not session.cameraFault then return true end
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
  local used=previous.liters-liters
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

local historyKeys = {'track','driver','bestLap','fuelUsed'}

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
  -- A personal best is a human lap at this track. AI runs are recorded and
  -- compared, but they can never set the number the garage calls your best.
  if summary.bestLap and summary.driver=='human' then
    local pb=summary.bestLap
    local function consider(run)
      if type(run)~='table' or run.driver~='human' or not run.bestLap or run.bestLap>=pb then return end
      if run.track and run.track~=summary.track then return end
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
  session.returning=true
  local script=session.script
  if script.returnToGarage then
    local ok, returned=pcall(script.returnToGarage,script)
    if ok and returned then return end
  end
  local mission=script.mission
  gameplay_missions_missionManager.startFromWithinMission(mission,deepcopy(mission.lastUserSettings or {}),false)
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
  local mission = session.script.mission
  gameplay_missions_missionManager.startFromWithinMission(mission,deepcopy(mission.lastUserSettings or {}),false)
end

function M.gearConfirmed(token, id, gear)
  local session = active(token)
  if session then session:gearConfirmed(id,gear) end
end

function M.wheelsConfirmed(token,id)
  local session = active(token)
  if session and session.phase == 'ROLLING_COUNTDOWN' then session.wheelsReady[id] = true end
end

function M.onVehicleSpawned(id)
  local session = active()
  if session then
    session:onVehicleSpawned(id)
    if id == session.script.playerVehicleId and session.reloadPending then session.reloadSeen = true end
  end
end

return M
