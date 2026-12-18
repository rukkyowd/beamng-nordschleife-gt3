local M={}
-- Bumped when the pedal/steering contract changes so a driven run can prove
-- the vehicle VM loaded this file and not a cached copy.
M.revision='2026-12-17-pace-09'
M.attackRevision=M.revision..'-attack'
local battlePath=require('gt3/raceSoloBattlePath')
local abs,min,max,sqrt=math.abs,math.min,math.max,math.sqrt
local G=9.80665
local STEP_M=5
local LIFT_DECEL=2.5
local LIFT_SPEED_ERROR=2
local LIFT_CONDITION=.88
local BRAKING_CONDITION=.93
local MAX_BRAKE_ENTRY_MARGIN=.01
local LINE_SCAN_STEP=25
local LINE_MIN_EXIT_GAIN=.12
local RISK_TO_RESERVE=.30
local MAX_RISK_RESERVE=.99
-- A battle speed cap that appears for one or two ticks and disappears again
-- pumped the pedals brake/throttle/brake at 180-270 km/h in a train. Drops
-- apply at once; a released cap is held this long before the plan target returns.
local BATTLE_CAP_HOLD=.9
-- Body slip past roughly eight degrees means the car is rotating, not slowing.
-- The first reference attempt held 0.66 brake through a -10.5 degree slide at
-- 182 km/h, added 17,188 engine damage and left the road 8.5 m off its line.
-- From the start of this band the pedal may only bleed, and by the top of it
-- the pressure is released; the tyres get the force back as the slide unwinds.
local SLIP_BLEED_START=.14
local SLIP_BLEED_FULL=.185
-- The edge response arms on the forecast body margin, not on the deficit that
-- only turns negative once 0.65 m of body margin is already spent, so the
-- throttle easing and the brake release start while the car is drifting rather
-- than after it is outside. Arming adds no pedal: this line legitimately runs at
-- 0-0.4 m of body margin (median 0.41 m over a recorded lap), so a brake tagged
-- to the margin in hand fired on 700-1,000 of 2,943 clean samples and slowed a
-- car that was not in trouble. The pedal still starts only where the bounded
-- correction can no longer recover the margin.
local EDGE_ARM_MARGIN=.95
-- Nordschleife stations where driven traces lost control. Leave the existing
-- ceiling and the braking lead into these bends in place.
local cornerPaceKeepouts={
  {5213.5938,5568.5938}, {6363.5938,6638.5938}, -- Hatzenbach and the subsequent field excursions
  {15463.5938,15808.5938}, {17573.5938,17788.5938}, -- Karussell approach and banked exit
  {20443.5938,20963.5938}, -- Pflanzgarten
}
-- A committed line must be back on the reference before the brake approach.
-- The first driven offset diverged on the Karussell approach, ahead of the banked bend.
local paceLineKeepouts={{17118.5938,17853.5938},{5193.5938,5583.5938},{20393.5938,20993.5938}}
-- Countersteer a sliding car is allowed, in radians: roughly the slip angle it
-- is correcting, never more than lock. Not a pace limit, the car keeps its speed.
M.countersteerLock=.34
M.countersteerGain=1.6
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
  M.entryBrakeTime=0
  M.battleCapValue=nil
  M.battleCapHold=nil
  M.paceLine=nil
  M.paceLineScan=nil
  M.paceLineGeneration=nil
  M.paceLineTracking=nil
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

-- The corner-pace extra fades to nothing inside the bends where a driven car
-- has already lost control, so those corners keep their un-boosted ceiling
-- while the rest of the lap keeps the gain. 1 outside a keepout, 0 inside.
local function cornerPaceMargin(station)
  local margin=1
  for _,bounds in ipairs(cornerPaceKeepouts) do
    local distance=max(bounds[1]-station,station-bounds[2],0)
    margin=min(margin,distance/45)
  end
  return margin
end

-- Integrate the tyre's available longitudinal force on the same path that
-- supplies curvature and heading to the steering controller.
local function rowAt(surface,station,condition,reserve,riskWindows,path,aeroScale)
  local row,lineOffset
  if path then row,lineOffset=battlePath.sample(surface,path,station) end
  row=row or surface.sampleAtStation(station)
  local offset=preferredOffset(row)
  local clearance=min(row.high-offset,offset-row.low)
  if path and path.paceLine and lineOffset and lineOffset~=0 then
    -- The survey's road edges and screened kerbs bound the offset. Do not
    -- use the narrower corridor compiled for the fixed preferred line.
    local halfWidth=surface.profile.vehicle.widthM*.5
    local roadClearance=min(row.roadHigh+(path.exitKerbs and row.exitKerbLeftM or 0)-offset,
      offset-row.roadLow+(path.exitKerbs and row.exitKerbRightM or 0))-halfWidth
    clearance=min(roadClearance,row.paceBaseClearance)
  end
  local paceConfidence=not row.junction and clamp(min((condition-.73)/.20,
    (clearance-.12)/.38,(row.kN+.0035)/.0025),0,1) or 0
  -- The higher setting buys speed in fast bends. Fade the extra grip
  -- request at tight radii where the live car lost exit speed to slide.
  local highGripPace=clamp((.016-abs(row.kL))/.006,0,1)
  local extraGrip=(max(0,min(reserve,.97)-.90)+max(0,reserve-.97)*highGripPace)*paceConfidence
    *cornerPaceMargin(row.s)
  local baseReserve=min(reserve,.90)+extraGrip
  local riskDelta,riskWeight=taperedWindowDelta(riskWindows,row.s,.80)
  local supported=riskDelta>0 and not row.junction and clamp(min((row.kN+.0022)/.0015,
    (clearance-.10)/.40,(condition-.74)/.15),0,1) or 0
  local extraReserve=min(RISK_TO_RESERVE*riskDelta,max(0,MAX_RISK_RESERVE-baseReserve)*riskWeight)
  local gripReserve=baseReserve+extraReserve*supported
  -- The risk windows are crash sites, not extra-grip grants. The old ceiling
  -- could not lower a plan that already spent 1.04 of the measured grip, so
  -- the fastest zones ignored the warning completely. Blend down toward the
  -- risk ceiling inside each window; away from it the calibrated pace stands.
  if riskDelta>0 and riskWeight>0 then
    local riskCap=max(.80,MAX_RISK_RESERVE-RISK_TO_RESERVE*riskDelta)
    gripReserve=min(gripReserve,baseReserve+(riskCap-baseReserve)*riskWeight)
  end
  -- At the downhill compression before the 10844 m run-off, the
  -- suspension load peaks just as the remaining pavement disappears.
  -- Spend less of that short vertical impulse while turning downhill.
  local compressionDiscount=0
  if row.s>10765 and row.s<10840 then
    compressionDiscount=clamp(min((row.s-10765)/25,(10840-row.s)/25,
      (-row.tangent[3]-.06)/.025,(abs(row.kL)-.005)/.003,(.65-clearance)/.45),0,1)
  end
  return {kL=row.kL,kN=row.kN,up=row.up,lateral=row.lateral,tangent=row.tangent,
    junction=row.junction,station=row.s,conditionScale=condition,frictionMult=1,pathDistanceScale=row.pathDistanceScale,
    gripReserve=gripReserve,baseReserve=baseReserve,riskDelta=riskDelta,riskWeight=riskWeight,pavedClearance=clearance,
    attackPace=clamp(extraGrip/.07,0,1),
    qualifyingPace=clamp((extraGrip-.07)/.07,0,1),
    -- A short compression peak isn't sustained tire support. Budget only
    -- up to .25 g for the approach, with full calibrated aero.
    maximumCompression=(.25-.12*compressionDiscount)*G,aeroScale=aeroScale}
end

