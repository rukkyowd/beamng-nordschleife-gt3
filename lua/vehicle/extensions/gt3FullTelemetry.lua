-- Read-only, mission-scoped physics sampler. One writer per vehicle.
local M = {}
local state, context = nil, {}
local fields = 'vehicleId timestamp simTime dtSim frameIndex posXYZ dirVecXYZ upVecXYZ heading pitch roll speedMps speedKph velXYZ longitudinalVel lateralVel throttle brake steering gear rpm parkingbrake accelX accelY accelZ lateralG longitudinalG bodySlipAngleDeg yawRate yawRateError staticFrictionCoef measuredGrip aiMode aggression targetSpeed actualVsTargetSpeedDelta turnForceCoef lookAheadKv staticFrictionCoefMult speedMode raceMode nearestNodeId sectorName racingLineOffsetM racingLineOffsetNorm roadEdgeClearanceL roadEdgeClearanceR roadWidth curvatureDemand verticalCurvature geometryTargetSpeed trafficTargetSpeed govAgg govTf govKv govFric govSafety govClearance curvApplied kappaAhead bridgeApply bridgeDeltaTurn bridgeDeltaBrake bridgeDeltaAggression criticQ criticShadow'
local keys = {}; for k in fields:gmatch('%S+') do keys[#keys+1] = k end
for _,k in ipairs({'routeSpeed','routeSpeedKph','speedControlActive'}) do keys[#keys+1]=k end
for _,k in ipairs({'safetyEnvelopeActive','safetyTargetSpeed','safetyTargetNode'}) do keys[#keys+1]=k end
for _,k in ipairs({'obstacleSensorAvailable','obstacleDistanceM','obstacleTargetSpeed','obstacleProbeCount','obstaclePreviewDistanceM','obstacleSensorAgeSim'}) do keys[#keys+1]=k end
for _,k in ipairs({'frontPosXYZ','cgPosXYZ','aeroForceXYZ','aeroForceBodyXYZ','engineDamageSum','kagoniThermalExtensionLoaded'}) do keys[#keys+1]=k end
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function encode(v)
  if v==nil or (type(v)=='number' and not finite(v)) then return 'null' end
  if type(v)~='table' then return jsonEncode(v) end
  local out={}
  if #v>0 then
    for i=1,#v do out[#out+1]=encode(v[i]) end
    return '['..table.concat(out,',')..']'
  end
  for k,x in pairs(v) do out[#out+1]=jsonEncode(tostring(k))..':'..encode(x) end
  return '{'..table.concat(out,',')..'}'
end
local function record(row, schema)
  local out={}; local seen={}
  for _,k in ipairs(schema or {}) do out[#out+1]=jsonEncode(k)..':'..encode(row[k]); seen[k]=true end
  for k,v in pairs(row) do if not seen[k] then out[#out+1]=jsonEncode(k)..':'..encode(v) end end
  return '{'..table.concat(out,',')..'}\n'
end
local function xyz(v) return {v.x,v.y,v.z} end
local function flush()
  if not state or not state.file then return end
  local ok,err=pcall(function()
    assert(state.file:write(table.concat(state.buffer)))
    assert(state.file:flush())
  end)
  state.buffer={}
  if not ok then
    log('E','GT3-FullTelemetry','Write failure: '..tostring(err))
    state.file:close(); state.file=nil; state.error=tostring(err)
  end
end
function M.stop(reason)
  if not state then return end
  if state.file then
    state.buffer[#state.buffer+1]=record({type='end',reason=reason or 'stop',simTime=state.time,samples=state.samples,physicsSteps=state.frame,droppedIntervals=state.dropped})
    flush(); if state.file then state.file:close() end
  end
  state=nil; context={}
end
function M.start(config)
  M.stop('restarted')
  config=config or {}; local id=obj:getID()
  local run=tostring(config.runId or os.time()):gsub('[^%w_%-]','_')
  if not config.outputRoot then log('E','GT3-FullTelemetry','Missing outputRoot from mission'); return false end
  -- BeamNG's sandboxed io.open resolves virtual paths into the user folder.
  local path='gt3_fulltelemetry_'..run..'_veh_'..id..'.jsonl'
  local f,err=io.open(path,'w')
  if not f then log('E','GT3-FullTelemetry',tostring(err)); return false end
  state={file=f,buffer={},time=0,elapsed=0,frame=0,samples=0,dropped=0,period=1/(config.sampleHz or 25),config=config,wallStart=os.time()}
  f:write(record({type='meta',schemaVersion=2,wheelReadMode='published_gfx_snapshot',vehicleId=id,runId=run,config=config,
    utcStart=os.date('!%Y-%m-%dT%H:%M:%SZ'),sampleHz=1/state.period,
    clocks={simTime='vehicle physics seconds since logger start',timestamp='UTC epoch seconds anchored at start + elapsed simulation time; not wall time during slowdown',dtSim='elapsed physics time since previous sample',frameIndex='physics step count since start'},
    units={position='m',speed='m/s unless Kph',acceleration='m/s^2',yawRate='rad/s',angles='degrees except heading/pitch/roll radians',tireTemp='C; engine wheel temperature Kelvin converted by subtracting 273.15; null until that getter moves 0.5 C (tireTempCarcassC keeps the raw value and tireTempUnavailableReason says why)',tyreThermalLayersC='C; KTS thermal layers from supported snapshot; separate from engine temperature',tyreConditionPercent='percent remaining in KTS state',tyreStateAgeSim='s since cached KTS snapshot; sampled at1Hz',downForce='N',aeroForce='N; engine total aerodynamic resultant, excluding gravity'},
    conventions={body='X forward, Y left, Z up; kinematic acceleration = world velocity difference projected on current body axes; includes free-fall gravity acceleration, not accelerometer specific force',wheelHeadingAngleDeg='positive left relative to chassis heading; derived from physical wheel axle nodes; includes steering and toe',slipRatio='(rollingSpeed - hubLongSpeed)/max(abs(rollingSpeed),abs(hubLongSpeed),1); derived at hub',slipAngle='atan2(hub lateral speed, abs(hub longitudinal speed)), degrees; wheel frame derived from axle and body up',yawRate='positive left, negative engine getYawAngularVelocity',racingLine='closest segment projection of mission pathnodes',roadEdges='native planner centerline/halfWidth estimates, body half-width subtracted; not surveyed barrier geometry'},
    availability={null='unavailable or inactive; per-sample unavailableChannels lists missing fields',wheelDynamics='hub kinematics at physics cadence; forces/slip/materials from published wheels.updateGFX snapshot, with wheelDataAgeSim; never reads the destructive wheel accumulator getter',suspensionTravel='unavailable: no verified travel source',bridgeCritic='null unless a producer supplies context',planner='native AI GFX state; plannerAgeSim records age; physics may update faster',staticFrictionCoef='engine unscaled tire/ground/load friction',measuredGrip='native configured friction estimate; not directly measured tire utilization'},
    positionReferences={posXYZ='engine vehicle origin, not necessarily center of mass',frontPosXYZ='engine front reference, world XYZ',cgPosXYZ='engine calcCenterOfGravity(false), includes wheel masses, world XYZ',aeroForceBodyXYZ='X forward, Y left, Z up; negative Z is downforce'},
    fields=keys}))
  f:flush(); enablePhysicsStepHook()
  log('I','GT3-FullTelemetry','Started '..path)
  return true
end
function M.setContext(value) context=value or {}; if state then context.receivedAt=state.time end end
local function wheelRows(dir,up)
  local out={}
  local thermals=extensions and rawget(extensions,'luukstyrethermalsandwear')
  local refresh=thermals and thermals._gripRefresh
  -- The supported KTS snapshot copies substantial state. Cache it at 1 Hz
  -- and expose age; the engine temperature getter is a separate measurement.
  if state and (not state.tireStateAt or state.time-state.tireStateAt>=1) then
    state.tireStateAt=state.time;state.tireState={}
    if thermals and type(thermals.forzaRewindCaptureState)=='function' then
      local ok,snapshot=pcall(thermals.forzaRewindCaptureState)
      if ok and type(snapshot)=='table' then
        for id,data in pairs(snapshot.tyreData or {}) do
          local layers={}
          for _,value in ipairs(data.temp or {}) do if finite(value) then layers[#layers+1]=value end end
          state.tireState[id]={condition=data.condition,workingTemp=data.working_temp,
            profile=data.tyre_profile,layers=#layers>0 and layers or nil}
        end
      end
    end
  end
  for _,w in pairs(wheels.wheels or {}) do
    if w.node1 and w.node2 and w.radius then
      local row={name=w.name,wheelId=w.wheelID}
      local applied=refresh and refresh.applied and refresh.applied[w.wheelID]
      local target=refresh and refresh.targets and refresh.targets[w.wheelID]
      row.appliedGripMultiplier=finite(applied) and applied or nil
      row.targetGripMultiplier=finite(target) and target or nil
      local tire=state and state.tireState and state.tireState[w.wheelID]
      row.tyreConditionPercent=tire and finite(tire.condition) and tire.condition or nil
      row.tyreWorkingTempC=tire and finite(tire.workingTemp) and tire.workingTemp or nil
      row.tyreThermalLayersC=tire and tire.layers or nil
      row.tyreProfile=tire and tire.profile or nil
      row.tyreStateAgeSim=tire and state.time-state.tireStateAt or nil
      local ok,err=pcall(function()
        local axle=(obj:getNodePosition(w.node2)-obj:getNodePosition(w.node1)):normalized()
        local forward=up:cross(axle):normalized(); if forward:dot(dir)<0 then forward=-forward end
        local left=up:cross(forward):normalized()
        local bodyLeft=up:cross(dir):normalized()
        row.wheelHeadingAngleDeg=math.deg(math.atan2(forward:dot(bodyLeft),forward:dot(dir)))
        local hubVel=(obj:getNodeVelocityVector(w.node1)+obj:getNodeVelocityVector(w.node2))*0.5
        row.hubPosXYZ=xyz(obj:getPosition()+(obj:getNodePosition(w.node1)+obj:getNodePosition(w.node2))*0.5)
        row.tireWidth=w.tireWidth
        row.radius=w.dynamicRadius or w.radius
        local vl,vs=hubVel:dot(forward),hubVel:dot(left)
        local av=w.angularVelocity or w.angularVelocityBrakeCouple
        local rolling=av and av*(w.dynamicRadius or w.radius)*(w.wheelDir or 1)
        row.slipRatio=rolling and (rolling-vl)/math.max(math.abs(vl),math.abs(rolling),1)
        row.slipAngle=math.abs(vl)>1 and math.deg(math.atan2(vs,math.abs(vl))) or nil
        row.hubLongitudinalVel=vl; row.hubLateralVel=vs; row.rollingSpeed=rolling
        -- That engine getter drains its accumulator. Wheels.updateGFX is its
        -- sole owner; a telemetry read must not steal inputs from native AI.
        row.slipVel,row.sideSlipVel,row.slipEnergy=w.lastSlip,w.lastSideSlip,w.slipEnergy
        row.downForce,row.peakForce,row.contactDepth=w.downForceRaw,w.peakForce,w.contactDepth
        row.material1,row.material2=w.contactMaterialID1,w.contactMaterialID2
        row.dataSource='published_wheels_gfx_snapshot'
        local tempOk,temp=pcall(obj.getWheelAvgTemperature,obj,w.wheelID)
        if tempOk and finite(temp) then
          row.tireTempCarcassC=temp-273.15
          -- The engine carcass getter can hold one value for a whole lap: the
          -- verified 422 s capture reads 24.64 C on all four wheels while the
          -- KTS working temperature sits at 105 C, so that reading is ambient,
          -- not a carcass measurement. Keep it raw, publish it only once it has
          -- actually moved, and never substitute the KTS layer stack, which is
          -- a different physical quantity.
          local tracker=state and state.carcassTemp and state.carcassTemp[w.wheelID]
          if state and not tracker then
            state.carcassTemp=state.carcassTemp or {}
            tracker={minimum=row.tireTempCarcassC,maximum=row.tireTempCarcassC,samples=1}
            state.carcassTemp[w.wheelID]=tracker
          elseif tracker then
            tracker.samples=tracker.samples+1
            tracker.minimum=math.min(tracker.minimum,row.tireTempCarcassC)
            tracker.maximum=math.max(tracker.maximum,row.tireTempCarcassC)
          end
          local spread=tracker and tracker.maximum-tracker.minimum or 0
          row.tireTempGetterSpreadC=tracker and spread or nil
          if row.tireTempCarcassC<2 then
            row.tireTempUnavailableReason='engine_carcass_getter_below_plausible_floor'
          elseif spread>=.5 then
            row.tireTemp=row.tireTempCarcassC
            row.tireTempSource='engineWheelAvgTemperature'
          elseif tracker and tracker.samples>=250 then
            row.tireTempUnavailableReason='engine_carcass_getter_frozen_at_ambient'
          else
            row.tireTempUnavailableReason='engine_carcass_getter_not_moving_yet'
          end
        end
      end)
      row.error=not ok and tostring(err) or nil
      row.unavailableChannels={}
      for _,k in ipairs({'slipRatio','slipAngle','wheelHeadingAngleDeg','downForce','tireTemp','suspensionTravel','appliedGripMultiplier','targetGripMultiplier','tyreConditionPercent','tyreWorkingTempC','tyreThermalLayersC','tyreProfile','tyreStateAgeSim'}) do
        if row[k]==nil then row.unavailableChannels[#row.unavailableChannels+1]=k end
      end
      -- Fixed nested schema retains nulls for unavailable wheel fields.
      out[#out+1]=row
    end
  end
  return out
end
local function sample(dt)
  local pos=obj:getPosition(); local dir=obj:getDirectionVector(); local up=obj:getDirectionVectorUp()
  local left=up:cross(dir):normalized(); local vel=vec3(obj:getVelocity())
  local long,lat=vel:dot(dir),vel:dot(left)
  local e=electrics.values or {}; local a=ai and ai.getFullTelemetryState and ai.getFullTelemetryState() or {}
  local roll,pitch,heading=obj:getRollPitchYaw()
  local row={type='sample',vehicleId=obj:getID(),timestamp=state.wallStart+state.time,simTime=state.time,dtSim=dt,frameIndex=state.frame,
    posXYZ=xyz(pos),dirVecXYZ=xyz(dir),upVecXYZ=xyz(up),heading=heading,pitch=pitch,roll=roll,
    speedMps=vel:length(),speedKph=vel:length()*3.6,velXYZ=xyz(vel),longitudinalVel=long,lateralVel=lat,
    throttle=e.throttle,brake=e.brake,steering=e.steering_input,gear=e.gearIndex,rpm=e.rpm,parkingbrake=e.parkingbrake,
    bodySlipAngleDeg=math.abs(long)>1 and math.deg(math.atan2(lat,math.abs(long))) or nil,
    yawRate=-obj:getYawAngularVelocity(),aiMode=ai and ai.mode,speedMode=ai and ai.speedMode,raceMode=ai and ai.raceMode,
    contextAgeSim=context.receivedAt and state.time-context.receivedAt,plannerAgeSim=state.lastGfx and state.time-state.lastGfx,
    gfxFrameIndex=state.gfxFrame or 0,wheelDataAgeSim=state.lastGfx and state.time-state.lastGfx,
    loadFrame=state.loadFrame,loadFrameAgeSim=state.loadFrame and state.time-state.loadFrame.simTime,
    wheels=wheelRows(dir,up),unavailableChannels={},droppedIntervals=state.dropped}
  -- Engine APIs also used by the shipped COG/aero debug extensions. Keep
  -- unavailable APIs nullable rather than stopping the physics writer.
  local frontOk,front=pcall(function() return obj:getFrontPosition() end)
  if frontOk and front then row.frontPosXYZ=xyz(front) end
  local cgOk,cg=pcall(function() return obj:calcCenterOfGravity(false) end)
  if cgOk and cg then row.cgPosXYZ=xyz(cg) end
  local forceOk,force=pcall(function() if not state.disableAero then return obj:calcTotalAeroForces() end end)
  if forceOk and force then
    local first=xyz(force)
    if not state.aeroReadChecked and force:length()>1 then
      state.aeroReadChecked=true
      local secondOk,second=pcall(function() return obj:calcTotalAeroForces() end)
      local error=secondOk and second and math.abs(first[1]-second.x)+math.abs(first[2]-second.y)+math.abs(first[3]-second.z) or math.huge
      state.disableAero=error>1e-6
      state.buffer[#state.buffer+1]=record({type='event',event='aeroGetterRepeatability',simTime=state.time,
        repeatable=not state.disableAero,absoluteDifferenceN=error})
    end
    if not state.disableAero then
      row.aeroForceXYZ=first
      row.aeroForceBodyXYZ={force:dot(dir),force:dot(left),force:dot(up)}
    end
  end
  row.engineDamageSum=beamstate and beamstate.damage
  if e.gt3EngineMap or e.gt3TCLevel or e.gt3ABSLevel then
    row.driverAids={engineMap=e.gt3EngineMap,tractionControl=e.gt3TCLevel,abs=e.gt3ABSLevel}
  end
  row.kagoniThermalExtensionLoaded=extensions and rawget(extensions,'luukstyrethermalsandwear')~=nil or false
  if state.prevVel then
    local acc=(vel-state.prevVel)/dt
    row.accelX=acc:dot(dir); row.accelY=acc:dot(left); row.accelZ=acc:dot(up)
    row.longitudinalG=row.accelX/9.80665; row.lateralG=row.accelY/9.80665
  end
  state.prevVel=vel
  for k,v in pairs(a) do row[k]=v end
  -- Read the actual AI state even when a UI action swaps the active driver.
  row.routeSpeed=ai and ai.routeSpeed
  row.routeSpeedKph=finite(row.routeSpeed) and row.routeSpeed*3.6 or nil
  row.speedControlActive=ai and (ai.speedMode=='set' or ai.speedMode=='limit' or ai.speedMode=='legal') or false
  if state.previousSpeedMode~=row.speedMode or state.previousRouteSpeed~=row.routeSpeed then
    state.buffer[#state.buffer+1]=record({type='event',event='speedControlChanged',simTime=state.time,
      speedMode=row.speedMode,routeSpeed=row.routeSpeed,routeSpeedKph=row.routeSpeedKph,
      previousSpeedMode=state.previousSpeedMode,previousRouteSpeed=state.previousRouteSpeed},
      {'speedMode','routeSpeed','routeSpeedKph','previousSpeedMode','previousRouteSpeed'})
    state.previousSpeedMode=row.speedMode;state.previousRouteSpeed=row.routeSpeed
  end
  for k,v in pairs(context) do if k~='receivedAt' then row[k]=v end end
  local nodes=state.config.nodes
  if nodes and #nodes>1 then
    local best,bestD,bestT=nil,math.huge,0
    local count=#nodes; local previous=state.node
    local function check(i)
      local j=i%count+1; local p,q=nodes[i],nodes[j]
      local dx,dy,dz=q[1]-p[1],q[2]-p[2],q[3]-p[3]
      local l2=dx*dx+dy*dy+dz*dz
      local t=l2>1e-9 and math.max(0,math.min(1,((pos.x-p[1])*dx+(pos.y-p[2])*dy+(pos.z-p[3])*dz)/l2)) or 0
      local d=(pos.x-p[1]-t*dx)^2+(pos.y-p[2]-t*dy)^2+(pos.z-p[3]-t*dz)^2
      if d<bestD then best,bestD,bestT=i,d,t end
    end
    if previous then for k=-5,20 do check((previous-1+k)%count+1) end end
    if not previous or bestD>2500 then for i=1,count do check(i) end end
    state.node=best
    local p,q=vec3(unpack(nodes[best])),vec3(unpack(nodes[best%count+1]))
    local tangent=q-p; local trackLeft=vec3(0,0,1):cross(tangent):normalized()
    row.nearestNodeId=best-1; row.segmentFraction=bestT
    row.racingLineOffsetM=(pos-(p+tangent*bestT)):dot(trackLeft)
    row.racingLineOffsetNorm=row.roadWidth and row.racingLineOffsetM/(row.roadWidth*0.5) or nil
    row.racingLineOffsetNormBasis='native road half-width; null without road geometry'
    for _,s in ipairs(state.config.sectors or {}) do if best-1>=s.from and best-1<=s.to then row.sectorName=s.name; break end end
  end
  row.yawRateError=finite(row.targetYawRate) and row.yawRate-row.targetYawRate or nil
  row.actualVsTargetSpeedDelta=finite(row.targetSpeed) and row.speedMps-row.targetSpeed or nil
  for _,k in ipairs(keys) do if row[k]==nil or (type(row[k])=='number' and not finite(row[k])) then row.unavailableChannels[#row.unavailableChannels+1]=k end end
  -- Keep wheel nulls explicit independently of Lua's nil table semantics.
  local wheelEncoded={}
  for _,w in ipairs(row.wheels) do wheelEncoded[#wheelEncoded+1]=record(w,{'name','wheelId','slipRatio','slipAngle','wheelHeadingAngleDeg','downForce','tireTemp','suspensionTravel','appliedGripMultiplier','targetGripMultiplier','tyreConditionPercent','tyreWorkingTempC','tyreThermalLayersC','tyreProfile','tyreStateAgeSim'}):gsub('\n$','') end
  row.wheels=nil
  local encoded=record(row,keys):gsub('}\n$',function() return ',"wheels":['..table.concat(wheelEncoded,',')..']}\n' end)
  state.buffer[#state.buffer+1]=encoded; state.samples=state.samples+1
  -- Flush in ~10 s batches at 25 Hz: the rows are identical, the syscalls
  -- are not.
  if #state.buffer>=200 then flush() end
end
function M.onPhysicsStep(dt)
  if not state or not state.file or not dt or dt<=0 then return end
  state.time=state.time+dt; state.elapsed=state.elapsed+dt; state.frame=state.frame+1
  if state.elapsed+1e-9<state.period then return end
  local elapsed=state.elapsed
  state.dropped=state.dropped+math.max(0,math.floor((elapsed+1e-9)/state.period)-1)
  state.elapsed=elapsed%state.period
  local interval=state.time-(state.lastSample or 0); state.lastSample=state.time
  local ok,err=pcall(sample,interval)
  if not ok then log('E','GT3-FullTelemetry','Sample failed: '..tostring(err)); M.stop('sample_error: '..tostring(err)) end
end
function M.updateGFX(dt)
  if not state then return end
  state.gfxFrame=(state.gfxFrame or 0)+1; state.lastGfx=state.time
  if not state.file then return end
  -- The load frame feeds the recorder, never the driver. Build it at the
  -- recorder's own rate instead of once per rendered frame.
  state.gfxAccum=(state.gfxAccum or 0)+(dt or 1/60)
  if state.gfxAccum<(state.period or 0.04) then return end
  state.gfxAccum=0
  -- Wheels owns its draining force getter and runs before extensions in main.
  -- Keep a coherent GFX observation separate from the physics-callback APIs:
  -- calcCenterOfGravity(world) can otherwise drift metres relative to the
  -- interpolated getPosition during a fast physics block.
  local ok,frame=pcall(function()
    local pos,dir,up=obj:getPosition(),obj:getDirectionVector(),obj:getDirectionVectorUp()
    local left=up:cross(dir):normalized()
    local result={simTime=state.time,intervalSim=dt,frameIndex=state.gfxFrame,
      phase='after_wheels_gfx_cached_force',originXYZ=xyz(pos),dirXYZ=xyz(dir),upXYZ=xyz(up),
      velocityXYZ=xyz(obj:getVelocity()),wheelLoadsN={}}
    if obj.getFrontPosition then result.frontXYZ=xyz(obj:getFrontPosition()) end
    if obj.calcCenterOfGravity then
      local cg=obj:calcCenterOfGravity(false);local offset=cg-pos
      result.cgXYZ=xyz(cg);result.cgBodyOffset={offset:dot(dir),offset:dot(left),offset:dot(up)}
      if obj.calcCenterOfGravityRel then
        local relative=obj:calcCenterOfGravityRel(false)
        result.cgRelativeXYZ=xyz(relative);result.originClosureErrorM=(cg-relative-pos):length()
      end
    end
    if obj.calcTotalAeroForces and not state.disableAero then result.aeroXYZ=xyz(obj:calcTotalAeroForces()) end
    for _,wheel in pairs(wheels.wheels or {}) do
      if wheel.name and finite(wheel.downForceRaw) then result.wheelLoadsN[wheel.name]=wheel.downForceRaw end
    end
    return result
  end)
  if ok then state.loadFrame=frame else state.loadFrame={simTime=state.time,error=tostring(frame)} end
end
function M.onReset() if state then state.prevVel=nil; state.buffer[#state.buffer+1]=record({type='event',event='vehicleReset',simTime=state.time}); flush() end end
function M.onExtensionUnloaded() M.stop('extension_unloaded') end
return M
