-- GE-only race instrumentation. Keep engine objects and scratch arrays out of JSON.
local racecraft = require('gt3/nativeRacecraft')
local M = {buildTag='gt3-20261218-19'}
local latest = 'settings/gt3-overhaul-last-run.json'
local serial = 0

local function note(level, r, reason, value)
  log(level,'GT3-Perf',string.format('car=%s t=%.3f run=%s build=%s value=%s reason=%s',
    tostring(r.data.playerId), r.age, r.data.runId, r.data.buildTag, tostring(value), reason))
end

local function save(r)
  -- A fresh archive name per request. Never read or amend someone else's result.
  for _,path in ipairs({r.data.archive, latest}) do
    local ok, saved = pcall(jsonWriteFile, path, r.data, true, nil, true)
    if not ok or not saved then
      note('E', r, 'write_failed', path..' '..tostring(saved))
    else
      note('I', r, r.data.status, path)
    end
  end
end

local function finite(v)
  return type(v)=='number' and v==v and math.abs(v)<math.huge
end

local function median(values)
  local n = #values
  if n==0 then return nil end
  table.sort(values)
  return (values[math.ceil(n/2)] + values[math.floor(n/2)+1]) / 2
end

local function focus()
  if Engine and Engine.isProgramFocused then
    local ok, value = pcall(Engine.isProgramFocused)
    if ok and type(value)=='boolean' then return value and 'yes' or 'no' end
  end
  return 'unknown'
end

local function combined(a,b)
  if a=='no' or b=='no' then return 'no' end
  if a=='unknown' or b=='unknown' then return 'unknown' end
  return 'yes'
end