local function cornerPace(previous,row,following)
  if previous.junction or row.junction or following.junction then return .96,1 end
  local curvature=abs(row.kL)
  local vertical=max(abs(previous.kN),abs(row.kN),abs(following.kN))
  local clearance=min(previous.pavedClearance,row.pavedClearance,following.pavedClearance)
  local change=max(abs(previous.kL-row.kL),abs(following.kL-row.kL))/max(.003,curvature)
  local extraPace=min(previous.qualifyingPace,row.qualifyingPace,following.qualifyingPace)
  local speedScale=.96+.020*min(previous.attackPace,row.attackPace,following.attackPace)+.010*extraPace
  if curvature>=.003 and curvature<=.014 and vertical<=.0016 and clearance>=.55 then
    speedScale=speedScale+.025*clamp((.4-change)/.25,0,1)
  end
  -- Spend part of the lateral reserve where the surveyed line has room
  -- and the curvature and vertical load stay consistent across samples.
  local confidence=clamp(min((.002-vertical)/.0015,(clearance-.20)/.40,
    (.75-change)/.45,(row.conditionScale-.80)/.12),0,1)
  local paceGate=min(cornerPaceMargin(previous.station),cornerPaceMargin(row.station),
    cornerPaceMargin(following.station))
  if curvature>=.003 and curvature<=.014 then
    speedScale=speedScale+.010*confidence*paceGate
  end
  local lateralGripScale=1+.06*confidence
  if row.riskDelta>0 then lateralGripScale=min(lateralGripScale,max(1,MAX_RISK_RESERVE/row.gripReserve)) end
  -- A short change in grade used to switch off the whole straight allowance.
  -- Taper it with curvature and crest severity. The force solve still sees
  -- every crest, and downforce stays capped at its calibrated speed.
  local straight=clamp(min((clearance-.40)/.20,(.0018-vertical)/.0006,
    (.002-max(abs(previous.kL),curvature,abs(following.kL)))/.0008),0,1)
  if row.riskDelta>0 or paceGate<1 or row.brakeReserveReduction>0 then
    straight=clearance>=.60 and vertical<.0008
      and max(abs(previous.kL),curvature,abs(following.kL))<.0012 and 1 or 0
  end
  return min(.995+.005*extraPace,speedScale),lateralGripScale,1+.06*extraPace*straight
end

local function paceLineRestricted(station)
  if cornerPaceMargin(station)<1 then return true end
  for _,bounds in ipairs(paceLineKeepouts) do
    if station>=bounds[1] and station<=bounds[2] then return true end
  end
  return false
end

local function brakeEntryGeometry(previous,row,following)
  local banking=row.lateral[3]
  return not (previous.junction or row.junction or following.junction)
    and min(previous.pavedClearance,row.pavedClearance,following.pavedClearance)>=.35
    and max(abs(previous.kL-row.kL),abs(following.kL-row.kL))<=.0015
    and min(previous.kN,row.kN,following.kN)>=-.001
    and max(previous.kN,row.kN,following.kN)<=.0016
    and max(abs(previous.kN-row.kN),abs(following.kN-row.kN))<=.0006
    and max(abs(previous.lateral[3]),abs(banking),abs(following.lateral[3]))<=.20
    and max(abs(previous.lateral[3]-banking),abs(following.lateral[3]-banking))<=.035
    and min(cornerPaceMargin(previous.station),cornerPaceMargin(row.station),cornerPaceMargin(following.station))>=1
    and row.riskDelta==0 and row.brakeReserveReduction==0
end

local function speedCeiling(surface,row,speedScale,lateralGripScale,straightSpeedScale)
  local function feasible(speed)
    local _,normal,lateral,mu=surface.forceBudget(speed*speed,row)
    return normal>=surface.profile.minimumNormalLoadG*G and abs(lateral)<=mu*normal*lateralGripScale
  end
  -- In clear, supported straights let the powertrain run past the surveyed
  -- speed target. The force model still caps its aero estimate at calibration.
  local high=surface.profile.calibratedMaxSpeedMps*(straightSpeedScale or 1)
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
    reserve=reserve+(.10+.025*row.attackPace)*confidence
    if row.attackBraking then
      -- Add up to .08 to the base reserve, retaining the existing brake
      -- reserve windows and bounded force on weak or combined-load rows.
      local extraConfidence=confidence*row.attackBraking
      reserve=min(1,reserve+.08*extraConfidence)
      local force=longitudinal*(reserve-row.brakeReserveReduction)
      return max(0,min(16,force)+extraConfidence*max(0,force-16)+G*row.tangent[3])
    end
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

function M.buildPlan(surface,station,speed,condition,reserve,riskWindows,brakeReserveWindows,path,driveAuthority,aeroScale,driver,paceProfile,attackSupport,cornerSupport)
  local start=math.floor(station/STEP_M)*STEP_M
  local count=math.ceil(max(230,speed*1.5+speed*speed/14)/STEP_M)+1
  local plan={start=start,rows={},condition=condition,generation=surface.generation,
    riskWindows=riskWindows,brakeReserveWindows=brakeReserveWindows,path=path,aeroScale=aeroScale or 1,driver=driver,
    reserve=reserve}
  for i=1,count do
    local row=rowAt(surface,start+(i-1)*STEP_M,condition,reserve,riskWindows,path,aeroScale)
    -- Schedule less of the available longitudinal force through a brake
    -- transition. The live actuator and the lateral ceiling keep their authority.
    row.brakeReserveReduction=taperedWindowDelta(brakeReserveWindows,row.station,.12)
    plan.rows[i]=row
  end
  local beforeStart=rowAt(surface,start-STEP_M,condition,reserve,riskWindows,path,aeroScale)
  local afterEnd=rowAt(surface,start+count*STEP_M,condition,reserve,riskWindows,path,aeroScale)
  local attackGeometry=paceProfile=='attack' and (not path or path.paceLine)
  local raceCorner=cornerSupport and not path and reserve>.97 and condition>=BRAKING_CONDITION
  local brakeSupport=attackGeometry and condition>=BRAKING_CONDITION and (attackSupport==true and 1 or attackSupport)
  local firstRestrictedRow
  for i=1,count do
    local row=plan.rows[i]
    local previous,following=plan.rows[i-1] or beforeStart,plan.rows[i+1] or afterEnd
    local cornerWeight=0
    if raceCorner or (attackGeometry and (condition>=LIFT_CONDITION or cornerSupport)) then
      -- Adjacent samples must agree before spending the extra force.
      local clearance=min(previous.pavedClearance,row.pavedClearance,following.pavedClearance)
      local vertical=max(abs(previous.kN),abs(row.kN),abs(following.kN))
      local change=max(abs(previous.kL-row.kL),abs(following.kL-row.kL))
      local joined=not (previous.junction or row.junction or following.junction)
        and clearance>=.55 and vertical<=.0016 and change<=.0015
        and row.brakeReserveReduction==0
      if attackGeometry and condition>=LIFT_CONDITION then
        row.attackApproach=joined
        if joined then
          row.attackBraking=brakeSupport or nil
        else
          firstRestrictedRow=firstRestrictedRow or i
        end
      end
      if cornerSupport and joined and abs(row.kL)>=.0035 and abs(row.kL)<=(attackGeometry and .014 or .026) then
        cornerWeight=clamp(min((.0016-vertical)/.0007,(.0015-change)/.0007,
          cornerPaceMargin(row.station)),0,1)
      end
    end
    local speedScale,lateralGripScale,straightSpeedScale=cornerPace(previous,row,following)
    if driver and driver.fastCornerGrip and abs(row.kL)>=.002 and abs(row.kL)<=.007
      and abs(row.kN)<.002 and not row.junction then
      lateralGripScale=lateralGripScale*driver.fastCornerGrip
      row.driverFastCornerGrip=driver.fastCornerGrip
    end
    -- Only spend verified spare grip. In tight corners preserve the
    -- calibrated force ceiling, even when both margins could be reduced.
    if raceCorner and not attackGeometry and cornerWeight>0 and previous.riskDelta==0
      and following.riskDelta==0 and brakeEntryGeometry(previous,row,following) then
      speedScale=speedScale+min(.012,1-speedScale)*cornerWeight
    elseif not attackGeometry then
      cornerWeight=0
    end
    if cornerWeight>0 and row.riskDelta==0 and row.gripReserve*lateralGripScale<.99 then
      -- The installed P10 grip and calibrated aero already contain a margin.
      -- Recover part of the extra discount, within 99% of that force budget.
      row.cornerGripBonus=min(.06*cornerWeight,.99/lateralGripScale-row.gripReserve)
      row.gripReserve=row.gripReserve+row.cornerGripBonus
      speedScale=speedScale+max(0,.995-speedScale)*cornerWeight
    end
    local pathStation=path and path.gripLimited and battlePath.advance(path,row.station)
    local maneuver=pathStation and pathStation>=0 and (path.paceLine and pathStation<=path.transition
      or not path.paceLine and pathStation<=path.transition+max(30,speed*1.4))
    if maneuver then
      local laneChangeLoad=battlePath.laneChangeLoad(path,pathStation)
      if path.paceLine then
        maneuver=laneChangeLoad>0
        lateralGripScale=lateralGripScale*(1-.07*laneChangeLoad)
      else
        lateralGripScale=lateralGripScale-(lateralGripScale-.84)*laneChangeLoad
      end
    end
    row.ceiling=speedCeiling(surface,row,speedScale,lateralGripScale,not maneuver and straightSpeedScale or nil)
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
      -- A dry, settled car can use some of the aero-supported braking
      -- above the basic 16 m/s² schedule. Require a clear approach all the
      -- way to a supported bend. A single weak row ends the allowance.
      if raceCorner and not attackGeometry then
        local turn=plan.rows[b.limit]
        if (b.limit==i+1 or b.attackBraking) and abs(turn.kL)>=.0035 and abs(turn.kL)<=.018
          and turn.riskDelta==0 and turn.brakeReserveReduction==0 and turn.pavedClearance>=.55
          and cornerPaceMargin(turn.station)>=1 and turn.kN>=-.001 and turn.kN<=.0016
          and b.riskDelta==0 and b.brakeReserveReduction==0
          and brakeEntryGeometry(plan.rows[i-1] or beforeStart,a,b) then
          a.attackBraking=.25
        end
      end
      local lo=b.speedSq
      local exitDecel=braking(surface,b.speedSq,b)
      -- Spend part of the stronger entry braking before the tires pick up
      -- the next row's cornering load. Keep the lower-end solve on crests,
      -- junctions, and unverified or changing-grip surfaces.
      local entryBlend=.55*min(a.qualifyingPace,b.qualifyingPace)
      if a.attackBraking and b.attackBraking then
        entryBlend=(.55+.30*min(a.attackBraking,b.attackBraking))*min(a.qualifyingPace,b.qualifyingPace)
      end
      local upperDecel=exitDecel
      if entryBlend>0 then
        upperDecel=exitDecel+entryBlend*max(0,braking(surface,lo,a)-exitDecel)
      end
      local hi=min(a.speedSq,lo+2*STEP_M*upperDecel)
      for _=1,10 do
        local trial=(lo+hi)*.5
        local entryDecel=braking(surface,trial,a)
        local reachable=b.speedSq+2*STEP_M*(min(exitDecel,entryDecel)+entryBlend*max(0,entryDecel-exitDecel))
        if trial<=reachable then lo=trial else hi=trial end
      end
      if lo<a.speedSq-.05 then a.limit=b.limit end
      a.speedSq=lo
    end
  end
  plan.rows[1].reachableSq=min(speed*speed,plan.rows[1].speedSq)
  plan.firstRestrictedRow=firstRestrictedRow
  for i=1,count-1 do
    local a,b=plan.rows[i],plan.rows[i+1]
    local longitudinal=surface.forceBudget(a.reachableSq,a)
    local drive=min(longitudinal,engineAcceleration(surface.profile,sqrt(a.reachableSq))*(driveAuthority or 1))
    b.reachableSq=min(b.speedSq,max(0,a.reachableSq+2*STEP_M*(drive-G*a.tangent[3])))
  end
  return plan
