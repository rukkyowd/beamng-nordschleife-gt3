-- Tactical traffic layer for the standalone trajectory planner.
--
-- The trajectory planner owns steering and pedals on the surveyed racing
-- line.  This module only decides two things for it when another car is
-- near:
--   * a speed cap from the existing rolling following model, and
--   * a lateral offset in the planner's own lateral frame.
--
-- It deliberately reuses nativeRacecraft's road-height, threat, relation and
-- following primitives so a car that is on another level or another piece of
-- tarmac is not treated as a battle opponent.

local M={}
local racecraft=require('gt3/nativeRacecraft')
local battlePath=require('gt3/raceSoloBattlePath')
local trafficModel=require('gt3/raceTraffic')
local abs,min,max=math.abs,math.min,math.max
local function clamp(x,a,b) return max(a,min(b,x)) end
local function dot(a,b)
  return a[1]*(b.x or b[1])+a[2]*(b.y or b[2])+a[3]*(b.z or b[3])
end

local CLEAR='clear'
local FOLLOW='follow'
local HOLD='hold_lane'
local ATTACK='attack'
-- Per-car census of why a pass attempt stopped before a path was committed.
-- The recorder carried only the outcome (mode, gap, cap), so a car sitting in
-- a train could not say which gate held it. Counters are per module instance,
-- which is per vehicle, and survive reset() so one run is one census.
M.rejections={}
local function tally(reason)
  M.rejections[reason]=(M.rejections[reason] or 0)+1
  M.lastRejection=reason
  return nil
end
local DEFEND='defend'

-- Start weaving only once the car is genuinely closing on the opponent, and
-- keep a committed side while the opponent is still within release range.
-- Attacking is a commitment, not a patient filter. Start looking a full
-- vehicle earlier, hold the attack further out, and commit with a much
-- smaller closing-speed requirement. Path safety still gates every pull-out.
local ATTACK_RANGE=110
local ATTACK_RELEASE=155
local AWARENESS_RANGE=260
local COMMIT_SPEED=0.0
local STANDSTILL_GAP=2.5
local HOLD_GAP=3.75
-- A car that has already stopped behind a stationary obstruction cannot build
-- the speed a normal pull-out assumes. While a checked lane round that
-- obstruction is committed, let it crawl instead of sitting at zero.
local CRAWL_SPEED=4
local REACTION_TIME=.4
local LEAD_BRAKING=11
local COLLISION_HORIZON=1.25
local MERGE_CLEARANCE=3
-- Keep a completed pass lane when another car occupies it within the time
-- needed to reach that car. A fixed 40 m window is less than a second at GT3
-- speed and causes needless merge/re-attack oscillation in a close train.
local TRAIN_HANDOFF_TIME=1.35
local TRAIN_HANDOFF_MAX=110
-- Corner-to-corner acceptance: arrive at least this much earlier than the
-- rival's predicted arrival and carry this much more exit speed.
local CORNER_FORECAST_WIN_S=.02
local CORNER_FORECAST_EXIT_MPS=.20

function M.reset()
  M.mode=CLEAR
  M.offsetM=0
  M.speedCap=nil
  M.opponentId=nil
  M.threat=0
  M.side=nil
  M.sideAge=0
  M.gap=nil
  M.clock=0
  M.egoStation=nil
  M.opponentTracks={}
  M.followers={}
  M.opponentFrames={}
  M.holds={}
  M.pass=nil
  M.passRetry=nil
  M.pathCheckIn=0
  M.lastRejection=nil
  M.pathRejection=nil
  M.pathCandidates=nil
  M.pathCandidateStation=nil
  M.departureForecast=nil
  M.cornerDecision=nil
  M.backoff=nil
  M.cover=nil
  M.coverCheckIn=0
  M.coverRejection=nil
  M.overlapLane=nil
  M.overlapReturn=nil
  M.overlapCheckIn=0
  M.overlapSpacing=nil
  M.overlapSpacingIn=0
  M.passSetup=nil
  M.passSetupCheck=0
  M.coveredOpponent=nil
  M.switchback=nil
  M.coveredPassSeen=false
end
M.reset()

local function preferredOffset(reference)
  return (reference.preferred[1]-reference.center[1])*reference.left[1]
    +(reference.preferred[2]-reference.center[2])*reference.left[2]
    +(reference.preferred[3]-reference.center[3])*reference.left[3]
end

-- Room to the positive and negative side of the surveyed preferred line,
-- expressed in the same lateral direction as the planner's offset scalar.
local function lateralRoom(reference,useRoad)
  local align=dot(reference.left,reference.lateral)
  local preferred=preferredOffset(reference)
  local hi=(useRoad and reference.roadHigh) or reference.high
  local lo=(useRoad and reference.roadLow) or reference.low
  local left=hi-preferred
  local right=preferred-lo
  if align>=0 then return max(0,left),max(0,right) end
  return max(0,right),max(0,left)
end

local function nearestOpponent(objects,ego,allowEarlyDefense,defenseRange,battlePathEnabled,joint,awareness)
  local ahead,bestAhead=math.huge,nil
  local asideDistance,aside=math.huge,nil
  local behindDistance,bestBehind=math.huge,nil
  local draftGap
  -- Count the close pack separately from the wider forward/side/rear field.
  -- One target is enough to act on, but a driver in a train has to know it is
  -- in one and keep awareness of traffic arriving from behind.
  local nearby,nearestRear,nearestAhead=0,math.huge,math.huge
  local awareAhead,awareAlongside,awareBehind=0,0,0
  for _,car in ipairs(objects or {}) do
    local forward,lateral,longitudinal,bodyLength,width,closing=racecraft.vehicleRelation(ego,car)
    if forward then
      if abs(longitudinal)<60 then nearby=nearby+1 end
      if abs(longitudinal)<AWARENESS_RANGE then
        if longitudinal>bodyLength then awareAhead=awareAhead+1
        elseif longitudinal< -bodyLength then awareBehind=awareBehind+1
        else awareAlongside=awareAlongside+1 end
      end
      if longitudinal<=0 then
        nearestRear=min(nearestRear,max(0,-longitudinal-bodyLength))
      else
        nearestAhead=min(nearestAhead,max(0,longitudinal-bodyLength))
      end
      if longitudinal>0 and forward<90 and abs(lateral)<width+2.5 and (not draftGap or forward<draftGap) then
        draftGap=forward
      end
      local threat=racecraft.trafficThreat(ego,car)
      -- A car that is merely matching pace is still a pass target. Waiting
      -- for a closing-threat score makes the chaser follow until it is almost
      -- touching the leader, which throws away the approach speed.
      local matched=battlePathEnabled and closing>=-1.5
      if longitudinal>0 and forward<(awareness and AWARENESS_RANGE or ATTACK_RELEASE)
        and (threat>=racecraft.THREAT_SCORE or forward<45 or matched) and forward<ahead then
        ahead=forward
        bestAhead={car=car,forward=forward,lateral=lateral,longitudinal=longitudinal,
          bodyLength=bodyLength,width=width,closing=closing,threat=threat}
      end
      -- The staggered rolling lanes are 4.4 m apart. Claim the observed
      -- lane before either car steers toward the preferred line.
      if abs(longitudinal)<bodyLength+.5 and abs(lateral)<width+(joint and 2.8 or 1.0)
        and -longitudinal<asideDistance then
        asideDistance=-longitudinal
        aside={car=car,forward=forward,lateral=lateral,longitudinal=longitudinal,
          bodyLength=bodyLength,width=width,closing=closing,threat=threat}
      end
      local defense=racecraft.defenseThreat(ego,car)
      local behindGap=-longitudinal-bodyLength
      local early=allowEarlyDefense and behindGap>1 and behindGap<defenseRange-ego.length and closing>1.25
        and behindGap/(closing+2)<4.5 and abs(lateral)<width*.75
      if early then defense=max(defense,racecraft.THREAT_SCORE) end
      if defense>=racecraft.THREAT_SCORE and -longitudinal<behindDistance then
        behindDistance=-longitudinal
        bestBehind={car=car,forward=forward,lateral=lateral,longitudinal=longitudinal,
          bodyLength=bodyLength,width=width,closing=closing,threat=defense,distance=-longitudinal}
      end
    end
  end
  return bestAhead,aside,bestBehind,draftGap,nearby,nearestRear<math.huge and nearestRear or nil,
    awareAhead,awareAlongside,awareBehind,nearestAhead<math.huge and nearestAhead or nil
end

-- Pick the side with the most room after the required centre separation.
-- `edge` keeps the chosen centre line far enough from the road edge for the
-- car body, not just for its centre point. Returns nil when neither side can
-- carry the car through the gap.
local function chooseSide(opponentLat,width,egoWidth,roomPositive,roomNegative,edge)
  local separation=max(width,egoWidth)+.35
  local positiveTarget=opponentLat+separation
  local negativeTarget=opponentLat-separation
  local positiveRoom=roomPositive-positiveTarget
  local negativeRoom=negativeTarget+roomNegative
  if positiveRoom<edge and negativeRoom<edge then return nil end
  if positiveRoom>=negativeRoom then return 1,positiveTarget end
  return -1,negativeTarget
end

-- Inside of the next bend, used only for a short defensive cover move.
local function insideLine(surface,reference,speed,horizon)
  local best,bestCurve=0,0
  local previous
  for look=15,horizon or 70*max(1,speed/60),5 do
    local row=surface.sampleAtStation(reference.s+look)
    if not row or row.junction then break end
    if previous and previous*row.kL>0 then
      local sustained=min(abs(previous),abs(row.kL))
      if sustained>bestCurve then bestCurve=sustained;best=row.kL>0 and 1 or -1 end
    end
    previous=row.kL
  end
  return bestCurve>=.0025 and best or 0
end

local function unwrapStation(station,near,length)
  return near+(station-near+length*.5)%length-length*.5
end

local function projectedOpponent(surface,reference,ego,car,worldLongitudinal)
  local length=surface.profile and surface.profile.lengthM
  local position=car.posMiddle or car.pos
  if not length or not surface.project or not position then return nil end
  local cached=M.opponentFrames[car.id]
  if cached~=nil then
    if cached then return cached.frame,cached.along,cached.offset end
    return nil
  end
  M.opponentFrames[car.id]=false
  local prior=M.opponentTracks[car.id]
  local velocity=car.vel
  local speedSq=velocity.x^2+velocity.y^2+velocity.z^2
  local direction=speedSq>16 and car.dirVec or nil
  local observed=car.snapshotTime or M.clock
  local age=prior and observed-prior.time
  local predicted=age and age>=0 and age<.6 and prior.station+prior.speed*age or nil
  local frame=surface.project(position,{direction=direction,station=predicted})
  if not frame or (direction and dot(frame.tangent,direction)<.45) then return nil end
  local egoStation=M.egoStation or reference.s
  local station=unwrapStation(frame.s,predicted or egoStation,length)
  local along=station-egoStation+ego.length*.5
  if abs(along-worldLongitudinal)>=30 then return nil end
  local offset=dot(frame.lateral,position)-dot(frame.lateral,frame.preferred)
  local speed=dot(frame.tangent,velocity)
  local acceleration=predicted and prior.acceleration or 0
  if predicted and age>0 then
    local change=clamp((speed-prior.speed)/age,-15,10)
    acceleration=acceleration+(change-acceleration)*min(1,age/.25)
  end
  -- The map cache can initially report zero velocity for a car that has
  -- already been placed at rolling speed. Require a consistent pair of
  -- observations before that speed can trigger a new tactical move.
  local velocityConfirmed=predicted and abs(speed-prior.speed)<=1+15*age
  M.opponentTracks[car.id]={station=station,time=observed,speed=speed,acceleration=acceleration,
    velocityConfirmed=velocityConfirmed}
  M.opponentFrames[car.id]={frame=frame,along=along,offset=offset}
  return frame,along,offset
end

-- Test the lateral sweep during the closing interval, not before it. A car
-- can cross the current lane well before either body could reach the other.
local function closingOverlap(gap,lateral,drift,width,closing,buffer,braking,speed)
  if closing<=.35 then return false end
  local horizon=clamp(speed/15,2.5,4.5)
  local stopRoom=buffer+closing*REACTION_TIME+closing^2/(2*braking)
  local arrival=max(0,(gap-stopRoom)/closing)
  if arrival>horizon then return false end
  local leaving=min(horizon,max(arrival,(gap+2)/closing))
  local first=lateral+drift*min(arrival,1.8)
  local last=lateral+drift*min(leaving,1.8)
  return first*last<=0 or min(abs(first),abs(last))<width+.35
end