-- Same millisecond buckets as BeamNG's telemetry/performanceSpatialSnapshot.
-- Include limiter wait. The four memory totals are not durations.
local memory = {physAvailable=true, physUsed=true, virtUsed=true, virtAvailable=true}
local function sampleFrame(r, dt)
  local p = r.data.frames
  local sample = {t=r.racingAge, focused=r.windowFocus, dtMs=dt*1000}
  p.samples[#p.samples+1] = sample
  r.windowFocus = 'yes'
  local read = Engine and Engine.Debug and Engine.Debug.getLastPerformanceMetrics
  local buckets = {}
  if read and pcall(read,buckets) then
    local sum = 0
    for key,value in pairs(buckets) do
      if not memory[key] and finite(value) and value>=0 then sum=sum+value end
    end
    if sum>0 then sample.frameMs=sum end
    if finite(buckets.PhysicsAndVLUA) and buckets.PhysicsAndVLUA>=0 then
      sample.PhysicsAndVLUA=buckets.PhysicsAndVLUA
    end
  end
  if sample.focused~='yes' then return end
  if sample.frameMs then r.frameMs[#r.frameMs+1]=sample.frameMs end
  if sample.PhysicsAndVLUA then r.physicsMs[#r.physicsMs+1]=sample.PhysicsAndVLUA end
end

local function xyz(v)
  if v then return {x=v.x, y=v.y, z=v.z} end
end

local function positions(s)
  local rows = {}
  for _,id in ipairs(s.ids) do
    local car = be:getObjectByID(id)
    local row = {id=id, slot=s.startOrder and s.startOrder[id]}
    if car then
      row.pos=xyz(car:getPosition())
      row.kmh=car:getVelocity():length()*3.6
    end
    rows[#rows+1]=row
  end
  return rows
end

local function vectorText(v)
  return v and string.format('%.3f,%.3f,%.3f',v.x,v.y,v.z) or 'missing'
end

local function placement(r,row,reason)
  local p,q=row.pos,row.target
  if p and q then
    row.errorM=math.sqrt((p.x-q.x)^2+(p.y-q.y)^2+(p.z-q.z)^2)
  end
  log('I','GT3-Session',string.format(
    'car=%s t=%.3f run=%s value=%s slot=%s target=%s errorM=%s headingDot=%s reason=%s',
    tostring(row.id),r.age,r.data.runId,vectorText(p),tostring(row.slot),
    vectorText(q),tostring(row.errorM),tostring(row.headingDot),reason))
end

function M.launchExit(s,player)
  local r=s.overhaulRun
  local row={id=r.data.playerId,pos=xyz(player:getPosition()),target=xyz(s.pitPoint),
    kmh=player:getVelocity():length()*3.6,t=r.age}
  r.data.launchExit=row
  if row.pos and row.target then
    local p,q=row.pos,row.target
    row.displacementM=math.sqrt((p.x-q.x)^2+(p.y-q.y)^2+(p.z-q.z)^2)
  end
  log('I','GT3-Session',string.format(
    'car=%s t=%.3f run=%s value=%s kmh=%.2f displacementM=%s reason=pit_roll',
    tostring(row.id),r.age,r.data.runId,vectorText(row.pos),row.kmh,tostring(row.displacementM)))

end

function M.begin(s)
  if s.overhaulRun then M.finish(s,'superseded') end
  local script = s.script
  local cfg = script.mission.missionTypeData or {}
  local nodes = script.cachedNodes or {}
  local stamp = os.date('!%Y%m%dT%H%M%SZ')
  local id, path
  repeat
    serial = serial + 1
    id = string.format('%s-%s-%d',stamp,tostring(s.token),serial)
    path = 'settings/gt3-overhaul-'..id..'.json'
  until not (FS and FS:fileExists(path))
  local pits = s.eventFormat=='race' and (s.raceLaps or 1)>1
  local data = {
    runId=id, buildTag=M.buildTag, baseBuildTag=pits and 'gt3-p2-20261217-02' or 'gt3-p1-20261216-05',
    date=os.date('!%Y-%m-%dT%H:%M:%SZ'), archive=path,
    status='requested', mode=s.eventFormat, driver=s.driverMode, playerId=script.playerVehicleId,
    aiSkill=s.aiSkill, aiRacecraft=s.aiRacecraft, diagnostics=s.raceDiagnostics,
    laps=s.raceLaps, missionLaps=cfg.lapCount, carCount=#s.ids, gridSlot=s.gridSlot,
    requestedOpponents=s.opponentCount, setup=deepcopy(s.setup or {}), tyres=deepcopy(s.runTyres or {}),
    route={file=cfg.raceFile, nodes=#nodes, start=xyz(nodes[1] and nodes[1].pos),
      layout=s.layoutName, lengthM=s.routeLengthM, prefab=s.layoutPrefab, prefabId=s.layoutId,
      prefabPresent=s.layoutId~=nil and scenetree.findObjectById(s.layoutId)~=nil,
      startStation=s.startStation, formationStation=s.formationStation},
    backend='internal', weatherMode='fixed_mission_environment',
    focused=focus(), frames={samples={}, source='Engine.Debug.getLastPerformanceMetrics', hz=1},
    gates={D2={maxGeared=0,total=#s.ids,formationLost=false}, D1={}},
    contacts={}, contactCount=0, dnfs={}, cars={}, followingGap={samples=0, below7m=0},
  }
  local r = {data=data, age=0, byId={}, frameMs={}, physicsMs={}, ratios={}}
  for _,vid in ipairs(s.ids) do
    local car = {id=vid, lapTimes={}, hudLaps={}, followSamples=0}
    local bundle=core_vehicle_manager and core_vehicle_manager.getVehicleData and core_vehicle_manager.getVehicleData(vid)
    local config=bundle and bundle.config
    local variables=bundle and bundle.vdata and bundle.vdata.variables
    local wing=variables and variables['$spoiler_angle_R']
    car.wingRequested=config and config.vars and tonumber(config.vars['$spoiler_angle_R'])
    car.wingLoaded=type(wing)=='table' and tonumber(wing.val) or nil
    data.cars[#data.cars+1]=car
    r.byId[vid]=car
  end
  s.overhaulRun=r
  local line=data.route
  log('I','GT3-Session',string.format(
    'car=%s t=0.000 run=%s value=%s layout=%s nodes=%d lengthM=%s formationM=%s prefabId=%s present=%s reason=start_line',
    tostring(data.playerId),id,vectorText(line.start),tostring(line.layout),line.nodes,
    tostring(line.lengthM),tostring(line.formationStation),tostring(line.prefabId),tostring(line.prefabPresent)))
  data.garage=positions(s)
  for _,row in ipairs(data.garage) do
    row.slot=nil
    if row.id==data.playerId then
      row.target=xyz(s.pitPoint)
      placement(r,row,'pit_box')
    else
      for _,seat in ipairs(s.warmupGrid or {}) do
        if seat.id==row.id then row.slot,row.target=seat.slot,xyz(seat.pos) break end
      end
      placement(r,row,s.garageSlots and 'service_box' or 'warmup_grid')
    end
  end
  save(r)
end

function M.grid(s)
  local r=s.overhaulRun
  r.data.grid=positions(s)
  for _,row in ipairs(r.data.grid) do
    local slot=s.slots[row.slot]
    row.target=xyz(slot and slot.point)
    if slot and slot.dir and slot.car then row.headingDot=slot.car:getDirectionVector():dot(slot.dir) end
    placement(r,row,'rolling_grid')
  end
  r.data.gates.D2.rollAttempts=s.rollAttempts
end

function M.green(s)
  local r=s.overhaulRun
  -- fileRace clears its race pointer on graph teardown. Keep the original
  -- timing object privately until finish so the final crossing is still read.
  r.race=s.timingNode and s.timingNode.race
  local gate=r.data.gates.D2
  gate.requestToGreenSec=r.age
  gate.elapsedAtGreen=s.elapsed
  gate.green=positions(s)
  r.racingAge, r.windowFocus=0,focus()
  r.data.status='racing'
  note('I',r,'green',r.data.carCount)
end

function M.contact(s,a,b,kmh)
  local r=s.overhaulRun
  local d=r.data
  d.contacts[#d.contacts+1]={a=a,b=b,kmh=kmh,phase=s.phase,t=r.age,raceTime=s.script.raceClock}
  d.contactCount=#d.contacts
end

-- Each batch contains successive body gaps and ego speeds in SI units.
-- The run ID rejects late vehicle messages from retries with reused car IDs.
function M.gaps(s,runId,id,pairsM,anyMin,traffic)
  local r=s.overhaulRun
  local car=r.byId[id]
  if runId~=r.data.runId or not car or not r.racingAge then return end
  local g=r.data.followingGap
  if type(traffic)=='table' then car.traffic=traffic end
  car.lastProbeSec=r.racingAge
  if finite(anyMin) and (not g.allModesMinM or anyMin<g.allModesMinM) then
    g.allModesMinM=anyMin
    g.allModesCar=id
  end
  for i=1,#pairsM,2 do
    local gap,speed=pairsM[i],pairsM[i+1]
    if finite(gap) and finite(speed) then
      car.followSamples=car.followSamples+1
      g.samples=g.samples+1
      r.ratios[g.samples]=gap/racecraft.desiredFollowingGap(speed)
      if gap<7 then
        g.below7m=g.below7m+1
        car.below7m=(car.below7m or 0)+1
        -- A slow minimum can coexist with a faster breach. Retain both
        -- observations, without discarding slow samples from the gate.
        local fastest=car.fastestBelow7m
        if not fastest or speed*3.6>fastest.kmh then
          car.fastestBelow7m={gapM=gap,kmh=speed*3.6,receivedSec=r.racingAge}
          if not g.fastestBelow7m or speed*3.6>g.fastestBelow7m.kmh then
            g.fastestBelow7m={car=id,gapM=gap,kmh=speed*3.6,receivedSec=r.racingAge}
          end
        end
        -- A batch arrives after the observation. Keep receipt position and
        -- time explicitly separate from the measured gap and ego speed.
        if not car.minimumFollow or gap<car.minimumFollow.gapM then
          local vehicle=be:getObjectByID(id)
          car.minimumFollow={gapM=gap,kmh=speed*3.6,receivedSec=r.racingAge,
            posAtReceipt=vehicle and xyz(vehicle:getPosition()) or nil}
        end
      end
      if not g.minM or gap<g.minM then
        g.minM,g.car,g.kmh,g.receivedSec=gap,id,speed*3.6,r.racingAge
      end
    end
  end
end

-- Read the timing data already produced by the flowgraph and the HUD. Calling
-- getRaceState here would also advance the mission's progress tracker.
local function collect(s,r)
  local script=s.script
  local race=(s.timingNode and s.timingNode.race) or r.race or (script.mission and script.mission.race)
  r.race=race
  if race and race.lapCount then r.data.timingLaps=race.lapCount end
  for id,car in pairs(r.byId) do
    local state=race and race.states and race.states[id]
    local tm=script.timing and script.timing[id]
    local retirement=script.retirements and script.retirements[id]
    local roster=script.vehicleRosterMap and script.vehicleRosterMap[id]
    car.name=car.name or (roster and roster.driverName)
    car.slot=s.startOrder and s.startOrder[id] or car.slot
    if state then
      local history=state.historicTimes or {}
      for n=#car.lapTimes+1,#history do
        local seconds=history[n].duration
        if finite(seconds) then car.lapTimes[n]=seconds end
      end
      if state.complete then car.complete=true end
    end
    if tm and tm.lastLapNo and tm.lastLap then
      car.hudLaps[tostring(tm.lastLapNo)]=tm.lastLap
    end
    if retirement or (state and state.isDNF) then
      car.dnf=true
      car.reason=(retirement and retirement.reason) or car.reason
      car.lap=(retirement and retirement.lap) or car.lap or (tm and tm.lap)
    end
  end
end

function M.update(s,dt,dtSim)
  local r=s.overhaulRun
  local d=r.data
  local gate=d.gates.D2
  r.age=r.age+dt
  local current=focus()
  d.focused=combined(d.focused,current)
  if s.phase=='STAGING_ROLLING' then
    local ready=0
    for _,id in ipairs(s.ids) do
      if s.gearReady[id] then ready=ready+1 end
    end
    gate.rollAttempts=s.rollAttempts
    if ready>gate.maxGeared then
      gate.maxGeared,gate.stageSec,gate.requestSec=ready,s.stageAge,r.age
    end
  elseif s.phase=='ROLLING_COUNTDOWN' then
    if s.formationLost then gate.formationLost=true end
  elseif s.phase=='RACING' and r.racingAge then
    r.windowFocus=combined(r.windowFocus,current)
    if dtSim<=0 then return end
    local previous=r.racingAge
    r.racingAge=previous+dt
    if previous<2 and r.racingAge>=2 then
      gate.plus2=positions(s)
      gate.sample2Sec=r.racingAge
    end
    if previous<10 and r.racingAge>=10 then
      gate.plus10=positions(s)
      gate.sample10Sec=r.racingAge
    end
    -- At most one sample per actual frame, even after a multi-second stall.
    if math.floor(previous)<math.floor(r.racingAge) then
      sampleFrame(r,dt)
      collect(s,r)
    end
  end
end

function M.finish(s,status)
  local r=s.overhaulRun
  local d=r.data
  d.status=status
  d.endPhase=s.phase
  d.ended=os.date('!%Y-%m-%dT%H:%M:%SZ')
  d.wallSec=r.age
  d.focused=combined(d.focused,focus())
  if r.racingAge then
    d.raceSec=s.script.raceClock
    collect(s,r)
    for _,v in ipairs((s.finishedState and s.finishedState.vehicles) or {}) do
      local car=r.byId[v.id]
      if car then
        car.position,car.lap,car.finished=v.position,v.lap,v.finished
        car.bestLap,car.totalTime=v.bestLap,v.totalTime
        if v.dnf then car.dnf,car.reason=true,v.retirementReason or car.reason end
      end
    end
  end
  for _,car in ipairs(d.cars) do
    if car.dnf then
      d.dnfs[#d.dnfs+1]={id=car.id,lap=car.lap,reason=car.reason or 'unknown'}
    end
  end
  d.dnfCount=#d.dnfs
  local p=d.frames
  p.total=#p.samples
  p.count,p.physicsCount=#r.frameMs,#r.physicsMs
  p.medianMs=median(r.frameMs)
  p.p95Ms=r.frameMs[math.ceil(.95*p.count)]
  table.sort(r.physicsMs)
  p.PhysicsAndVLUAP95Ms=r.physicsMs[math.ceil(.95*p.physicsCount)]
  d.followingGap.medianRatio=median(r.ratios)
  local traffic={reportedCars=0,finishedCars=0,followClearChanges=0,quickReversals=0,predictionSamples=0,
    samples=d.followingGap.samples,minimumGapM=d.followingGap.minM,below7m=d.followingGap.below7m,
    contacts=d.contactCount,dnfs=d.dnfCount}
  for _,car in ipairs(d.cars) do
    if car.finished then traffic.finishedCars=traffic.finishedCars+1 end
    if car.traffic then
      traffic.reportedCars=traffic.reportedCars+1
      for _,key in ipairs({'followClearChanges','quickReversals','predictionSamples'}) do
        traffic[key]=traffic[key]+(tonumber(car.traffic[key]) or 0)
      end
    end
  end
  d.gates.A2=traffic
  d.gates.D1={focused=d.focused,count=p.count,physicsCount=p.physicsCount,
    medianMs=p.medianMs,p95Ms=p.p95Ms,PhysicsAndVLUAP95Ms=p.PhysicsAndVLUAP95Ms,
    dnfs=d.dnfCount,result=status}
  local gate=d.gates.D2
  gate.followingGapMinM=d.followingGap.minM
  gate.medianRatio=d.followingGap.medianRatio
  gate.contacts,gate.dnfs=d.contactCount,d.dnfCount
  note('I',r,'summary',string.format('frames=%d focused=%s p95Ms=%s physicsP95Ms=%s dnfs=%d contacts=%d',
    p.count,d.focused,tostring(p.p95Ms),tostring(p.PhysicsAndVLUAP95Ms),d.dnfCount,d.contactCount))
  save(r)
  s.overhaulRun=nil
end

return M
