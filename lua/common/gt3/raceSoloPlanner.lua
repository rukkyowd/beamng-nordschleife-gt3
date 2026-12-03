local M={}
local battlePath=require('gt3/raceSoloBattlePath')
local abs,min,max,sqrt=math.abs,math.min,math.max,math.sqrt
local G=9.80665
local STEP_M=5
local RISK_TO_RESERVE=.30
local MAX_RISK_RESERVE=.99
M.driverProfiles={
  reference={},
  ['earlier-braking']={brakePreviewSeconds=.010,attackRangeM=64,defenseRangeM=31,defenseOffsetM=1.10},
  ['gentler-exit']={exitThrottle=.974,attackRangeM=73,defenseRangeM=36,defenseOffsetM=1.35},
  ['fast-corner-reserve']={fastCornerGrip=.996,attackRangeM=100,defenseRangeM=42,defenseOffsetM=1.60},
}
local function clamp(x,a,b) return max(a,min(b,x)) end
local function dot(a,b)
  return a[1]*(b.x or b[1])+a[2]*(b.y or b[2])+a[3]*(b.z or b[3])
end
local function preferredOffset(row)
  return dot(row.left,row.preferred)-dot(row.left,row.center)
end

function M.reset()
  M.plan=nil
  M.steering=0
  M.brake=0
  M.condition=nil
  M.edgeCorrection=0
  M.aeroScale=1
  M.trafficRecovery=0
end
M.reset()

local function taperedWindowDelta(windows,station,maximum)
  if not windows then return 0,0 end
  for _,window in ipairs(windows) do
    local start,finish,delta=window[1],window[2],window[3]
    if station>start and station<finish then
      local taper=min(25,(finish-start)/3)
      local weight=clamp(min(station-start,finish-station)/taper,0,1)
      return clamp(delta,0,maximum)*weight,weight
    end
  end
  return 0,0
end

-- Integrate the tyre's available longitudinal force on the same path that
-- supplies curvature and heading to the steering controller.
local function rowAt(surface,station,condition,reserve,riskWindows,path,aeroScale)
  local row=(path and battlePath.sample(surface,path,station)) or surface.sampleAtStation(station)
  local offset=preferredOffset(row)
  local clearance=min(row.high-offset,offset-row.low)
  local riskDelta,riskWeight=taperedWindowDelta(riskWindows,row.s,.80)
  local supported=riskDelta>0 and not row.junction and clamp(min((row.kN+.0022)/.0015,
    (clearance-.10)/.40,(condition-.74)/.15),0,1) or 0
  local extraReserve=min(RISK_TO_RESERVE*riskDelta,max(0,MAX_RISK_RESERVE-reserve)*riskWeight)
  return {kL=row.kL,kN=row.kN,up=row.up,lateral=row.lateral,tangent=row.tangent,
    junction=row.junction,station=row.s,conditionScale=condition,frictionMult=1,
    gripReserve=reserve+extraReserve*supported,riskDelta=riskDelta,pavedClearance=clearance,
    -- A short compression peak isn't sustained tire support. Budget only
    -- .25 g of that transient for the approach, with full calibrated aero.
    maximumCompression=.25*G,aeroScale=aeroScale}
end

local function cornerPace(previous,row,following)
  if previous.junction or row.junction or following.junction then return .96,1 end
  local curvature=abs(row.kL)
  local vertical=max(abs(previous.kN),abs(row.kN),abs(following.kN))
  local clearance=min(previous.pavedClearance,row.pavedClearance,following.pavedClearance)
  local change=max(abs(previous.kL-row.kL),abs(following.kL-row.kL))/max(.003,curvature)
  local speedScale=.96
  if curvature>=.003 and curvature<=.014 and vertical<=.0016 and clearance>=.55 then
    speedScale=speedScale+.025*clamp((.4-change)/.25,0,1)
  end
  -- Spend part of the lateral reserve where the surveyed line has room
  -- and the curvature and vertical load stay consistent across samples.
  local confidence=clamp(min((.002-vertical)/.0015,(clearance-.20)/.40,
    (.75-change)/.45,(row.conditionScale-.80)/.12),0,1)
  local lateralGripScale=1+.06*confidence
  if row.riskDelta>0 then lateralGripScale=min(lateralGripScale,max(1,MAX_RISK_RESERVE/row.gripReserve)) end
  return speedScale,lateralGripScale
end

local function speedCeiling(surface,row,speedScale,lateralGripScale)
  local function feasible(speed)
    local _,normal,lateral,mu=surface.forceBudget(speed*speed,row)
    return normal>=surface.profile.minimumNormalLoadG*G and abs(lateral)<=mu*normal*lateralGripScale
  end
  local high=surface.profile.calibratedMaxSpeedMps
  if feasible(high) then return high end
  local low=0
  for _=1,13 do
    local middle=(low+high)*.5
    if feasible(middle) then low=middle else high=middle end
  end
  -- A reserve below the lateral or crest boundary gives the next integration
  -- sweep enough longitudinal force to combine braking and steering.
  return low*speedScale
