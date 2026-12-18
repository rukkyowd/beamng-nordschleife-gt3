local M={}
M.MAX_OFFSET=3.0
M.RACE_OFFSET=3.7
-- Surveyed test envelope. Only used for an otherwise unreachable side.
M.WIDE_OFFSET=4.25
local WIDE_ROAD_MARGIN=.55
local MAX_RECOVERY_OFFSET=3.85
M.MIN_ROAD_MARGIN=.30
M.CORNER_ROAD_MARGIN=.20
M.PACE_ROAD_MARGIN=.15
local PACE_TRACKING_RESERVE=.30
local abs,min,max,sqrt=math.abs,math.min,math.max,math.sqrt

local function clamp(x,lo,hi) return max(lo,min(hi,x)) end
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
local function sub(a,b) return {a[1]-b[1],a[2]-b[2],a[3]-b[3]} end

function M.advance(path,station)
  local distance=(station-path.station)%path.trackLength
  return distance>path.trackLength*.5 and distance-path.trackLength or distance
end

local function blendOffset(initial,target,slope,transition,distance)
  if distance<0 then return initial+slope*distance end
  local t=clamp(distance/transition,0,1)
  local t2,t3=t*t,t*t*t
  local blend=t3*(10+t*(-15+6*t))
  local hermiteSlope=t*(1-t)^3*(1+3*t)
  return initial+(target-initial)*blend+slope*transition*hermiteSlope
end

function M.offsetAt(path,distance)
  if path.anchors then
    local previous,offset,slope=0,path.initial,path.slope
    for _,anchor in ipairs(path.anchors) do
      if distance<=anchor.distance then
        return blendOffset(offset,anchor.offset,slope,anchor.distance-previous,distance-previous)
      end
      previous,offset,slope=anchor.distance,anchor.offset,0
    end
    return offset
  end
  return blendOffset(path.initial,path.target,path.slope,path.transition,distance)
end

function M.laneChangeLoad(path,distance)
  if path.recovery then return 1 end
  if distance>path.transition+4 then return 0 end
  local before=M.offsetAt(path,distance-4)
  local middle=M.offsetAt(path,distance)
  local after=M.offsetAt(path,distance+4)
  return clamp((max(before,middle,after)-min(before,middle,after))/.32,0,1)
end