end

function M.compareAtStation(surface,station,distance,speed,condition,path,following,driveAuthority,aeroScale,driver,gripReserve,paceProfile,attackSupport)
  local plan=M.buildPlan(surface,station,speed,condition,gripReserve or .90,nil,nil,path,driveAuthority,aeroScale,driver,paceProfile,attackSupport)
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

function M.passEntrySpeed(surface,station,speed,condition,path,riskWindows,brakeReserveWindows,aeroScale,driver,gripReserve,paceProfile,attackSupport)
  local plan=M.buildPlan(surface,station,speed,condition,gripReserve or .90,riskWindows,brakeReserveWindows,path,nil,aeroScale,driver,paceProfile,attackSupport)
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

local function paceLineCorner(surface,station)
  local apex,curve
  for distance=60,125,5 do
    local a=surface.sampleAtStation(station+distance-5)
    local b=surface.sampleAtStation(station+distance)
    local c=surface.sampleAtStation(station+distance+5)
    local average=(a.kL+2*b.kL+c.kL)*.25
    if abs(average)>.006 and (not curve or abs(average)>abs(curve)) then apex,curve=distance,average end
    if apex and average*curve<=0 then break end
  end
  if not apex then return nil end
  local entry,exit=max(45,apex-20),apex+20
  local roomLeft,roomRight=math.huge,math.huge
  for distance=entry,exit,5 do
    local row=surface.sampleAtStation(station+distance)
    if not row.roadLow or not row.roadHigh or row.junction or paceLineRestricted(row.s) then return nil end
    local offset=preferredOffset(row)
    roomLeft=min(roomLeft,row.roadHigh+(row.exitKerbLeftM or 0)-offset)
    roomRight=min(roomRight,offset-row.roadLow+(row.exitKerbRightM or 0))
  end
  return entry,exit,apex,curve>0 and -1 or 1,roomLeft,roomRight
end

local function paceLineResult(plan,distance)
  local elapsed=0
  for i=2,1+distance/STEP_M do
    local a,b=plan.rows[i-1],plan.rows[i]
    elapsed=elapsed+STEP_M*((a.pathDistanceScale or 1)+(b.pathDistanceScale or 1))
      /max(2,sqrt(a.reachableSq)+sqrt(b.reachableSq))
  end
  return sqrt(plan.rows[1+distance/STEP_M].reachableSq),elapsed
end

local function selectPaceLine(surface,reference,ego,condition,reserve,riskWindows,brakeReserveWindows,aeroScale,driver)
  local start=math.floor(reference.s/STEP_M)*STEP_M
  local entry,exit,apex,side,left,right=paceLineCorner(surface,start)
  if not entry then return nil end
  local scoreAt=exit+10
  local finish=scoreAt+max(45,5*math.ceil(ego.speed*.95/5))
  for distance=0,finish+10,5 do
    local row=surface.sampleAtStation(start+distance)
    if row.junction or not row.roadLow or not row.roadHigh or paceLineRestricted(row.s)
      or row.kN<-.0028 or abs(row.lateral[3])>.35 then return nil end
  end
  local survey=surface.profile.validation
  local kerbs=survey.exitKerbDenseStepM and survey.exitKerbDenseStepM<=.5
    and surface.profile.sourceHashes and surface.profile.sourceHashes['exit_kerb_dense_screen.json']~=nil
  local center=M.buildPlan(surface,start,ego.speed,condition,reserve,riskWindows,brakeReserveWindows,nil,nil,
    aeroScale,driver,'attack',nil,true)
  local centerExit,centerTime=paceLineResult(center,scoreAt)
  local _,centerRecoveryTime=paceLineResult(center,scoreAt+20)
  local best,bestExit=nil,centerExit+LINE_MIN_EXIT_GAIN
  for _,direction in ipairs({side,-side}) do
    local room=(direction>0 and left or right)-ego.width*.5-battlePath.PACE_ROAD_MARGIN
    for _,fraction in ipairs({.35,.65,1}) do
      local offset=direction*max(0,room)*fraction
      if abs(offset)>=.30 then
        for _,anchors in ipairs({
          {{distance=entry-5,offset=offset},{distance=scoreAt-10,offset=offset},{distance=finish-10,offset=0}},
          {{distance=apex-10,offset=offset},{distance=finish-10,offset=0}},
        }) do
          local path=battlePath.build(surface,{s=start+10},0,offset,0,ego.speed)
          path.paceLine,path.gripLimited,path.exitKerbs=true,true,kerbs
          battlePath.setAnchors(path,anchors)
          if battlePath.checkPaceLine(surface,path,ego.width,ego.length,5) then
            local plan=M.buildPlan(surface,start,ego.speed,condition,reserve,riskWindows,brakeReserveWindows,path,nil,
              aeroScale,driver,'attack',nil,true)
            local exitSpeed,elapsed=paceLineResult(plan,scoreAt)
            local _,recoveryTime=paceLineResult(plan,scoreAt+20)
            if exitSpeed>bestExit and elapsed<=centerTime-.005 and recoveryTime<=centerRecoveryTime then
              local clearance=battlePath.checkPaceLine(surface,path,ego.width,ego.length,.5)
              if clearance then
                path.peakOffset,path.clearance=offset,clearance
                path.exitGain=exitSpeed-centerExit
                best,bestExit=path,exitSpeed
              end
            end
          end
        end
      end
    end
  end
  return best
