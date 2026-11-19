-- Coast feasibility against native physical ceilings, not sector speed labels.
-- Positive-pedal guard v3, three steps:
--  1. Coast projection: if even coasting cannot meet a previewed ceiling,
--     brake exactly the required deceleration (net of the drag coasting
--     already provides), proportional, latched with hysteresis.
--  2. Throttle projection: if holding the native throttle would arrive at a
--     ceiling too fast, lift the throttle proportionally - at the boundary
--     this drives the car at the exact feasible arrival rate instead of
--     flap-chopping throttle and brake; reaching 0 becomes a plain coast.
--  3. Otherwise the native command passes untouched.
-- v3.2 lessons (run 20261111T044459Z, 431.8 s to Galgenkopf, -10 s vs v3 lap):
-- the guard engaged brake at 0.5 m/s^2 of requirement and feather-braked
-- 0.08-0.15 for entire corner approaches (1017 of 1734 brake samples under
-- 1 m/s^2, Kallenhard ~25 s straight) - braking early and gently loses ~0.8 s
-- per braking zone versus coasting deep and braking once at racing decel, and
-- both strategies arrive at the same ceiling. Engage is now a fraction of
-- braking capability. The lap census also showed the plan braking profile at
-- .75 of capability and corner ceilings double-discounted (grip reserve .93
-- x legacy .95) while live grip measured 15-20 percent above budget - both
-- raised in the surface/grip planners.
-- v3.1 lessons (run 20261111T035120Z, first complete lap, 466 s vs 410 s
-- envelope): the sampler stored observed acceleration with gravity still in
-- it while the projection re-added the slope from plan elevations - on every
-- descent the predicted arrival exploded and the guard coasted under targets
-- 30+ km/h above the car (1924 of 2694 coast samples, ~2.2 min/lap); and the
-- launch pull was projected to the full horizon although aero drag eats it
-- within ~1.5 s, coasting the T13 launch and Hatzenbach. The pull is now
-- stored gravity-free and applied over a persistence horizon only, and the
-- unmeasured coast estimate follows real aero (quadratic, cap 3.5).
-- v2 lessons (runs 20261111T030552Z + 20261111T032805Z): assuming zero coast
-- drag made predictions ignore engine braking (92% of interventions ran
-- drag-less), the fixed minimum brake turned 0.6-0.9 m/s^2 requirements into
-- 0.12-brake drag all lap (launch straight, Foxhole crest), and the
-- engage-threshold crossing flap-chopped brake 0.12 <-> throttle 0.98 every
-- ~0.3 s - the pedal flapping at 250 km/h in Kesselchen unsettled the car
-- into a wall at node 556.
local M={}
local BRAKE_ENGAGE_FRACTION=.55
local BRAKE_RELEASE_FRACTION=.40
local BRAKE_MIN=.08
function M.reset()
  if M.brakeResponse then M.brakeResponse.reset() end
  M.brakeResponse=nil;M.elapsed=0;M.physicalBrake=false
  M.previousSpeed=nil;M.previousGear=nil;M.measureSpeed=nil;M.coastTime=0;M.age=math.huge;M.resistance=0;M.gear=nil;M.thrAccel=nil;M.brake=false;M.liftApplied=nil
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
    and (plan.gt3PhysicalProfileMin or 0)>ego.speed+3
    and math.abs(plan.gt3PhysicalLateralAccel or math.huge)<.5*9.80665
  local usingPhysicalBudget=plan.gt3PhysicalBrakeBudget and plan.gt3BrakeActuator
    and (physicalApproach or (M.brake and M.physicalBrake))
  -- The same force solver already budgets banking, aero, tyre condition and
  -- combined lateral demand. Do not impose a lower raw-mu braking budget
  -- while its unsmoothed backward profile still has a reaction margin.
  local braking=usingPhysicalBudget and math.max(baseBraking,math.min(baseBraking*2,plan.gt3PhysicalBrakeBudget)) or baseBraking
  -- The surface solver already reserves combined-force braking headroom.
  -- On a low-lateral approach with native speed headroom, avoid applying
  -- the guard's earlier trim point over that solved profile. Keep the full
  -- physical ceiling scan and arm before the fixed brake budget is exhausted.
  local anchor=plan[1]
  local raceApproach=plan.gt3RaceClearAir==true and (not anchor or anchor.gt3SurfaceForceActive~=false)
    and (not anchor or not anchor.curvature or math.abs(anchor.curvature)*ego.speed*ego.speed<.5*9.80665)
    and (plan.targetSpeed or 0)>ego.speed+3
  local engageFraction=(usingPhysicalBudget or raceApproach) and .75 or BRAKE_ENGAGE_FRACTION
  local releaseFraction=usingPhysicalBudget and BRAKE_RELEASE_FRACTION or (raceApproach and .72 or BRAKE_RELEASE_FRACTION)
  result.raceApproachHeadroom=raceApproach or false
  result.physicalApproachHeadroom=physicalApproach or false
  result.physicalBrakeBudgetMps2=usingPhysicalBudget and braking or nil
  if brake<=0 then
    local maxBrake,maxCut,info,seenPreview,distance=-math.huge,-math.huge,nil,false,0
    local horizon=math.max(100,ego.speed*4)
    -- Throttle projection uses the measured pull; when unknown, fall back to
    -- plain coasting rather than pretending the car holds speed for free.
    local projAcc=throttle>.01 and math.max(M.thrAccel or -coastDecel,-coastDecel) or nil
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
          if ceiling-coastPred<-.3 then
            info={limitingPlanIndex=i,limitingPathIndex=n.pathidx,limitingDistanceM=distance,ceilingMps=ceiling,predictedCoastMps=coastPred}
          end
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
        end
      end
      if distance>=horizon then seenPreview=true;break end
    end
    -- Late braking: coasting is free and braking costs time, so the guard
    -- keeps coasting until the requirement is a real fraction of braking
    -- capability instead of feather-braking from the first 0.5 m/s^2 of
    -- overshoot. The feedback loop still paces arrival at the ceiling - it
    -- just starts at a racing braking point. Run 20261111T044459Z: 1017 of
    -- 1734 guard-brake samples carried requirements under 1 m/s^2 - seconds
    -- of trim drag per corner (Kallenhard feather-braked 0.08-0.15 for 25 s).
    -- v3.5: raise raceApproach engage to 5.5 m/s² (from 3.5) and release to
    -- 3.6 m/s² (from 2.0).  The 3.5 threshold still fired on 0.05-0.15 pedal
    -- feather-braking throughout every fast sweeper (Kesselchen, Fuchsröhre,
    -- Brünnchen, Flugplatz) where the car should be flat-out.  5.5 m/s² is
    -- ~58 % of the peak braking budget and only engages when a real correction
    -- is unavoidable; it still catches Nordkehre, Einfahrt, and every hard
    -- braking zone without phantom trim events on the high-speed sectors.
    local engage=math.max(raceApproach and 5.5 or .5,braking*engageFraction)
    -- Trail release. The old formula resolved to .72*braking for a racing
    -- approach, i.e. the pedal dropped from .72 straight to zero the moment
    -- average demand dipped under the engage threshold - a cliff, not a
    -- trail, and it re-armed almost immediately so the brake flapped against
    -- its own engage point. Releasing at a small fraction lets the pedal
    -- trace .75 -> ~.15 into the apex and keeps the application continuous.
    local release
    if usingPhysicalBudget then release=math.max(1.6,baseBraking*.20)
    elseif raceApproach then release=math.max(1.2,braking*.16)
    else release=math.max(.3,braking*BRAKE_RELEASE_FRACTION) end
    result.coastRequiredDecelMps2=maxBrake>-math.huge and maxBrake or nil
    result.powerRequiredDecelMps2=maxCut>-math.huge and maxCut or nil
    result.brakeBudgetMps2=braking;result.brakeEngageMps2=engage;result.brakeReleaseMps2=release
    -- Entry ladder v4: flat, then brake. There is no throttle-feather state.
    --
    -- maxBrake is the deceleration that coasting from this point could not
    -- provide, i.e. the brake pressure the geometry demands now. The old lift
    -- branch instead feathered the throttle whenever the full-throttle
    -- projection (maxCut) exceeded a fraction of capability, which fired
    -- hundreds of metres early: the car coasted the whole approach 40+ km/h
    -- under its own current target and then braked late anyway (run
    -- 20261118T052728Z: 9.9% of the lap in coast, median 12.6 m/s below the
    -- live target while coasting; Hatzenbach 16%, Fuchsroehre 19.5%,
    -- Ex-Muehle 18.7%; T13 launch 76% partial throttle).
    --
    -- Lifting early is never faster: coasting and a late brake arrive at the
    -- same ceiling, and the late brake carries more speed for the whole
    -- approach. A driver holds the throttle to the braking point, brakes once
    -- at the pressure the corner asks for, then trails it off - which the
    -- pedal law below already does. maxCut is kept as a hard backstop for the
    -- case where holding throttle would need more than the whole brake budget.
    local wasBraking = M.brake or (last and last.brake and last.brake > 0.1)
    local stopNow = maxBrake>engage or (maxCut>-math.huge and maxCut>braking)
    if (wasBraking and maxBrake>release) or stopNow then
      M.brake=true;M.physicalBrake=usingPhysicalBudget or false;M.cut=false;M.liftApplied=nil
      result.action='brake';result.reason='coast_exceeds_future_ceiling'
      result.requiredDecelMps2=math.max(0,maxBrake);result.resistanceMps2=coastDecel;result.coastMeasurementAgeSim=M.age
      if info then for k,v in pairs(info) do result[k]=v end end
      -- Pedal follows the requirement, so it starts at the corner's actual
      -- pressure and trails out as the speed error closes.
      local demand=math.max(maxBrake,0)
      if stopNow and demand<engage*.5 then demand=engage*.5 end
      local pedal=math.max(BRAKE_MIN,math.min(1,demand/braking))

      local torquePedal,torqueGain
      if plan.gt3BrakeActuator then torquePedal,torqueGain=plan.gt3BrakeActuator.pedal(maxBrake,braking,wheels and wheels.wheels) end
      if torquePedal and torquePedal<pedal then
        result.brakeTorqueBaselinePedal=pedal;result.brakeTorqueActuatorGain=torqueGain
        pedal=torquePedal
      elseif M.brakeResponse and loadedWheels==4 and not unsettled and lateralG and math.abs(lateralG)<.6 then
        local corrected,gain=M.brakeResponse.pedal(maxBrake,braking,ego.speed,ego.staticFrictionCoef or .3)
        if corrected and corrected<pedal then
          result.brakeResponseBaselinePedal=pedal;result.brakeResponseGain=gain
          pedal=corrected
        end
      end
      return 0,pedal,result
    end
    M.brake=false;M.physicalBrake=false
    if plan.gt3NativePowerPace and not wasBraking and not unsettled and throttle>0 and maxBrake<=release then
      M.liftApplied=nil
      result.reason='native_power_coast_headroom'
      result.requiredDecelMps2=math.max(0,maxBrake)
      return throttle,0,result
    end
    -- v4 removes the proportional-lift branch entirely. Every earlier
    -- revision of it (scaled against engine pull in v3.4, then against
    -- braking capability in v3.5) eventually produced the same signature: a
    -- throttle plateau well before the braking point, the car 10-45 km/h
    -- under its live target, then a late brake. Padding a long coast ahead
    -- of a corner can never gain time - the brake is what stops the car, and
    -- delaying it keeps the whole approach faster. The pedal law reaches the
    -- brake on its own: maxBrake is computed from the full preview and uses
    -- the surface colours, so the engage point is already the racing braking
    -- point, and the pedal traces the required deceleration down to the
    -- release threshold instead of dropping to zero at the boundary.
    M.liftApplied=nil
    if seenPreview then
      if throttle<=.01 then result.action='coast' end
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
      if throttle<=.01 then result.action='coast' end
      result.reason='coast_meets_preview';result.marginMps=minimum;result.previewM=distance;result.resistanceMps2=coastDecel
      return 0,0,result
    end
  end
  result.reason='insufficient_preview'
  return throttle,brake,result
end
return M