function M.setAnchors(path,anchors)
  local previous=0
  for _,anchor in ipairs(anchors) do
    if anchor.distance<=previous then return nil end
    previous=anchor.distance
  end
  if #anchors==0 then return nil end
  path.anchors=anchors
  path.transition=previous
  path.target=anchors[#anchors].offset
  return path
end

-- surface.sampleAtStation returns a shared, cached row. This module builds
-- the lane line by editing the row, so it copies the row before the first
-- write; a call that returns early leaves the cached row untouched.
local function privateRow(row)
  local copy={}
  for key,value in pairs(row) do copy[key]=value end
  return copy
end

local function point(surface,path,station)
  local row=surface.sampleAtStation(station)
  if not row then return nil end
  local offset=M.offsetAt(path,M.advance(path,station))
  return {row.preferred[1]+row.lateral[1]*offset,row.preferred[2]+row.lateral[2]*offset,
    row.preferred[3]+row.lateral[3]*offset},row,offset
end

function M.sample(surface,path,station)
  local position,row,offset=point(surface,path,station)
  if not position then return nil end
  local distance=M.advance(path,station)
  if path.paceLine and (distance < -2.5 or distance > path.transition+2.5) then return row,0 end
  local owned
  if path.paceLine then
    row=privateRow(row);owned=true
    local baseline=dot(row.left,sub(row.preferred,row.center))
    row.paceBaseClearance=min(row.high-baseline,baseline-row.low)
  end
  local parallel=path.paceLine and offset==M.offsetAt(path,distance-2.5) and offset==M.offsetAt(path,distance+2.5)
  if path.gripLimited and (parallel or distance>=path.transition+.5) then
    -- A settled lane is a parallel curve. Second differences of the offset
    -- spline across survey knots can invent lateral load on a straight.
    local scale=1-row.kL*offset
    if scale<=.2 then return nil end
    if not owned then row=privateRow(row);owned=true end
    if path.paceLine then row.pathDistanceScale=scale end
    row.kL,row.kN=row.kL/scale,row.kN/scale
    row.preferred=position
    return row,offset
  end
  local step=path.gripLimited and 2.5 or .5
  local before,beforeRow=point(surface,path,station-step)
  local after,afterRow=point(surface,path,station+step)
  if not before or not after then return nil end
  local tangent=sub(after,before)
  local lengthSq=dot(tangent,tangent)
  if lengthSq<1e-6 then return nil end
  local length=sqrt(lengthSq)
  if not owned then row=privateRow(row);owned=true end
  if path.paceLine then
    local base=sub(afterRow.preferred,beforeRow.preferred)
    row.pathDistanceScale=length/max(.1,sqrt(dot(base,base)))
  end
  local current=position
  local baseL,baseN=0,0
  if path.gripLimited then
    -- Keep surveyed turn and crest curvature. Estimate only the change from
    -- the lateral displacement over five metres so a change in bank slope
    -- at a survey knot does not look like a sudden loss of tire load.
    before=sub(before,beforeRow.preferred)
    after=sub(after,afterRow.preferred)
    current=sub(position,row.preferred)
    baseL,baseN=row.kL,row.kN
  end
  local acceleration={after[1]-2*current[1]+before[1],after[2]-2*current[2]+before[2],
    after[3]-2*current[3]+before[3]}
  local baseScale=4*step*step
  row.kL=(baseL*baseScale+4*dot(acceleration,row.lateral))/lengthSq
  row.kN=(baseN*baseScale+4*dot(acceleration,row.up))/lengthSq
  row.tangent={tangent[1]/length,tangent[2]/length,tangent[3]/length}
  row.preferred=position
  return row,offset
end

local function paceRoadMargin(row,position,right,halfWidth,kerbs)
  if not row or row.junction or not row.roadLow or not row.roadHigh then return nil end
  local low,high=row.roadLow,row.roadHigh
  if kerbs then
    low=low-(row.exitKerbRightM or 0)
    high=high+(row.exitKerbLeftM or 0)
  end
  local offset=dot(row.left,sub(position,row.center))
  local width=right and halfWidth*abs(dot(row.left,right)) or halfWidth
  local left,starboard=high-offset-width,offset-low-width
  return min(left,starboard),left<starboard and 1 or -1
end

function M.paceBodyMargin(surface,row,front,direction,right,width,length,kerbs)
  local margin,side=paceRoadMargin(row,front,right,width*.5,kerbs)
  if not margin then return nil end
  local rear={front[1]-direction[1]*length,front[2]-direction[2]*length,front[3]-direction[3]*length}
  local rearStation=row.s-dot(row.tangent,direction)*length/max(.5,row.parameterSpeed or 1)
  local rearMargin,rearSide=paceRoadMargin(surface.sampleAtStation(rearStation),rear,right,width*.5,kerbs)
  if not rearMargin then return nil end
  if rearMargin<margin then return rearMargin,rearSide end
  return margin,side
end

function M.pacePathMargin(surface,path,station,width,length,error,checkFootprint)
  local row=M.sample(surface,path,station)
  if not row then return nil end
  local lever=surface.profile.steeringCalibration.frontReferenceToRearAxleM
  local direction,right=surface.frontBodyFrame(row.tangent,row.up,row.kL,lever)
  local p,l=row.preferred,row.lateral
  local front={p[1]+error*l[1],p[2]+error*l[2],p[3]+error*l[3]}
  local margin,side=M.paceBodyMargin(surface,row,front,direction,right,width,length,path.exitKerbs)
  if checkFootprint and margin and surface.footprint then
    local footprint=surface.footprint(front,direction,right,width,length,path.exitKerbs,true)
    if not footprint.complete then return nil end
    margin=min(margin,footprint.minClearanceL,footprint.minClearanceR)
  end
  return margin,side
end

function M.checkPaceLine(surface,path,width,length,step)
  local clearance=math.huge
  local segments=math.ceil(path.transition/step)
  for i=0,segments do
    local station=path.station+path.transition*i/segments
    local margin=M.pacePathMargin(surface,path,station,width,length,0,step<=.5)
    if not margin or margin<M.PACE_ROAD_MARGIN+PACE_TRACKING_RESERVE then return nil end
    clearance=min(clearance,margin)
  end
  return clearance
end

function M.build(surface,reference,initial,target,slope,speed,commitment)
  local length=surface.profile and surface.profile.lengthM
  if not length or length<=0 then return nil end
  return {station=reference.s,trackLength=length,initial=initial,target=target,slope=clamp(slope,-.06,.06),
    transition=clamp(max(20,speed*1.15,sqrt(abs(target-initial)*max(1,speed*speed)*1.15)),20,85),
    commitment=commitment}
end

-- The installed steering calibration maps positive input to right turn.
function M.steeringInput(points,angle)
  if angle>=points[1].wheelAngleRad then return points[1].input end
  for i=2,#points do
    local a,b=points[i-1],points[i]
    if angle>=b.wheelAngleRad then
      local t=(angle-a.wheelAngleRad)/(b.wheelAngleRad-a.wheelAngleRad)
      return a.input+t*(b.input-a.input)
    end
  end
  return points[#points].input
end

function M.steeringRate(speed)
  return clamp(2.05-.027*speed,.36,2.05)
end

function M.steeringSpeedLimit(calibration,before,after,step,speed)
  local wheelbase=calibration.wheelbaseM
  local first=M.steeringInput(calibration.points,math.atan(wheelbase*before))
  local last=M.steeringInput(calibration.points,math.atan(wheelbase*after))
  local demand=abs(last-first)/step
  if demand*speed<=.85*M.steeringRate(speed) then return speed end
  local low,high=0,speed
  for _=1,8 do
    local trial=(low+high)*.5
    if demand*trial<=.85*M.steeringRate(trial) then low=trial else high=trial end
  end
  return low
end

-- Use the same bank, load, aero and tire condition as the trajectory
-- planner, with more lateral reserve for a path shared with traffic.
local function lateralSpeedLimit(surface,forceRow,speed,laneChangeLoad)
  local function feasible(testSpeed)
    local _,normal,lateral,mu=surface.forceBudget(testSpeed*testSpeed,forceRow)
    return normal>=(surface.profile.minimumNormalLoadG or .50)*9.80665
      and abs(lateral)<=(1-.16*laneChangeLoad)*mu*normal
  end
  if feasible(speed) then return nil end
  local low,high=0,speed
  for _=1,8 do
    local trial=(low+high)*.5
    if feasible(trial) then low=trial else high=trial end
  end
  return low
end

local function trafficClearance(traffic,travel,offset,earlier,later,width,halfLength,returnGap)
  local minimum=math.huge
  for _,other in ipairs(traffic) do
    local first=other.forward+other.speed*earlier
    local last=other.forward+other.speed*later
    local buffer=halfLength+other.halfLength+(returnGap or (1.5+min(4,later*.65)))
    if travel>min(first,last)-buffer and travel<max(first,last)+buffer then
      local firstOffset=other.offset+other.lateralSpeed*min(earlier,.7)-offset
      local lastOffset=other.offset+other.lateralSpeed*min(later,.7)-offset
      local separation=firstOffset*lastOffset<=0 and 0 or min(abs(firstOffset),abs(lastOffset))
      local clearance=separation-width-other.halfWidth
      if clearance<.35 then return nil,other.id end
      minimum=min(minimum,clearance)
    end
  end
  return minimum
end

function M.earliestArrival(distance,speed,departure)
  if not departure then return distance/speed end
  local maxSpeed,accel=departure.speed,departure.acceleration
  local accelerationDistance=(maxSpeed^2-speed^2)/(2*accel)
  if distance<=accelerationDistance then
    return 2*distance/(speed+sqrt(speed^2+2*accel*distance))
  end
  return (maxSpeed-speed)/accel+(distance-accelerationDistance)/maxSpeed
end

function M.straightJunctionBounds(surface,station)
  local route=surface.sampleAtStation(station)
  if not route or abs(route.kL)>.0015 or not route.roadLow or not route.roadHigh then return nil end
  local base=dot(route.left,sub(route.preferred,route.center))
  local low,high=route.roadLow-base,route.roadHigh-base
  for _,direction in ipairs({-1,1}) do
    local edge
    for distance=5,40,5 do
      local sample=surface.sampleAtStation(station+direction*distance)
      if not sample or abs(sample.kL)>.0015 or dot(sample.tangent,route.tangent)<.999 then return nil end
      if not sample.junction then edge=sample;break end
    end
    if not edge or not edge.roadLow or not edge.roadHigh then return nil end
    local preferred=dot(edge.left,sub(edge.preferred,edge.center))
    low=max(low,edge.roadLow-preferred)
    high=min(high,edge.roadHigh-preferred)
  end
  return low+base,high+base
end

-- Extra offset is discretionary. Require room through the estimated
-- point of clearing the rival, plus the first part of a checked return.
-- This road-only screen supplements the live traffic and grip forecasts.
function M.roomToClear(surface,station,ego,rival,target)
  local closing=ego.speed-rival.speed
  if closing<=0 then return false end
  local gain=rival.forward+ego.length*.5+rival.halfLength+7+min(3,max(1,ego.speed*.05))
  local distance=ego.speed*(gain/closing+1.2)
  if distance>410 then return false end
  local n=math.ceil(distance/5)
  for i=0,n do
    local row=surface.sampleAtStation(station+distance*i/n)
    if not row or row.junction or not row.roadHigh or not row.roadLow then return false end
    local side=dot(row.left,sub(row.preferred,row.center))+target*dot(row.left,row.lateral)
    if min(row.roadHigh-side,side-row.roadLow)-ego.width*.5<WIDE_ROAD_MARGIN then return false end
  end
  return true
end

function M.check(surface,path,ego,traffic,braking,progress,horizon,allowSlow,condition,departure,aeroScale)
  M.surfaceReason=nil
  if not path then M.surfaceReason='no_path';return nil,'surface' end
  progress=progress or 0
  local length=horizon or max(path.transition-progress+18,ego.speed*1.15)
  local width,halfLength=ego.width*.5,ego.length*.5
  local minimumClearance=math.huge
  local speedLimit=math.huge
  local maxOffset=max(path.recovery and MAX_RECOVERY_OFFSET or path.offsetLimit or M.MAX_OFFSET,abs(path.initial))
  local roadReserve=M.MIN_ROAD_MARGIN
  if path.kind=='late_apex' or path.kind=='inside_brake' or path.kind=='switchback' then
    -- A corner attack line runs closer to the edge than a settled lane does.
    -- The body still has to stay inside the road; the extra half metre of
    -- reserve on top of the settled margin is what failed every dive.
    roadReserve=min(roadReserve,M.CORNER_ROAD_MARGIN)
  end
  local wider=path.wideLane
  if wider then
    if not surface.frontBodyFrame or not surface.profile.steeringCalibration
      or not surface.profile.steeringCalibration.frontReferenceToRearAxleM then return nil,'surface' end
    roadReserve=WIDE_ROAD_MARGIN
  end
  local segments=math.ceil(length/(wider and 2 or 3))
  local previousCurvature
  local steering=surface.profile.steeringCalibration
  local modeledGrip=not path.kind and condition and surface.forceBudget
  local samples=modeledGrip and {}
  for i=0,segments do
    local travel=length*i/segments
    local station=path.station+progress+travel
    local row,offset=M.sample(surface,path,station)
    if not row then M.surfaceReason='not_row';return nil,'surface' end
    if not row.roadHigh then M.surfaceReason='no_roadHigh';return nil,'surface' end
    if not row.roadLow then M.surfaceReason='no_roadLow';return nil,'surface' end
    local roadLow,roadHigh=row.roadLow,row.roadHigh
    if row.junction then
      if wider then return nil,'road_clearance' end
      -- Use only width shared by the verified straight on both sides.
      -- Recovery and corner-specific paths need verified geometry throughout.
      local settled=path.settledJunction and progress>=path.transition and abs(path.target)>=.5
      roadLow=nil
      if not path.recovery and not path.kind and (settled or path.verifiedStraightJunctions) then
        roadLow,roadHigh=M.straightJunctionBounds(surface,station)
      end
      if not roadLow then M.surfaceReason='junction';return nil,'surface' end
    end
    local lateral=row.lateral
    local front=dot(row.left,sub(row.preferred,row.center))
    local direction,right=row.tangent,nil
    if surface.frontBodyFrame and steering and steering.frontReferenceToRearAxleM then
      direction,right=surface.frontBodyFrame(row.tangent,row.up,row.kL,steering.frontReferenceToRearAxleM)
    end
    local rear=front-dot(row.left,direction)*ego.length
    local projectedWidth=right and width*abs(dot(row.left,right)) or width
    local edge=min(roadHigh-max(front,rear),min(front,rear)-roadLow)-projectedWidth
    if wider then
      -- Compare the rear corners with the road at the rear axle end.
      -- Checking the front cross-section twice misses a narrowing verge.
      local rearMargin=M.paceBodyMargin(surface,row,row.preferred,direction,right,ego.width,ego.length,false)
      if not rearMargin then return nil,'road_clearance' end
      edge=min(edge,rearMargin)
    end
    if edge<roadReserve then return nil,'road_clearance' end
    if abs(offset)>maxOffset+.001 then return nil,'unreachable_offset' end
    local speed=max(5,ego.speed)
    local localLimit=speed
    if previousCurvature then
      local delta=abs(row.kL-previousCurvature)
      local wheelbase=steering and steering.wheelbaseM or 2.65
      local maxRateSpeed=.46*(length/segments)/max(.0001,delta*wheelbase)
      if modeledGrip then
        localLimit=steering and steering.points
          and M.steeringSpeedLimit(steering,previousCurvature,row.kL,length/segments,speed) or min(speed,maxRateSpeed)
      elseif path.kind then
        if speed>maxRateSpeed then
          if not allowSlow then return nil,'steering_rate' end
          speedLimit=min(speedLimit,maxRateSpeed)
        end
      elseif delta>.012 then
        return nil,'transition_curvature'
      end
    end
    -- Corner tactics use the planner's combined tyre-force solve on the
    -- sampled path. Remaining longitudinal braking is not a lateral limit.
    local forceRow
    if modeledGrip then
      forceRow={kL=row.kL,kN=row.kN,up=row.up,lateral=row.lateral,
        conditionScale=condition,frictionMult=1,gripReserve=.93,maximumCompression=.25*9.80665,aeroScale=aeroScale}
      local lateralLimit=lateralSpeedLimit(surface,forceRow,speed,M.laneChangeLoad(path,progress+travel))
      if lateralLimit then localLimit=min(localLimit,lateralLimit) end
      if localLimit<5 then return nil,'transition_grip' end
    elseif not path.kind and abs(row.kL)*speed*speed>braking*.73 then
      if not allowSlow then return nil,'transition_curvature' end
      speedLimit=min(speedLimit,sqrt(braking*.73/abs(row.kL)))
    end
    previousCurvature=row.kL
    if modeledGrip then
      samples[#samples+1]={travel=travel,offset=offset,speed=localLimit,forceRow=forceRow,
        supported=path.joint and not row.junction and edge>=.45 and abs(row.kN)<.0015}
    else
      local elapsed=travel/speed
      local clearance,obstacle=trafficClearance(traffic,travel,offset,M.earliestArrival(travel,speed,departure),elapsed,width,halfLength,path.returnGap)
      if not clearance then return nil,'traffic_clearance',nil,obstacle end
      minimumClearance=min(minimumClearance,clearance)
    end
    minimumClearance=min(minimumClearance,edge)
  end
  if modeledGrip then
    local step=length/segments
    -- Test whether the measured speed can reach a downstream bend at the
    -- required speed. Occupancy includes both arrival estimates.
    for i=#samples-1,1,-1 do
      local entry,exit=samples[i],samples[i+1]
      local decel=braking*.65
      if entry.supported and exit.supported and entry.speed^2>exit.speed^2+2*step*decel then
        -- Avoid scheduling another early brake just for changing lanes.
        -- Credit the additional braking only when both ends have spare grip
        -- at their planned speeds, and keep the traffic and steering checks.
        local entryGrip=surface.forceBudget(entry.speed^2,entry.forceRow)
        local exitGrip=surface.forceBudget(exit.speed^2,exit.forceRow)
        decel=max(decel,min(braking*.88,entryGrip*.87,exitGrip*.87))
      end
      entry.speed=min(entry.speed,sqrt(exit.speed^2+2*step*decel))
    end
    if samples[1].speed+1e-4<ego.speed then
      if not allowSlow then return nil,'transition_grip' end
      speedLimit=min(speedLimit,samples[1].speed)
    end
    local elapsed=0
    for i,sample in ipairs(samples) do
      local earlier=M.earliestArrival(sample.travel,max(5,ego.speed),departure)
      if i>1 then elapsed=elapsed+2*step/max(2,sample.speed+samples[i-1].speed) end
      local clearance,obstacle=trafficClearance(traffic,sample.travel,sample.offset,earlier,elapsed,width,halfLength,path.returnGap)
      if not clearance then return nil,'traffic_clearance',nil,obstacle end
      minimumClearance=min(minimumClearance,clearance)
    end
  end
  return minimumClearance,nil,speedLimit<math.huge and speedLimit or nil
end

return M