end

local function updatePaceLine(surface,reference,ego,condition,tires,slip,offset,alignment,reserve,riskWindows,
    brakeReserveWindows,battle,driver,paceProfile)
  local profile=surface.profile
  local survey=profile.validation
  if paceProfile~='attack' or not survey or survey.footprintViolations~=0 or survey.wallFootprintViolations~=0
    or not profile.vehicle or not ego.width or not ego.length
    or (battle and (battle.mode~='clear' or battle.path or battle.speedCap~=nil or battle.raceFlag or battle.pathBlock
      or battle.opponentId or battle.followingVehicleId or (battle.brakeDemandMps2 or 0)>0 or abs(battle.offsetM or 0)>.05)) then
    M.paceLine=nil
    return nil
  end
  if M.paceLineGeneration~=surface.generation then
    M.paceLine,M.paceLineScan,M.paceLineGeneration=nil,nil,surface.generation
  end
  local path=M.paceLine
  if path then
    local progress=battlePath.advance(path,reference.s)
    if progress>=-14 and progress<=path.transition+15 then return path end
    M.paceLine=nil
  end
  local scan=math.floor(reference.s/LINE_SCAN_STEP)
  if scan==M.paceLineScan or ego.speed<23 or abs(offset)>.40 or abs(slip)>.035 or alignment<.995
    or condition<.86 or (tires.normalLoad or 0)<.95*G or tires.drivenLoaded<2
    or (tires.driveSlip or 0)>.08 or M.brake>.08 or M.trafficRecovery>0 then return nil end
  M.paceLineScan=scan
  M.paceLine=selectPaceLine(surface,reference,ego,condition,reserve,riskWindows,brakeReserveWindows,M.aeroScale,driver)
  M.paceLineTracking=true
  return M.paceLine
end

local function previewPaceLine(surface,path,reference,ego,error,drift,correction)
  local front={ego.pos.x,ego.pos.y,ego.pos.z}
  local direction={ego.dirVec.x,ego.dirVec.y,ego.dirVec.z}
  local right={ego.rightVec.x,ego.rightVec.y,ego.rightVec.z}
  local margin,side=battlePath.paceBodyMargin(surface,reference,front,direction,right,ego.width,ego.length,path.exitKerbs)
  if not margin then return M.previewCorridor(surface,reference,error,drift,ego.speed,correction) end
  local forecast=margin
  for i=1,5 do
    local time=i*.12
    local predicted,edgeSide=battlePath.pacePathMargin(surface,path,reference.s+ego.speed*time,ego.width,ego.length,
      error+lateralDisplacement(time,drift,correction))
    if predicted and predicted<forecast then forecast,side=predicted,edgeSide end
  end
  return margin,forecast,side,forecast-battlePath.PACE_ROAD_MARGIN,forecast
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

local function throttleThroughBend(plan,progress,speed,availableDrive)
  local speedSq=speed*speed
  local horizon=clamp(speed*1.35,30,105)
  local powerDistance=speed*.25
  local distance,throttle=0,1
  for i=2,#plan.rows do
    local previous,row=plan.rows[i-1],plan.rows[i]
    local endDistance=(i-1)*STEP_M-progress
    local grade=G*(previous.tangent[3]+row.tangent[3])*.5
    local coastDecel=.20+.00050*speedSq+grade
    speedSq=max(0,speedSq-2*coastDecel*(endDistance-distance))
    -- Use the physical ceiling through the bend and preserve the full
    -- braking envelope at the end of the lift preview.
    local limit=endDistance>=horizon and row.speedSq or row.ceiling^2
    local room=limit-speedSq
    if room<0 then return nil end
    local gain=2*availableDrive*min(endDistance,powerDistance)
    if gain>0 then throttle=min(throttle,room/gain) end
    if endDistance>=horizon then return throttle end
    distance=endDistance
  end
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

function M.warmupSpeed(session)
  local elapsed=(session.elapsed or 0)-(session.delay or 0)
  if elapsed<0 then return 0 end
  -- A warm-up car should leave its box promptly and build pace like a GT3,
  -- not spend the first seconds crawling while the rest of the field queues.
  return min(session.speed,21+elapsed*2.0)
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

