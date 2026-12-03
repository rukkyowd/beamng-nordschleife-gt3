-- Coast feasibility against native physical ceilings, not sector speed labels.
-- Keep applying drive while braking can still cover the upcoming ceiling.
-- Engage near the available deceleration budget and release with hysteresis.
local M={}
local BRAKE_ENGAGE_FRACTION=.78
local BRAKE_RELEASE_FRACTION=.50
local PROTECTIVE_ENGAGE_FRACTION=.72
local BRAKE_RAMP_TIME=.07
local COAST_WINDOW=.45
function M.reset()
  if M.brakeResponse then M.brakeResponse.reset() end
  M.brakeResponse=nil;M.elapsed=0;M.physicalBrake=false
  M.previousSpeed=nil;M.previousGear=nil;M.measureSpeed=nil;M.coastTime=0;M.age=math.huge;M.resistance=0;M.gear=nil;M.thrAccel=nil;M.brake=false;M.entryCoastTime=0
end
M.reset()
function M.configure(profile,model,config)
  M.profile=nil
  config=tostring(config or ''):gsub('\\','/'):match('([^/]+)$') or ''
  config=config:gsub('%.pc$','')
  if type(profile)~='table' or profile.schemaVersion~=1 or model~=profile.vehicleModel or config~=profile.vehicleConfig then return false end
  if profile.calibrationKind=='gfx_kts_repeated_coast' then
    if not (profile.conditions and profile.conditions.ktsEnabled and profile.conditions.preheat=='soaked'
        and type(profile.sources)=='table' and #profile.sources>=6
        and type(profile.entries)=='table' and #profile.entries>0) then return false end
    for _,entry in ipairs(profile.entries or {}) do
      if not (type(entry.runs)=='table' and #entry.runs>=2 and (entry.samples or 0)>=10
          and type(entry.resistanceMps2)=='number' and entry.resistanceMps2==entry.resistanceMps2
          and entry.resistanceMps2>=0 and entry.resistanceMps2<=6
          and type(entry.minSpeedMps)=='number' and type(entry.maxSpeedMps)=='number'
          and entry.minSpeedMps>=0 and entry.maxSpeedMps<=90 and entry.minSpeedMps<entry.maxSpeedMps) then return false end
    end
  end
  M.profile=profile
  return true
end
function M.calibratedResistance(gear,speed)
  local matched=M.profile and M.profile.calibrationKind=='gfx_kts_repeated_coast'
  if matched then
    local tire=extensions and extensions.luukstyrethermalsandwear
    if not (tire and tire._trafficSimulation and tire._trafficSimulation.enableAllSpawnedCars) then return 0 end
  end
  for _,entry in ipairs(M.profile and M.profile.entries or {}) do
    if entry.gear==gear and speed>=entry.minSpeedMps and speed<=entry.maxSpeedMps then
      -- New measured bins already include a .3m/s² reserve. Do not clip
      -- their observed high-speed drag to the old narrow-probe ceiling.
      return math.max(0,math.min(matched and 6 or 1.5,entry.resistanceMps2))
    end
  end
  return 0
end
-- Compute the additional braking work per unit mass that is still available
-- after one more control update. The pedal adds force as it travels.
function M.brakeWorkAfterDelay(distance,speed,braking,riseRate,delaySeconds,powerOverCoast)
  local delay=math.min(distance,speed*delaySeconds)
  local remaining=distance-delay
  local rampDistance=speed/riseRate
  local building=math.min(remaining,rampDistance)
  return braking*(remaining-building+.5*building*building/rampDistance)-powerOverCoast*delay
end

function M.decide(plan,ego,dt,last,gear,mode,throttle,brake,obstacle)
  M.elapsed=M.elapsed+dt
  if M.brakeResponse~=plan.gt3BrakeResponse then
    if M.brakeResponse then M.brakeResponse.reset() end
    M.brakeResponse=plan.gt3BrakeResponse
    if M.brakeResponse then M.brakeResponse.reset() end
  end
  M.age=M.age+dt
  local previous=M.previousSpeed;M.previousSpeed=ego.speed
  local previousGear=M.previousGear;M.previousGear=gear
  local forward=ego.dirVec:dot(ego.vel)
  local grade=-9.80665*ego.dirVec.z
  if previous and dt>0 and dt<=.1 and previousGear==gear and math.abs((ego.speed-previous)/dt-grade)<=6.3 and math.abs(ego.rightVec:dot(ego.vel))<math.max(.5,ego.speed*.05) and (last.throttle or 0)<.01 and (last.brake or 0)<.01 and (last.parkingbrake or 0)<.01 then
    M.coastTime=M.coastTime+dt
    if M.coastTime>.5 then
      -- Reserve .3m/s^2 against noise and overestimating engine/rolling drag.
      -- The old 1.5 cap clipped real high-speed aero/engine drag, making a
      -- recent observation less accurate than the fallback speed estimate.
      M.resistance=math.max(0,math.min(6,grade-(ego.speed-previous)/dt-.3))
      M.age=0;M.gear=gear;M.measureSpeed=ego.speed
    end
  else M.coastTime=0 end
  -- Persistence of throttle acceleration, sampled while any meaningful
  -- throttle was applied (lifted throttle included, brake samples never
  -- poison it) and decayed slowly so a released brake does not hide the
  -- engine's real pull. The slope term is removed before storing: observed
  -- acceleration already contains gravity and the throttle projection re-adds
  -- it from the plan elevations, so keeping it double-counted every descent
  -- into a permanent coast (v3 run: Eschbach t=362-366 held full coast at
  -- 180 km/h under 250-311 km/h targets for 3.5 s straight).
  local inst=(previous and dt>0 and dt<=.1) and (ego.speed-previous)/dt or 0
  if previous and dt>0 and dt<=.1 and (last.throttle or 0)>=.3 and (last.brake or 0)<.01 and (last.parkingbrake or 0)<.01 and inst>-2 then
    M.thrAccel=M.thrAccel and M.thrAccel*.85+(inst-grade)*.15 or inst-grade
  elseif M.thrAccel then M.thrAccel=M.thrAccel*.98 end
  -- Floor below zero, not at zero: partial throttle on a grade legitimately
  -- nets out negative (engine braking released), and the projection clamps
  -- against the coast estimate anyway.
  if M.thrAccel then M.thrAccel=math.max(-3,math.min(12,M.thrAccel)) end
  local result={action=brake>0 and 'brake' or (throttle<=.01 and 'coast' or (throttle>=.95 and 'full_throttle' or 'partial_throttle')),reason='native_command'}
  result.nativeThrottle=throttle;result.nativeBrake=brake
  if (mode and mode~='off') or obstacle or (plan.targetAcc and plan.targetAcc<0) then result.reason='override_obstacle_or_explicit_deceleration';return throttle,brake,result end
  local unsettled=math.abs(ego.rightVec:dot(ego.vel))>ego.speed*.05
  if ego.speed<10 or forward<0 or (unsettled and brake>0) then result.reason='low_speed_or_unsettled';return throttle,brake,result end
  -- v3.4.1 Flugplatz fix: an unsettled POSITIVE-pedal state no longer ends the
  -- guard here. Run 20261111T165928Z veh 38460: full throttle to 239 km/h down
  -- the Quiddelbacher crest, the v3.4 lift feathered 0.93->0 (t=59.2-61.8,
  -- ceiling visible the whole way, required decel 0.6->5.4 m/s^2), then the
  -- chop unsettled the car and this pass-through relayed the raw native pedal
  -- (0/0.79/0/0.46/0.61/0.82) while slip built 2->6.7 deg at 236 km/h - native
  -- brake never exceeded 0.23, wall at node 130 (t=64.2, 190-196 km/h).
  -- Braking is safe while unsettled, so the projection below may still fire
  -- the racing-brake branch; only the throttle shaping is skipped.
  local fresh=M.age<2 and M.gear==gear and M.measureSpeed and math.abs(ego.speed-M.measureSpeed)<=math.max(3,ego.speed*.1)
  local drag=fresh and M.resistance or M.calibratedResistance(gear,ego.speed)
  -- Without a measurement, estimate flat-road coast deceleration from aero,
  -- rolling and engine braking rather than pretending the car loses nothing.
  -- The quadratic term dominates at Autobahn speeds: underestimating it made
  -- coast predictions overshoot high-speed ceilings and brake too early
  -- (Kesselchen approach, Caracciola exit in the v3 run).
  local coastDecel=drag>0 and drag or math.min(3.5,math.max(.6,.5+.0006*ego.speed*ego.speed))
  local lateralG=sensors and type(sensors.gx)=='number' and sensors.gx/9.80665 or nil
  local loadedWheels=M.brakeResponse and M.brakeResponse.loadedWheels(wheels and wheels.wheels)
  if M.brakeResponse then
    M.brakeResponse.observe({time=M.elapsed,dt=dt,speed=ego.speed,grade=grade,resistance=coastDecel,
      brake=last.brake or 0,throttle=last.throttle or 0,parkingBrake=last.parkingbrake or 0,
      gear=gear,slip=math.deg(math.atan2(ego.rightVec:dot(ego.vel),math.max(.1,forward))),
      lateralG=lateralG,grip=ego.staticFrictionCoef or .3,
      loadedWheels=loadedWheels})
  end
  result.coastDragSource=fresh and 'recent_measurement' or (drag>0 and 'matched_configuration_probe' or 'speed_estimate')
  local baseBraking=math.max(.3,ego.staticFrictionCoef or .3)*9.80665*.65
  local physicalApproach=plan.gt3PhysicalBrakeBudget and plan.gt3BrakeActuator and not unsettled
    and (plan.gt3PhysicalProfileMin or 0)>ego.speed+1.5
    and math.abs(plan.gt3PhysicalLateralAccel or math.huge)<.75*9.80665
  local usingPhysicalBudget=plan.gt3PhysicalBrakeBudget and plan.gt3BrakeActuator
    and (physicalApproach or (M.brake and M.physicalBrake))
  local anchor=plan[1]
  local lateralDemand=math.max(math.abs(lateralG or 0),
    math.abs(anchor and anchor.curvature or 0)*ego.speed*ego.speed/9.80665)
  -- A falling native target is the expected result of an upcoming corner.
  -- Use tyre load and chassis stability to select the brake approach budget.
  local raceApproach=plan.gt3RaceClearAir==true and (not anchor or anchor.gt3SurfaceForceActive~=false)
  local raceWeight=raceApproach and math.max(0,math.min(1,(1.4-lateralDemand)/.45)) or 0
  if usingPhysicalBudget then raceWeight=1 end
  if unsettled then raceWeight=0 end
  local braking=baseBraking
  if usingPhysicalBudget then
    -- The candidate force solver already accounts for banking, aero and tyre load.
    braking=math.max(baseBraking,math.min(baseBraking*2,plan.gt3PhysicalBrakeBudget))
  elseif raceWeight>0 and anchor and anchor.gt3SurfaceForceActive
    and (plan.gt3SurfaceJoinFraction or 0)>=.95 then
    -- Settled threshold samples with the pedal loaded showed additional
    -- deceleration at medium/high speed. Fade out that allowance through
    -- slower entries, turn-in, and rejoining the surveyed line.
    local speedWeight=math.max(0,math.min(1,(ego.speed-25)/8))
    local loadWeight=math.max(0,math.min(1,(1.15-lateralDemand)/.45))
    braking=baseBraking*(1+(.88/.65-1)*speedWeight*loadWeight)
  end
  local engageFraction=PROTECTIVE_ENGAGE_FRACTION+(BRAKE_ENGAGE_FRACTION-PROTECTIVE_ENGAGE_FRACTION)*raceWeight
  result.raceApproachHeadroom=raceWeight>0
  result.physicalApproachHeadroom=physicalApproach or false
  result.physicalBrakeBudgetMps2=usingPhysicalBudget and braking or nil
  local finalNode=plan[plan.planCount]
  local openRoute=raceApproach and plan.gt3NativePowerPace and not unsettled
    and (not plan.stopSeg or plan.stopSeg>plan.planCount)
    and finalNode and (finalNode.speed or 0)>=.5
  local canReplaceTrim=openRoute and brake<=.15
    and lateralDemand<1.1 and (plan.targetSpeed or 0)>ego.speed+1.5
  -- Native brake can come from a falling smoothed target while the car
  -- still has speed headroom on its own line. Recheck the actual approach
  -- only on a settled, fully joined surface segment.
  local canReplanBrake=openRoute and brake>.15 and lateralDemand<1.2
    and anchor and anchor.gt3SurfaceForceActive and (plan.gt3SurfaceJoinFraction or 0)>=.95
    and math.min(anchor.gt3HorizontalSpeed or 0,anchor.gt3VerticalSpeed or 0,
      math.sqrt(math.max(0,anchor.gt3CrestCapSq or math.huge)),
      anchor.manSpeed or math.huge,plan.trafficTargetSpeed or math.huge)>ego.speed+1
  local rampRise=plan.gt3BrakePreviewRiseRate
  local useMeasuredRamp=rampRise and rampRise>0 and openRoute
    and lateralDemand<1.2 and (plan.gt3SurfaceJoinFraction or 0)>=.999
    and plan.gt3SurfaceConnectionFeasible~=false and (last.brake or 0)<.02
  local canPush=canReplaceTrim or canReplanBrake
  local drive=canPush and 1 or throttle
  if brake<=0 or canPush then
    local urgent,closePowerConflict=false,false
    local maxBrake,maxCut,info,seenPreview,distance=-math.huge,-math.huge,nil,false,0
    local horizon=math.max(100,ego.speed*4)
    -- Throttle projection uses the measured pull; when unknown, fall back to
    -- plain coasting rather than pretending the car holds speed for free.
    local projAcc=drive>.01 and math.max(M.thrAccel or -coastDecel,-coastDecel) or nil
    for i=1,plan.planCount-1 do
      local n=plan[i]
      if i>1 then distance=distance+(plan[i-1].length or 0)*(i==2 and (1-math.max(0,math.min(1,plan.egoXnormOnSeg or 0))) or 1) end
      if not n.pos or not n.gt3HorizontalSpeed or not n.gt3VerticalSpeed then result.reason='missing_physical_ceilings';return throttle,brake,result end
      local ceiling=math.min(n.gt3HorizontalSpeed,n.gt3VerticalSpeed,math.sqrt(math.max(0,n.gt3CrestCapSq or math.huge)),n.manSpeed or math.huge,plan.trafficTargetSpeed or math.huge)
      if plan.stopSeg and plan.stopSeg<=i then ceiling=0 end
      local base=ego.speed*ego.speed-2*9.80665*(n.pos.z-ego.pos.z)
      if distance>1 then
        -- The car cannot decelerate to the node it already occupies, so skip
        -- the anchor node; every reachable node votes its braking need.
        local coastPred=math.sqrt(math.max(0,base-2*coastDecel*distance))
        local req=(coastPred*coastPred-ceiling*ceiling)/(2*distance)
        if req>maxBrake then
          maxBrake=req
          info={limitingPlanIndex=i,limitingPathIndex=n.pathidx,limitingDistanceM=distance,ceilingMps=ceiling,predictedCoastMps=coastPred}
        end
        if projAcc then
          -- Engine pull is short-lived: aero drag eats the surplus within a
          -- couple of seconds, so apply the pull only over a persistence
          -- horizon (~1.5 s of travel) and coast-decay the rest. Projecting
          -- the launch pull to the full horizon made even the T13 launch and
          -- Hatzenbach coast (325 unnecessary samples in the v3 run) while
          -- targets sat far above the car.
          local persist=math.min(distance,ego.speed*1.5)
          local thrPred=math.sqrt(math.max(0,base+2*projAcc*persist-2*coastDecel*(distance-persist)))
          local treq=(thrPred*thrPred-ceiling*ceiling)/(2*distance)
          if treq>maxCut then maxCut=treq end
          if distance<=ego.speed*COAST_WINDOW and treq>0 then closePowerConflict=true end
          -- Reserve the distance needed to load the pedal, including the
          -- speed gained if throttle is held through that period.
          if req>0 then
            if useMeasuredRamp and n.gt3SurfaceForceActive and not n.manSpeed and ceiling==n.gt3HorizontalSpeed and n.gt3HorizontalSpeed<n.gt3VerticalSpeed then
              local work=M.brakeWorkAfterDelay(distance,ego.speed,braking,rampRise,
                math.max(.02,math.min(.06,dt)),math.max(0,projAcc+coastDecel))
              if req*distance>work then urgent=true end
              result.brakeRampPreviewUsed=true
            else
              local rampDistance=math.min(distance,ego.speed*BRAKE_RAMP_TIME)
              local lostBrake=(braking+projAcc+coastDecel)*rampDistance
              if req*distance+lostBrake>braking*distance then urgent=true end
            end
          end
        end
      end
      if distance>=horizon then seenPreview=true;break end
    end
    local engage=braking*engageFraction
    local release=math.min(braking,baseBraking)*(BRAKE_RELEASE_FRACTION+(.74-BRAKE_RELEASE_FRACTION)*raceWeight)
    result.coastRequiredDecelMps2=maxBrake>-math.huge and maxBrake or nil
    result.powerRequiredDecelMps2=maxCut>-math.huge and maxCut or nil
    result.brakeBudgetMps2=braking;result.brakeEngageMps2=engage;result.brakeReleaseMps2=release
    local wasBraking=M.brake or ((last.brake or 0)>.15 and (last.throttle or 0)<.01)
    local nearbyPowerConflict=canReplanBrake and maxBrake>0 and maxCut>braking
      and info and info.limitingDistanceM<=ego.speed*1.2
    local strongNativeBrake=nearbyPowerConflict and brake>=.8
    -- Blend the engine-pull projection's protection through turn-in. The
    -- coast and brake-ramp estimates still enforce the geometric limit.
    local protectiveBackstop=raceWeight<1 and maxCut>braking*(1+raceWeight)
    local entryCoastExpired=strongNativeBrake and M.entryCoastTime>=COAST_WINDOW and maxBrake>release
    if maxBrake>=engage or (wasBraking and maxBrake>release) or urgent or protectiveBackstop or entryCoastExpired then
      M.brake=true;M.physicalBrake=usingPhysicalBudget or false;M.entryCoastTime=0
      result.action='brake';result.reason='coast_exceeds_future_ceiling'
      result.requiredDecelMps2=math.max(0,maxBrake);result.resistanceMps2=coastDecel;result.coastMeasurementAgeSim=M.age
      if info then for k,v in pairs(info) do result[k]=v end end
      local demand=(urgent or protectiveBackstop or entryCoastExpired) and math.max(engage,maxBrake) or maxBrake
      local pedal=math.min(1,demand/braking)
      local torquePedal,torqueGain
      if plan.gt3BrakeActuator then torquePedal,torqueGain=plan.gt3BrakeActuator.pedal(demand,braking,wheels and wheels.wheels) end
      if torquePedal and torquePedal<pedal then
        result.brakeTorqueBaselinePedal=pedal;result.brakeTorqueActuatorGain=torqueGain
        pedal=torquePedal
      elseif M.brakeResponse and loadedWheels==4 and not unsettled and lateralG and math.abs(lateralG)<.6 then
        local corrected,gain=M.brakeResponse.pedal(demand,braking,ego.speed,ego.staticFrictionCoef or .3)
        if corrected and corrected<pedal then
          result.brakeResponseBaselinePedal=pedal;result.brakeResponseGain=gain
          pedal=corrected
        end
      end
      return 0,pedal,result
    end
    M.brake=false;M.physicalBrake=false
    -- A strong native brake request and a nearby physical limit can make
    -- continued power infeasible before the coasting demand reaches bite.
    local powerReentryConflict=nearbyPowerConflict and (last.throttle or 1)<.05
    if canPush and not wasBraking and drive>.01 and (powerReentryConflict or strongNativeBrake or (closePowerConflict and maxBrake<=0))
      and M.entryCoastTime<COAST_WINDOW then
      M.entryCoastTime=M.entryCoastTime+math.max(0,dt)
      result.action='coast';result.reason='short_entry_coast'
      if powerReentryConflict or strongNativeBrake then
        result.powerReentryBlocked=powerReentryConflict or nil
        result.powerContinuationBlocked=strongNativeBrake and not powerReentryConflict or nil
        result.limitingPathIndex=info.limitingPathIndex;result.limitingDistanceM=info.limitingDistanceM
      end
      return 0,0,result
    end
    if not closePowerConflict and not powerReentryConflict and not strongNativeBrake then M.entryCoastTime=0 end
    if canPush and seenPreview then
      result.action=drive>=.95 and 'full_throttle' or 'partial_throttle';result.reason='native_power_coast_headroom'
      result.requiredDecelMps2=math.max(0,maxBrake)
      return drive,0,result
    end
    if plan.gt3NativePowerPace and not wasBraking and not unsettled and throttle>0 and maxBrake<=release then
      result.reason='native_power_coast_headroom'
      result.requiredDecelMps2=math.max(0,maxBrake)
      return throttle,0,result
    end
    if seenPreview then
      result.reason='coast_meets_preview';result.previewM=distance;result.resistanceMps2=coastDecel
    else
      result.reason='insufficient_preview'
    end
    return throttle,brake,result
  end
  if not plan.targetSpeed or ego.speed-plan.targetSpeed>3 then result.reason='large_speed_error';return throttle,brake,result end
  local distance=0
  local horizon=math.max(100,ego.speed*4,ego.speed*ego.speed/(2*braking)+ego.speed*.3)
  if not plan[plan.planCount] or (plan[plan.planCount].speed or 0)<.5 then result.reason='route_end';return throttle,brake,result end
  local minimum=math.huge
  for i=1,plan.planCount-1 do
    local n=plan[i]
    if i>1 then distance=distance+(plan[i-1].length or 0)*(i==2 and (1-math.max(0,math.min(1,plan.egoXnormOnSeg or 0))) or 1) end
    if not n.pos or not n.gt3HorizontalSpeed or not n.gt3VerticalSpeed then result.reason='missing_physical_ceilings';return throttle,brake,result end
    local ceiling=math.min(n.gt3HorizontalSpeed,n.gt3VerticalSpeed,math.sqrt(math.max(0,n.gt3CrestCapSq or math.huge)),n.manSpeed or math.huge,plan.trafficTargetSpeed or math.huge)
    if plan.stopSeg and plan.stopSeg<=i then ceiling=0 end
    -- Potential energy follows the actual planned elevation. Coasting drag
    -- decays the prediction even without a fresh measurement.
    local predicted=math.sqrt(math.max(0,ego.speed*ego.speed-2*coastDecel*distance-2*9.80665*(n.pos.z-ego.pos.z)))
    local margin=ceiling-predicted;minimum=math.min(minimum,margin)
    if margin<.5 then
      result.reason='coast_exceeds_future_ceiling';result.marginMps=minimum
      result.limitingPlanIndex=i;result.limitingPathIndex=n.pathidx
      result.limitingDistanceM=distance;result.ceilingMps=ceiling;result.predictedCoastMps=predicted
      result.resistanceMps2=coastDecel;result.coastMeasurementAgeSim=M.age
      return throttle,brake,result
    end
    if distance>=horizon then
      -- A clear preview canceled the native trim. End the previous braking
      -- phase so its lower release threshold cannot reapply the brake.
      M.brake=false;M.physicalBrake=false;M.entryCoastTime=0
      result.action='coast'
      result.reason='coast_meets_preview';result.marginMps=minimum;result.previewM=distance;result.resistanceMps2=coastDecel
      return 0,0,result
    end
  end
  result.reason='insufficient_preview'
  return throttle,brake,result
end
return M