local function followingConstraints(surface,reference,egoOffset,objects,ego,braking,dt,joint,awareness,raceSpacing)
  local strongest,hardest
  local prediction=joint and raceSpacing
  local nextFollowers={}
  local holds={}
  local constraints={}
  local contacts={}
  local observations=awareness and {} or nil
  for _,car in ipairs(objects or {}) do
    if car.touching then contacts[#contacts+1]=car.id end
    local forward,lateral,longitudinal,_,width=racecraft.vehicleRelation(ego,car)
    if forward and longitudinal>0 and forward<((awareness or prediction) and AWARENESS_RANGE or 160) and car.vel then
      local leadSpeed=max(0,ego.dirVec.x*car.vel.x+ego.dirVec.y*car.vel.y+ego.dirVec.z*car.vel.z)
      local ev=ego.vel
      local relativeLateral=ego.rightVec.x*(car.vel.x-ev.x)+ego.rightVec.y*(car.vel.y-ev.y)
        +ego.rightVec.z*(car.vel.z-ev.z)
      local frame,along,offset=projectedOpponent(surface,reference,ego,car,longitudinal)
      local roadAligned=frame and (along>ego.length or joint)
      if roadAligned then
        -- At overlap the local longitudinal gap can stay in the car frame,
        -- while the surveyed lateral coordinates still separate both lanes.
        if along>ego.length then forward=along-ego.length*.5 end
        lateral=offset-egoOffset
        leadSpeed=max(0,dot(frame.tangent,car.vel))
        relativeLateral=dot(frame.lateral,car.vel)-dot(reference.lateral,ev)
      end
      local projected=lateral+relativeLateral*min(1.2,max(0,forward)/max(2,ego.speed-leadSpeed))
      local swept=lateral*projected<=0 and 0 or min(abs(lateral),abs(projected))
      local halfLength=(car.length or ego.length)*.5
      local longitudinalReach=halfLength
      if car.dirVec then
        local yaw=abs(ego.rightVec.x*car.dirVec.x+ego.rightVec.y*car.dirVec.y+ego.rightVec.z*car.dirVec.z)
        local alignment=abs(ego.dirVec.x*car.dirVec.x+ego.dirVec.y*car.dirVec.y+ego.dirVec.z*car.dirVec.z)
        width=max(width,ego.width*.5+(car.width or ego.width)*.5*alignment+halfLength*yaw)
        longitudinalReach=max(halfLength,halfLength*alignment+(car.width or ego.width)*.5*yaw)
      end
      local gap=forward-longitudinalReach
      local buffer=STANDSTILL_GAP+.18*leadSpeed
      local crossing=swept<width+.35
      local stopRoom=awareness and car.hasVelocity~=false and 2.5*clamp((6-leadSpeed)/5.55,0,1) or 0
      local occupied=(awareness or prediction) and closingOverlap(gap,lateral,relativeLateral,width,ego.speed-leadSpeed,
        buffer+stopRoom,braking,ego.speed)
      -- Detect converging lanes before the short collision sweep. Only
      -- reserve space if the cars will still share the road at overlap.
      local mergeTime=prediction and abs(lateral)>width+.35 and lateral*relativeLateral<0
        and abs(relativeLateral)>.3 and (abs(lateral)-width-.35)/abs(relativeLateral)
      local converging=mergeTime and mergeTime<=2.5 and gap>=0
        and gap-(ego.speed-leadSpeed)*mergeTime>-(ego.length+2*halfLength)
      if crossing or occupied or converging then
        local stopGap=STANDSTILL_GAP+stopRoom
        buffer=buffer+stopRoom
        -- A rival that is not in ego's path is beside it, however small the
        -- longitudinal gap looks: there is no following gap to keep, no pace to
        -- cut and nothing to brake for. Without the clearance test the gap law
        -- braked a car from 226 to 190 km/h for a rival alongside that was
        -- already faster, and the car behind simply drove past.
        local lateralClosing=lateral*relativeLateral<0 and abs(relativeLateral) or 0
        local reactionClearance=roadAligned and abs(lateral)-width-lateralClosing*.5 or nil
        local sideClear=not converging and reactionClearance~=nil and reactionClearance>=.10
          and swept>=width+.10 and car.hasVelocity~=false
        local speed=sideClear and leadSpeed or leadSpeed+(gap-buffer)*.7
        local track=M.opponentTracks[car.id]
        local predictionState
        if prediction and not sideClear and car.hasVelocity~=false then
          local acceleration=frame and track and track.velocityConfirmed and track.acceleration or nil
          predictionState=trafficModel.follow(M.followers[car.id],dt,ego.speed,leadSpeed,gap,
            acceleration,braking,racecraft.desiredFollowingGap(ego.speed),occupied)
          if predictionState then
            nextFollowers[car.id]=predictionState
            speed=min(speed,predictionState.cap)
          end
        elseif raceSpacing and not sideClear and ego.speed>=leadSpeed-.2 then
          local desired=racecraft.desiredFollowingGap(ego.speed)
          if gap<desired then
            speed=min(speed,racecraft.followingSpacingSpeed(leadSpeed,gap,ego.speed))
          end
        end
        if M.backoff and M.backoff.id==car.id and M.clock<M.backoff.expires and gap<M.backoff.gap then
          -- Make room for another attempt without treating the tactical gap
          -- as a collision buffer. The normal following and stop limits
          -- still apply if the lead car actually slows.
          speed=min(speed,leadSpeed-min(1.2,(M.backoff.gap-gap)*.20))
        end
        local closing=max(0,ego.speed-leadSpeed)
        local remaining=max(0,gap-STANDSTILL_GAP)
        local relative=math.sqrt((braking*REACTION_TIME)^2+2*braking*remaining)-braking*REACTION_TIME
        local stoppingRoom=max(0,gap-stopGap)
        local approach=stopRoom>0 and math.sqrt((braking*REACTION_TIME)^2+2*braking*stoppingRoom)
          -braking*REACTION_TIME or relative
        speed=max(0,min(speed,leadSpeed+approach))
        local stopped=leadSpeed<.45 and crossing and gap<=HOLD_GAP+stopRoom
        local held=M.holds[car.id]
        if stopped or held then
          local release=not stopped and (leadSpeed>.8 or gap>HOLD_GAP+stopRoom+.75 or (awareness and not crossing))
          local time=release and (held or 0)+dt or 0
          if time<.25 then holds[car.id]=time;speed=0 end
        end
        local safeSpeed=leadSpeed+relative
        -- With no closing speed braking only hands over the position; a
        -- stopped rival still counts for collision avoidance at a standstill.
        local collision=not sideClear
          and (ego.speed>safeSpeed or gap<STANDSTILL_GAP)
          and (closing>.5 or leadSpeed<.45)
        local demand=collision and min(braking,max(2,
          (ego.speed*ego.speed-safeSpeed*safeSpeed)/(2*max(.25,remaining)),
          gap>0 and gap<STANDSTILL_GAP and ego.speed*ego.speed/(2*max(.25,gap)) or 0)) or 0
        if predictionState then demand=max(demand,predictionState.demand) end
        local row={speedMps=speed,gapM=gap,vehicleId=car.id,brakeDemandMps2=demand,
          predictedGapM=predictionState and predictionState.predictedGap,
          forwardM=forward,leadSpeedMps=leadSpeed,desiredGapM=buffer,lateralM=lateral,
          leadLateralMps=dot((frame or reference).lateral,car.vel),combinedHalfWidthM=width,
          hasVelocity=car.hasVelocity,touching=car.touching}
        row.leadAccelerationMps2=frame and track and track.acceleration or nil
        local lateralOpening=lateral*relativeLateral>0 and abs(relativeLateral) or 0
        row.laneClearanceStable=abs(lateral)-width-lateralClosing*.35>=.15
        row.reactionSideClearanceM=reactionClearance
        if lateralOpening>.3 then
          local clearIn=max(0,width+.35-abs(lateral))/lateralOpening+.15
          if frame and along>ego.length then
            row.predictedSideClearSeconds=clearIn
            row.signedLateralGapM=lateral
          end
          if abs(lateral)>width*.5 then
            local closingRoom=closing*clearIn+.5*(LEAD_BRAKING+4)*clearIn*clearIn+1.25
            row.clearingSafely=clearIn<.8 and gap>closingRoom and speed>0
          end
        end
        if observations then observations[car.id]=row end
        if predictionState or (not awareness and not prediction) or occupied or demand>0 or holds[car.id] or (crossing and car.hasVelocity==false)
          or (crossing and M.backoff and M.backoff.id==car.id and M.clock<M.backoff.expires) then
          constraints[#constraints+1]=row
          if not strongest or speed<strongest.speedMps or (speed==strongest.speedMps and gap<strongest.gapM) then
            strongest=row
          end
        end
        if demand>0 and (not hardest or demand>hardest.brakeDemandMps2) then hardest=row end
      end
    end
  end
  M.holds,M.followers=holds,nextFollowers
  return strongest,hardest,constraints,contacts,observations
end

local function passSeparatesFootprints(path,reference,ego,egoOffset,constraint)
  if constraint.hasVelocity==false or constraint.touching
    or (constraint.reactionSideClearanceM or 0)<.30 then return false end
  local progress=battlePath.advance(path,reference.s)
  local offset=battlePath.offsetAt(path,progress)
  local error=egoOffset-offset
  if abs(error)>.25 then return false end
  local slope=(battlePath.offsetAt(path,progress+1)-battlePath.offsetAt(path,progress-1))*.5
  local errorRate=dot(reference.lateral,ego.gt3FrontVelocity or ego.vel)-slope*ego.speed
  local leadOffset=egoOffset+constraint.lateralM
  local side=constraint.lateralM>0 and -1 or 1
  for i=0,8 do
    local elapsed=i*COLLISION_HORIZON/8
    local drift=error+errorRate*min(elapsed,.5)
    if abs(drift)>.35 then return false end
    local planned=battlePath.offsetAt(path,progress+ego.speed*elapsed)
    local rival=leadOffset+constraint.leadLateralMps*elapsed
    if side*(planned+drift-rival)<constraint.combinedHalfWidthM+.25 then return false end
  end
  return true
end

local function pullOutSpeed(path,station,egoSpeed,egoOffset,constraint)
  -- `followingLimit` can return a lightweight stopping-envelope row for a
  -- synthetic/stale traffic observation. It has gap and speed data but no
  -- lateral footprint. This is only an optional scoring forecast, so skip it
  -- when the full footprint snapshot is unavailable instead of throwing from
  -- updateGFX and interrupting the vehicle's race controller.
  if type(constraint)~='table' or type(constraint.combinedHalfWidthM)~='number'
    or type(constraint.lateralM)~='number' or type(constraint.leadLateralMps)~='number'
    or type(constraint.gapM)~='number' or type(constraint.leadSpeedMps)~='number' then return nil end
  local progress=battlePath.advance(path,station)
  local planned=battlePath.offsetAt(path,progress)
  local trackingError=abs(egoOffset-planned)
  if trackingError>.35 then return nil end
  local required=constraint.combinedHalfWidthM+.35+trackingError
  local leadOffset=egoOffset+constraint.lateralM
  local clearTime
  for i=0,25 do
    local elapsed=i*.1
    local lead=leadOffset+constraint.leadLateralMps*min(elapsed,.7)
    local separation=abs(battlePath.offsetAt(path,progress+egoSpeed*elapsed)-lead)
    if separation>=required then
      clearTime=clearTime or elapsed
    else
      clearTime=nil
    end
  end
  if not clearTime then return nil end
  local horizon=clearTime+REACTION_TIME
  local leadSpeed=constraint.leadSpeedMps
  local brakeTime=min(horizon,leadSpeed/LEAD_BRAKING)
  local leadTravel=leadSpeed*horizon-LEAD_BRAKING*brakeTime*(horizon-.5*brakeTime)
  local speed=(constraint.gapM-STANDSTILL_GAP+leadTravel)/horizon
  -- A slower car takes longer to clear this lane. If the current speed
  -- cannot reach clearance safely, keep the ordinary stopping constraint.
  if speed<egoSpeed then return nil end
  return speed
end

local function passTraffic(surface,objects,ego,reference,egoOffset,awareness)
  local traffic={}
  for _,car in ipairs(objects or {}) do
    local _,lateral,longitudinal,_,width=racecraft.vehicleRelation(ego,car)
    if longitudinal and abs(longitudinal)<(awareness and AWARENESS_RANGE or 180) and car.vel then
      local frame,along,offset=projectedOpponent(surface,reference,ego,car,longitudinal)
      frame, longitudinal, offset=frame or reference, along or longitudinal, offset or egoOffset-lateral
      local halfWidth=max(.5,width-ego.width*.5)+(car.hasVelocity==false and .20 or 0)
      local halfLength=(car.length or ego.length)*.5
      if awareness and car.dirVec then
        local yaw=abs(dot(frame.lateral,car.dirVec))
        local alignment=abs(dot(frame.tangent,car.dirVec))
        halfWidth,halfLength=max(halfWidth,halfWidth*alignment+halfLength*yaw),
          max(halfLength,halfLength*alignment+halfWidth*yaw)
      end
      traffic[#traffic+1]={id=car.id,forward=longitudinal,offset=offset,
        speed=dot(frame.tangent,car.vel),lateralSpeed=dot(frame.lateral,car.vel),
        halfWidth=halfWidth,halfLength=halfLength}
    end
  end
  return traffic
end

local function contestedOpening(traffic,opponent,target,side,ego)
  if not opponent or opponent.forward<=0 then return nil end
  for _,car in ipairs(traffic) do
    local leadGap=opponent.forward-car.forward
    local width=car.halfWidth+ego.width*.5
    local hasPriority=car.forward>.8 or (abs(car.forward)<=.8 and ego.id and car.id<ego.id)
    if car.id~=opponent.id and hasPriority and car.forward<min(90,ego.speed*1.25)
      and leadGap>0 and leadGap<50 and car.speed>opponent.speed+1
      and side*(car.offset-opponent.offset)>width*.5
      and abs(car.offset-target)<width+.35 then
      -- The closer attacker already has a run down this side. Give its
      -- opening priority and leave the opposite side available for checking.
      return car.id
    end
  end
end

local function returnGap(speed)
  return 7+clamp(speed*.05,1,3)
end

local function returnToPreferredPath(surface,reference,ego,egoOffset,slope,pass,traffic,braking,condition,aeroScale,observation)
  local path=battlePath.build(surface,reference,egoOffset,0,slope,ego.speed,pass.id)
  if not path then return nil end
  path.recovery=true
  if pass.path.kind then path.kind='corner_merge' end
  path.gripLimited=condition and not path.kind and true or nil
  path.joint=pass.path.joint
  -- Apply a body gap in both directions at every point where the lanes
  -- meet. Retain the smaller collision envelope for ordinary side-by-side
  -- driving and for corrections already inside the preferred lane.
  if path.joint and abs(egoOffset)>ego.width*.5 then
    path.returnGap=returnGap(ego.speed)
    -- Require a real opening now as well as projected clearance. A
    -- leading car can brake again before we finish the transition.
    for _,other in ipairs(traffic) do
      if abs(other.offset)<ego.width*.5+other.halfWidth+.35
        and abs(other.forward)<ego.length*.5+other.halfLength+path.returnGap then
        return nil
      end
    end
    -- At hairpin speed a short blend across a full lane can exceed the
    -- steering-rate check even on a clear road. Try a gentler one first.
    path.transition=max(path.transition,32)
  end
  if (path.joint and ego.speed>=45) or (observation and ego.speed>=30) then
    path.transition=max(path.transition,min(155,ego.speed*1.95))
  end
  local entryPace,minimumPace
  if observation and condition and surface.profile.driveCalibration and ego.speed>=18 then
    local compare=require('gt3/raceSoloPlanner').passEntrySpeed
    entryPace=function(candidate)
      return compare(surface,reference.s,ego.speed,condition,candidate,
        observation.riskWindows,observation.brakeReserveWindows,aeroScale,observation.driver,observation.gripReserve,
        observation.paceProfile,observation.attackSupport)
    end
    minimumPace=min(ego.speed,entryPace(pass.path))-.75
  end
  local nominal=path.transition
  for _,scale in ipairs(entryPace and {1,1.25,.82,.66} or {1,.82,.66}) do
    path.transition=max(16,nominal*scale)
    local horizon=path.transition+max(8,ego.speed*.15)
    local clearance,_,speedLimit=battlePath.check(surface,path,ego,traffic,braking,0,horizon,true,condition,nil,aeroScale)
    if clearance and (not entryPace or min(speedLimit or math.huge,entryPace(path))>=minimumPace) then
      return path,speedLimit
    end
  end
end

local function holdAbortLane(surface,reference,ego,egoOffset,slope,pass,traffic,braking,condition,aeroScale)
  local target=clamp(egoOffset+ego.speed*slope*.25,-battlePath.MAX_OFFSET,battlePath.MAX_OFFSET)
  local path=battlePath.build(surface,reference,egoOffset,target,slope,ego.speed,pass.id)
  if not path then return nil end
  path.recovery=true
  path.gripLimited=condition and true or nil
  path.transition=clamp(ego.speed*.5,16,34)
  local clear,_,speedLimit=battlePath.check(surface,path,ego,traffic,braking,0,path.transition+8,true,condition,nil,aeroScale)
  if clear then return path,speedLimit end
end

local function retainPassLane(surface,reference,ego,egoOffset,slope,pass,opponent,traffic,braking,condition,observation,horizon,away)
  local target=pass.path.target
  if not condition or (not away and abs(target)<.6) then return nil end
  local side=target<opponent.offset and -1 or 1
  local direction=away and side or (target>0 and -1 or 1)
  -- An inward move consumes shared space. Keep extra tracking room while
  -- alongside, so a series of valid road-edge corrections cannot pinch the pass.
  local separation=ego.width*.5+opponent.halfWidth+(away and .55 or .85)
  local aeroScale=observation and observation.aeroScale
  local minimumPace=min(ego.speed,observation and observation.clearAirPaceMps or ego.speed)-.75
  for _,change in ipairs({.45,.75,1.0}) do
    local inset=target+direction*change
    if abs(inset)<=battlePath.MAX_OFFSET and side*(inset-opponent.offset)>=separation then
      local lane=battlePath.build(surface,reference,egoOffset,inset,slope,ego.speed,pass.id)
      if lane then
        lane.joint,lane.gripLimited=true,true
        lane.passLaneAdjustment=away and 'side_clearance' or 'narrowing'
        lane.transition=max(lane.transition,min(115,ego.speed*1.22))
        local clear=battlePath.check(surface,lane,ego,traffic,braking,0,
          max(horizon,lane.transition+20),false,condition,nil,aeroScale)
        if clear and (not surface.profile.driveCalibration or require('gt3/raceSoloPlanner').passEntrySpeed(
          surface,reference.s,ego.speed,condition,lane,observation.riskWindows,observation.brakeReserveWindows,
          aeroScale,observation.driver,observation.gripReserve,observation.paceProfile,observation.attackSupport)>=minimumPace) then return lane end
      end
    end
  end
end

local function overlapNarrowingDistance(surface,station,target,ego)
  -- Scan the settled lane far enough ahead to find a narrowing while a
  -- small steering correction can still be made on the straight.
  for distance=120,min(410,ego.speed*5.4),10 do
    local row=surface.sampleAtStation(station+distance)
    if not row then break end
    if not row.junction and row.roadLow and row.roadHigh then
      local positive,negative=lateralRoom(row,true)
      local sideRoom=target>0 and positive or negative
      if sideRoom-abs(target)-ego.width*.5<battlePath.MIN_ROAD_MARGIN+.10 then return distance end
    end
  end
end

local function spaceAlongside(surface,reference,ego,egoOffset,objects,constraints,roomPositive,roomNegative,edge,dt,braking,observation)
  M.overlapSpacingIn=max(0,M.overlapSpacingIn-dt)
  local path=M.overlapSpacing
  if path and M.overlapSpacingIn>0 then return path end
  local condition=observation and observation.condition
  local aeroScale=observation and observation.aeroScale
  if path then
    local progress=battlePath.advance(path,reference.s)
    if progress>=path.transition then
      M.overlapLane=path.target
      M.overlapSpacing=nil
      return nil
    end
    local traffic=passTraffic(surface,objects,ego,reference,egoOffset)
    local clear=battlePath.check(surface,path,ego,traffic,braking,progress,
      path.transition-progress+12,false,condition,nil,aeroScale)
    M.overlapSpacingIn=.25
    if clear then return path end
    M.overlapLane=egoOffset
    M.overlapSpacing=nil
    return nil
  end
  if M.overlapSpacingIn>0 or not condition then return nil end
  local nearby
  local approachGap=clamp(ego.speed*.45,8,20)
  for _,row in ipairs(constraints) do
    local clearance=row.reactionSideClearanceM
    if clearance and clearance<.55 and row.gapM<approachGap
      and abs(row.lateralM)>=row.combinedHalfWidthM+.35
      and (not nearby or clearance<nearby.reactionSideClearanceM) then
      nearby=row
    end
  end
  M.overlapSpacingIn=.25
  local move
  if nearby then
    move=nearby.lateralM>0 and -.55 or .55
  elseif abs(egoOffset)>.85 then
    -- Claim usable room toward the preferred line before the outside
    -- narrows, provided the other car can keep its lane throughout.
    local direction=egoOffset>0 and 1 or -1
    for _,distance in ipairs({15,clamp(ego.speed*1.35,20,90)}) do
      local frame=surface.sampleAtStation(reference.s+distance)
      if frame and not frame.junction and frame.roadLow and frame.roadHigh then
        local positive,negative=lateralRoom(frame,true)
        local room=direction>0 and positive or negative
        if room-abs(egoOffset)-edge<.65 then
          move=-direction*.45
          break
        end
      end
    end
  end
  if not move then return nil end
  local target=clamp(egoOffset+move,-min(battlePath.MAX_OFFSET,max(0,roomNegative-edge)),
    min(battlePath.MAX_OFFSET,max(0,roomPositive-edge)))
  if abs(target-egoOffset)<.20 or (target-egoOffset)*move<=0 then return nil end
  local slope=dot(reference.lateral,ego.vel)/max(8,ego.speed)
  path=battlePath.build(surface,reference,egoOffset,target,slope,ego.speed,nearby and nearby.vehicleId or nil)
  if not path then return nil end
  path.gripLimited=true
  path.overlapAdjustment=nearby and 'side_clearance' or 'road_margin'
  local traffic=passTraffic(surface,objects,ego,reference,egoOffset)
  if not battlePath.check(surface,path,ego,traffic,braking,0,path.transition+12,false,condition,nil,aeroScale) then return nil end
  if surface.profile.driveCalibration then
    local entry=require('gt3/raceSoloPlanner').passEntrySpeed(surface,reference.s,ego.speed,condition,path,
      observation.riskWindows,observation.brakeReserveWindows,aeroScale,observation.driver,observation.gripReserve,
      observation.paceProfile,observation.attackSupport)
    if entry<min(ego.speed,observation.clearAirPaceMps or ego.speed)-.75 then return nil end
  end
  M.overlapSpacing=path
  return path
end

-- One owner for the defence window. A fixed 38 m is half a second at 250 km/h,
-- so the window has to grow with speed; the closing-rate gates still reject a
-- car that is not actually coming.
local function defenseWindow(ego,driver)
  return (driver and driver.defenseRangeM) or max(38,min(95,(ego.speed or 0)*1.1))
end

local function coverPath(surface,reference,ego,objects,egoOffset,behind,aside,roomPositive,roomNegative,dt,braking,yielding,cancel,driver,condition,aeroScale,joint)
  M.coverCheckIn=max(0,M.coverCheckIn-dt)
  if M.cover and M.coverCheckIn>0 then return M.cover.path,M.cover.mode,M.cover.speedLimit end
  local defenseRange=not yielding and defenseWindow(ego,driver) or 38
  local coverCurvature=joint and not yielding and condition and ego.speed<42 and .0045 or .002
  if not M.cover then
    if cancel or M.coverCheckIn>0 or not behind or aside or ego.speed<12 or behind.distance>defenseRange then return nil end
    if abs(reference.kL)>coverCurvature then
      if joint then M.coverRejection='curved_entry' end
      return nil
    end
    if joint and not yielding and behind.car.snapshotTime then
      local _,_,longitudinal=racecraft.vehicleRelation(ego,behind.car)
      if longitudinal and behind.car.vel then projectedOpponent(surface,reference,ego,behind.car,longitudinal) end
      local track=M.opponentTracks[behind.car.id]
      if not (track and track.velocityConfirmed) then
        M.coverRejection='unconfirmed_threat'
        return nil
      end
    end
  end
  M.coverCheckIn=.30
  local traffic=passTraffic(surface,objects,ego,reference,egoOffset)
  local slope=dot(reference.lateral,ego.vel)/max(8,ego.speed)
  local cover=M.cover
  if cover then
    local progress=battlePath.advance(cover.path,reference.s)
    local pressured=behind and behind.car.id==cover.id
    for _,other in ipairs(traffic) do
      if other.id==cover.id then
        local clearAhead=other.halfLength+ego.length*.5+MERGE_CLEARANCE
        pressured=pressured or (other.forward>-50 and other.forward<clearAhead)
        if other.forward>=clearAhead then cover.passed=true end
        break
      end
    end
    if cover.mode=='cover_merge' and progress>=cover.path.transition then
      if cover.defending then
        M.coveredOpponent=cover.id
        M.coveredPassSeen=cover.passed==true
        if cover.passed then M.switchback={id=cover.id,station=reference.s,age=0} end
      end
      M.cover=nil
      return nil
    end
    local horizon=cover.defending and clamp(ego.speed*2.1,40,100) or clamp(ego.speed,16,55)
    if cover.mode=='cover_merge' then
      horizon=min(horizon,cover.path.transition-progress+max(8,ego.speed*.15))
    end
    local clear,reason,coverSpeed=battlePath.check(surface,cover.path,ego,traffic,braking,progress,horizon,true,condition,nil,aeroScale)
    M.coverRejection=reason
    cover.speedLimit=coverSpeed or (not clear and max(8,ego.speed-2) or nil)
    local slowingOnCover=cover.defending and coverSpeed and coverSpeed<ego.speed*.95
    local settled=not joint or not cover.defending or progress>=cover.path.transition
    if cover.mode~='cover_merge' and not aside
      and (cancel or (settled and not pressured and abs(reference.kL)<.0025) or not clear or slowingOnCover) then
      local merge,mergeSpeed=returnToPreferredPath(surface,reference,ego,egoOffset,slope,cover,traffic,braking,condition,aeroScale)
      if merge and (not slowingOnCover or not mergeSpeed or mergeSpeed>coverSpeed) then
        cover.path,cover.mode=merge,'cover_merge'
        cover.speedLimit=mergeSpeed
      end
    end
    return cover.path,cover.mode,cover.speedLimit
  end
  if not yielding and behind.car.id==M.coveredOpponent then return nil end
  local inside=insideLine(surface,reference,ego.speed,clamp(ego.speed*4.5,75,135))
  if inside==0 and not yielding then M.coverRejection='no_bend';return nil end
  local direction=yielding and (inside~=0 and -inside or (roomPositive>=roomNegative and 1 or -1)) or inside
  local room=direction>0 and roomPositive or roomNegative
  local desiredOffset=yielding and 2.75 or (driver and driver.defenseOffsetM or 1.45)
  local target=direction*min(desiredOffset,room-ego.width*.5-.35)
  if target*direction<.60 then M.coverRejection='road_clearance';return nil end
  for _,fraction in ipairs({1,.75}) do
    local path=battlePath.build(surface,reference,egoOffset,target*fraction,slope,ego.speed,behind.car.id)
    if path and condition then path.gripLimited=true end
    local clear,reason=battlePath.check(surface,path,ego,traffic,braking,nil,nil,false,condition,nil,aeroScale)
    M.coverRejection=reason
    if clear then
      path.joint=joint
      M.cover={path=path,id=behind.car.id,mode=yielding and 'blue_yield' or DEFEND,defending=not yielding}
      return path,M.cover.mode
    end
    if yielding or not condition or reason~='road_clearance' or abs(target)*.75<.60 then break end
  end
end

local function cornerAhead(surface,station,minimumCurve,range)
  local entry,apex,peak,direction
  local exit
  for distance=15,range or 120,5 do
    local row=surface.sampleAtStation(station+distance)
    if not row or row.junction then break end
    local curve=abs(row.kL)
    if not entry and curve>minimumCurve*.7 then entry=distance end
    if entry then
      if not peak or curve>peak then apex,peak,direction=distance,curve,row.kL>0 and 1 or -1 end
      if distance>apex+10 and (curve<minimumCurve*.5 or row.kL*direction<0) then exit=distance;break end
    end
  end
  if entry and apex>=35 and exit and peak>minimumCurve then
    return {entry=entry,apex=apex,exit=exit,direction=direction,peak=peak,comparisonDistance=exit+45}
  end
end

local function linkedCornerExit(surface,reference,approachRange)
  local turning=abs(reference.kL)>=.003
  local clearDistance=0
  local range=approachRange and 275 or 240
  for distance=5,range,5 do
    local row=surface.sampleAtStation(reference.s+distance)
    if not row or row.junction then return turning and distance or nil end
    if abs(row.kL)>=.003 then
      turning,clearDistance=true,0
    elseif turning and abs(row.kL)<.0025 then
      clearDistance=clearDistance+5
      if clearDistance>=20 then return distance end
    else
      clearDistance=0
    end
    if not turning and distance>=(approachRange or 45) then return nil end
  end
  return turning and range or nil
end

local function cornerPath(surface,reference,ego,initial,slope,target,ahead,corner,kind,braking)
  local path=battlePath.build(surface,reference,initial,target,slope,ego.speed,ahead.car.id)
  if not path then return nil,'surface' end
  if kind=='late_apex' then
    if corner.peak<.005 then return nil,'shallow_corner' end
    path=battlePath.setAnchors(path,{
      {distance=corner.apex-14,offset=-corner.direction*.45},
      {distance=corner.apex+10,offset=corner.direction*.32},
      {distance=max(corner.apex+40,corner.comparisonDistance-30),offset=target},
    })
  elseif target*corner.direction<=0 then
    return nil,'outside_lane'
  elseif ahead.closing<-1 then
    -- Only a rival that is pulling away rules the dive out.  Requiring a
    -- sustained two metres per second of closing speed vetoed the move that
    -- works between equal cars: arriving at the corner at the same speed and
    -- braking later.  Whether the line is actually quicker is decided by the
    -- plan comparison, and the path check still vets road and traffic room.
    return nil,'overlap_after_turn_in'
  else
    -- Arrival time to turn-in is not entry/current-speed: the car is on the
    -- brakes and reaches the entry slower, so the rival has longer to clear.
    -- This still guards a fast-closing car that would reach the corner before
    -- the rival has cleared it.
    local entrySpeed=math.sqrt(max(64,ego.speed*ego.speed
      -2*(braking or 9.80665)*.7*max(0,corner.entry)))
    local arrival=2*corner.entry/max(8,ego.speed+entrySpeed)
    if ahead.forward/max(.1,ahead.closing)<arrival+.25 then
      return nil,'overlap_after_turn_in'
    end
    local required=trafficModel.transitionDistance(ego.speed,target-initial,braking or 9.80665)
    if required>corner.entry-3 then return nil,'late_turn_in' end
    path.transition=min(max(18,required,path.transition*.76),corner.entry-3)
  end
  if path then
    path.kind=kind
    path.entryStation=reference.s+corner.entry
    path.apexStation=reference.s+corner.apex
    path.comparisonStation=reference.s+corner.comparisonDistance
  end
  return path
end

-- Corner-to-corner win: the rival reaches the comparison station sooner than
-- the ego's own followed line by its head start, so its arrival is
-- referenceProgress.seconds minus gap/leadSpeed. Computed for every corner
-- decision and published as data.
local function cornerPassForecast(following,referenceProgress,prediction)
  if not (referenceProgress and prediction and following
    and type(following.gapM)=='number' and type(following.leadSpeedMps)=='number') then return nil end
  local rivalSpeed=max(5,following.leadSpeedMps)
  local headStart=following.gapM/rivalSpeed
  local rivalSeconds=referenceProgress.seconds-headStart
  return {rivalSeconds=rivalSeconds,headStartSeconds=headStart,
    winSeconds=rivalSeconds-prediction.seconds,
    exitDeltaMps=prediction.exitSpeedMps-referenceProgress.exitSpeedMps,
    referenceSeconds=referenceProgress.seconds,predictionSeconds=prediction.seconds}
end
M.cornerPassForecast=cornerPassForecast

local function pullOutPreview(ego,traffic,opponentId,observation,paceLimit,departure,awareness)
  local opponent
  for _,car in ipairs(traffic) do
    if car.id==opponentId then opponent=car;break end
  end
  if not opponent then return nil,departure end
  local pace=observation and observation.clearAirPaceMps or ego.speed
  if type(paceLimit)=='number' then pace=min(pace,paceLimit) end
  local drive=observation and observation.usableDriveMps2 or 0
  if not departure and pace>ego.speed+.1 and drive>.1 then
    departure={speed=pace,acceleration=min(8,drive)}
  end
  local bodyLength=ego.length*.5+opponent.halfLength
  local distance=0
  for step=1,awareness and 24 or 18 do
    local elapsed=step*.25
    distance=ego.speed*elapsed
    if departure then
      local accelerating=min(elapsed,max(0,departure.speed-ego.speed)/departure.acceleration)
      distance=distance+departure.acceleration*accelerating*(elapsed-.5*accelerating)
    end
    local opponentRear=opponent.forward+opponent.speed*elapsed-bodyLength
    if distance>=opponentRear then return distance+bodyLength+MERGE_CLEARANCE,departure end
  end
  return distance,departure
end

local function passReach(ego,lead,halfLength,observation)
  -- Traffic positions are centre-to-centre. The forecast uses free space
  -- from our nose to the other car's rear bumper.
  return halfLength+ego.length*.5+trafficModel.passReach(ego.speed,lead,
    racecraft.desiredFollowingGap(ego.speed),observation)
end

local function updatePassPath(surface,reference,ego,objects,egoOffset,ahead,roomPositive,roomNegative,dt,braking,parameters,following,observation,replacement)
  local forcedSide=parameters.gt3ValidationPassSide
  local flagged=parameters.gt3RacecraftLocalYellow or parameters.gt3RacecraftBlueFlag
  local driver=observation and observation.driver
  local awareness=observation and (observation.paceProfile=='attack' or observation.raceAwareness==true)
  local attackRange=driver and driver.attackRangeM or ATTACK_RANGE
  -- At race speed the lane change alone is over 100 m long.  Start checking
  -- it before the ordinary following cap has to scrub the approach speed, or
  -- the car reaches the leader at matched pace and the run is already gone.
  local planRange=max(attackRange,min(awareness and AWARENESS_RANGE or ATTACK_RELEASE,ego.speed*(awareness and 4.0 or 3.0)))
  -- The corner forecast decides when a corner is close enough to carry the
  -- pass. Setting gt3CornerPassForecastEnabled=false restores the old
  -- straight-runway gate exactly, which is the control for every comparison.
  local useCornerForecast=parameters.gt3CornerPassForecastEnabled~=false
    and parameters.gt3SoloBattleCornerEnabled==true
  M.cornerForecastEnabled=useCornerForecast
  local cornerForecastRange=awareness and clamp(ego.speed*5,250,650) or clamp(ego.speed*3.5,200,450)
  local cornerInRange=useCornerForecast
    and (cornerAhead(surface,reference.s,.005,cornerForecastRange)
      or cornerAhead(surface,reference.s,.0032,cornerForecastRange)) or nil
  M.pathCheckIn=max(0,M.pathCheckIn-dt)
  local pass=M.pass
  if pass and M.pathCheckIn>0 then return pass.path,pass.phase,pass.block,pass.speedLimit end
  local departure
  local setupCorner
  local standstillPull=false
  local verifiedStraightJunctions=parameters.gt3SoloBattleJointEnabled
    and parameters.gt3SoloBattleGripPathsEnabled~=false and observation and observation.condition and surface.forceBudget
  if not pass then
    -- A local yellow forbids overtaking, but a stopped car in the racing line is
    -- an obstacle, not a competitor. Refusing to go round it queues the field
    -- behind the wreck, and every car that stops then holds the yellow alive, so
    -- the session never goes green again.
    local leadVelocity=ahead and ahead.car.vel
    local leadSpeed=leadVelocity and math.sqrt(leadVelocity.x^2+leadVelocity.y^2+leadVelocity.z^2) or 0
    local inLane=ahead and ahead.forward>0
      and abs(ahead.lateral or 0)<(ahead.width or ego.width)+.75
    local stoppedHazard=inLane and ahead.car.hasVelocity~=false and leadSpeed<6
    local matchingFollowing=ahead and following and following.vehicleId==ahead.car.id
    -- Native following may reject a sideways wreck as a normal lead car. If
    -- it is visibly stopped in the ego's corridor, synthesize only the small
    -- set of lead fields the checked escape path needs, so the normal lane,
    -- grip and collision forecasts can still veto an unsafe move.
    if stoppedHazard and not matchingFollowing then
      local bodyLength=(ego.length+(ahead.car.length or ego.length))*.5
      local forwardSpeed=leadVelocity and max(0,leadVelocity.x*ego.dirVec.x
        +leadVelocity.y*ego.dirVec.y+leadVelocity.z*ego.dirVec.z) or 0
      following={vehicleId=ahead.car.id,forwardM=ahead.forward,gapM=max(0,ahead.forward-bodyLength),
        leadSpeedMps=forwardSpeed,speedMps=forwardSpeed,brakeDemandMps2=0,reactionSideClearanceM=nil}
      matchingFollowing=true
    end
    local blockedLane=matchingFollowing and following.leadSpeedMps<6
    local stationary=stoppedHazard and leadSpeed<.45
    standstillPull=blockedLane and ego.speed<8
    -- A stopped obstruction can be cleared without a race-speed forecast.
    local stoppedObstruction=standstillPull and following.leadSpeedMps<.45
    -- The speed gate must not pre-empt the blocked-lane exception: a car that
    -- has already stopped behind the obstruction can only start the move from
    -- zero, and refusing to plan there is what deadlocked it. The lane is
    -- still checked before anything is committed.
    local flaggedEscape=blockedLane and (not awareness or stationary)
    if flagged and not flaggedEscape then return tally('flagged') end
    if not ahead then return tally('no_target') end
    if ego.speed<8 and not blockedLane then return tally('slow_ego') end
    if ahead.forward>planRange then return tally('out_of_range') end
    if parameters.gt3SoloBattleJointEnabled and ahead.car.snapshotTime then
      local track=M.opponentTracks[ahead.car.id]
      if not stoppedHazard and (ahead.car.hasVelocity==false or not (track and track.velocityConfirmed)) then return nil end
    end
    if reference.junction and not (verifiedStraightJunctions
      and battlePath.straightJunctionBounds(surface,reference.s)) then
      M.pathCheckIn=0
      M.pathRejection='surface'
      return tally('junction')
    end
    if M.pathCheckIn>0 then return tally('throttled') end
    -- Space out rejected forecasts as well as full path checks.
    if parameters.gt3SoloBattleJointEnabled then M.pathCheckIn=.15 end
    M.departureForecast=nil
    if parameters.gt3SoloBattleJointEnabled and not replacement and not blockedLane and not stoppedHazard then
      local car=ahead.car
      local halfLength=(car.length or ego.length)*.5
      local distance=ahead.forward+ego.length*.5
      -- Project along the road. A bent straight can make a car at matched
      -- pace look much slower when measured along our own heading.
      if car.vel then
        local frame,along=projectedOpponent(surface,reference,ego,car,distance)
        if frame then distance,leadSpeed=along,max(0,dot(frame.tangent,car.vel)) end
      end
      if distance>passReach(ego,leadSpeed,halfLength,observation) then
        return tally('pass_out_of_reach')
      end
      local retry=M.passRetry
      if retry and retry.id==car.id and M.clock<retry.after
        and distance-halfLength-ego.length*.5>max(0,ego.speed-leadSpeed)*2.5 then
        return tally('retry_cooldown')
      end
    end
    if not stoppedObstruction and parameters.gt3SoloBattleJointEnabled and parameters.gt3SoloBattleCornerEnabled
      and following and following.vehicleId==ahead.car.id and following.gapM>=STANDSTILL_GAP
      and following.gapM<=min(25,ego.speed*.85) and ahead.closing>=-.5 then
      setupCorner=cornerAhead(surface,reference.s,.005)
    end
    local lowClosing=not stoppedObstruction and not setupCorner
      and (ahead.closing<1 or (ego.speed>=45 and ahead.closing<3))
    M.lastClearAirPace=observation and observation.clearAirPaceMps
    M.lastLeadSpeed=following and following.leadSpeedMps
    if not lowClosing then M.rejections.no_forecast_fast_closing=(M.rejections.no_forecast_fast_closing or 0)+1 end
    if lowClosing then
      if not parameters.gt3SoloBattleJointEnabled and M.passRetry and M.passRetry.id==ahead.car.id
        and M.clock<M.passRetry.after then return tally('retry_cooldown') end
      local pace=observation and observation.clearAirPaceMps
      local paceLimit=parameters.gt3ValidationPaceLimitMps
      if pace and type(paceLimit)=='number' then pace=min(pace,paceLimit) end
      local drive=observation and observation.usableDriveMps2
      local runway=observation and observation.passPreviewDistanceM
      -- Judge a low-closing-speed pass by the progress available before the
      -- next speed restriction, including the time spent pulling out.
      if not following or following.vehicleId~=ahead.car.id or ahead.closing<-2.0 or not pace or not drive
        or not runway or following.gapM<1.5 then return tally('no_forecast_inputs') end
      local forecast={opponentId=ahead.car.id,gapM=following.gapM,closingMps=ahead.closing,
        clearAirPaceMps=pace,availableDriveMps2=drive,runwayM=runway}
      M.departureForecast=forecast
      -- Usable drive is evidence about the car, not about the straight, so it
      -- is required in every mode. A corner line can beat a matched-speed rival
      -- without a speed edge, but not without the ability to pull out.
      -- Only a car that cannot keep up is out of the attack. A target at or
      -- below the car's clear-air pace is a pass, even when the car is not
      -- faster at this instant: the run and the exit supply the difference.
      if drive<.5 or (not cornerInRange and pace<following.leadSpeedMps-.5) then
        forecast.rejection='no_exit_advantage';return tally('no_exit_advantage')
      end
      local acceleration=min(8,drive*(observation.driveAuthority or 1),max(1.5,(following.gapM-STANDSTILL_GAP)*.6))
      departure={speed=pace,acceleration=acceleration}
      local laneChangeTime=1.25
      local startDistance=ego.speed*laneChangeTime
      local leadDrive=clamp(following.leadAccelerationMps2 or 0,0,8)
      local leadAccelerationTime=max(0,pace-following.leadSpeedMps)/max(.001,leadDrive)
      local function gainAtDistance(distance)
        local travel=max(0,distance-startDistance)
        local time=laneChangeTime+battlePath.earliestArrival(travel,max(5,ego.speed),departure)
        local leadTime=min(time,leadAccelerationTime)
        return distance-(following.leadSpeedMps*time+leadDrive*leadTime*(time-leadTime*.5))
      end
      forecast.leadDriveMps2=leadDrive
      forecast.predictedGainM=gainAtDistance(runway)
      forecast.requiredGainM=ahead.forward+ego.length*.5+MERGE_CLEARANCE
      -- The straight test still runs whenever a corner is not carrying the
      -- pass, so gt3CornerPassForecastEnabled=false is the exact old gate.
      if not cornerInRange then
        if useCornerForecast then
          M.rejections.corner_straight_fallback=(M.rejections.corner_straight_fallback or 0)+1
        end
        if forecast.predictedGainM<forecast.requiredGainM then
          -- A full pass is not the only useful outcome. Inside the commit
          -- range the car takes the lane and attacks: the live loop either
          -- completes it or merges back. Waiting for a guaranteed win leaves
          -- it following at matched pace lap after lap.
          local commitRange=max(ATTACK_RANGE,min(planRange,ego.speed*2.2))
          if ahead.forward>commitRange then
            forecast.rejection='insufficient_pass_distance';return tally('insufficient_pass_distance')
          end
          M.rejections.provisional_pass=(M.rejections.provisional_pass or 0)+1
        end
      end
      local short,long=min(runway,startDistance),runway
      for _=1,8 do
        local distance=(short+long)*.5
        if gainAtDistance(distance)<forecast.requiredGainM then short=distance else long=distance end
      end
      forecast.requiredDistanceM=long
      departure.requiredDistanceM=long
    end
  end
  M.pathCheckIn=.25
  local traffic=passTraffic(surface,objects,ego,reference,egoOffset,awareness)
  local slope=dot(reference.lateral,ego.vel)/max(8,ego.speed)
  local pathCondition=(parameters.gt3SoloBattleGripPathsEnabled~=false) and observation and observation.condition
  local aeroScale=observation and observation.aeroScale
  local opponent
  if pass then
    for _,car in ipairs(traffic) do if car.id==pass.id then opponent=car;break end end
  end
  if pass and pass.phase=='pass' and not pass.path.kind and not flagged and following
    and following.vehicleId~=pass.id and abs(egoOffset)<.8 and abs(slope)<.025
    and following.forwardM<=attackRange and ego.speed-following.leadSpeedMps>1 then
    local hasClearedTransition=battlePath.advance(pass.path,reference.s)>=pass.path.transition
    local targetPullingAway=not opponent or (opponent.speed>=ego.speed
      and opponent.forward>max(following.forwardM+ego.length+5,opponent.halfLength+ego.length))
    if hasClearedTransition and targetPullingAway then
      for _,car in ipairs(objects or {}) do
        if car.id==following.vehicleId then
          local _,lateral=racecraft.vehicleRelation(ego,car)
          ahead={car=car,forward=following.forwardM,lateral=lateral or 0,
            closing=ego.speed-following.leadSpeedMps,width=(ego.width+(car.width or ego.width))*.5}
          -- The old path is settled near the preferred line. Its target is
          -- pulling away and a different car is now blocking this lane.
          M.pass=nil
          pass=nil
          break
        end
      end
    end
  end
  if pass then
    local progress=battlePath.advance(pass.path,reference.s)
    local returning=pass.phase=='merge' or pass.phase=='abort'
    if returning and not pass.holdingAbortLane and progress>=pass.path.transition then M.pass=nil;return nil end
    local mergeGap=opponent and opponent.halfLength+ego.length*.5+MERGE_CLEARANCE
    local overlap=mergeGap and abs(opponent.forward)<=mergeGap
    local reach=parameters.gt3SoloBattleJointEnabled and opponent and opponent.speed>=6
      and passReach(ego,opponent.speed,opponent.halfLength,observation)
    local expired=trafficModel.expired(pass,opponent,M.clock,overlap,reach)
    if expired then
      M.pass,M.pathCheckIn,M.pathRejection=nil,0,expired
      M.passRetry={id=pass.id,after=M.clock+3}
      -- Once off line use the existing checked overlap return. Never
      -- substitute a direct steer back to centre when a rival blocks it.
      if abs(egoOffset)>.25 then
        -- The old spline request can differ from the actual lane. Start
        -- the hold at the measured offset, including on the expiry frame.
        M.offsetM=egoOffset
        M.overlapLane,M.overlapReturn,M.overlapCheckIn=egoOffset,nil,0
      end
      return nil
    end
    local exitComplete=not pass.path.kind or progress>=pass.path.transition
    local trackingLost=false
    if not returning and not overlap and not pass.path.kind and ego.speed>=45 then
      local row,plannedOffset=battlePath.sample(surface,pass.path,reference.s)
      if row then
        local error=egoOffset-plannedOffset
        local frontVelocity=ego.gt3FrontVelocity or ego.vel
        local errorRate=dot(reference.lateral,frontVelocity)-dot(reference.lateral,row.tangent)*ego.speed
        trackingLost=abs(error)>.40 and error*errorRate>.45 and abs(error+errorRate*.25)>.90
      end
    end
    -- Once a lane is checked and committed, do NOT back out just because the
    -- leader temporarily restores pace or matches us.  A lost closing
    -- advantage is not an abort: hold the pass lane until we are past the
    -- opponent, until a real flag drops, until tracking is lost, or until the
    -- path itself is unsafe.  Otherwise a mid-pass pace restore backs us off
    -- and leaves us stuck behind.
    local clearingStoppedCar=opponent and abs(opponent.speed)<.45 and abs(opponent.lateralSpeed)<.45
    local abandon=((flagged and not clearingStoppedCar) or trackingLost) and not overlap
    if abandon and abs(egoOffset)<.25 then M.pass=nil;return nil end
    if (pass.holdingAbortLane and not overlap)
      or (not returning and (abandon or (mergeGap and exitComplete and opponent.forward<-mergeGap))) then
      -- A train: the opponent just cleared can hide a second one a few
      -- metres further on in the same lane. Merging into that gap gives up a
      -- run the car has already paid for, then starts it again from the line.
      -- Stay in the pass lane and let the planner pick the next car, which is
      -- the multi-car case the single-target merge used to break.
      local trainCar
      if not returning and not abandon and pass.phase=='pass' and exitComplete then
        local laneTarget=pass.path.target or egoOffset
        local handoffRange=min(TRAIN_HANDOFF_MAX,max(40,ego.speed*TRAIN_HANDOFF_TIME))
        for _,car in ipairs(traffic) do
          if car.id~=pass.id and car.forward>ego.length*.5 and car.forward<handoffRange
            and abs(car.offset-laneTarget)<car.halfWidth+ego.width*.5+.5 then
            trainCar=car
            break
          end
        end
      end
      if trainCar then
        -- Transfer the commitment to the next car while retaining the checked
        -- lane path. Dropping M.pass here briefly sent the controller back to
        -- the racing line for a frame, then made it plan a fresh pull-out.
        -- That merge/re-attack cycle is especially visible at speed in a train.
        pass.id=trainCar.id
        -- The following cap releases and the crawl-around allowance read the
        -- path's commitment, not pass.id. Without this the old car stays the
        -- commitment and the new target is held as ordinary traffic.
        pass.path.commitment=trainCar.id
        M.pass=pass
        return pass.path,'pass',nil,pass.speedLimit
      end
      local discretionary=not abandon and not pass.holdingAbortLane
      local merge,mergeSpeed=returnToPreferredPath(surface,reference,ego,egoOffset,slope,pass,traffic,braking,
        pathCondition,aeroScale,discretionary and observation)
      if merge then
        pass.path,pass.phase,pass.block,pass.speedLimit=merge,(abandon or pass.holdingAbortLane) and 'abort' or 'merge',nil,mergeSpeed
        pass.holdingAbortLane=nil
        if trackingLost then
          M.pathRejection='path_tracking'
          M.passRetry={id=pass.id,after=M.clock+3}
        end
        return merge,pass.phase,nil,mergeSpeed
      end
    end
    if opponent and not returning and not overlap and opponent.forward>mergeGap
      and progress>=pass.path.transition and abs(egoOffset)<.25
      and abs(battlePath.offsetAt(pass.path,progress))<.25 then
      -- An anchored pass line has returned to the racing line while the rival
      -- is still ahead: the move is over. Keeping the pass active hid the
      -- normal following cap and left the car in attack mode on the line.
      M.pass=nil
      return nil
    end
    local horizon=clamp(ego.speed*1.2,18,70)
    if returning and not pass.holdingAbortLane then horizon=min(horizon,pass.path.transition-progress+max(8,ego.speed*.15)) end
    pass.path.settledJunction=pass.path.joint and not returning and not pass.path.kind
      and progress>=pass.path.transition and abs(egoOffset-pass.path.target)<=.35 and abs(slope)<.025 or nil
    local safe,reason,speedLimit=battlePath.check(surface,pass.path,ego,traffic,braking,progress,
      horizon,true,pathCondition,nil,aeroScale)
    local narrowingHorizon=min(190,ego.speed*2.7)
    if not overlap and opponent then
      -- While still behind, the lane is only needed until the car is past the
      -- rival and has room to return to the line. Reserving the full 190 m
      -- look-ahead here aborted most passes on the narrow circuit for a pinch
      -- the car would not reach while still in the pass lane.
      narrowingHorizon=min(narrowingHorizon,max(horizon,opponent.forward+ego.length+24,ego.speed*1.5))
    end
    local checkedOverlap=overlap and not pass.path.kind and progress>=pass.path.transition
      and abs(egoOffset-pass.path.target)<=.35
    local farNarrowing
    local upcomingNarrowing=checkedOverlap and pass.path.joint and pathCondition and ego.speed>=45
      and overlapNarrowingDistance(surface,reference.s,pass.path.target,ego)
    if safe and pass.path.joint and not returning and (not overlap or checkedOverlap) and ego.speed>=45 then
      -- Reserve enough distance to get a race-speed car back into line.
      -- The shorter live horizon still checks nearby moving traffic.
      local _,roadReason=battlePath.check(surface,pass.path,ego,{},braking,progress,
        narrowingHorizon,true,pathCondition,nil,aeroScale)
      farNarrowing=roadReason=='road_clearance'
      if farNarrowing and not overlap then safe,reason=nil,roadReason end
    end
    if (upcomingNarrowing or farNarrowing or reason=='road_clearance')
      and checkedOverlap and pass.path.joint and not returning and not flagged then
      local lane=retainPassLane(surface,reference,ego,egoOffset,slope,pass,opponent,traffic,braking,
        pathCondition,observation,max(narrowingHorizon,(upcomingNarrowing or 0)+35))
      if lane then
        pass.path,pass.block,pass.speedLimit=lane,nil,nil
        return lane,'pass',nil,nil
      end
    end
    if checkedOverlap and pass.path.joint and not returning and not flagged and not upcomingNarrowing
      and not farNarrowing and reason~='road_clearance' and following and following.vehicleId==pass.id
      and following.reactionSideClearanceM and following.reactionSideClearanceM<.50
      and abs(following.lateralM)-following.combinedHalfWidthM>.35 then
      local horizon=max(40,min(120,ego.speed*1.4))
      local lane=retainPassLane(surface,reference,ego,egoOffset,slope,pass,opponent,traffic,braking,
        pathCondition,observation,horizon,true)
      if lane then
        pass.path,pass.block,pass.speedLimit=lane,nil,nil
        return lane,'pass',nil,nil
      end
    end
    if not safe and reason=='road_clearance' and overlap and ego.speed-opponent.speed>4 then
      local toClear=opponent.forward+mergeGap
      local clearTime=max(0,toClear)/(ego.speed-opponent.speed-2)+.20
      local required=max(10,ego.speed*clearTime)
      if required<horizon then
        safe,reason,speedLimit=battlePath.check(surface,pass.path,ego,traffic,braking,progress,required,true,pathCondition,nil,aeroScale)
      end
    end
    local threatenedOpening
    if safe and opponent and progress>=pass.path.transition and not overlap then
      local separation=pass.path.target-opponent.offset
      local closingSide=separation*opponent.lateralSpeed>0 and abs(opponent.lateralSpeed) or 0
      threatenedOpening=closingSide>.25 and opponent.forward<ego.speed*.65
        and abs(separation)-ego.width*.5-opponent.halfWidth-closingSide*.5<.40
    end
    if (not safe or threatenedOpening) and not overlap then
      if not returning and not abandon and not pass.path.kind and not pass.replanned and pathCondition
        and not forcedSide and ahead and (threatenedOpening or reason=='traffic_clearance' or reason=='road_clearance') then
        local oldCheckIn=M.pathCheckIn
        local oldSide=pass.path.passSide or (opponent and (pass.path.target>opponent.offset and 1 or -1))
        local sameOpponent=ahead.car.id==pass.id
        M.pass,M.pathCheckIn=nil,0
        local alternate,phase
        if (threatenedOpening or reason=='traffic_clearance') and sameOpponent and oldSide then
          -- Traffic can close the original line while leaving room further
          -- out on the committed side. Recheck from the measured pose before
          -- considering a crossover, which gives up the progress already made.
          alternate,phase=updatePassPath(surface,reference,ego,objects,egoOffset,ahead,roomPositive,roomNegative,
            0,braking,parameters,following,observation,{side=oldSide,previousTarget=pass.path.target})
        end
        if not alternate and not safe then
          M.pathCheckIn=0
          alternate,phase=updatePassPath(surface,reference,ego,objects,egoOffset,ahead,roomPositive,roomNegative,
            0,braking,parameters,following,observation,{excludedSide=sameOpponent and oldSide or nil})
        end
        if alternate then
          M.pass.replanned=true
          M.pass.replannedFrom=pass.id
          return alternate,phase
        end
        M.pass,M.pathCheckIn=pass,oldCheckIn
      end
    end
    if not safe and not overlap then
      if not returning and abs(egoOffset)>.25 then
        local retreat,retreatSpeed=returnToPreferredPath(surface,reference,ego,egoOffset,slope,pass,traffic,braking,pathCondition,aeroScale)
        if retreat then
          pass.path,pass.phase,pass.block,pass.speedLimit=retreat,'abort',nil,retreatSpeed
          M.pathRejection=reason
          return retreat,'abort',nil,retreatSpeed
        end
      end
      if abs(egoOffset)>.25 then
        local hold=holdAbortLane(surface,reference,ego,egoOffset,slope,pass,traffic,braking,pathCondition,aeroScale)
        if hold then
          -- holdAbortLane already verified a footprint-clear lane. Do not
          -- stack another passSpeedLimit + pathBlock brake on top of it; keep
          -- holding the checked lane. following/collision caps are separate.
          pass.path,pass.phase,pass.holdingAbortLane=hold,'abort',true
          pass.block=nil
          pass.speedLimit=nil
          return hold,pass.phase,nil,nil
        end
      end
      M.pass=nil
      M.pathCheckIn=.75
      return nil,'abort',reason
    elseif not safe then
      pass.block=reason
      pass.speedLimit=max(5,opponent.speed-1.5)
      if reason=='road_clearance' then
        local nearDistance=clamp(ego.speed*.65,9,24)
        local nearClear,_,nearLimit=battlePath.check(surface,pass.path,ego,traffic,braking,progress,
          nearDistance,true,pathCondition,nil,aeroScale)
        if nearClear then
          -- Ease back while the current lane still has room. Matching a
          -- braking rival immediately can unsettle the car during overlap.
          pass.speedLimit=min(nearLimit or math.huge,max(pass.speedLimit,ego.speed-1.3))
        end
      end
      return pass.path,pass.phase,reason,pass.speedLimit
    end
    pass.block=trackingLost and 'path_tracking' or (pass.holdingAbortLane and pass.block) or nil
    pass.speedLimit=trackingLost and min(speedLimit or math.huge,max(5,ego.speed-.6)) or speedLimit
    if pass.holdingAbortLane and opponent then
      pass.speedLimit=min(pass.speedLimit or math.huge,max(5,opponent.speed))
    end
    return pass.path,pass.phase,pass.block,pass.speedLimit
  end
  local opponentOffset=egoOffset-ahead.lateral
  for _,car in ipairs(traffic) do
    if car.id==ahead.car.id then opponent,opponentOffset=car,car.offset;break end
  end
  local best,bestScore,bestSpeedLimit
  M.pathCandidates={}
  M.pathCandidateStation=reference.s
  local overlapPreview
  local linkedExit
  local movingRival=not awareness or (opponent and opponent.speed>=6)
  if parameters.gt3SoloBattleJointEnabled then
    overlapPreview,departure=pullOutPreview(ego,traffic,ahead.car.id,observation,
      parameters.gt3ValidationPaceLimitMps,departure,awareness)
    if parameters.gt3SoloBattleCornerEnabled and movingRival then
      linkedExit=linkedCornerExit(surface,reference,awareness and clamp(ego.speed*2.2,45,120))
    end
  end
  local cornerRange=awareness and clamp(ego.speed*3,120,180) or nil
  local corner=not replacement and parameters.gt3SoloBattleCornerEnabled and movingRival
    and (setupCorner or cornerAhead(surface,reference.s,.005,cornerRange)
      or cornerAhead(surface,reference.s,.0032,cornerRange))
  local compare=corner and require('gt3/raceSoloPlanner').compareAtStation
  local condition=observation and observation.condition or 1
  local driveAuthority=observation and observation.driveAuthority
  local gripReserve=observation and observation.gripReserve
  local paceProfile=observation and observation.paceProfile
  local attackSupport=observation and observation.attackSupport
  local approachSpeed=min(ego.speed,observation and observation.clearAirPaceMps or ego.speed)
  local roadRequiresBraking=parameters.gt3SoloBattleJointEnabled and pathCondition
    and surface.profile.driveCalibration and approachSpeed<ego.speed-.75
  local referenceProgress
  if compare then
    referenceProgress=compare(surface,reference.s,corner.comparisonDistance,ego.speed,condition,nil,
      following,driveAuthority,aeroScale,driver,gripReserve,paceProfile,attackSupport)
    M.cornerDecision={apexStation=reference.s+corner.apex,comparisonStation=reference.s+corner.comparisonDistance,
      follow=referenceProgress,candidates={},driveAuthority=driveAuthority,
      referenceSeconds=referenceProgress and referenceProgress.seconds,
      followingGapM=following and following.gapM,followingLeadSpeedMps=following and following.leadSpeedMps}
  end
  local trial=parameters.gt3ValidationCornerChoice
  local selectedSide=forcedSide or (replacement and (replacement.side
    or (replacement.excludedSide and -replacement.excludedSide)))
  local setupOnly=setupCorner and (ahead.closing<1 or (ego.speed>=45 and ahead.closing<3))
  local offsetLimit=verifiedStraightJunctions and battlePath.RACE_OFFSET or battlePath.MAX_OFFSET
  local canExtend=verifiedStraightJunctions and awareness and not reference.junction
    and not replacement and not flagged and pathCondition>=.95 and surface.frontBodyFrame
    and ego.speed>=18 and opponent and opponent.speed>=12 and not standstillPull
  -- A car that is already stopped behind an obstruction cannot wait for the
  -- settle spline to start its lane change: the spline leaves the line
  -- tangent to the current heading, so the car first drives at the wreck.
  -- Treat that case as its own shape: pull out immediately, aim properly
  -- clear, and only then settle alongside.
  -- setupOnly used to skip the entire corner candidate loop. That suppressed
  -- every checked attack exactly when the rival's corner exit made it worth
  -- preparing a pass, leaving the ordinary following cap to brake the car.
  -- In this state evaluate the safer late-apex line only; retain inside-brake
  -- attacks for normal closing-speed approaches.
  local attackSides=selectedSide and {selectedSide} or {-1,1}
  local attackKinds=setupOnly and {'late_apex'} or {'late_apex','inside_brake'}
  for _,side in ipairs(attackSides) do
    local baseSep=max(ahead.width,ego.width,awareness and opponent and opponent.halfWidth+ego.width*.5 or 0)
    -- From matching pace the chaser accelerates as it clears the leader.
    -- Prefer extra space for tracking error when the whole lane can fit it.
    local marginAvailable=corner or abs(opponentOffset)>=.5
    local margins
    if standstillPull then margins={1.60,1.20,.90}
    elseif parameters.gt3SoloBattleJointEnabled and marginAvailable then margins={.90,.70,.48}
    else
      margins=(departure and {.75,.48} or {.70,.48})
    end
    local clearance,reason,obstacle,path,target,entrySpeed,entryRetryRejection,speedLimit
    for _,margin in ipairs(margins) do
      entrySpeed,entryRetryRejection,speedLimit=nil,nil,nil
      local drift=0
      if replacement and replacement.previousTarget and opponent then
        drift=clamp(side*opponent.lateralSpeed*.7,0,.55)
      end
      local required=opponentOffset+side*(baseSep+margin+drift)
      -- Preserve the existing lane wherever it can fit. Only try the
      -- outer strip if the old cap itself rules out side clearance.
      local extend=canExtend and offsetLimit-side*opponentOffset<baseSep+.35
      local reach=extend and battlePath.WIDE_OFFSET or offsetLimit
      target=clamp(required,-reach,reach)
      local competing=contestedOpening(traffic,opponent,target,side,ego)
      if extend and not battlePath.roomToClear(surface,reference.s,ego,opponent,target) then
        reason,obstacle='wide_exit',nil
      elseif replacement and replacement.previousTarget and side*(target-replacement.previousTarget)<.25 then
        reason,obstacle='insufficient_side_room',nil
      elseif side*(target-opponentOffset)<baseSep+.35 then
        reason,obstacle='unreachable_offset',nil
      elseif target>=roomPositive or target<=-roomNegative then
        reason,obstacle='road_clearance',nil
      elseif competing then
        reason,obstacle='contested_opening',competing
      else
        -- Steer out from the first metre: size the initial lateral slope to
        -- the measured overlap so the crawl leaves the blocked line by the
        -- time the nose reaches the obstruction, instead of nudging into it.
        local pullSlope=slope
        if standstillPull and following.reactionSideClearanceM then
          local deficit=.35-min(0,following.reactionSideClearanceM)
          pullSlope=clamp(side*deficit/max(1.5,min(ahead.forward-ego.length,8)),-.06,.06)
        end
        path=battlePath.build(surface,reference,egoOffset,target,pullSlope,ego.speed,ahead.car.id)
        local settleDistance=18
        -- A stopped or crawling rival is an obstacle to get past, not race-speed
        -- traffic to settle alongside. Size that pull-out for this speed and
        -- finish it inside the gap; the race-speed settling length below is
        -- longer than the gap and leaves the lane only after the car itself.
        local staticOvertake=(ego.speed>=8 and ego.speed-(ahead.closing or 0)<6) or standstillPull
        if path and staticOvertake then
          path.transition=min(clamp(max(30,ego.speed*1.4),30,90),
            max(16,ahead.forward-ego.length))
          settleDistance=8
        end
        if path and pathCondition then
          path.gripLimited=true
          path.verifiedStraightJunctions=verifiedStraightJunctions and true or nil
          path.offsetLimit=reach
          path.wideLane=abs(target)>offsetLimit or nil
          if ego.speed>=45 and not staticOvertake then
            -- The lane change must leave time to settle before accelerating
            -- alongside at race speed, even on a geometrically straight road.
            -- A small correction from an established lane needs to reach
            -- the available space sooner than a pull-out from behind.
            local sameSideCorrection=replacement and replacement.previousTarget
              and abs(target-egoOffset)<=1.2
            if not sameSideCorrection then
              -- A moving opponent's current distance is not the distance
              -- available to steer. Check its moving footprint over the
              -- complete transition instead of compressing the manoeuvre.
              path.transition=max(path.transition,min(135,ego.speed*1.8),
                trafficModel.transitionDistance(ego.speed,target-egoOffset,braking))
            end
            settleDistance=max(settleDistance,ego.speed*.75)
          end
        end
        local function checkDistance()
          local distance=path and max(path.transition+settleDistance,ego.speed*1.15,
            departure and departure.requiredDistanceM or 0,overlapPreview or 0,linkedExit or 0)
          if distance and staticOvertake then
            -- Judge the lane across the overlap only. Beyond that the car is
            -- past the obstacle and merges back on its own checked path, so a
            -- pinch far down the road cannot veto the move.
            distance=min(distance,max(path.transition+18,max(0,ahead.forward)+ego.length+12))
          end
          return distance
        end
        local horizon=checkDistance()
        -- A pass can use speed already lost to the corner, or slow to go
        -- round an obstruction. Compare other candidates at race pace.
        local allowSlow=staticOvertake or roadRequiresBraking or false
        clearance,reason,speedLimit,obstacle=battlePath.check(surface,path,ego,traffic,braking,nil,horizon,
          allowSlow,pathCondition,departure,aeroScale)
        if path and path.gripLimited and reason=='transition_grip' then
          -- A longer lane change can satisfy the actuator at race speed.
          path.transition=path.transition*1.5
          horizon=checkDistance()
          clearance,reason,speedLimit,obstacle=battlePath.check(surface,path,ego,traffic,braking,nil,horizon,
            allowSlow,pathCondition,departure,aeroScale)
        end
        if clearance and not staticOvertake and path.gripLimited and ego.speed>=18 and surface.profile.driveCalibration then
          local planner=require('gt3/raceSoloPlanner')
          local function entryPace()
            return planner.passEntrySpeed(surface,reference.s,ego.speed,condition,path,
              observation.riskWindows,observation.brakeReserveWindows,aeroScale,driver,gripReserve,paceProfile,attackSupport)
          end
          entrySpeed=min(entryPace(),speedLimit or math.huge)
          if entrySpeed<approachSpeed-.75 then
            -- Try a gentler pull-out before accepting a brake application
            -- caused by the pass itself. Check its complete occupancy again.
            path.transition=path.transition*1.25
            horizon=checkDistance()
            local retryClearance,retryReason,retryLimit,retryObstacle=battlePath.check(surface,path,ego,traffic,braking,nil,horizon,
              allowSlow,pathCondition,departure,aeroScale)
            if retryClearance then entrySpeed=min(entryPace(),retryLimit or math.huge) end
            if retryClearance and entrySpeed>=approachSpeed-.75 then
              clearance,reason,obstacle,speedLimit=retryClearance,nil,nil,retryLimit
            else
              clearance,reason,obstacle=nil,'entry_speed_loss',retryObstacle
              entryRetryRejection=retryReason
            end
          end
        end
        if not clearance and path and not path.anchors and not path.kind
          and (reason=='road_clearance' or (reason=='surface' and path.verifiedStraightJunctions)) then
          -- A constant-offset lane has to stay inside the road for the whole
          -- forecast. On a narrow road it cannot, and every catch was written
          -- off as no pass. Commit to the lane for the pull-out and a short
          -- hold past the rival, then return. The live check re-checks the
          -- lane every frame and merges if it narrows.
          -- Hold until the rival's centre, not a fixed time: at the far end
          -- of the commit window a time-sized hold stops one metre short.
          local holdEnd=path.transition+clamp(ahead.forward-path.transition+ego.length*.5,30,60)
          local returnDistance=max(30,ego.speed*1.2)
          local anchors={{distance=path.transition,offset=target},
            {distance=holdEnd,offset=target},
            {distance=holdEnd+returnDistance,offset=0}}
          local anchored=battlePath.build(surface,reference,egoOffset,target,slope,ego.speed,ahead.car.id)
          if holdEnd<=horizon and anchored and battlePath.setAnchors(anchored,anchors) then
            anchored.gripLimited=path.gripLimited
            anchored.verifiedStraightJunctions=path.verifiedStraightJunctions
            anchored.offsetLimit=path.offsetLimit
            anchored.wideLane=path.wideLane
            -- Judge the pull-out and the hold, not the return leg. The
            -- anchors make anchored.transition the end of the whole path.
            local aClear,_,aLimit=battlePath.check(surface,anchored,ego,traffic,braking,nil,
              holdEnd+10,true,pathCondition,departure,aeroScale)
            if aClear and (staticOvertake or not surface.profile.driveCalibration or not aLimit or aLimit>=approachSpeed-.75) then
              -- setAnchors names the whole chain as the transition and the
              -- final return offset as the target. The live loop needs the
              -- lane change end and the pass lane, or it cannot retain the
              -- lane, hand off in a train, or detect the settled overlap.
              anchored.target=target
              anchored.transition=path.transition
              clearance,reason,obstacle,path,speedLimit=aClear,nil,nil,anchored,aLimit
            end
          end
        end
        if clearance then break end
      end
    end
    if reason=='traffic_clearance' and obstacle==ahead.car.id then reason='insufficient_side_room' end
    local predictedApproach=clearance and parameters.gt3SoloBattleJointEnabled
      and following and following.vehicleId==ahead.car.id
      and (pullOutSpeed(path,reference.s,ego.speed,egoOffset,following) or following.speedMps) or nil
    M.pathCandidates[#M.pathCandidates+1]={side=side,opponentId=ahead.car.id,targetM=target,
      clearanceM=clearance,rejection=reason,blockingVehicleId=obstacle,entrySpeedMps=entrySpeed,
      approachSpeedMps=entrySpeed and approachSpeed,entryRetryRejection=entryRetryRejection,
      trafficApproachSpeedMps=predictedApproach,overlapPreviewM=overlapPreview}
    if clearance then
      path.passSide=side
      local score=clearance-.12*abs(target-egoOffset)
      if predictedApproach then score=score-max(0,ego.speed-predictedApproach) end
      if not bestScore or score>bestScore then best,bestScore,bestSpeedLimit=path,score,speedLimit end
    else
      M.pathRejection=reason
    end
  end
  if corner and compare and referenceProgress then
    local ordinary=best and compare(surface,reference.s,corner.comparisonDistance,ego.speed,condition,best,nil,
      driveAuthority,aeroScale,driver,gripReserve,paceProfile,attackSupport)
      or referenceProgress
    M.cornerDecision.ordinary=ordinary
    local winner=ordinary
    if not trial and best and referenceProgress.seconds+.10<ordinary.seconds then
      best,winner,bestSpeedLimit=nil,referenceProgress,nil
      M.pathRejection='slower_than_following'
    end
    for _,side in ipairs(forcedSide and {forcedSide} or {-1,1}) do
      local target=opponentOffset+side*(max(ahead.width,ego.width)+.65)
      if abs(target)<=battlePath.MAX_OFFSET or (canExtend and abs(target)<=battlePath.RACE_OFFSET
        and battlePath.roomToClear(surface,reference.s,ego,opponent,target)) then
        for _,kind in ipairs(attackKinds) do
          local path,rejection=cornerPath(surface,reference,ego,egoOffset,slope,target,ahead,corner,kind,braking)
          local clearance,reason
          if path then
            if abs(target)>battlePath.MAX_OFFSET then
              path.offsetLimit=battlePath.RACE_OFFSET
              path.wideLane=true
            end
            local horizon=linkedExit and max(linkedExit,corner.comparisonDistance,path.transition+18) or nil
            clearance,reason=battlePath.check(surface,path,ego,traffic,braking,nil,horizon,true,nil,departure)
          end
          reason=reason or rejection
          local decision={kind=kind,side=side,clearanceM=clearance,rejection=reason}
          M.cornerDecision.candidates[#M.cornerDecision.candidates+1]=decision
          if clearance then
            local prediction=compare(surface,reference.s,corner.comparisonDistance,ego.speed,condition,path,nil,
              driveAuthority,aeroScale,driver,gripReserve,paceProfile,attackSupport)
            decision.prediction=prediction
            local win=cornerPassForecast(following,referenceProgress,prediction)
            decision.forecast=win
            if win and (not M.cornerDecision.bestWinSeconds or win.winSeconds>M.cornerDecision.bestWinSeconds) then
              M.cornerDecision.bestWinSeconds=win.winSeconds
              M.cornerDecision.bestWinKind=kind
              M.cornerDecision.bestWinExitDelta=win.exitDeltaMps
            end
            local beatsFollowing=prediction and prediction.seconds<referenceProgress.seconds-.04
              and prediction.exitSpeedMps>referenceProgress.exitSpeedMps+.15
            local improvement=beatsFollowing and prediction.seconds<winner.seconds-.04
              and prediction.exitSpeedMps>winner.exitSpeedMps+.15
            local exitSetup=setupCorner and kind=='late_apex' and prediction
              and prediction.seconds<=referenceProgress.seconds+.12
              and prediction.exitSpeedMps>referenceProgress.exitSpeedMps+.50
              and (not best or prediction.exitSpeedMps>winner.exitSpeedMps+.25)
            local forecastGranted=useCornerForecast and win and win.winSeconds>=CORNER_FORECAST_WIN_S
              and win.exitDeltaMps>=CORNER_FORECAST_EXIT_MPS
              and (not winner or prediction.seconds<=winner.seconds+.16)
            -- A rival that loses meaningful speed on corner exit gives the
            -- attacker a real passing window. Commit to the checked lane while
            -- that exit advantage is fresh instead of waiting for a large
            -- predicted lap-time win that only exists after the gap is gone.
            local exitCommit=useCornerForecast and win and win.exitDeltaMps>=.65
              and win.winSeconds>=-.08 and prediction
              and (not winner or prediction.seconds<=winner.seconds+.22)
            local chosenTrial=trial==kind and (not best or best.kind~=trial or prediction and prediction.seconds<winner.seconds)
            if prediction and (chosenTrial or (not trial and (improvement or exitSetup or forecastGranted or exitCommit))) then
              best,winner,bestSpeedLimit=path,prediction,nil
              path.prediction=prediction
              path.referencePrediction=referenceProgress
            elseif not trial and prediction and not beatsFollowing and not exitCommit then
              decision.rejection='slower_than_following'
              if not best then M.pathRejection=decision.rejection end
            end
          elseif trial==kind then
            M.pathRejection=reason
          end
        end
      end
    end
    if useCornerForecast then
      local w=M.cornerDecision and M.cornerDecision.bestWinSeconds
      if w and w>=CORNER_FORECAST_WIN_S
        and (M.cornerDecision.bestWinExitDelta or -math.huge)>=CORNER_FORECAST_EXIT_MPS then
        M.rejections.corner_forecast_win=(M.rejections.corner_forecast_win or 0)+1
      elseif w and w>=CORNER_FORECAST_WIN_S then
        tally('corner_forecast_exit')
      elseif w then
        tally('corner_forecast_loss')
      else
        tally('corner_forecast_none')
      end
    end
    if trial and best and best.kind~=trial then best=nil end
  elseif trial then
    best=nil
  end
  if best then
    M.backoff=nil
    M.lastRejection=nil
    M.pathRejection=nil
    best.joint=parameters.gt3SoloBattleJointEnabled
    local switchback=M.switchback
    if switchback and best.kind=='late_apex' and switchback.id==ahead.car.id
      and (reference.s-switchback.station)%surface.profile.lengthM<130 then
      best.kind='switchback'
      M.switchback=nil
    end
    M.selected=(M.selected or 0)+1
    M.pass={id=ahead.car.id,path=best,phase='pass',speedLimit=bestSpeedLimit}
    return best,'pass',nil,bestSpeedLimit
  end
  if corner and ahead then
    -- A corner is coming and no line fits from here: fall back to the gap the
    -- lines need instead of following nose to tail through the corner.
    M.backoff={id=ahead.car.id,gap=min(22,STANDSTILL_GAP+.18*max(0,ego.speed)+8),
      expires=M.clock+3}
  end
end

local function positionForPass(surface,reference,ego,objects,egoOffset,following,roomPositive,roomNegative,observation,braking)
  local condition=observation and observation.condition
  local gap=following and following.gapM or 0
  if not condition or not surface.forceBudget or reference.junction or gap<8+ego.speed*.12 or gap>40
    or following.brakeDemandMps2>0 or abs(ego.speed-following.leadSpeedMps)>3
    or (observation.clearAirPaceMps or 0)<ego.speed-.25 or (observation.usableDriveMps2 or 0)<.7 then return nil end
  local previous=M.passSetup
  if previous and previous.id~=following.vehicleId then previous=nil end
  if M.clock<M.passSetupCheck then return previous and previous.path end
  M.passSetupCheck=M.clock+.35
  local traffic=passTraffic(surface,objects,ego,reference,egoOffset)
  local horizon=clamp(ego.speed*1.6,35,100)
  local function checked(candidate)
    local progress=battlePath.advance(candidate,reference.s)
    return battlePath.check(surface,candidate,ego,traffic,braking,progress,
      max(horizon,candidate.transition-progress+10),false,condition,nil,observation.aeroScale)
  end
  if previous and checked(previous.path) then return previous.path end
  local slope=dot(reference.lateral,ego.vel)/max(8,ego.speed)
  local rivalOffset=egoOffset+following.lateralM
  local best,bestClearance
  for _,side in ipairs({1,-1}) do
    local room=side>0 and roomPositive or roomNegative
    local target=rivalOffset+side*1.45
    if abs(target)<battlePath.MAX_OFFSET and room-side*rivalOffset>ego.width*1.5+.65 then
      local candidate=battlePath.build(surface,reference,egoOffset,target,slope,ego.speed)
      if candidate then
        candidate.gripLimited=true
        candidate.transition=max(candidate.transition,ego.speed*1.4)
        local clearance=checked(candidate)
        if clearance and (not bestClearance or clearance>bestClearance) then best,bestClearance=candidate,clearance end
      end
    end
  end
  if best then M.passSetup={id=following.vehicleId,path=best} end
  return best
end

function M.update(surface,ego,objects,parameters,dt,braking,observation,deferPaths)
  local reference=surface.projectPreferred(ego.pos)
  if not reference then M.reset();return {mode=CLEAR,offsetM=0,speedCap=nil,threat=0} end
  dt=max(0,dt)
  M.clock=M.clock+dt
  M.opponentFrames={}
  local length=surface.profile and surface.profile.lengthM
  M.egoStation=length and unwrapStation(reference.s,M.egoStation or reference.s,length) or reference.s
  for id,track in pairs(M.opponentTracks) do
    if M.clock-track.time>=.6 then M.opponentTracks[id]=nil end
  end
  if M.switchback then
    M.switchback.age=M.switchback.age+dt
    if M.switchback.age>8 then M.switchback=nil end
  end
  if M.coveredOpponent then
    local nearby=false
    for _,car in ipairs(objects or {}) do
      local position=car.posMiddle or car.pos
      if car.id==M.coveredOpponent and position then
        local dx,dy=position.x-ego.pos.x,position.y-ego.pos.y
        nearby=dx*dx+dy*dy<2500
        if nearby and not M.coveredPassSeen and car.hasVelocity~=false then
          local _,_,longitudinal=racecraft.vehicleRelation(ego,car)
          local _,along
          if longitudinal and car.vel then
            _,along=projectedOpponent(surface,reference,ego,car,longitudinal)
          end
          local clearance=((car.length or ego.length)+ego.length)*.5+MERGE_CLEARANCE
          if along and along>=clearance and along<=35 then
            M.switchback={id=car.id,station=reference.s,age=0}
            M.coveredPassSeen=true
          end
        end
        break
      end
    end
    if not nearby then M.coveredOpponent=nil;M.coveredPassSeen=false end
  end
  local egoLat=dot(reference.lateral,ego.pos)-dot(reference.lateral,reference.preferred)
  local joint=parameters and parameters.gt3SoloBattleJointEnabled
  local awareness=observation and (observation.paceProfile=='attack' or observation.raceAwareness==true)
  local roomPositive,roomNegative=lateralRoom(reference,parameters and parameters.gt3SoloBattlePathEnabled)
  local following,collision,constraints,contacts,motion=followingConstraints(surface,reference,egoLat,objects,ego,
    max(.5,braking or 9.80665),dt,joint,awareness,not (parameters and parameters.gt3SoloBattleFollowOnly))
  local driver=observation and observation.driver
  local defenseRange=defenseWindow(ego,driver)
  local ahead,aside,behind,draftGap,awareCount,awareRear,awareAhead,awareAlongside,awareBehind,awareFront=nearestOpponent(objects,ego,parameters and parameters.gt3SoloBattlePathEnabled,
    defenseRange,parameters and parameters.gt3SoloBattlePathEnabled,joint,awareness)
  local nearestBlocksLane=false
  if ahead then
    for _,constraint in ipairs(constraints) do
      if constraint.vehicleId==ahead.car.id then
        nearestBlocksLane=not constraint.laneClearanceStable or constraint.brakeDemandMps2>0
        break
      end
    end
  end
  if parameters and parameters.gt3SoloBattlePathEnabled and following
    and (not nearestBlocksLane or ahead.car.id==following.vehicleId) then
    for _,car in ipairs(objects or {}) do
      if car.id==following.vehicleId then
        local _,lateral=racecraft.vehicleRelation(ego,car)
        ahead={car=car,forward=following.forwardM,lateral=lateral or 0,
          closing=ego.speed-following.leadSpeedMps,width=(ego.width+(car.width or ego.width))*.5,
          threat=racecraft.THREAT_SCORE}
        break
      end
    end
  end

  local mode,desired,side=CLEAR,0,nil
  local path,passPhase,pathBlock,pathSpeedLimit,coverMode
  local yellow=parameters and parameters.gt3RacecraftLocalYellow
  local blue=parameters and parameters.gt3RacecraftBlueFlag
  local edge=ego.width*.5+.30
  local observedLeader=motion and ahead and motion[ahead.car.id]
  local moving=(ego.speed or 0)>=8
  -- Defence is a lateral decision about the car behind, so evaluate it on its
  -- own. It used to sit at the end of the mode chain behind "is there a car
  -- ahead", which in a race train is always true and made it unreachable.
  local defenseSide,defenseDesired
  if moving and behind and (behind.distance or 0)<30 and not yellow and not blue
    and not M.pass then
    local inside=insideLine(surface,reference,ego.speed)
    if inside~=0 then
      local room=inside>0 and roomPositive or roomNegative
      if room>2.0 then
        defenseSide=inside
        defenseDesired=inside*min(1.8,room-.6)
      end
    end
  end
  if parameters and parameters.gt3SoloBattleFollowOnly then
    if following then mode=FOLLOW end
  elseif parameters and parameters.gt3SoloBattlePathEnabled then
    local authority=max(.5,braking or 9.80665)
    -- A rolling pair already occupies two lanes. Finish that overlap
    -- before planning a fresh pass. Continue checking an existing path.
    if not deferPaths and not M.cover and (not joint or not aside or M.pass) then
      path,passPhase,pathBlock,pathSpeedLimit=updatePassPath(surface,reference,ego,objects,egoLat,ahead,roomPositive,roomNegative,dt,
        authority,parameters,following or observedLeader,observation)
    end
    if not deferPaths and not path and (M.cover or (not yellow and (blue or behind) and not M.pass)) then
      local cancel=yellow or (blue and M.cover and M.cover.mode==DEFEND)
      local condition=parameters.gt3SoloBattleGripPathsEnabled~=false and observation and observation.condition
      path,coverMode,pathSpeedLimit=coverPath(surface,reference,ego,objects,egoLat,behind,aside,roomPositive,roomNegative,
        dt,authority,blue,cancel,driver,condition,observation and observation.aeroScale,joint)
    end
    if path then
      mode=aside and HOLD or coverMode or (passPhase=='abort' and FOLLOW) or ATTACK
      desired=battlePath.offsetAt(path,battlePath.advance(path,reference.s))
    elseif aside then mode,desired=HOLD,egoLat
    -- At race speed the scalar fallback can request a lane change while
    -- the car is already braking. Use only the footprint-checked cover.
    elseif not deferPaths and defenseSide and ego.speed<45 and not (joint and M.overlapLane) then mode,side,desired=DEFEND,defenseSide,defenseDesired
    elseif following then mode=FOLLOW end
  elseif yellow or blue then
    if aside then mode,desired=HOLD,egoLat
    elseif following then mode=FOLLOW end
  elseif aside then
    -- Side-by-side: hold the current lane and do not add a lateral command
    -- that could steer into the other car. followingLimit still protects a
    -- car whose nose is just ahead.
    mode=HOLD
    desired=egoLat
    side=M.side
  elseif ahead and ahead.forward<=ATTACK_RELEASE then
    local opponentLat=egoLat-ahead.lateral
    local keep=M.side
    local committedTarget
    if keep then
      local separation=max(ahead.width,ego.width)+.35
      committedTarget=opponentLat+keep*separation
      local room=keep>0 and roomPositive or roomNegative
      if keep>0 then
        if room-committedTarget<edge then keep=nil end
      elseif committedTarget+roomNegative<edge then
        keep=nil
      end
    end
    if keep then
      side=keep
      desired=committedTarget
    elseif moving and ahead.forward<=ATTACK_RANGE and (ahead.closing>COMMIT_SPEED or ahead.forward<32) then
      side,desired=chooseSide(opponentLat,ahead.width,ego.width,roomPositive,roomNegative,edge)
    end
    if side then
      mode=ATTACK
      M.sideAge=M.sideAge+dt
    elseif defenseSide then
      -- Nothing ahead is passable, and there is a car close behind: hold the
      -- inside line instead of sitting on the preferred line in its way.
      mode,side,desired=DEFEND,defenseSide,defenseDesired
    else
      mode=FOLLOW
      desired=0
    end
  elseif defenseSide then
    mode,side,desired=DEFEND,defenseSide,defenseDesired
  end

  if joint and not deferPaths and not path and mode==FOLLOW and not yellow and not blue
    and not parameters.gt3SoloBattleFollowOnly and not pathBlock then
    path=positionForPass(surface,reference,ego,objects,egoLat,following,roomPositive,roomNegative,
      observation,max(.5,braking or 9.80665))
    if path then
      passPhase='positioning'
      desired=battlePath.offsetAt(path,battlePath.advance(path,reference.s))
    elseif M.passSetup then
      M.passSetup=nil
      if abs(egoLat)>.35 then M.overlapLane=egoLat end
    end
  elseif M.passSetup then
    M.passSetup=nil
    if not path and abs(egoLat)>.35 then M.overlapLane=egoLat end
  end

  if joint and not deferPaths and not path and aside and not yellow and not blue then
    path=spaceAlongside(surface,reference,ego,egoLat,objects,constraints,roomPositive,roomNegative,edge,dt,
      max(.5,braking or 9.80665),observation)
    if path then
      M.overlapLane=M.overlapLane or egoLat
      desired=battlePath.offsetAt(path,battlePath.advance(path,reference.s))
    end
  else
    if M.overlapSpacing then M.overlapLane=egoLat end
    M.overlapSpacing=nil
    M.overlapSpacingIn=0
  end

  if joint and not deferPaths and not path and M.overlapLane and not aside and not yellow and not blue then
    local returning=M.overlapReturn
    local authority=max(.5,braking or 9.80665)
    local condition=parameters.gt3SoloBattleGripPathsEnabled~=false and observation and observation.condition
    local aeroScale=observation and observation.aeroScale
    M.overlapCheckIn=max(0,M.overlapCheckIn-dt)
    if returning and battlePath.advance(returning.path,reference.s)>=returning.path.transition
      and abs(egoLat)<.35 then
      M.overlapLane,M.overlapReturn=nil,nil
    elseif M.overlapCheckIn==0 then
      local traffic=passTraffic(surface,objects,ego,reference,egoLat)
      if returning then
        local progress=battlePath.advance(returning.path,reference.s)
        local clear,_,limit=battlePath.check(surface,returning.path,ego,traffic,authority,progress,
          clamp(ego.speed*1.1,18,85),true,condition,nil,aeroScale)
        returning=clear and {path=returning.path,speed=limit} or nil
        if not returning then M.overlapLane=egoLat end
      else
        local slope=dot(reference.lateral,ego.vel)/max(8,ego.speed)
        local merge,limit=returnToPreferredPath(surface,reference,ego,egoLat,slope,{path={joint=true}},
          traffic,authority,condition,aeroScale)
        returning=merge and {path=merge,speed=limit} or nil
      end
      M.overlapReturn=returning
      M.overlapCheckIn=.25
    end
    if M.overlapLane then
      mode,desired=HOLD,M.overlapLane
      if returning then
        path,pathSpeedLimit=returning.path,returning.speed
        desired=battlePath.offsetAt(path,battlePath.advance(path,reference.s))
      elseif abs(egoLat)>ego.width*.5 and ahead and ahead.car.vel then
        -- When the preferred lane is occupied by a car just ahead, open
        -- a slot instead of running abreast indefinitely. Never slow for
        -- a car behind, an empty lane or a stationary obstruction here.
        local car=ahead.car
        local frame,along,offset=projectedOpponent(surface,reference,ego,car,ahead.forward+ego.length*.5)
        if frame and abs(offset)<(ego.width+(car.width or ego.width))*.5+.35 then
          local gap=along-(ego.length+(car.length or ego.length))*.5
          local lead=dot(frame.tangent,car.vel)
          local deficit=returnGap(ego.speed)+1-gap
          if gap>=0 and deficit>0 and lead>=6 then
            pathSpeedLimit=min(pathSpeedLimit or math.huge,max(lead-min(2,deficit*.5),ego.speed-2))
          end
        end
      end
    end
  elseif path or aside or yellow or blue then
    M.overlapReturn=nil
    M.overlapCheckIn=0
  end

  if side then
    if M.side~=side then M.side=side;M.sideAge=0 end
  elseif mode==CLEAR or mode==FOLLOW then
    M.side=nil
    M.sideAge=0
  end

  -- Keep the request inside both the road and the planner's own tracking
  -- envelope. The planner treats |offset|>4 m as a lost car and brakes hard.
  local startLaneHold=joint and not path and mode==HOLD and M.overlapLane==nil
  if joint and not path and mode==HOLD then
    M.overlapLane=M.overlapLane or egoLat
    desired=M.overlapLane
  elseif not M.overlapReturn and not M.overlapSpacing then
    M.overlapLane=nil
  end
  if path then
    M.offsetM=desired
  else
    local limit=battlePath.MAX_OFFSET
    local lower=-min(limit,max(0,roomNegative-edge))
    local upper=min(limit,max(0,roomPositive-edge))
    desired=clamp(desired,lower,upper)
    local rate=(mode==ATTACK and 2.2) or (mode==DEFEND and 2.0) or 2.6
    if startLaneHold then
      M.offsetM=desired
    else
      M.offsetM=M.offsetM+clamp(desired-M.offsetM,-dt*rate,dt*rate)
    end
  end
  if abs(M.offsetM)<1e-4 then M.offsetM=0 end

  local speedCap=following and following.speedMps or nil
  local releasedVehicleId,holdingApproachSpeed
  if joint and path and passPhase=='pass' and not pathBlock and not yellow and not blue then
    following,speedCap,collision=nil,nil,nil
    for _,constraint in ipairs(constraints) do
      local limit=constraint.speedMps
      if constraint.vehicleId==path.commitment and not M.holds[constraint.vehicleId]
        and constraint.leadSpeedMps>.8 then
        if constraint.laneClearanceStable then
          limit=nil
          releasedVehicleId=constraint.vehicleId
          -- The straight velocity extrapolation can predict a collision
          -- while the car is settling on a checked lane. Recheck the body
          -- sweep on that lane, including the measured tracking error.
          if constraint.brakeDemandMps2>0 and passSeparatesFootprints(path,reference,ego,egoLat,constraint) then
            constraint.brakeDemandMps2=0
          end
        else
          local openingSpeed=pullOutSpeed(path,reference.s,ego.speed,egoLat,constraint)
          if openingSpeed and openingSpeed>limit then
            limit=openingSpeed
            holdingApproachSpeed=constraint.vehicleId
          end
        end
      end
      if limit and (not speedCap or limit<speedCap) then following,speedCap=constraint,limit end
      if constraint.brakeDemandMps2>0 and (not collision or constraint.brakeDemandMps2>collision.brakeDemandMps2) then
        collision=constraint
      end
    end
    if speedCap and speedCap<ego.speed then holdingApproachSpeed=nil end
  elseif joint and mode==HOLD and aside and not yellow and not blue and not M.overlapReturn
    and length and length>0 and M.overlapLane then
    -- The rolling grid and close racing can already leave a car in a separate
    -- lane. Check that lane before treating the car alongside as a leader.
    local heldLane=path or {station=reference.s,trackLength=length,transition=1,
      initial=M.overlapLane,target=M.overlapLane,slope=0}
    following,speedCap,collision=nil,nil,nil
    for _,constraint in ipairs(constraints) do
      local clear=constraint.vehicleId==aside.car.id and constraint.laneClearanceStable
        and not M.holds[constraint.vehicleId] and passSeparatesFootprints(heldLane,reference,ego,egoLat,constraint)
      if clear then
        releasedVehicleId=constraint.vehicleId
      else
        if not speedCap or constraint.speedMps<speedCap then following,speedCap=constraint,constraint.speedMps end
        if constraint.brakeDemandMps2>0 and (not collision or constraint.brakeDemandMps2>collision.brakeDemandMps2) then
          collision=constraint
        end
      end
    end
  elseif path and passPhase=='pass' and not pathBlock and not yellow and not blue then
    local remaining,clearingSafely
    local progress=battlePath.advance(path,reference.s)
    local pathOffset=battlePath.offsetAt(path,progress)
    local trackingPath=abs(egoLat-pathOffset)<=.35
    for _,constraint in ipairs(constraints) do
      if constraint.vehicleId==path.commitment then
        -- The checked lane is the commitment.  Waiting for the car to settle
        -- onto it first lets the ordinary gap cap brake away the approach
        -- speed, which is exactly the momentum that makes the pass possible.
        -- Keep the constraint for a car that is being held, and keep collision
        -- braking independent of this release.
        if not M.holds[constraint.vehicleId] then
          releasedVehicleId=constraint.vehicleId
          clearingSafely=constraint.clearingSafely or (trackingPath and constraint.leadSpeedMps>.8
            and (constraint.reactionSideClearanceM or -math.huge)>=.30)
        end
      elseif not remaining or constraint.speedMps<remaining.speedMps then
        remaining=constraint
      end
    end
    if releasedVehicleId then
      following=remaining
      speedCap=following and following.speedMps or nil
      if clearingSafely and collision and collision.vehicleId==releasedVehicleId then
        collision=nil
        for _,constraint in ipairs(constraints) do
          if constraint.vehicleId~=releasedVehicleId and constraint.brakeDemandMps2>0
            and (not collision or constraint.brakeDemandMps2>collision.brakeDemandMps2) then collision=constraint end
        end
      end
    elseif following and following.vehicleId==path.commitment and not M.holds[following.vehicleId]
      and following.gapM>STANDSTILL_GAP+1.0
      and not (collision and collision.vehicleId==following.vehicleId) then
      local approachSpeed=following.leadSpeedMps+1.0
      local recheckTime=REACTION_TIME+.25
      local clearTime=following.predictedSideClearSeconds
      local nearClear=(following.reactionSideClearanceM or -math.huge)>=-.10
      local openingOnPath=clearTime and clearTime<=1 and following.signedLateralGapM
        *(battlePath.offsetAt(path,progress+ego.speed*.2)-pathOffset)<0
      if trackingPath and following.leadSpeedMps>.8 and (nearClear or openingOnPath) then
        -- Preserve momentum as the car opens the checked lane, while leaving
        -- room for the leader to brake before the next clearance check.
        local horizon=nearClear and recheckTime or max(recheckTime,clearTime)
        local closingRoom=following.gapM-STANDSTILL_GAP-.5*LEAD_BRAKING*horizon^2
        local safeApproach=min(ego.speed,following.leadSpeedMps+max(0,closingRoom/horizon))
        if safeApproach>max(speedCap,approachSpeed) then
          approachSpeed=safeApproach
          if approachSpeed>=ego.speed then holdingApproachSpeed=following.vehicleId end
        end
      end
      speedCap=min(remaining and remaining.speedMps or math.huge,max(speedCap,approachSpeed))
      if holdingApproachSpeed and speedCap<ego.speed then holdingApproachSpeed=nil end
    end
  end
  -- The stop hold keeps the cap at zero while the obstruction sits in the
  -- lane, which would strand the car in front of the lane the planner just
  -- committed. Crawl at the pace permitted by other cars in the approach.
  -- Collision braking is computed separately and still applies.
  local crawlingAround
  if path and passPhase=='pass' and not pathBlock and following
    and following.vehicleId==path.commitment and (following.leadSpeedMps or 0)<.45
    and (following.speedMps or 0)<CRAWL_SPEED then
    local obstructionId=following.vehicleId
    following=nil
    holdingApproachSpeed=nil
    speedCap=CRAWL_SPEED
    crawlingAround=true
    for _,constraint in ipairs(constraints) do
      if constraint.vehicleId~=obstructionId and (constraint.speedMps<speedCap
        or (following and constraint.speedMps==speedCap and constraint.gapM<following.gapM)) then
        following,speedCap=constraint,constraint.speedMps
        crawlingAround=false
      end
    end
  end
  local paceSource=joint and speedCap and (holdingApproachSpeed and following.vehicleId==holdingApproachSpeed
    and 'pull_out_clearance' or 'following_gap') or nil
  if crawlingAround then paceSource='crawl_around' end
  if pathSpeedLimit and pathSpeedLimit<(speedCap or math.huge) then
    speedCap=pathSpeedLimit
    if joint then paceSource='path_speed' end
  end
  if yellow then
    -- A local yellow marks a stopped car on the road. Approach at 18 m/s from
    -- 65 m back and hold that pace past it; 24 m/s left too little room to
    -- steer or stop when the stopped car was in the lane.
    local distance=parameters.gt3RacecraftYellowDistanceM
    local yellowSpeed=type(distance)=='number' and math.sqrt(18^2+12*max(0,distance-65)) or 18
    if not speedCap or speedCap>yellowSpeed then
      speedCap=yellowSpeed
      if joint then paceSource='local_yellow' end
    end
  end
  if pathBlock and not pathSpeedLimit and not (M.pass and M.pass.holdingAbortLane)
    then
    local blockedSpeed=max(5,ego.speed-3)
    if blockedSpeed<(speedCap or math.huge) then
      speedCap=blockedSpeed
      if joint then paceSource='blocked_path' end
    end
  end
  M.mode=mode
  M.speedCap=speedCap
  M.opponentId=(ahead and ahead.car and ahead.car.id) or (aside and aside.car and aside.car.id)
    or (behind and behind.car and behind.car.id)
  M.threat=ahead and ahead.threat or (behind and behind.threat) or 0
  M.gap=ahead and ahead.forward or nil
  return {mode=mode,offsetM=M.offsetM,speedCap=speedCap,threat=M.threat,
    opponentId=M.opponentId,gap=M.gap,side=side,roomPositive=roomPositive,roomNegative=roomNegative,
    egoOffsetM=egoLat,followingGap=following and following.gapM or nil,
    followingLeadSpeedMps=following and following.leadSpeedMps or nil,
    observedLeadSpeedMps=observedLeader and observedLeader.leadSpeedMps or nil,
    followingVehicleId=following and following.vehicleId,stopHold=following and M.holds[following.vehicleId]~=nil,
    brakeDemandMps2=collision and collision.brakeDemandMps2,collisionVehicleId=collision and collision.vehicleId,
    rejections=M.rejections,lastRejection=M.lastRejection,selected=M.selected,
    awarenessGates=awareness and true or nil,
    awarenessCount=awareCount,awarenessRearM=awareRear,awarenessFrontM=awareFront,
    awarenessAheadCount=awareAhead,awarenessAlongsideCount=awareAlongside,awarenessBehindCount=awareBehind,
    cornerForecastEnabled=M.cornerForecastEnabled,
    cornerWinSeconds=M.cornerDecision and M.cornerDecision.bestWinSeconds,
    cornerWinKind=M.cornerDecision and M.cornerDecision.bestWinKind,
    clearAirPaceMps=M.lastClearAirPace,leadSpeedMps=M.lastLeadSpeed,
    forecastGainM=M.departureForecast and M.departureForecast.predictedGainM,
    forecastRequiredM=M.departureForecast and M.departureForecast.requiredGainM,
    constraints=constraints,contactVehicleIds=contacts,path=path,passPhase=passPhase,pathBlock=pathBlock,
    trafficPaceSource=paceSource,predictiveTraffic=joint and not parameters.gt3SoloBattleFollowOnly,
    predictedGapM=following and following.predictedGapM,
    trafficLine=joint and (path and (path.kind or passPhase or coverMode) or mode) or nil,
    pathBlockDetail=pathBlock=='surface' and battlePath.surfaceReason or nil,
    holdingAbortLane=M.pass and M.pass.holdingAbortLane or nil,
    replannedPassFromVehicleId=M.pass and M.pass.replannedFrom or nil,
    pathRejection=M.pathRejection,pathSpeedLimit=pathSpeedLimit,cornerDecision=M.cornerDecision,pathCandidates=M.pathCandidates,
    pathCandidateStation=M.pathCandidateStation,
    departureForecast=M.departureForecast,
    releasedFollowingVehicleId=releasedVehicleId,holdingApproachSpeedForVehicleId=holdingApproachSpeed,
    coverPhase=coverMode,coverRejection=M.coverRejection,
    switchbackOpponentId=M.switchback and M.switchback.id,
    rearThreatDistanceM=behind and behind.distance,draftGapM=draftGap,
    raceFlag=yellow and 'local_yellow' or (blue and 'blue' or nil)}
end

return M