end

local function braking(surface,speedSq,row)
  local longitudinal,normal,lateral,mu=surface.forceBudget(speedSq,row)
  local reserve=.86
  if not row.junction then
    -- Use more of the braking budget when the road and tires can support
    -- it. Return the reserve progressively at turn-in, crests and edges.
    local lateralShare=abs(lateral)/max(.1,mu*normal)
    local confidence=clamp(min((normal-.80*G)/(.30*G),(.92-lateralShare)/.45,
      (row.kN+.002)/.002,(row.pavedClearance-.20)/.35),0,1)
    reserve=reserve+.10*confidence
  end
  return max(0,min(16,longitudinal*(reserve-row.brakeReserveReduction))+G*row.tangent[3])
end

local function engineAcceleration(profile,speed)
  local bins=profile.driveCalibration.bins
  if speed<=bins[1].speedMps then return bins[1].accelerationMps2 end
  for i=2,#bins do
    local a,b=bins[i-1],bins[i]
    if speed<=b.speedMps then
      local t=(speed-a.speedMps)/(b.speedMps-a.speedMps)
      return a.accelerationMps2+t*(b.accelerationMps2-a.accelerationMps2)
    end
  end
  return bins[#bins].accelerationMps2
end

function M.buildPlan(surface,station,speed,condition,reserve,riskWindows,brakeReserveWindows,path,driveAuthority,aeroScale,driver)
  local start=math.floor(station/STEP_M)*STEP_M
  local count=math.ceil(max(230,speed*1.5+speed*speed/14)/STEP_M)+1
  local plan={start=start,rows={},condition=condition,generation=surface.generation,
    riskWindows=riskWindows,brakeReserveWindows=brakeReserveWindows,path=path,aeroScale=aeroScale or 1,driver=driver}
  for i=1,count do
    local row=rowAt(surface,start+(i-1)*STEP_M,condition,reserve,riskWindows,path,aeroScale)
    -- Schedule less of the available longitudinal force through a brake
    -- transition. The live actuator and the lateral ceiling keep their authority.
    row.brakeReserveReduction=taperedWindowDelta(brakeReserveWindows,row.station,.12)
    plan.rows[i]=row
  end
  local beforeStart=rowAt(surface,start-STEP_M,condition,reserve,riskWindows,path,aeroScale)
  local afterEnd=rowAt(surface,start+count*STEP_M,condition,reserve,riskWindows,path,aeroScale)
  for i=1,count do
    local row=plan.rows[i]
    local previous,following=plan.rows[i-1] or beforeStart,plan.rows[i+1] or afterEnd
    local speedScale,lateralGripScale=cornerPace(previous,row,following)
    if driver and driver.fastCornerGrip and abs(row.kL)>=.002 and abs(row.kL)<=.007
      and abs(row.kN)<.002 and not row.junction then
      lateralGripScale=lateralGripScale*driver.fastCornerGrip
      row.driverFastCornerGrip=driver.fastCornerGrip
    end
    local pathStation=path and path.gripLimited and battlePath.advance(path,row.station)
    local maneuver=pathStation and pathStation>=0 and pathStation<=path.transition+max(30,speed*1.4)
    if maneuver then lateralGripScale=min(lateralGripScale,.84) end
    row.ceiling=speedCeiling(surface,row,speedScale,lateralGripScale)
    local steering=surface.profile.steeringCalibration
    if maneuver and steering and steering.points then
      row.ceiling=battlePath.steeringSpeedLimit(steering,row.kL,following.kL,STEP_M,row.ceiling)
    end
    row.speedSq=row.ceiling^2
    row.limit=i
  end
  for i=count-1,1,-1 do
    local a,b=plan.rows[i],plan.rows[i+1]
    if a.speedSq>b.speedSq then
      local lo=b.speedSq
      local exitDecel=braking(surface,b.speedSq,b)
      local hi=min(a.speedSq,lo+2*STEP_M*exitDecel)
      for _=1,10 do
        local trial=(lo+hi)*.5
        local reachable=b.speedSq+2*STEP_M*min(exitDecel,braking(surface,trial,a))
        if trial<=reachable then lo=trial else hi=trial end
      end
      if lo<a.speedSq-.05 then a.limit=b.limit end
      a.speedSq=lo
    end
  end
  plan.rows[1].reachableSq=min(speed*speed,plan.rows[1].speedSq)
  for i=1,count-1 do
    local a,b=plan.rows[i],plan.rows[i+1]
    local longitudinal=surface.forceBudget(a.reachableSq,a)
    local drive=min(longitudinal,engineAcceleration(surface.profile,sqrt(a.reachableSq))*(driveAuthority or 1))
    b.reachableSq=min(b.speedSq,max(0,a.reachableSq+2*STEP_M*(drive-G*a.tangent[3])))
  end
  return plan
end

function M.compareAtStation(surface,station,distance,speed,condition,path,following,driveAuthority,aeroScale,driver)
  local plan=M.buildPlan(surface,station,speed,condition,.90,nil,nil,path,driveAuthority,aeroScale,driver)
  local progress=station-plan.start
  local elapsed=0
  local previousSpeed
  for index,row in ipairs(plan.rows) do
    local segmentStart=(index-2)*STEP_M-progress
    local segmentEnd=segmentStart+STEP_M
    local speedHere=sqrt(row.reachableSq)
    if following then
      local lead=following.leadSpeedMps
      local travel=max(0,segmentEnd)
      local arrival=elapsed+min(STEP_M,travel)/max(2,previousSpeed or speed)
      local gap=following.gapM+lead*arrival-travel
      local desiredGap=following.desiredGapM or following.gapM
      speedHere=min(speedHere,max(0,lead+(gap-desiredGap)*.7))
    end
    if previousSpeed and segmentEnd>0 then
      local begin=max(0,segmentStart)
      local finish=min(distance,segmentEnd)
      local beginSpeed=previousSpeed+(speedHere-previousSpeed)*(begin-segmentStart)/STEP_M
      local endSpeed=previousSpeed+(speedHere-previousSpeed)*(finish-segmentStart)/STEP_M
      elapsed=elapsed+2*(finish-begin)/max(2,beginSpeed+endSpeed)
      if segmentEnd>=distance then return {seconds=elapsed,exitSpeedMps=endSpeed} end
    end
    previousSpeed=speedHere
  end
end

function M.passEntrySpeed(surface,station,speed,condition,path,riskWindows,brakeReserveWindows,aeroScale,driver)
  local plan=M.buildPlan(surface,station,speed,condition,.90,riskWindows,brakeReserveWindows,path,nil,aeroScale,driver)
  local extra=driver and driver.brakePreviewSeconds or 0
  local progress=station-plan.start
  local first=progress+clamp(speed*(.17+extra),4,14)
  local last=progress+max(first-progress,speed*.50)
  local function speedSqAt(distance)
    local index=1+math.floor(distance/STEP_M)
    local weight=distance/STEP_M-(index-1)
    return plan.rows[index].speedSq*(1-weight)+plan.rows[index+1].speedSq*weight
  end
  -- Check the first half-second of the pull-out. A limit just past the
  -- initial pedal preview can otherwise force the car to brake as it turns.
  local entrySq=min(speedSqAt(first),speedSqAt(last))
  for index=1+math.ceil(first/STEP_M),1+math.floor(last/STEP_M) do
    entrySq=min(entrySq,plan.rows[index].speedSq)
  end
  return sqrt(entrySq)
end

M.steeringInput=battlePath.steeringInput

local function corridorAt(row,error,body)
  local kerbLeft=row.junction and 0 or (row.exitKerbLeftM or 0)
  local kerbRight=row.junction and 0 or (row.exitKerbRightM or 0)
  local low,high=row.low-kerbRight,row.high+kerbLeft
  local bodyMargin
  if body and row.roadLow and row.roadHigh then
    local reach=body.halfWidth+body.halfLength*abs(dot(row.left,body.direction))
    low,high=row.roadLow+reach,row.roadHigh-reach
    bodyMargin=battlePath.MIN_ROAD_MARGIN
  end
  local preferred=preferredOffset(row)
  local offset=preferred+error*dot(row.left,row.lateral)
  local left,right=high-offset,offset-low
  local baseline=min(high-preferred,preferred-low)
  return min(left,right),left<right and 1 or -1,bodyMargin or clamp(baseline-.12,.25,.65)
end

local function lateralDisplacement(time,velocity,correction)
  if not correction or correction<=0 then return time*velocity end
  -- Give steering its response time before crediting any correction.
  local delay=min(.15,time)
  local magnitude=abs(velocity)
  local correcting=min(time-delay,magnitude/correction)
  local distance=magnitude*(delay+correcting)-.5*correction*correcting*correcting
  return velocity>=0 and distance or -distance
end

function M.previewCorridor(surface,reference,offset,lateralSpeed,speed,correction,body)
  local margin,side,requiredMargin=corridorAt(reference,offset,body)
  local least=margin-requiredMargin
  local predicted,minimumMargin=margin,margin
  for i=1,5 do
    local look=i*.12
    local station=surface.sampleAtStation(reference.s+look*speed)
    local edge,direction,floor=corridorAt(station,offset+lateralDisplacement(look,lateralSpeed,correction),body)
    minimumMargin=min(minimumMargin,edge)
    local deficit=edge-floor
    if deficit<least then least,predicted,side=deficit,edge,direction end
  end
  return margin,predicted,side,least,minimumMargin
end

-- At the end of the control/actuator lookahead the same speed envelope
-- sets the most drive or least braking that reaches the target speed.
function M.longitudinalDecision(speedSq,ceilingSq,distance,availableDrive,coastDecel,coastToleranceMps)
  local coastSq=speedSq-2*distance*coastDecel
  local acceleration=(ceilingSq-coastSq)/(2*distance)
  if acceleration<0 then
    if coastToleranceMps and coastSq<=(sqrt(ceilingSq)+coastToleranceMps)^2 then return 0,0 end
    return 0,-acceleration
  end
  if availableDrive<=0 then return 0,0 end
  return min(1,acceleration/availableDrive),0
end

function M.steeringAuthority(wheelbase,speed,lateralForce)
  local speedSq=max(65,speed*speed)
  local correction=math.atan(wheelbase*.35*lateralForce/speedSq)
  local compliance=clamp(1.25/max(25,speed),.018,.050)
  return math.atan(wheelbase*.94*lateralForce/speedSq)+compliance,min(.055,correction)
end

function M.formationPace(surface,ego,session,lead)
  local target=session.speed
  if lead and lead.pos and lead.vel then
    local here=surface.project(ego.pos)
    local ahead=surface.project(lead.pos)
    if here and ahead then
      -- ego.pos is the front reference, while the map reports the lead car's center.
      local gap=(ahead.s-here.s)%surface.profile.lengthM
      if gap < 55 then
        local leadSpeed=dot(ahead.tangent,lead.vel)
        target=clamp(leadSpeed+(gap-11)*.45,0,target)
      end
    end
  end
  return {mode='formation',speedCap=target,formationLane=session.lane}
end

local function formationStep(surface,ego,dt,yawLeft,battle)
  local reference=surface.project(ego.pos)
  if not reference then return nil,'formation_projection' end
  local profile=surface.profile
  local calibration=profile.steeringCalibration
  local speed=ego.speed
  local look=clamp(7+speed*.34,10,21)
  local aim=surface.sampleAtStation(reference.s+look)
  local before=surface.sampleAtStation(reference.s-4)
  local after=surface.sampleAtStation(reference.s+4)
  local left=reference.left
  local longitudinal=vec3(after.center)-vec3(before.center)
  local tangent=longitudinal:normalized()
  local function laneAt(row)
    local clearance=(ego.width or 2.23)*.5+.35
    return clamp(battle.formationLane,min(0,row.roadLow+clearance),max(0,row.roadHigh-clearance))
  end
  local laneError=dot(left,ego.pos)-dot(left,reference.center)-laneAt(reference)
  if abs(laneError)>3 or tangent:dot(ego.dirVec)<.65 then
    return {steering=0,throttle=0,brake=.45,target=0,reason='formation_lost_lane',station=reference.s}
  end
  local aimPoint=vec3(aim.center)+vec3(aim.left)*laneAt(aim)
  local lever=calibration.frontReferenceToRearAxleM
  local aimForward=(vec3(aim.center)-vec3(after.center)):normalized()
  local displacement=aimPoint-lever*aimForward-(ego.pos-lever*ego.dirVec)
  local curvature=-2*displacement:dot(ego.rightVec)/max(4,displacement:dot(displacement))
  local lateralSpeed=dot(left,ego.vel)
  local angle=math.atan(calibration.wheelbaseM*curvature)
    -.035*(yawLeft-curvature*speed)-.40*math.atan(lateralSpeed/max(8,speed))
    -.24*math.atan(laneError/look)
  local steering=M.steeringInput(calibration.points,clamp(angle,-.24,.24))
  local steeringRate=battlePath.steeringRate(speed)
  M.steering=M.steering+clamp(steering-M.steering,-dt*steeringRate,dt*steeringRate)
  local target=battle.speedCap
  local speedError=target-speed
  local throttle=clamp(.12+.65*tangent.z+.15*speedError,0,.72)
  local brake=clamp((-speedError-.65)*.08,0,.35)
  if brake>0 then throttle=0 end
  return {steering=M.steering,throttle=throttle,brake=brake,target=target,
    reason='formation_pace',station=reference.s,offset=laneError}
end

function M.step(surface,ego,dt,yawLeft,condition,tires,actuator,riskWindows,baseRisk,brakeLeadWindows,lateralDampingWindows,yawDampingWindows,brakeReserveWindows,battle,driver)
  local profile=surface.profile
  local calibration=profile.steeringCalibration
  if not calibration or not calibration.points or #calibration.points<2 then return nil,'steering_calibration' end
  if battle and battle.formationLane then return formationStep(surface,ego,dt,yawLeft,battle) end
  if not profile.driveCalibration or #profile.driveCalibration.bins<2 then return nil,'drive_calibration' end
  local reference=surface.projectPreferred(ego.pos)
  if not reference then return nil,'road_projection' end

  local speed=ego.speed
  local forward=ego.dirVec:dot(ego.vel)
  local slip=math.atan2(ego.rightVec:dot(ego.vel),max(.1,forward))
  local offset=dot(reference.lateral,ego.pos)-dot(reference.lateral,reference.preferred)
  local alignment=dot(reference.tangent,ego.dirVec)
  if abs(offset)>4 or alignment<.35 or (speed>9 and abs(slip)>.52) then
    return {steering=0,throttle=0,brake=.65,target=0,reason='outside_tracking_envelope',station=reference.s}
  end

  local reserve=.90
  local path=battle and battle.path
  -- A single unloaded tire or brush with a kerb is a local observation.
  -- Keep it authoritative for the current pedal, and blend it into the
  -- future grip estimate as the condition persists.
  M.condition=M.condition or condition
  M.condition=M.condition+(condition-M.condition)*min(1,dt/.55)
  local measuredAero=tires.measuredAeroScale or 1
  local aeroResponse=measuredAero<M.aeroScale and .25 or .9
  M.aeroScale=M.aeroScale+(measuredAero-M.aeroScale)*min(1,dt/aeroResponse)
  -- Hold one physical horizon while the car advances within its first cell.
  -- A material grip change or map/repair change invalidates the entire solve.
  local plan=M.plan
  local progress=plan and (reference.s-plan.start)%profile.lengthM or math.huge
  if not plan or progress>=STEP_M or abs(M.condition-plan.condition)>.025 or abs(M.aeroScale-plan.aeroScale)>.04
    or plan.generation~=surface.generation or plan.riskWindows~=riskWindows
    or plan.brakeReserveWindows~=brakeReserveWindows or plan.path~=path or plan.driver~=driver then
    plan=M.buildPlan(surface,reference.s,speed,M.condition,reserve,riskWindows,brakeReserveWindows,path,nil,M.aeroScale,driver)
    M.plan=plan
    progress=(reference.s-plan.start)%profile.lengthM
  end
  local first,second=plan.rows[1],plan.rows[2]
  local t=clamp(progress/STEP_M,0,1)
  local currentV2=first.speedSq+(second.speedSq-first.speedSq)*t
  local target=sqrt(currentV2)
  local corner=plan.rows[first.limit]

  local currentRow=rowAt(surface,reference.s,condition,reserve,riskWindows,path,M.aeroScale)
  currentRow.measuredNormalLoad=tires.normalLoad
  if not tires.normalLoad or tires.normalLoad<.65*G then currentRow.gripReserve=reserve end
  local localAccel,surfaceLoad,lateralDemand,mu=surface.forceBudget(speed*speed,currentRow)
  local steeringGrip=mu*(reserve/currentRow.gripReserve)
  local steerLimit,edgeLimit=M.steeringAuthority(calibration.wheelbaseM,speed,max(1,steeringGrip*max(0,surfaceLoad)))

  -- The map line belongs to the vehicle's front reference. Convert its
  -- preview position to the rear axle before applying pure pursuit.
  local lookahead=clamp(7+speed*.30,8,26)
  local aim=path and battlePath.sample(surface,path,reference.s+lookahead) or surface.sampleAtStation(reference.s+lookahead)
  local referenceCurvature=path and currentRow.kL or reference.kL
  local curvatureScale=max(abs(referenceCurvature),abs(aim.kL))
  local curveLookahead=clamp(.35/max(.01,curvatureScale),6,lookahead)
  if curveLookahead<lookahead then
    lookahead=curveLookahead
    aim=path and battlePath.sample(surface,path,reference.s+lookahead) or surface.sampleAtStation(reference.s+lookahead)
  end
  local lever=calibration.frontReferenceToRearAxleM
  local bodyDirection=surface.frontBodyFrame(aim.tangent,aim.up,aim.kL,lever)
  local lineOffset=path and battlePath.offsetAt(path,battlePath.advance(path,reference.s)) or (battle and battle.offsetM or 0)
  local aimX,aimY,aimZ=aim.preferred[1],aim.preferred[2],aim.preferred[3]
  local holdingTrafficLane=battle and battle.trafficLine=='hold_lane'
  if not path and lineOffset~=0 then
    local lateral=holdingTrafficLane and aim.lateral or reference.lateral
    aimX=aimX+lateral[1]*lineOffset
    aimY=aimY+lateral[2]*lineOffset
    aimZ=aimZ+lateral[3]*lineOffset
  end
  local dx=aimX-lever*bodyDirection[1]-(ego.pos.x-lever*ego.dirVec.x)
  local dy=aimY-lever*bodyDirection[2]-(ego.pos.y-lever*ego.dirVec.y)
  local dz=aimZ-lever*bodyDirection[3]-(ego.pos.z-lever*ego.dirVec.z)
  local targetLeft=-(dx*ego.rightVec.x+dy*ego.rightVec.y+dz*ego.rightVec.z)
  local curvature=2*targetLeft/max(4,dx*dx+dy*dy+dz*dz)
  local lateralSpeed=dot(reference.lateral,ego.gt3FrontVelocity or ego.vel)
  local plannedLateralSpeed=path and dot(reference.lateral,currentRow.tangent)*speed or 0
  local body=(path or holdingTrafficLane) and ego.width and ego.length
    and {halfWidth=ego.width*.5,halfLength=ego.length*.5,direction=ego.dirVec} or nil
  local margin,projectedMargin,edgeSide,edgeDeficit=M.previewCorridor(surface,reference,offset,lateralSpeed,speed,nil,body)
  local roadBodyMargin
  if battle and reference.roadHigh and reference.roadLow then
    local front=dot(reference.left,ego.pos)-dot(reference.left,reference.center)
    local rear=front-dot(reference.left,ego.dirVec)*ego.length
    local halfWidth=ego.width*.5*abs(dot(reference.left,ego.rightVec))
    roadBodyMargin=min(reference.roadHigh-max(front,rear),min(front,rear)-reference.roadLow)-halfWidth
  end
  local edgeTarget=-edgeSide*edgeLimit*clamp(-edgeDeficit/.8,0,1)
  M.edgeCorrection=M.edgeCorrection+(edgeTarget-M.edgeCorrection)*min(1,dt/.16)
  local referenceYaw=referenceCurvature*speed
  local responseIndex=1+math.ceil((progress+speed*.10)/STEP_M)
  local upcomingYaw=plan.rows[responseIndex].kL*speed
  local excessYaw=yawLeft-clamp(yawLeft,min(referenceYaw,upcomingYaw),max(referenceYaw,upcomingYaw))
  local transientYawDamping=0
  local yawDampingExtra=0
  if speed>=25 and (abs(slip)<.025 or excessYaw*slip>0) then
    transientYawDamping=.12*excessYaw*clamp((abs(excessYaw)-.18)/.25,0,1)
    local gain=taperedWindowDelta(yawDampingWindows,reference.s,.12)
    if gain>0 and tires.normalLoad then
      -- Attenuate excess rotation before slip recovery takes over.
      yawDampingExtra=gain*excessYaw*clamp((abs(excessYaw)-.10)/.20,0,1)
        *clamp((surfaceLoad-.60*G)/(.40*G),0,1)*clamp((.10-abs(slip))/.06,0,1)
    end
  end
  local lateralDampingExtra=taperedWindowDelta(lateralDampingWindows,reference.s,.45)
  if lateralDampingExtra>0 then
    -- Arrest outward drift while there is still room to recover. Preserve
    -- the normal steering response while centered or already moving inward.
    lateralDampingExtra=lateralDampingExtra*clamp((speed-30)/10,0,1)
      *clamp((.80-edgeDeficit)/.80,0,1)*clamp((edgeSide*lateralSpeed-.4)/1.4,0,1)
  end
  local angle=math.atan(calibration.wheelbaseM*curvature)
    -.055*(yawLeft-referenceYaw)-transientYawDamping-yawDampingExtra
    -(.68+lateralDampingExtra)*math.atan((lateralSpeed-plannedLateralSpeed)/max(8,speed))
    -.45*math.atan((offset-lineOffset)/max(8,lookahead))+M.edgeCorrection
  local slideWeight=clamp((abs(slip)-.08)/.19,0,1)
  angle=angle+(-slip-angle)*slideWeight
  steerLimit=steerLimit+min(.035,abs(slip)*.20)*slideWeight
  local steering=M.steeringInput(calibration.points,clamp(angle,-steerLimit,steerLimit))
  local steeringRate=battlePath.steeringRate(speed)
  M.steering=M.steering+clamp(steering-M.steering,-dt*steeringRate,dt*steeringRate)

  local grade=G*reference.tangent[3]
  -- Matched wake captures showed no drag reduction after correcting for
  -- speed. Keep the same resistance forecast at every following gap.
  local drag=.20+.00050*speed*speed
  local paceScale=1+(battle and battle.paceBias or 0)
  local drive=max(.4,engineAcceleration(profile,speed)*paceScale+drag)
  local availableDrive=min(localAccel*.90,drive)
  -- Once pressure is established, the pedal no longer needs the full
  -- application lead. Track the envelope closer to the car during release.
  local pressureWeight=0
  if edgeDeficit>=0 and abs(slip)<.055 and surfaceLoad>=G and abs(corner.kN)<.0016 then
    pressureWeight=clamp((M.brake-.12)/.18,0,1)
  end
  local distanceToLimit=(first.limit-1)*STEP_M-progress
  local shorterLead=taperedWindowDelta(brakeLeadWindows,reference.s,.045)
  local appliedLead=0
  if shorterLead>0 and not currentRow.junction and not corner.junction and tires.normalLoad then
    -- Trim the application lead on loaded approaches with room to recover.
    -- Fade it back in before the car exhausts its speed or tracking margin.
    local confidence=clamp(min((edgeDeficit-.03)/.22,(surfaceLoad-.95*G)/(.22*G),
      (.06-abs(slip))/.025,(5.5-abs(lateralDemand))/2,
      (distanceToLimit-max(20,speed*.34))/15,
      (min(reference.kN,corner.kN)+.0017)/.0012,(.35-(speed-target))/.35),0,1)
    appliedLead=shorterLead*(1-pressureWeight)*confidence
  end
  local extraPreview=driver and driver.brakePreviewSeconds and distanceToLimit>0 and corner.ceiling<speed-2
    and driver.brakePreviewSeconds or 0
  local previewDistance=clamp(speed*(.17-.045*pressureWeight-appliedLead+extraPreview),4-pressureWeight,14)
  local lookIndex=1+(progress+previewDistance)/STEP_M
  local index=math.floor(lookIndex)
  local weight=lookIndex-index
  local previewV2=plan.rows[index].speedSq*(1-weight)+plan.rows[index+1].speedSq*weight
  local clearAirPreviewV2=previewV2
  local passPreviewDistance
  if battle and battle.followingVehicleId and not path then
    local minimumPace=max(speed,battle.followingLeadSpeedMps or speed)+.2
    passPreviewDistance=(#plan.rows-1)*STEP_M-progress
    for i=2,#plan.rows do
      if plan.rows[i].speedSq<minimumPace^2 then
        passPreviewDistance=max(0,(i-1)*STEP_M-progress)
        break
      end
    end
  end
  local battleSpeedCap=battle and battle.speedCap
  local collisionDemand=battle and battle.brakeDemandMps2 or 0
  if battle and battle.trafficLine and not path and speed>=30 then
    if collisionDemand>0 then
      M.trafficRecovery=.65
    else
      M.trafficRecovery=max(0,M.trafficRecovery-dt)
    end
  else
    M.trafficRecovery=0
  end
  local pedalDistance=previewDistance
  local trafficCapBinding=battleSpeedCap~=nil and battleSpeedCap*battleSpeedCap<previewV2
  if trafficCapBinding then
    previewV2=battleSpeedCap*battleSpeedCap
    if battleSpeedCap<4 and speed<5 then
      pedalDistance=clamp(speed*.45,.5,2)
    elseif collisionDemand==0 and battleSpeedCap<speed then
      -- Use a smooth following horizon for battle speed caps so small speed
      -- ripples coast instead of triggering jerky 0.17s-horizon brake pulses.
      pedalDistance=max(pedalDistance,clamp(speed*.65,6,28))
    end
  end
  local descent=(previewV2-currentV2)/(2*previewDistance)
  -- Avoid starting a new brake application for a sub-km/h preview error
  -- while tracking is settled and there is still time before the speed limit.
  local coastToleranceMps
  if M.brake<=.015 and slideWeight==0 and edgeDeficit>=0 and surfaceLoad>=.90*G
    and corner.kN>=-.001 and distanceToLimit>=max(2*STEP_M,speed*.35) then
    coastToleranceMps=(battleSpeedCap~=nil and collisionDemand==0) and .45 or .15
  end
  local clearAirPace=sqrt(min(currentV2,clearAirPreviewV2))
  local throttle,demand=M.longitudinalDecision(speed*speed,previewV2,pedalDistance,availableDrive,grade+drag,coastToleranceMps)
  -- Use available exit grip as soon as brake pressure is released. Keep
  -- braking on the longer preview, but spend positive speed headroom over
  -- a shorter interval so the car builds speed before the next brake zone.
  if demand==0 and M.brake<=.015 and battleSpeedCap==nil and speed>=10
    and slideWeight==0 and projectedMargin>=.15 and surfaceLoad>=.90*G
    and (not tires.normalLoad or tires.normalLoad>=.90*G)
    and distanceToLimit>=max(2*STEP_M,speed*.35) and previewV2>speed*speed then
    local powerDistance=min(pedalDistance,max(1,speed*.06))
    local exitThrottle=M.longitudinalDecision(speed*speed,previewV2,powerDistance,availableDrive,grade+drag)
    throttle=max(throttle,exitThrottle)
  end
  throttle=throttle*availableDrive/drive
  local exitProfileActive=driver and driver.exitThrottle and demand==0 and M.brake<=.015 and speed>=15
    and abs(reference.kL)>=.002 and abs(lateralDemand)>=3 and abs(yawLeft)<=abs(referenceYaw)+.12
    and abs(plan.rows[index+1].kL)<abs(reference.kL)*.93
  if exitProfileActive then throttle=min(throttle,driver.exitThrottle) end
  if collisionDemand>0 then throttle=0;demand=max(demand,collisionDemand) end
  local stopHold=battleSpeedCap==0 and speed<2.5
  if battleSpeedCap==0 then throttle=0 end
  local request=0
  if demand>0 then
    local budget=localAccel*.82
    request=(actuator and actuator(demand,budget)) or min(1,demand/max(2,budget))
  end
  if tires.driveSlip then throttle=throttle*(1-.94*clamp((tires.driveSlip-.09)/.12,0,1)) end
  if tires.drivenLoaded<2 or surfaceLoad<.45*G then throttle=min(throttle,.18) end
  throttle=throttle*(1-clamp((abs(slip)-.08)/.20,0,1))
  local trafficRecoveryLimit
  if M.trafficRecovery>0 then
    -- A new traffic snapshot can clear an emergency demand while the car
    -- is still rotating. Coast until the tyres have settled before adding
    -- power again. The speed envelope and brake authority still apply.
    trafficRecoveryLimit=1-clamp((abs(slip)-.030)/.035,0,1)
    throttle=min(throttle,trafficRecoveryLimit)
  end
  if battle and battle.followingVehicleId and not path and speed>=30
    and corner.ceiling<speed-4 and distanceToLimit<speed*1.8 then
    -- A change in the following cap can call for power between brake pulses.
    -- Hold that power back if the car is still sliding toward a tighter turn.
    throttle=throttle*(1-clamp((abs(slip)-.035)/.035,0,1))
  end
  local recoveringMargin,edgeBrake=nil,0
  if edgeDeficit<0 and speed>10 then
    -- Use both forecasts. Steering responds to the uncorrected drift
    -- immediately. Pedals use the margin after a bounded correction
    -- that spends only spare lateral force.
    local correction=min(4,max(0,steeringGrip*surfaceLoad-abs(lateralDemand))*.35)
    local _,_,_,_,recovered=M.previewCorridor(surface,reference,offset,lateralSpeed,speed,correction,body)
    recoveringMargin=recovered
    if recoveringMargin<.15 then
      throttle=min(throttle,clamp((recoveringMargin+.25)/.40,0,1))
    end
    edgeBrake=.28*clamp((-.20-recoveringMargin)/.65,0,1)
    request=max(request,edgeBrake)
    -- During an outward slide, braking competes for the same grip needed
    -- to steer back. Release pressure while the corrected path still runs
    -- out of road, then return it as the car comes back into line.
    local outwardDrift=clamp((edgeSide*lateralSpeed-.8)/2.2,0,1)
    local slideRisk=clamp((abs(slip)-.055)/.07,0,1)
    local marginRisk=clamp(-recoveringMargin/.8,0,1)
    request=request*(1-.75*min(outwardDrift,slideRisk,marginRisk))
  end
  -- When slide catch owns steering, release longitudinal force progressively
  -- so the front axle can take a set. The tyre ABS remains in command.
  local measuredSupport=tires.normalLoad and clamp(tires.normalLoad/(.90*G),.18,1) or 1
  if stopHold then request=max(request,.45) end
  request=min(request,1-.62*slideWeight,measuredSupport)
  M.brake=M.brake+clamp(request-M.brake,-dt*9,dt*14)
  if M.brake>.015 then throttle=0 end
  return {steering=M.steering,throttle=throttle,brake=M.brake,target=battleSpeedCap and min(target,battleSpeedCap) or target,
    trafficRecoveryThrottleLimit=trafficRecoveryLimit,
    trafficBrakeSource=battle and battle.trafficLine and
      (collisionDemand>0 and 'emergency' or (trafficCapBinding and request>.02 and battle.trafficPaceSource)) or nil,
    reason=stopHold and 'battle_stop_hold' or (collisionDemand>0 and 'battle_collision_brake'
      or (request>.02 and 'trajectory_brake' or (throttle>.02 and 'trajectory_drive' or 'trajectory_coast'))),
    station=reference.s,offset=offset,targetStation=corner.station,targetCeiling=corner.ceiling,
    scheduledDecel=max(0,-descent),lateralCurvature=reference.kL,normalLoad=surfaceLoad,
    lateralVelocity=lateralSpeed,plannedLateralVelocityMps=path and plannedLateralSpeed or nil,
    edgeMargin=path and corridorAt(reference,offset) or margin,roadBodyMarginM=roadBodyMargin,
    roadPathEdgeMarginM=path and margin or nil,
    projectedEdgeMargin=projectedMargin,edgeDeficit=edgeDeficit,gripCondition=M.condition,
    reachableSpeed=sqrt(plan.rows[index].reachableSq),slideWeight=slideWeight,observedNormalLoad=tires.normalLoad,steeringLimit=steerLimit,edgeSteering=M.edgeCorrection,
    recoveringEdgeMargin=recoveringMargin,edgeBrake=edgeBrake,speedBrakeDemandMps2=demand,
    brakePreviewDistanceM=previewDistance,brakeLeadReductionSeconds=appliedLead,transientYawDamping=transientYawDamping,
    plannedBrakeReserveReduction=first.brakeReserveReduction+(second.brakeReserveReduction-first.brakeReserveReduction)*t,
    lateralDampingExtra=lateralDampingExtra,yawDampingExtra=yawDampingExtra,
    battleSpeedCap=battleSpeedCap,lineOffsetM=lineOffset,usableBrakingMps2=localAccel*.82,
    usableDriveMps2=battle and availableDrive or nil,clearAirPaceMps=battle and clearAirPace or nil,
    passPreviewDistanceM=passPreviewDistance,
    coastResistanceMps2=battle and drag or nil,aeroPreviewScale=M.aeroScale,
    driverBrakePreviewExtraSeconds=driver and extraPreview or nil,
    driverExitThrottleCap=exitProfileActive and driver.exitThrottle or nil,
    driverFastCornerGrip=first.driverFastCornerGrip,
    soloRiskBase=baseRisk,soloRisk=baseRisk and baseRisk+(currentRow.gripReserve-reserve)/RISK_TO_RESERVE,
    soloRiskRequested=baseRisk and baseRisk+currentRow.riskDelta,
    requestedRiskDelta=currentRow.riskDelta,gripReserve=currentRow.gripReserve,limitingGripReserve=corner.gripReserve}
end
return M