function M.step(surface,ego,dt,yawLeft,condition,tires,actuator,riskWindows,baseRisk,brakeLeadWindows,lateralDampingWindows,yawDampingWindows,brakeReserveWindows,battle,driver,gripReserve,paceProfile,brakeEntryMargin)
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
  -- Recovery is for a car that has lost control, not for one that is merely wide.
  -- Firing on offset alone grabbed a car that was 6 m off line but still pointed
  -- down the road and still gripping (20261204T194901Z_1654706 at the Karussell:
  -- 110 km/h, 3.6 degrees of slip) and gave it opposite lock with 0.65 brake,
  -- which unloaded the rear and turned a wide entry into a 65-degree spin. Stay
  -- on the normal controller while the car still tracks, and only catch a real
  -- slide, or a car too slow for the geometry to matter.
  local lostControl = speed>9 and abs(slip)>.52
  if lostControl or (speed<=12 and (abs(offset)>4 or alignment<.35)) then
    M.paceLine=nil
    -- The last resort still has to point the car. Commanding zero steering here
    -- turned every 30-degree slide into an 86-degree spin in
    -- 20261204T174313Z_3709767: the only input that can catch a slide was
    -- discarded, and both cars rotated to a stop off the road. Hold opposite
    -- lock at the same sign convention the normal path uses (angle -= slip),
    -- under the ordinary wheel slew limit.
    local catch=M.steeringInput(calibration.points,clamp(-slip,-.24,.24))
    local rate=battlePath.steeringRate(speed)
    M.steering=M.steering+clamp(catch-M.steering,-max(dt,0)*rate,max(dt,0)*rate)
    -- Full pedal on a car that is still travelling unloads the rear further;
    -- catch the slide first, then slow it down.
    local catchBrake=speed>22 and .30 or .65
    return {steering=M.steering,throttle=0,brake=catchBrake,target=0,reason='outside_tracking_envelope',
      station=reference.s,recoverySteering=true}
  end

  local reserve=gripReserve or .90
  local path=battle and battle.path
  -- A single unloaded tire or brush with a kerb is a local observation.
  -- Keep it authoritative for the current pedal, and blend it into the
  -- future grip estimate as the condition persists.
  M.condition=M.condition or condition
  M.condition=M.condition+(condition-M.condition)*min(1,dt/.55)
  local measuredAero=tires.measuredAeroScale or 1
  local aeroResponse=measuredAero<M.aeroScale and .25 or .9
  M.aeroScale=M.aeroScale+(measuredAero-M.aeroScale)*min(1,dt/aeroResponse)
  local paceLine=updatePaceLine(surface,reference,ego,min(condition,M.condition),tires,slip,offset,alignment,reserve,
    riskWindows,brakeReserveWindows,battle,driver,paceProfile)
  path=path or paceLine
  local currentRow=rowAt(surface,reference.s,condition,reserve,riskWindows,path,M.aeroScale)
  currentRow.measuredNormalLoad=tires.normalLoad
  if not tires.normalLoad or tires.normalLoad<.65*G then currentRow.gripReserve=min(reserve,.90) end
  local localAccel,surfaceLoad,lateralDemand,mu=surface.forceBudget(speed*speed,currentRow)
  local steeringGrip=mu*min(1,currentRow.baseReserve/currentRow.gripReserve)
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
  -- The line is chosen for the body, not for its centre point. The band keeps
  -- the footprint, the margin and the lag this car actually carries off its own
  -- line out of the available road, taking the tightest stretch of the next
  -- 18 m so a tightening corner is entered already narrow. Defending on the
  -- Hohenrain approach asked for 1.38 m where the road could not hold the car, and a corner
  -- of it ran 0.69 m outside; this is the one place that decides what is legal.
  local lag=0
  if lineOffset~=0 and offset*lineOffset>0 then lag=clamp(abs(offset)-abs(lineOffset),0,.8) end
  M.lineLag=(M.lineLag or 0)+(lag-(M.lineLag or 0))*min(1,dt/.6)
  if not path and ego.width and ego.length then
    local function band(row)
      if not (row.roadLow and row.roadHigh) then return nil end
      local reach=ego.width*.5+ego.length*.5*abs(dot(row.left or reference.left,ego.dirVec))
      local headroom=reach+M.lineLag
      local preferred=preferredOffset(row)
      return row.roadLow+headroom+battlePath.MIN_ROAD_MARGIN-preferred,
        row.roadHigh-headroom-battlePath.MIN_ROAD_MARGIN-preferred
    end
    local lowLimit,highLimit=band(reference)
    if lowLimit and lowLimit<=highLimit then
      -- A line that fits here can still be too wide a body length ahead: the
      -- road tightens before Hohenrain and the car was already 1.3 m out when the
      -- corner arrived. Take the tightest band over the next 18 m.
      for _,look in ipairs({6,12,18}) do
        local ok,row=pcall(surface.sampleAtStation,reference.s+look)
        if ok and type(row)=='table' then
          local low,high=band(row)
          if low and low<=high then
            lowLimit=max(lowLimit,low)
            highLimit=min(highLimit,high)
          end
        end
      end
      if lowLimit<=highLimit then lineOffset=clamp(lineOffset,lowLimit,highLimit) end
    end
  end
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
  local margin,projectedMargin,edgeSide,edgeDeficit
  if paceLine then
    margin,projectedMargin,edgeSide,edgeDeficit=previewPaceLine(surface,paceLine,reference,ego,
      offset-lineOffset,lateralSpeed-plannedLateralSpeed)
  else
    margin,projectedMargin,edgeSide,edgeDeficit=M.previewCorridor(surface,reference,offset,lateralSpeed,speed,nil,body)
  end
  local ordinaryLine=not path or paceLine
  local planPath=path
  if paceLine then
    local error=offset-lineOffset
    local errorAhead=abs(error+.30*(lateralSpeed-plannedLateralSpeed))
    local tolerance=M.paceLineTracking and .40 or .23
    M.paceLineTracking=max(abs(error),errorAhead)<=tolerance and projectedMargin>=.15 and abs(slip)<=.045
    if not M.paceLineTracking then planPath=nil end
  end
  local attackSupport,liftSupport,cornerSupport
  -- Measure support before applying the keepout on either profile.
  local keepoutMargin=cornerPaceMargin(reference.s)
  local supportEligible=ordinaryLine and not reference.junction and currentRow.pavedClearance>=.55
    and abs(reference.kN)<=.0016
    and projectedMargin>=.25 and edgeDeficit>=.08 and abs(slip)<=.045
    and tires.drivenLoaded>=2 and (tires.driveSlip or 0)<=.08 and tires.normalLoad
    and speed>=20 and min(condition,M.condition)>=.86 and abs(M.condition-condition)<=.025
    and not (battle and (battle.mode~='clear' or battle.speedCap~=nil or battle.raceFlag
      or battle.pathBlock or battle.followingVehicleId or (battle.brakeDemandMps2 or 0)>0))
  local wouldSupport
  if supportEligible then
    local _,expectedLoad=surface.forceBudget(speed*speed,{
      kN=currentRow.kN,kL=currentRow.kL,up=currentRow.up,lateral=currentRow.lateral,
      maximumCompression=currentRow.maximumCompression,aeroScale=currentRow.aeroScale,
      conditionScale=currentRow.conditionScale,frictionMult=currentRow.frictionMult,
      gripReserve=currentRow.gripReserve,
    })
    wouldSupport=expectedLoad>=1.02*G and tires.normalLoad>=.94*expectedLoad or nil
  end
  if paceProfile=='attack' then
    liftSupport=ordinaryLine and not holdingTrafficLane and not reference.junction
      and currentRow.pavedClearance>=.55 and abs(reference.kN)<=.0016
      and edgeDeficit>=.15 and projectedMargin>=.30 and abs(slip)<=.04
      and tires.drivenLoaded>=2 and (tires.driveSlip or 0)<=.09
      and tires.normalLoad~=nil and surfaceLoad>=.95*G
      and min(condition,M.condition)>=LIFT_CONDITION and abs(M.condition-condition)<=.025
      and not (battle and (battle.raceFlag or battle.pathBlock or (battle.brakeDemandMps2 or 0)>0))
    attackSupport=false
    if liftSupport and min(condition,M.condition)>=BRAKING_CONDITION then
      local confidence=clamp(min((surfaceLoad-.95*G)/(.20*G), (projectedMargin-.30)/.30,
        (edgeDeficit-.15)/.20,(.04-abs(slip))/.025,(.09-(tires.driveSlip or 0))/.04),0,1)
      -- Reuse plans within each support band. A loss of support still takes
      -- effect in the current physics step.
      local band=math.floor(confidence*4)/4
      if band>0 then attackSupport=band end
    end
    if keepoutMargin>0 then cornerSupport=wouldSupport end
  elseif reserve>.97 and keepoutMargin>=1 and wouldSupport and min(condition,M.condition)>=BRAKING_CONDITION then
    cornerSupport=true
  end
  -- Hold one physical horizon while the car advances within its first cell.
  -- Rebuild immediately when live support for the attack profile changes.
  local plan=M.plan
  local progress=plan and (reference.s-plan.start)%profile.lengthM or math.huge
  if not plan or progress>=STEP_M or abs(M.condition-plan.condition)>.025 or abs(M.aeroScale-plan.aeroScale)>.04
    or plan.generation~=surface.generation or plan.riskWindows~=riskWindows or plan.reserve~=reserve
    or plan.brakeReserveWindows~=brakeReserveWindows or plan.path~=planPath or plan.driver~=driver
    or plan.paceProfile~=paceProfile or plan.attackSupport~=attackSupport or plan.cornerSupport~=cornerSupport
    or (liftSupport and plan.condition<LIFT_CONDITION) then
    plan=M.buildPlan(surface,reference.s,speed,M.condition,reserve,riskWindows,brakeReserveWindows,planPath,nil,
      M.aeroScale,driver,paceProfile,attackSupport,cornerSupport)
    plan.paceProfile,plan.attackSupport,plan.cornerSupport=paceProfile,attackSupport,cornerSupport
    M.plan=plan
    progress=(reference.s-plan.start)%profile.lengthM
  end
  local first,second=plan.rows[1],plan.rows[2]
  local t=clamp(progress/STEP_M,0,1)
  local cornerGripBonus=(first.cornerGripBonus or 0)*(1-t)+(second.cornerGripBonus or 0)*t
  if cornerGripBonus>0 then
    currentRow.gripReserve=min(.99,currentRow.gripReserve+cornerGripBonus)
    localAccel=surface.forceBudget(speed*speed,currentRow)
  end
  local currentV2=first.speedSq+(second.speedSq-first.speedSq)*t
  local target=sqrt(currentV2)
  local corner=plan.rows[first.limit]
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
  local slideStart=gripReserve and .06 or .08
  local slideWeight=clamp((abs(slip)-slideStart)/.19,0,1)
  local slipBleed=clamp((abs(slip)-SLIP_BLEED_START)/(SLIP_BLEED_FULL-SLIP_BLEED_START),0,1)
  angle=angle+(-slip-angle)*slideWeight
  -- A slide is caught with roughly the slip angle of countersteer. Clamping the
  -- allowance at .035 rad left the car holding ~5 degrees against an 18 degree
  -- slide, so the rear kept rotating until the last-resort guard added full lock
  -- far too late. Countersteer authority now follows the slide, up to lock.
  steerLimit=steerLimit+min(M.countersteerLock,abs(slip)*M.countersteerGain)*slideWeight
  local steering=M.steeringInput(calibration.points,clamp(angle,-steerLimit,steerLimit))
  local steeringRate=battlePath.steeringRate(speed)
  M.steering=M.steering+clamp(steering-M.steering,-dt*steeringRate,dt*steeringRate)

  local grade=G*reference.tangent[3]
  -- Matched wake captures showed no drag reduction after correcting for
  -- speed. Keep the same resistance forecast at every following gap.
  local drag=.20+.00050*speed*speed
  local paceScale=1+(battle and battle.paceBias or 0)
  local drive=max(.4,engineAcceleration(profile,speed)*paceScale+drag)
  -- Roll on power as the line opens. Spend the last part of the
  -- longitudinal reserve only with two settled driven wheels and road
  -- left at the exit. The measured combined-force budget stays binding.
  local exitDrive=0
  if cornerSupport and not path and paceProfile~='attack' and M.brake<=.015 and currentRow.riskDelta==0
    and first.brakeReserveReduction==0 and tires.driveSlip~=nil and abs(currentRow.kL)>.002 and projectedMargin>=.35
    and not aim.junction and currentRow.kL*aim.kL>=0 and abs(yawLeft-referenceYaw)<.12 then
    exitDrive=clamp(min((1-abs(aim.kL/currentRow.kL))/.40,
      (.07-(tires.driveSlip or 0))/.04,(.045-abs(slip))/.025,(projectedMargin-.35)/.4),0,1)
  end
  local availableDrive=min(localAccel*(.90+.08*exitDrive),drive)
  -- Once pressure is established, the pedal no longer needs the full
  -- application lead. Track the envelope closer to the car during release.
  local pressureWeight=0
  if edgeDeficit>=0 and abs(slip)<.055 and surfaceLoad>=G and abs(corner.kN)<.0016 then
    pressureWeight=clamp((M.brake-.12)/.18,0,1)
  end
  local distanceToLimit=(first.limit-1)*STEP_M-progress
  local shorterLead=max(taperedWindowDelta(brakeLeadWindows,reference.s,.045),
    .035*currentRow.attackPace+.050*currentRow.qualifyingPace)
  local appliedLead=0
  if shorterLead>0 and not currentRow.junction and not corner.junction and tires.normalLoad then
    -- Trim the application lead on loaded approaches with room to recover.
    -- Fade it back in before the car exhausts its speed or tracking margin.
    local confidence=clamp(min((edgeDeficit-.03)/.22,(surfaceLoad-.95*G)/(.22*G),
      (.06-abs(slip))/.025,(5.5-abs(lateralDemand))/2,
      (distanceToLimit-max(16,speed*.30))/15,
      (min(reference.kN,corner.kN)+.0017)/.0012,(.35-(speed-target))/.35),0,1)
    appliedLead=shorterLead*(1-pressureWeight)*confidence
  end
  local extraPreview=driver and driver.brakePreviewSeconds and distanceToLimit>0 and corner.ceiling<speed-2
    and driver.brakePreviewSeconds or 0
  local previewDistance=clamp(speed*(.17-.045*pressureWeight-appliedLead+extraPreview),
    4-pressureWeight-min(1,appliedLead/.035),14)
  local attackPreview=liftSupport and first.attackApproach and distanceToLimit>=max(2*STEP_M,speed*.35)
    and (not plan.firstRestrictedRow or first.limit<plan.firstRestrictedRow)
    and not (battle and battle.speedCap~=nil)
  local attackLift
  if attackPreview then
    local speedLossSq=max(0,speed*speed-corner.ceiling^2)
    local requiredDecel=speedLossSq/(2*distanceToLimit)
    local brakeBudget=max(0,localAccel*.82)
    local coastDecel=grade+drag
    local pressure=clamp((requiredDecel-coastDecel)/max(2,brakeBudget),0,1)
    -- Travel during command latency and while building the pressure this
    -- corner needs. Holding pressure takes only the command latency.
    local response=max(dt,.04)+max(0,pressure-M.brake)/14+extraPreview
    local forcePreview=clamp(speed*response,1,distanceToLimit)
    local availableDistance=distanceToLimit-max(previewDistance,forcePreview)
    local coastSpeed=sqrt(max(0,speed*speed-2*coastDecel*distanceToLimit))
    -- Leave enough room for a later brake application with force in reserve.
    -- A small speed error alone cannot waive braking at the corner itself.
    attackLift=speedLossSq>0 and (requiredDecel<=LIFT_DECEL
      or (speed<=corner.ceiling+LIFT_SPEED_ERROR and coastSpeed<=corner.ceiling+LIFT_SPEED_ERROR))
      and speed-target<=LIFT_SPEED_ERROR
      and speedLossSq<=2*availableDistance*max(0,coastDecel+.75*brakeBudget)
    if first.attackBraking then
      previewDistance=forcePreview
    else
      -- At lift-only confidence keep the ordinary braking lead whenever
      -- the force response would otherwise shorten it.
      previewDistance=max(previewDistance,forcePreview)
    end
  end
  local lookIndex=1+(progress+previewDistance)/STEP_M
  local index=math.floor(lookIndex)
  local weight=lookIndex-index
  local previewV2=plan.rows[index].speedSq*(1-weight)+plan.rows[index+1].speedSq*weight
  -- An exit row can be faster than the apex still under the nose.
  -- Keep that minimum in the pedal preview until we have passed it.
  if distanceToLimit>0 and distanceToLimit<previewDistance then
    previewV2=min(previewV2,corner.speedSq)
  end
  local clearAirPreviewV2=previewV2
  local brakeEntryOverspeedFraction
  if brakeEntryMargin and brakeEntryMargin>0 and not path
    and cornerSupport and min(condition,M.condition)>=LIFT_CONDITION and not attackLift
    and speed>=25 and speed*speed<=currentV2 and previewV2<currentV2
    and M.brake<=.20 and abs(slip)<=.035 and abs(yawLeft-referenceYaw)<=.14
    and lineOffset==0 and M.trafficRecovery==0 and not (battle and battle.trafficLine and battle.trafficLine~='clear')
    and not corner.junction and min(reference.kN,corner.kN)>=-.001 and max(reference.kN,corner.kN)<=.0016
    and cornerPaceMargin(corner.station)>=1 and abs(corner.lateral[3])<=.20
    and distanceToLimit>=max(15,speed*.38)+previewDistance
    and ego.width and ego.length and reference.roadLow and reference.roadHigh
    and taperedWindowDelta(brakeLeadWindows,reference.s,.045)==0
    and taperedWindowDelta(yawDampingWindows,reference.s,.12)==0
    and taperedWindowDelta(lateralDampingWindows,reference.s,.45)==0 then
    local coastDecel=grade+drag
    local coastV2=speed*speed-2*previewDistance*coastDecel
    local demand=(coastV2-previewV2)/(2*previewDistance)
    local budget=localAccel*.82
    local response=max(dt,.04)+max(0,demand/max(2,budget)-M.brake)/14
    local trim=min(.045*speed,previewDistance-speed*response)
    if trim>0 and previewV2<speed*speed and demand>0 and demand<=.75*budget
      and speed*speed-corner.ceiling^2<=2*(distanceToLimit-speed*response)*max(0,.85*budget+coastDecel) then
      local joined=true
      local last=1+math.ceil((progress+max(previewDistance,.60*speed))/STEP_M)
      for i=2,last do
        if not brakeEntryGeometry(plan.rows[i-1],plan.rows[i],plan.rows[i+1]) then
          joined=false
          break
        end
      end
      if joined then
        -- The projected point is at the front. Include the rear's full
        -- lateral reach when checking pavement through the response horizon.
        local _,forecast,_,deficit=M.previewCorridor(surface,reference,offset,lateralSpeed,speed,nil,
          {halfWidth=ego.width*.5,halfLength=ego.length,direction=ego.dirVec})
        if forecast>=.15 and deficit>=0 then
          -- Use only the headroom between the current and preview rows.
          -- Stop at coasting speed so this cannot add power to a brake zone.
          local approachV2=min(previewV2*(1+min(brakeEntryMargin,MAX_BRAKE_ENTRY_MARGIN))^2,coastV2,speed*speed,
            previewV2+(currentV2-previewV2)*trim/previewDistance)
          brakeEntryOverspeedFraction=sqrt(approachV2/previewV2)-1
          previewV2=approachV2
        end
      end
    end
  end
  local passPreviewDistance
  -- An observed car ahead is enough to measure the remaining straight. The
  -- race profile is stable, so waiting for followingVehicleId left the
  -- straight unknown until after the following cap had already started.
  local observedLeadSpeed=battle and battle.observedLeadSpeedMps or nil
  if battle and (battle.followingVehicleId or observedLeadSpeed) and not path then
    local minimumPace=max(speed,battle.followingLeadSpeedMps or observedLeadSpeed or speed)+.2
    passPreviewDistance=(#plan.rows-1)*STEP_M-progress
    for i=2,#plan.rows do
      if plan.rows[i].speedSq<minimumPace^2 then
        passPreviewDistance=max(0,(i-1)*STEP_M-progress)
        break
      end
    end
  end
  local rawBattleCap=battle and battle.speedCap
  local battleSpeedCap=rawBattleCap
  if battle and battle.predictiveTraffic then
    -- The observed car now owns release timing. A stale independent cap
    -- would keep braking into a clear lane or a checked pass.
    M.battleCapValue,M.battleCapHold=nil,nil
  elseif rawBattleCap then
    if rawBattleCap>4 then
      M.battleCapValue=rawBattleCap
      M.battleCapHold=BATTLE_CAP_HOLD
    else
      -- Stop and crawl caps (4 m/s or less) are never held: a cleared
      -- obstruction must let the car move at once.
      M.battleCapValue=nil
      M.battleCapHold=nil
    end
  elseif M.battleCapHold and M.battleCapValue then
    M.battleCapHold=M.battleCapHold-dt
    if M.battleCapHold>0 then
      battleSpeedCap=M.battleCapValue
    else
      M.battleCapValue=nil
      M.battleCapHold=nil
    end
  end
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
  local normalFollowing=battle and battle.trafficPaceSource=='following_gap' and (battle.followingGap or 0)>8
  if trafficCapBinding then
    previewV2=battleSpeedCap*battleSpeedCap
    if battleSpeedCap<4 and speed<5 then
      pedalDistance=clamp(speed*.45,.5,2)
    elseif battleSpeedCap<speed and (normalFollowing or collisionDemand==0) then
      -- Use a smooth following horizon for battle speed caps so small speed
      -- ripples coast instead of triggering jerky 0.17s-horizon brake pulses.
      local followingDistance=normalFollowing and clamp(speed,8,45) or clamp(speed*.65,6,28)
      pedalDistance=max(pedalDistance,followingDistance)
    end
  end
  local descent=(previewV2-currentV2)/(2*previewDistance)
  -- Avoid starting a new brake application for a sub-km/h preview error
  -- while tracking is settled and there is still time before the speed limit.
  local coastToleranceMps
  if M.brake<=.015 and slideWeight==0 and edgeDeficit>=0 and surfaceLoad>=.90*G
    and corner.kN>=-.001 and distanceToLimit>=max(2*STEP_M,speed*.35) then
    coastToleranceMps=.15+.15*currentRow.attackPace
  end
  local gapCoastTolerance=coastToleranceMps
  if trafficCapBinding and collisionDemand==0 then
    if coastToleranceMps then gapCoastTolerance=.45 end
    if battle.trafficPaceSource=='following_gap' and battle.followingLeadSpeedMps
      and slideWeight==0 and edgeDeficit>=0 and surfaceLoad>=.90*G then
      local closing=max(0,speed-battle.followingLeadSpeedMps)
      -- Let existing pressure decay at small closing speeds if the driver
      -- still has room to coast. Collision and road demands stay separate.
      if closing<=1.5 and (battle.followingGap or 0)>4.5+1.25*closing then gapCoastTolerance=.45 end
    end
  end
  local clearAirPace=sqrt(min(currentV2,clearAirPreviewV2))
  local throttle,demand=M.longitudinalDecision(speed*speed,previewV2,pedalDistance,availableDrive,grade+drag,gapCoastTolerance)
  attackLift=attackLift and (demand>0 or throttle<1)
  if attackLift then
    -- Keep only the drive that fits in the coast trajectory. Once the
    -- coasting car uses its remaining speed headroom, lift completely.
    local coastHeadroom=(corner.ceiling^2-speed*speed)/(2*distanceToLimit)+grade+drag
    throttle=min(throttle,max(0,coastHeadroom)/max(.4,availableDrive))
    demand=0
  end
  if trafficCapBinding then
    -- Ease ordinary gap corrections while preserving the braking schedule
    -- for the actual corner or crest ahead.
    local _,roadDemand=M.longitudinalDecision(speed*speed,clearAirPreviewV2,previewDistance,
      availableDrive,grade+drag,coastToleranceMps)
    if roadDemand>0 then throttle,demand=0,max(demand,roadDemand) end
  end
  local coastingThroughCorner=attackLift or nil
  local bendWithinReach=distanceToLimit<=speed*1.35 and corner.ceiling<speed+max(2,availableDrive)
  if not attackPreview and reserve>.97 and (demand>0 or bendWithinReach) and collisionDemand==0 and not trafficCapBinding and ordinaryLine
    and not (battle and (battle.raceFlag or battle.pathBlock or battle.trafficLine=='hold_lane'))
    and speed>=18 and slideWeight==0 and currentRow.conditionScale>=.88 and projectedMargin>=.15
    and surfaceLoad>=.90*G and abs(lateralDemand)<=.96*mu*surfaceLoad then
    local bendThrottle=throttleThroughBend(plan,progress,speed,availableDrive)
    if bendThrottle~=nil and (demand>0 or bendThrottle<throttle) then
      throttle,demand=bendThrottle,0
      coastingThroughCorner=true
    end
  end
  -- Use available exit grip as soon as brake pressure is released. Keep
  -- braking on the longer preview, but spend positive speed headroom over
  -- a shorter interval so the car builds speed before the next brake zone.
  if demand==0 and not coastingThroughCorner and M.brake<=.015 and not trafficCapBinding and speed>=10
    and slideWeight==0 and projectedMargin>=.15 and surfaceLoad>=.90*G
    and (not tires.normalLoad or tires.normalLoad>=.90*G)
    and distanceToLimit>=max(2*STEP_M,speed*.35) and previewV2>speed*speed then
    local powerDistance=min(pedalDistance,max(1,speed*(.06-.02*currentRow.qualifyingPace)))
    local exitThrottle=M.longitudinalDecision(speed*speed,previewV2,powerDistance,availableDrive,grade+drag)
    throttle=max(throttle,exitThrottle)
  end
  -- Don't reopen the throttle between two brake applications on
  -- the same tightening arc. Use the existing envelope, including
  -- downhill acceleration, to test whether coasting still needs braking.
  local bendHold
  M.entryBrakeTime=max(0,M.entryBrakeTime-dt)
  if not path and speed>=20 and reserve>.97 and abs(currentRow.kL)>.003 then
    if M.brake>.05 and collisionDemand==0 and not trafficCapBinding then M.entryBrakeTime=.35 end
    if throttle>0 and M.entryBrakeTime>0 and distanceToLimit>0 and corner.kL*currentRow.kL>0 then
      local distance=min(distanceToLimit,speed*.65)
      local look=1+(progress+distance)/STEP_M
      local j=math.floor(look)
      local bound=plan.rows[j].speedSq+(plan.rows[j+1].speedSq-plan.rows[j].speedSq)*(look-j)
      local headroom=(bound-speed*speed)/(2*max(1,distance))+grade+drag
      local permitted=clamp(headroom/max(.4,availableDrive),0,1)
      if permitted<throttle then throttle=permitted; bendHold=true end
    end
    -- While actual rotation is diverging from the planned yaw, let
    -- the tyres regain direction before spending grip on acceleration.
    if throttle>0 and abs(excessYaw)>.16 then
      throttle=throttle*clamp((.38-abs(excessYaw))/.22,0,1)
    end
  else
    M.entryBrakeTime=0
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
  throttle=throttle*(1-clamp((abs(slip)-slideStart)/.20,0,1))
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
  local recoveringMargin,edgeBrake,edgeRequest=nil,0,0
  -- Arm on the margin the body still has ahead of it, not on the deficit that
  -- only turns negative once that margin is spent. A car merely standing close
  -- to the edge is left alone; outward drift or an established slide is what
  -- asks for the response.
  local edgeDrift=edgeSide*lateralSpeed
  local closingMargin=max(0,margin-projectedMargin)
  local edgeArmed=speed>10 and (edgeDeficit<0
    or (projectedMargin<EDGE_ARM_MARGIN and (edgeDrift>.4 or slideWeight>.35)))
  if edgeArmed then
    -- Use both forecasts. Steering responds to the uncorrected drift
    -- immediately. Pedals use the margin after a bounded correction
    -- that spends only spare lateral force.
    local correction=min(4,max(0,steeringGrip*surfaceLoad-abs(lateralDemand))*.35)
    local _,_,_,_,recovered
    if paceLine then
      _,_,_,_,recovered=previewPaceLine(surface,paceLine,reference,ego,offset-lineOffset,lateralSpeed-plannedLateralSpeed,correction)
    else
      _,_,_,_,recovered=M.previewCorridor(surface,reference,offset,lateralSpeed,speed,correction,body)
    end
    recoveringMargin=recovered
    if recoveringMargin<.15 then
      throttle=min(throttle,clamp((recoveringMargin+.25)/.40,0,1))
    end
    -- Pedal only once the corrected path is actually past the edge; the earlier
    -- arming above is what buys the lead, and it cannot add pressure.
    edgeBrake=.28*clamp((-.20-recoveringMargin)/.65,0,1)
    request=max(request,edgeBrake)
    -- During an outward slide, braking competes for the same grip needed
    -- to steer back. Release pressure while the corrected path still runs
    -- out of road, then return it as the car comes back into line.
    local outwardDrift=clamp((edgeSide*lateralSpeed-.8)/2.2,0,1)
    local slideRisk=clamp((abs(slip)-.055)/.07,0,1)
    local marginRisk=clamp(-recoveringMargin/.8,0,1)
    local edgeRelease=1-.75*min(outwardDrift,slideRisk,marginRisk)
    request=request*edgeRelease
    edgeRequest=edgeBrake*edgeRelease
  end
  -- When slide catch owns steering, release longitudinal force progressively
  -- so the front axle can take a set. The tyre ABS remains in command.
  local measuredSupport=tires.normalLoad and clamp(tires.normalLoad/(.90*G),.18,1) or 1
  if stopHold then request=max(request,.45) end
  -- Cutting brake authority to 38% (1-.62*slideWeight) while the car was still
  -- rotating left it coasting off the road at 80-90 km/h instead of slowing.
  -- Keep most of the authority and refuse to *build* pressure while the car is
  -- rotating instead; the release path is unchanged.
  request=min(request,1-.35*slideWeight,measuredSupport)
  -- Past eight degrees of body slip, bleed what is there instead of building
  -- it.  The edge response is exempt: bleeding it too held the pedal at 0.00
  -- from 7,006 to 7,010 m in 20261207T174242Z while edgeBrake asked 0.28 with
  -- the body 4.5 m outside, so the one rule that keeps the car off the fence
  -- was the one the slide switched off.
  local bleedable=max(0,request-edgeRequest)
  request=min(request,bleedable*(1-slipBleed)+min(edgeRequest,request))
  -- As the car turns in, transfer braking to cornering progressively.
  -- Only smooth an established application near the scheduled speed.
  -- Traffic, sliding, light wheels and an urgent speed error always take priority.
  local trailBrake
  local releaseRate=9
  if M.brake>.015 and reserve>.97 and speed>=16 and not path
    and slideWeight==0 and not edgeArmed and projectedMargin>=.15 and not trafficCapBinding
    and collisionDemand==0 and not stopHold and M.trafficRecovery==0
    and not (battle and (battle.raceFlag or battle.pathBlock or holdingTrafficLane))
    and tires.drivenLoaded>=2 and tires.normalLoad and surfaceLoad>=.90*G
    and min(condition,M.condition)>=.88 and abs(slip)<.045 then
    local share=clamp(abs(lateralDemand)/max(1,mu*surfaceLoad),0,1)
    local entry=plan.rows[index+1]
    local turning=share>.12 and abs(entry.kL)>=.7*abs(currentRow.kL) and entry.kL*currentRow.kL>0
    -- At the lateral limit a shrinking denominator can turn a small
    -- deceleration request into full pedal. Keep the current pressure
    -- instead while on schedule. Overspeed and urgent braking bypass it.
    if turning and demand<3.5 and speed<=target+.15 and localAccel<4 then
      request=min(request,max(M.brake,demand/4))
    end
    if turning and request<M.brake and (throttle<=.12 or (speed>=target-.10 and currentV2>second.speedSq))
      and demand<localAccel*.82 then
      -- Taper pressure on the way down, never clip a required brake
      -- application. Shorten the tail as lateral load consumes the grip.
      local remaining=sqrt(1-share*share)
      releaseRate=3.0+2.5*(1-remaining)
      local excess=min(.30,.10/max(.01,dt*localAccel))
      releaseRate=min(9,max(releaseRate,(M.brake-request-excess)/max(.001,dt)))
      trailBrake=true
    end
  end
  if not trailBrake and request<=.015 and not trafficCapBinding and collisionDemand==0 and projectedMargin>=.15
    and slideWeight==0 and surfaceLoad>=.90*G then
    releaseRate=releaseRate+4*currentRow.qualifyingPace
    if liftSupport and first.attackApproach and demand==0 then releaseRate=releaseRate+6 end
  end
  -- A zero build rate pinned the pedal at zero even when the edge response
  -- asked for pressure, so the same exemption applies to building it.
  local bleedBuild=slipBleed
  if edgeRequest>M.brake then bleedBuild=0 end
  local buildRate=(slideWeight>0 and 4 or 14)*(1-bleedBuild)
  M.brake=M.brake+clamp(request-M.brake,-dt*releaseRate,dt*buildRate)
  if M.brake>.015 then throttle=0 end
  return {steering=M.steering,throttle=throttle,brake=M.brake,target=battleSpeedCap and min(target,battleSpeedCap) or target,
    trailBrake=trailBrake,exitDrive=exitDrive>0 and exitDrive or nil,trafficRecoveryThrottleLimit=trafficRecoveryLimit,
    coastingThroughCorner=coastingThroughCorner,bendHold=bendHold,
    attackSupport=attackSupport,attackPreview=attackPreview or nil,attackLift=attackLift or nil,
    cornerGripBonus=cornerGripBonus>0 and cornerGripBonus or nil,
    -- Activation census for the keepout gate: the margin it allowed at the
    -- reference station (1 outside every keepout, 0 fully inside) and whether
    -- the corner-pace extra had live support at all. Without these two the
    -- recorded lap cannot separate "gate held the corner back" from "gate never
    -- engaged".
    cornerPaceKeepoutMargin=keepoutMargin,
    cornerPaceSupport=cornerSupport,
    cornerPaceWouldSupport=wouldSupport,
    brakeEntryOverspeedFraction=brakeEntryOverspeedFraction,
    paceLineStartStationM=paceLine and paceLine.station or nil,
    paceLinePeakOffsetM=paceLine and paceLine.peakOffset or nil,
    paceLineMinimumPlanMarginM=paceLine and paceLine.clearance or nil,
    paceLineExitSpeedGainMps=paceLine and paceLine.exitGain or nil,
    paceLineApprovedBodyMarginM=paceLine and margin or nil,
    paceLineUsesOrdinarySpeedPlan=paceLine and not M.paceLineTracking or nil,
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
    reachableSpeed=sqrt(plan.rows[index].reachableSq),slideWeight=slideWeight,slipBleed=slipBleed>0 and slipBleed or nil,
    observedNormalLoad=tires.normalLoad,steeringLimit=steerLimit,edgeSteering=M.edgeCorrection,
    edgeArmed=edgeArmed or nil,edgeClosingMarginM=closingMargin>0 and closingMargin or nil,
    recoveringEdgeMargin=recoveringMargin,edgeBrake=edgeBrake,
    edgeRequest=edgeRequest>0 and edgeRequest or nil,speedBrakeDemandMps2=demand,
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
    soloRiskBase=baseRisk,soloRisk=baseRisk and baseRisk+max(0,currentRow.gripReserve-currentRow.baseReserve)/RISK_TO_RESERVE,
    soloRiskRequested=baseRisk and baseRisk+currentRow.riskDelta,
    requestedRiskDelta=currentRow.riskDelta,gripReserve=currentRow.gripReserve,limitingGripReserve=corner.gripReserve}
end
return M
