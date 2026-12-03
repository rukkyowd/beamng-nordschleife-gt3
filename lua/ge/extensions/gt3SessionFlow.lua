-- Mission-local garage and rolling start. The flowgraph owns official results.
local surface = require('gt3/nativeSurface650')
local M = {}
local C = {}
C.__index = C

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

-- Bounded in-memory log so a bug report can carry what just happened without
-- grepping the whole beamng.log.
local function record(level, message)
  recentLog[#recentLog+1] = string.format('[%.2f] %s', os.clock(), tostring(message))
  if #recentLog > 200 then table.remove(recentLog,1) end
  log(level,'GT3-Session',message)
end

local function switchFreeCamera()
  if commands and commands.setFreeCamera and pcall(commands.setFreeCamera) then return true end
  return pcall(core_camera.setByName,0,'free',false)
end

function M.new(missionScript)
  nextSession = nextSession + 1
  return setmetatable({script=missionScript, token=nextSession, phase='GARAGE_WARMUP',
    changes={}, elapsed=0, gearReady={}, wheelsReady={}, camera='pit', cameraMisses=0}, C)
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
  local graphs = self.script.mission.mgr.graphs
  local nodes = {}
  for _, graph in pairs(graphs) do
    if graph.name == 'Start Screen' then nodes.start = graph.nodes[7107795] end
    if graph.name == 'Countdown' then nodes.countdown = graph.nodes[29] end
    if graph.name == 'Race' then
      nodes.race = graph.nodes[237]
      nodes.ai = graph.nodes[78]
    end
  end
  assert(nodes.start and nodes.start.startFromUi and nodes.countdown and
    nodes.race and nodes.race.pinInLocal.rolling and nodes.ai, 'Unsupported aiRace flowgraph')
  self.graphWork = {}
  local function wrap(node, key, wrapper)
    self.graphWork[#self.graphWork+1] = {node, key, rawget(node,key)}
    local original = node[key]
    node[key] = function(n, ...)
      return wrapper(n, original, ...)
    end
  end
  wrap(nodes.start, 'work', function(node)
    if node.pinIn.reset.value then node:onNodeReset() end
    local flow = node.pinIn.flow.value
    if flow and not node.done then node:startFromUi() end
    node.pinOut.build.value = false
    node.pinOut.flow.value = flow and node.done
  end)
  wrap(nodes.countdown, 'work', function(node)
    local flow = node.pinIn.flow.value
    node.pinOut.flow.value = flow
    node.pinOut.finished.value = flow
    node.pinOut.ongoing.value = false
  end)
  wrap(nodes.race, 'work', function(node, original, ...)
    if self.phase ~= 'RACING' then
      if node.pinIn.reset.value then node.started = false end
      node.pinOut.active.value = false
      node.pinOut.flow.value = false
      node.pinOut.complete.value = false
      node.pinOut.raceData.value = nil
      return
    end
    if not node.started or node.pinIn.reset.value then
      local path = node.pinIn.pathData.value
      if not path then return end
      alignTimingCheckpoints(path)
      local rolling, automatic = rawget(node.pinIn,'rolling'), rawget(node.pinIn,'autoStartAI')
      rawset(node.pinIn,'rolling',{value=true})
      rawset(node.pinIn,'autoStartAI',{value=false})
      local ok, err = pcall(original,node,...)
      rawset(node.pinIn,'rolling',rolling)
      rawset(node.pinIn,'autoStartAI',automatic)
      if not ok then error(err,0) end
      return
    end
    return original(node, ...)
  end)
  -- The mission governor already configures opponents for their assigned roles.
  wrap(nodes.ai, 'workOnce', function() end)
end

function C:broadcast()
  local field = {}
  local roster = self.script.vehicleRosterMap or {}
  for _, id in ipairs(self.ids or {}) do
    local car = be:getObjectByID(id)
    if car then
      local entry = roster[id] or {}
      field[#field+1] = {
        id=id, player=id == self.script.playerVehicleId, number=entry.carNumber,
        name=entry.driverName, speed=math.floor(car:getVelocity():length()*3.6+.5),
      }
    end
  end
  guihooks.trigger('GT3SessionFlow', {
    token=self.token, phase=self.phase, setup=self.setup, gridSize=self.ids and #self.ids,
    gridSlot=self.gridSlot, lights=self.lights or 0, green=self.green == true,
    error=self.error, waiting=self.waiting == true, trackside=self.trackside == true,
    camera=self.camera or (self.trackside and 'trackside' or 'pit'),
    ready=self.ready == true, edited=next(self.changes) ~= nil, field=field,
    pace=pace*3.6, distance=self.distanceToLine,
  })
end

function C:park(player)
  local pit = scenetree.findObject('SpawnSphere_Pits')
  assert(pit, 'The level has no GP pit spawn point')
  spawn.safeTeleport(player, vec3(pit:getPosition()), quat(pit:getRotation()) * quat(0,0,1,0))
  player:queueLuaCommand(hold..'electrics.setIgnitionLevel(2)')
  core_camera.setByName(0,'orbit',false)
end

function C:readSetup(player)
  local data = core_vehicle_manager.getVehicleData(player:getID())
  if not data or not data.config then return end
  local vars = data.config.vars or {}
  self.setup = {
    fuel=(vars['$fuel_L'] or 20)+(vars['$fuel_R'] or 20),
    bias=math.floor((vars['$brakebias'] or .58)*100+.5),
    tc=vars['$tc_speeddiff'] or 7, abs=vars['$abs_slipratiotarget'] or 6,
    frontPressure=vars[tuneKeys.frontPressure] or 29, rearPressure=vars[tuneKeys.rearPressure] or 29,
    wing=vars[tuneKeys.wing] or 8,
  }
  for key, value in pairs(self.changes) do self.setup[key] = value end
end

function C:enter(transData)
  self.enterRequested = true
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
  end
  if self.ids or self.error then return end
  local script = self.script
  script:updateVehicleIds(transData)
  local playerId = script.playerVehicleId
  local player = playerId and be:getObjectByID(playerId)
  if not player or not script.aiVehIds or #script.aiVehIds == 0 then return end
  if not script.cachedNodes or #script.cachedNodes == 0 then
    -- A restart clears the cached route before the warm-up is re-entered.
    if script.loadNodes then script:loadNodes() end
  end
  if not script.cachedNodes or #script.cachedNodes == 0 then
    self.error = 'The mission route is not loaded. Restart the session.'
    return
  end
  local ok, err = xpcall(function()
    self.ids = {playerId}
    local added = {[playerId]=true}
    for _, id in ipairs(script.aiVehIds) do
      if not added[id] then
        self.ids[#self.ids+1] = id
        added[id] = true
      end
    end
    self.gridSlot = math.ceil(#self.ids/2)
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
    self:park(player)
    self:readSetup(player)
    script:launchRaceChecked(transData, 'warmup')
    self.ready = true
  end, debug.traceback)
  if not ok then
    self.error = tostring(err):match('^[^\n]+')
    record('E',err)
  end
  self:broadcast()
end

function C:changeSetup(key, value)
  local range = setupLimits[key]
  if not self.ready or self.phase ~= 'GARAGE_WARMUP' or self.waiting or not range
    or type(value) ~= 'number' or value ~= value or value < range[1] or value > range[2] then return false end
  self.changes[key] = math.floor(value+.5)
  self.setup[key] = self.changes[key]
  return true
end

function C:selectGrid(gridSlot)
  if not self.ready or self.phase ~= 'GARAGE_WARMUP' or self.waiting then return end
  if type(gridSlot) == 'number' and gridSlot >= 1 and gridSlot <= #self.ids then
    self.gridSlot = math.floor(gridSlot)
  end
end

function C:requestStart(gridSlot)
  if self.phase ~= 'GARAGE_WARMUP' or not self.ready or self.waiting then return false end
  self:selectGrid(gridSlot)
  self.error = nil
  self.waiting = true
  self.requestAge = 0
  self.applied = false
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
  for index, id in ipairs(opponents) do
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
  if self.trackside then
    commands.setGameCamera()
    core_camera.setByName(0,'orbit',false)
    self.trackside = false
  end
  self.slots = slots
  self.phase = 'STAGING_ROLLING'
  self.elapsed = 0
  self.gearReady = {}
  self.waiting = false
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

function C:prepareRolling()
  for _, slot in ipairs(self.slots) do
    local position, forward = slot.car:getPosition(), slot.car:getDirectionVector()
    assert((position-slot.point):length() < 5 and forward:dot(slot.dir) > .95,
      'A car could not be placed at its surveyed grid slot')
  end
  self.script:launchRaceChecked(nil, 'formation', self.slots)
  for _, slot in ipairs(self.slots) do
    slot.car:queueLuaCommand(hold..string.format([[
      if ai.setGt3SessionPace and ai.setGt3SessionPace('formation', %.8f, %.2f, %s, %d) then
        controller.mainController.setGearboxMode('realistic')
      end
    ]],pace,slot.lane,tostring(slot.leader),self.token))
  end
  self.prepared = true
end

function C:greenFlag()
  self.phase = 'RACING'
  self.green = true
  self.elapsed = 0
  self.lights = 0
  for _, slot in ipairs(self.slots) do
    slot.car:queueLuaCommand('if ai and ai.setGt3SessionPace then ai.setGt3SessionPace() end')
    if slot.id == self.script.playerVehicleId then
      slot.car:queueLuaCommand('if ai then ai.setMode("disabled") end; '..unlock..release)
      local radio = extensions.gt3CrewChief
      if radio and radio.onRollingCountdown then radio.onRollingCountdown(0) end
    else
      slot.car:queueLuaCommand(unlock..'controller.mainController.setGearboxMode("arcade")')
    end
  end
  self.script:startRollingTiming()
  self:broadcast()
end

function C:updateTrackside(dt)
  if not self.trackside then return end
  local playerId = self.script.playerVehicleId
  local car = self.cameraCar and be:getObjectByID(self.cameraCar)
  local speed = car and car:getVelocity():length() or 0
  if speed < 3 then
    local best = 0
    for _, id in ipairs(self.ids or {}) do
      if id ~= playerId then
        local other = be:getObjectByID(id)
        local otherSpeed = other and other:getVelocity():length()
        if otherSpeed and otherSpeed > best then car, self.cameraCar, best = other, id, otherSpeed end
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
  local position = target-heading*11+side*3+vec3(0,0,6)
  local blend = math.min(1,dt*5)
  position = self.cameraPosition and (self.cameraPosition+(position-self.cameraPosition)*blend) or position
  local focus = target+vec3(0,0,1.7)
  local ok, obstruction = pcall(castRay,focus,position,true,false)
  if ok and obstruction and obstruction.pt then
    position = obstruction.pt+(focus-obstruction.pt):normalized()*.4
  end
  self.cameraPosition = position
  local rotation = quatFromDir((target+heading*7-position):normalized(),vec3(0,0,1))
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

function C:update(dt)
  if self.phase == 'FINISHED' then return end
  self.elapsed = self.elapsed + dt
  self.spawnAge = (self.spawnAge or 1) + dt
  self.publishAge = (self.publishAge or 0) + dt
  if self.publishAge >= .25 then self.publishAge=0; self:broadcast() end
  if self.phase == 'GARAGE_WARMUP' then
    if not self.ready then
      if self.enterRequested then self:enter() end
      return
    end
    local player = be:getObjectByID(self.script.playerVehicleId)
    if not player then return end
    self:updateTrackside(dt)
    if self.spawnAge >= .3 then self:readSetup(player) end
    if not self.waiting then return end
    self.requestAge = self.requestAge + dt
    if self.reloadPending and self.spawnAge < .3 then return end
    if self.reloadPending then
      if not self.reloadSeen and self.requestAge < 5 then return end
      self.reloadPending = false
      if not self.reloadSeen then
        self.waiting = false
        self.error = 'Tuning reload timed out. Check the setup and try again.'
        return
      end
    end
    if self.spawnAge < .3 then return end
    if not self.applied then
      local vars = {}
      for key,var in pairs(tuneKeys) do vars[var] = self.changes[key] end
      self.applied = true
      if next(vars) then
        local data = core_vehicle_manager.getVehicleData(player:getID())
        local merged = deepcopy(data and data.config and data.config.vars or {})
        for key, value in pairs(vars) do merged[key] = value end
        self.reloadPending = true
        self.reloadSeen = false
        self.requestAge = 0
        core_vehicle_partmgmt.setConfigVars(merged, true)
        return
      end
    end
    local ok, err = pcall(self.stage,self)
    if not ok then
      self.waiting = false
      self.error = tostring(err)
      record('E',self.error)
    end
  elseif self.phase == 'STAGING_ROLLING' then
    if self.elapsed < .35 then return end
    if not self.prepared then
      local ok, err = pcall(self.prepareRolling,self)
      if not ok then
        self.error = tostring(err)
        self.prepared = true
        record('E',self.error)
      end
    end
    local allReady = true
    for _, id in ipairs(self.ids) do allReady = allReady and self.gearReady[id] == true end
    if allReady then
      for _, slot in ipairs(self.slots) do
        local velocity = slot.dir*pace
        slot.car:applyClusterVelocityScaleAdd(slot.car:getRefNodeId(),0,velocity.x,velocity.y,velocity.z)
        if slot.id == self.script.playerVehicleId then
          slot.car:queueLuaCommand('local aids=controller.getController("gt3DriverAids"); if aids then aids.applyGarageSetup('..serialize(self.changes)..') end')
        end
        slot.car:queueLuaCommand(release)
      end
      self.phase = 'ROLLING_COUNTDOWN'
      self.elapsed = 0
      local radio = extensions.gt3CrewChief
      if radio and radio.onRollingCountdown then radio.onRollingCountdown(nil) end
      self:broadcast()
    elseif self.elapsed > 5 and not self.error then
      self.error = 'A car did not confirm formation control and third gear. Restart the session.'
      record('E',self.error)
      self:broadcast()
    end
  elseif self.phase == 'ROLLING_COUNTDOWN' then
    self:updateDistance()
    if not self.stable then
      local stable = true
      for _, slot in ipairs(self.slots) do
        local kmh = slot.car:getVelocity():length()*3.6
        if not self.wheelsReady[slot.id] or kmh < 95 or kmh > 122 then stable = false; break end
      end
      self.settledFor = stable and (self.settledFor or 0)+dt or 0
      local atCountdown = self.distanceToLine and self.distanceToLine <= pace*countdownSeconds+greenDistance
      if self.settledFor < 1.5 or not atCountdown then
        if self.elapsed >= 12 then
          self.error = 'The field did not settle at formation speed. Restart the session.'
          self.phase = 'STAGING_ROLLING'
          self.gearReady = {}
          for _, slot in ipairs(self.slots) do slot.car:queueLuaCommand('ai.setMode("disabled"); '..hold) end
          self:broadcast()
        end
        return
      end
      self.stable = true
      self.elapsed = 0
    end
    local lights = math.min(countdownSeconds, math.floor(self.elapsed)+1)
    if self.elapsed >= countdownSeconds then
      self:greenFlag()
    elseif lights > (self.lights or 0) then
      self.lights = lights
      local radio = extensions.gt3CrewChief
      if radio and radio.onRollingCountdown then radio.onRollingCountdown(6-lights) end
      self:broadcast()
    end
  elseif self.phase == 'RACING' and self.green and self.elapsed >= 1.5 then
    self.green = false
    self:broadcast()
  end
end

function C:finish()
  self.phase = 'FINISHED'
  self.green = false
  self:broadcast()
end

function C:stop()
  if self.trackside or self.camera == 'drone' then
    pcall(function() if commands and commands.setGameCamera then commands.setGameCamera() end end)
    pcall(core_camera.setByName,0,'orbit',false)
  end
  self.trackside, self.camera = false, 'pit'
  if self.graphWork then
    for _, wrapper in ipairs(self.graphWork) do wrapper[1][wrapper[2]] = wrapper[3] end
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

function M.resetSetup(token)
  local session = active(token)
  if not session or not session.ready or session.phase ~= 'GARAGE_WARMUP' or session.waiting then return end
  session.changes = {}
  local car = be:getObjectByID(session.script.playerVehicleId)
  if car then session:readSetup(car) end
  session:broadcast()
end

local function setCameraMode(session, mode)
  if mode ~= 'trackside' and mode ~= 'drone' then mode = 'pit' end
  session.camera = mode
  session.trackside = mode == 'trackside'
  session.cameraPosition = nil
  session.cameraMisses, session.cameraFault = 0, false
  if mode == 'trackside' then
    switchFreeCamera()
    session:updateTrackside(0)
    record('I','camera trackside')
  elseif mode == 'drone' then
    -- The external fpv_cam_drone mod registers the chaseDrone camera mode.
    pcall(function() if commands and commands.setGameCamera then commands.setGameCamera() end end)
    local ok = pcall(core_camera.setByName,0,'chaseDrone',false)
    record(ok and 'I' or 'E', ok and 'camera drone (FPV Cam)' or 'camera drone unavailable')
  else
    pcall(function() if commands and commands.setGameCamera then commands.setGameCamera() end end)
    pcall(core_camera.setByName,0,'orbit',false)
    record('I','camera pit box')
  end
  session:broadcast()
end

local function setTrackside(session, enabled)
  setCameraMode(session, enabled and 'trackside' or 'pit')
end

function M.openTuning(token)
  local session = active(token)
  if not session or not session.ready or session.phase ~= 'GARAGE_WARMUP' or session.waiting then return end
  if session.trackside then setTrackside(session,false) end
  -- ui_router owns the native tuning page; never let a missing router turn
  -- the garage button into a silent no-op.
  local router = extensions.ui_router
  if router and router.navigate then
    for _, route in ipairs({'menu.vehicleconfig.tuning','menu.vehicleconfig'}) do
      if pcall(router.navigate,route) then
        log('I','GT3-Session','native tuning -> '..route)
        return
      end
    end
  end
  if ui_message then ui_message('Open the tuning menu from the vehicle config app.',6,'gt3') end
end

function M.setCamera(token, mode)
  local session = active(token)
  if not session or not session.ready or session.phase ~= 'GARAGE_WARMUP' or session.waiting then return end
  if type(mode) == 'boolean' then mode = mode and 'trackside' or 'pit' end
  if type(mode) ~= 'string' then return end
  if (session.camera or 'pit') == mode and not session.cameraFault then return end
  setCameraMode(session, mode)
end

-- Dump the recent session ring buffer for a bug report.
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

function M.retry(token)
  local session = active(token)
  if not session or not session.error or session.phase == 'RACING' or session.retrying then return end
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
