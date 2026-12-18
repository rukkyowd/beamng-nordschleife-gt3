-- Tactical lane intent. Tyre-force and obstacle limits remain with the planner.
local M={}
local awareness=require('gt3/nativeObstacleAwareness')
local ROAD_HEIGHT=2
M.THREAT_SCORE=1
-- Speed-scaled minimum following gap. A GT3 needs roughly half a second to
-- react to the car ahead; at 60 m/s that is a 33 m gap. The stopping envelope
-- alone let a matched-speed train settle at 6-15 m, less than one reaction
-- time, so any lift or bump put two cars in contact. The correction is capped
-- to a lift, not a brake, so opening the gap never shocks the car behind.
local FOLLOW_GAP_MIN=7
local FOLLOW_GAP_MAX=45
local FOLLOW_GAP_TIME=.55
local FOLLOW_GAP_GAIN=.35
local FOLLOW_GAP_CLOSE_MAX=6
local FOLLOW_GAP_LIFT_MAX=4.5
local PASS_TIMEOUT=12
local PASS_OBSERVATION_GRACE=.75
local OVERLAP_OBSERVATION_GRACE=1.25
local DEFEND_HOLD=3
-- A caught car is an overtake target even when the attacker is no longer
-- closing on it. Waiting for closing speed to reappear makes the attacker
-- match the leader's pace and kills the run before the lane move starts.
local OVERTAKE_RANGE=65
local OVERTAKE_PULL_AWAY=-2.5
local abs,min,max=math.abs,math.min,math.max
function M.desiredFollowingGap(speed)
  return max(FOLLOW_GAP_MIN,min(FOLLOW_GAP_MAX,(tonumber(speed) or 0)*FOLLOW_GAP_TIME))
end
function M.followingSpacingSpeed(leadSpeed,gap,speed)
  local correction=max(-FOLLOW_GAP_LIFT_MAX,min(FOLLOW_GAP_CLOSE_MAX,
    ((tonumber(gap) or 0)-M.desiredFollowingGap(speed or leadSpeed))*FOLLOW_GAP_GAIN))
  return max(0,(tonumber(leadSpeed) or 0)+correction)
end
function M.reset() M.side=nil;M.base=nil;M.offset=0;M.clearTime=0;M.holdBase=nil;M.holdClear=0;M.holdPositive=false;M.holdNegative=false;M.passOpponent=nil;M.passAge=0;M.passOverlapped=false;M.passUnseen=0;M.passReleaseReason=nil;M.defendHold=0;M.state={mode='racing_line'} end
M.reset()
-- Road-frame projection handed over by the planner. Used only to tell
-- same-road traffic apart from vehicles on a stacked or distant piece of tarmac.
function M.setRoadProjection(project,length)
  M.roadProjection=type(project)=='function' and project or nil
  M.roadLength=type(length)=='number' and length>0 and length or nil
end
function M.roadRelation(ego,position)
  if not M.roadProjection or not M.roadLength then return nil end
  local a,b=M.roadProjection(ego.pos),M.roadProjection(position)
  if not a or not b or type(a.s)~='number' or type(b.s)~='number' then return nil end
  local separation=abs(a.s-b.s)%M.roadLength
  local along=min(separation,M.roadLength-separation)
  -- A projection can select the same ribbon for an overhead vehicle. Check
  -- the height above each local road plane before accepting that match.
  if a.center and b.center then
    local egoHeight=ego.pos.z-a.center[3]
    local otherHeight=position.z-b.center[3]
    if abs(egoHeight-otherHeight)>ROAD_HEIGHT then return false end
  end
  if along<=150 then return true end
  -- Remote station IDs alone do not prove clearance: at-grade crossings
  -- and wide junction aprons can still contain a conflicting vehicle.
  if a.preferred and b.preferred and abs(a.preferred[3]-b.preferred[3])>ROAD_HEIGHT then return false end
  return nil
end
-- Compare separation normal to the car's road plane, not global altitude.
-- This retains nearby cars on a grade while rejecting vertically stacked
-- roads. Curved-road/topology awareness remains a separate constraint.
function M.withinRoadHeight(ego,position,tolerance)
  local related=M.roadRelation(ego,position)
  if related~=nil then return related end
  local dx,dy,dz=position.x-ego.pos.x,position.y-ego.pos.y,position.z-ego.pos.z
  local up=ego.upVec
  if up then
    local magnitude=math.sqrt(up.x*up.x+up.y*up.y+up.z*up.z)
    if magnitude>1e-6 then return abs(dx*up.x+dy*up.y+dz*up.z)<tolerance*magnitude end
  end
  return abs(dz)<tolerance
end
function M.passMargins(parameters)
  -- Attack only buys a genuinely small speed/time margin. Two cars on the same
  -- plan otherwise run identical laps, so no pass can ever be completed.
  if parameters.gt3RaceEnabled and parameters.gt3RacecraftAttack then return .6,.15 end
  return 2,1
end
function M.allowPassAcceleration(lateralSq,geometricBrakeSq,availableSq,trafficAttack)
  local budgetSq=trafficAttack and availableSq*.7 or availableSq
  return lateralSq+geometricBrakeSq<budgetSq
end
function M.allowPassThrottle(parameters,plan,lastThrottle,currentThrottle,alternativeThrottle,delta,attackTraffic)
  local trafficLimited=(plan.trafficTargetSpeed or math.huge)+.5<(plan.originaltargetSpeed or plan.targetSpeed or 0)
  -- Allow a traffic-limited attack to pass the throttle gates while keeping
  -- speed, time, clearance and grip checks. When attacking in traffic, the
  -- alternative throttle should not be blocked just because it differs from
  -- the current throttle by a fixed delta.
  if parameters.gt3RaceEnabled and parameters.gt3RacecraftAttack and (trafficLimited or attackTraffic) then
    -- Traffic braking is a reason to pass, and a full-throttle alternative
    -- cannot request more than the already-saturated main throttle.
    return alternativeThrottle<math.huge
  end
  -- When not attacking in traffic, require alternative throttle to exceed
  -- current by a small delta, unless the last throttle was positive or we're
  -- at the target speed matching the traffic target.
  return (lastThrottle>0 or plan.targetSpeed==plan.trafficTargetSpeed)
    and alternativeThrottle<math.huge and alternativeThrottle>min(currentThrottle+delta,1)
end
function M.allowPassLateralForce(force)
  if M.holdBase==nil then return true end
  return (force>1e-6 and not M.holdPositive) or (force< -1e-6 and not M.holdNegative)
end
-- Offsets use the ego front reference. The signed centre separation
-- makes the same clearance rule work for a successful or abandoned pass.
function M.vehicleRelation(ego,car)
  local p=car.posMiddle or car.pos
  if not p or not M.withinRoadHeight(ego,p,ROAD_HEIGHT) then return nil end
  local dx,dy,dz=p.x-ego.pos.x,p.y-ego.pos.y,p.z-ego.pos.z
  local forward=dx*ego.dirVec.x+dy*ego.dirVec.y+dz*ego.dirVec.z
  local lateral=dx*ego.rightVec.x+dy*ego.rightVec.y+dz*ego.rightVec.z
  local width=(ego.width+(car.width or ego.width))*.5
  local longitudinal=forward+ego.length*.5
  local bodyLength=(ego.length+(car.length or ego.length))*.5
  local closing=0
  if car.vel then
    local otherSpeed=car.vel.x*ego.dirVec.x+car.vel.y*ego.dirVec.y+car.vel.z*ego.dirVec.z
    closing=longitudinal>=0 and (ego.speed or 0)-otherSpeed or otherSpeed-(ego.speed or 0)
  end
  return forward,lateral,longitudinal,bodyLength,width,closing
end
-- A car ahead inside the overtaking window. Unlike trafficThreat() this does
-- not require the attacker to be closing: matching the leader's pace is the
-- state the pass has to start from, not a reason to keep following.
function M.overtakeTarget(ego,car,maxGap)
  maxGap=maxGap or OVERTAKE_RANGE
  local forward,lateral,longitudinal,_,width,closing=M.vehicleRelation(ego,car)
  if not forward or longitudinal<=0 or forward>maxGap then return false end
  if abs(lateral)>width+1 then return false end
  -- A car pulling clearly away is not a pass target. A car merely matching
  -- pace is: the attack pace and the offset lane supply the difference.
  if closing and closing<OVERTAKE_PULL_AWAY then return false end
  return true
end
function M.closeTargetAhead(objects,ego,maxGap)
  for _,car in ipairs(objects or {}) do
    if car.id and M.overtakeTarget(ego,car,maxGap) then return true end
  end
  return false
end
-- Start the move only when its own planned lane can carry the car through
-- the initial lateral transition without an immediate heavy turn or stop.
-- A committed car still holds its lane through the same conditions.
function M.canCommitOnApproach(plan,ego)
  if not plan or not plan.planCount or plan.planCount<3 then return false end
  local horizon=max(35,ego.speed*1.6)
  local speedSq=ego.speed*ego.speed
  local distance=0
  for i=1,plan.planCount-1 do
    local node=plan[i]
    local width=node.halfWidth
    local steeringLoad=abs(node.curvature or 0)*speedSq
    -- Start a pass only where the car still has grip in hand. 9.3 m/s2 is
    -- about .95 g, so a pass could begin while the tyres were already at the
    -- limit; 5.5 m/s2 keeps pull-outs on straights and gentle bends.
    if not width or width<ego.width*1.6 or steeringLoad>5.5 then return false end
    local speedLimit=min(node.gt3HorizontalSpeed or math.huge,node.gt3VerticalSpeed or math.huge)
    if speedLimit<ego.speed-2 and speedSq-speedLimit*speedLimit>6*max(5,distance) then return false end
    distance=distance+(node.length or 0)
    if distance>=horizon then return true end
  end
  return false
end

function M.commitPass(objects,ego)
  if M.passOpponent then return true end
  local function commit(matched)
    local nearest=math.huge
    for _,car in ipairs(objects or {}) do
      local forward,_,longitudinal=M.vehicleRelation(ego,car)
      local target
      if matched then target=M.overtakeTarget(ego,car)
      else target=M.trafficThreat(ego,car)>=M.THREAT_SCORE end
      if car.id and forward and longitudinal>0 and longitudinal<100 and forward<nearest and target then
        nearest=forward;M.passOpponent=car.id;M.passAge=0;M.passOverlapped=false;M.passUnseen=0;M.passReleaseReason=nil
      end
    end
  end
  -- Prefer a car that is actually closing, then fall back to a caught car
  -- running at the same pace. Committing to the matched car is what turns a
  -- passive follow into a completed pass.
  commit(false)
  if not M.passOpponent then commit(true) end
  return M.passOpponent~=nil
end
local function releasePass(reason)
  M.passOpponent=nil
  M.passReleaseReason=reason
  return false
end
function M.holdPass(objects,ego,dt)
  if not M.passOpponent then return false end
  dt=max(0,dt)
  M.passAge=M.passAge+dt
  for _,car in ipairs(objects or {}) do
    if car.id==M.passOpponent then
      local position=car.posMiddle or car.pos
      local forward,_,longitudinal,bodyLength=M.vehicleRelation(ego,car)
      if forward then
        M.passUnseen=0
        local clearance=bodyLength+ego.length
        if abs(longitudinal)<=bodyLength then M.passOverlapped=true end
        if longitudinal < -clearance then return releasePass('opponent_clear_behind') end
        if longitudinal > clearance and (M.passOverlapped or M.passAge>=PASS_TIMEOUT) then
          return releasePass('opponent_clear_ahead')
        end
        return true
      end
      if position and (M.roadRelation(ego,position)==false or abs(position.z-ego.pos.z)>ROAD_HEIGHT) then
        return releasePass('opponent_off_road_level')
      end
      break
    end
  end
  -- The traffic snapshot can omit an opponent briefly during a pass.
  -- Preserve the selected side until a fresh observation can prove clearance.
  M.passUnseen=M.passUnseen+dt
  local grace=M.passOverlapped and OVERLAP_OBSERVATION_GRACE or PASS_OBSERVATION_GRACE
  if M.passUnseen<grace then return true end
  return releasePass('opponent_observation_expired')
end
function M.trafficThreat(ego,car)
  local forward,lateral,longitudinal,bodyLength,width,closing=M.vehicleRelation(ego,car)
  if not forward or longitudinal<=0 then return 0 end
  -- Hold geometry pace next to a parallel car with a separate lane. An
  -- intersecting trajectory is still a collision hazard.
  local horizon=min(1.5,max(0,forward)/max(1,closing))
  local ev=ego.vel or {x=0,y=0,z=0}
  if not car.vel then return 0 end
  local relativeLateral=(car.vel.x-ev.x)*ego.rightVec.x+(car.vel.y-ev.y)*ego.rightVec.y+(car.vel.z-ev.z)*ego.rightVec.z
  local projected=lateral+relativeLateral*horizon
  local swept=lateral*projected<=0 and 0 or min(abs(lateral),abs(projected))
  -- Body widths are summed as half-widths. A car halfway out of the
  -- current lane can still intersect the body while it is being passed.
  if closing>2 and longitudinal<bodyLength*2 and swept<width-.15 then
    return max(M.THREAT_SCORE,awareness.vehicleThreat(closing,swept,width+.2))
  end
  return awareness.vehicleThreat(closing,swept,width+.2)
end
function M.defenseThreat(ego,car)
  local forward,lateral,longitudinal,bodyLength,width,closing=M.vehicleRelation(ego,car)
  -- Spot a real closing attacker while there is still time to choose and hold
  -- a defensive line. The old 1.5-car-length cutoff detected the threat only
  -- after the attacker was already close enough to overlap at racing speed.
  local gap=longitudinal and -longitudinal-bodyLength
  local lookahead=max(18,min(45,(ego.speed or 0)*.8))
  if not forward or longitudinal>=-bodyLength or gap>lookahead or closing<=2 then return 0 end
  return awareness.vehicleThreat(closing,abs(lateral),width)
end
function M.followingLimit(objects,ego,braking)
  local limit,reading=math.huge,nil
  local a=max(.5,braking)
  -- 0.35 s reaction is the racing figure. Attack mode used to add both a
  -- 0.15 s reaction and a 1.08x dive-brake boost, which read as phantom
  -- braking from behind and closed the gap too late to actually pass.
  local reaction=.35
  local desired=M.desiredFollowingGap(ego.speed)
  for _,car in ipairs(objects or {}) do
    local forward,lateral,_,_,bodyWidth,closing=M.vehicleRelation(ego,car)
    if forward and forward>0 and forward<100 and car.vel then
      -- ego.pos is the front reference; subtract only the other half-body.
      local gap=max(0,forward-(car.length or ego.length)*.5-.8)
      local score=M.trafficThreat(ego,car)
      -- A matched-speed car in my lane is still a following constraint. The
      -- closing-speed threat score is zero once the car has eased off, so
      -- gating the gap law on it released the constraint exactly when it was
      -- needed and let the train close again.
      local sameLane=abs(lateral or 0)<(bodyWidth or ego.width or 2)*.8
      -- A car already sliding back is not over-closing; do not slow it again.
      local held=sameLane and gap<desired+1 and (closing or 0)>=-.2
      if score>=M.THREAT_SCORE or held then
        local leading=max(0,car.vel.x*ego.dirVec.x+car.vel.y*ego.dirVec.y+car.vel.z*ego.dirVec.z)
        -- Relative closing distance: reaction*vRel + vRel^2/(2*a).
        -- Also protect a minimum time gap. The stopping envelope alone lets a
        -- matched-speed train settle into a tiny gap after a failed pass, which
        -- leaves no room for a lift, a bump, or a car stepping onto the brakes.
        -- Once laterally clear, the overtaking car has no following constraint.
        local relative=math.sqrt((a*reaction)^2+2*a*gap)-a*reaction
        local spacingTarget=M.followingSpacingSpeed(leading,gap,ego.speed)
        local candidate=min(leading+relative,spacingTarget)
        if candidate<limit then
          local approaching=max(0,ego.speed-leading)
          local brakeFraction=ego.speed>candidate and min(1,approaching^2/(2*max(.25,gap)*a)) or 0
          limit=candidate
          reading={speedMps=candidate,gapM=gap,vehicleId=car.id,threatScore=max(score,held and .5 or 0),brakeFraction=brakeFraction}
        end
      end
    end
  end
  return reading
end
-- Defence is one move, and it must happen where a move is safe: a verified
-- straight with room to hold a lane. Swerving inside in a chicane or against
-- a narrow corridor loses more time than it takes away from the attacker.
function M.isDefensibleStraight(plan,ego,lookaheadDist)
  if not plan or not plan.planCount or plan.planCount<2 then return false end
  lookaheadDist=lookaheadDist or 50
  local dist=0
  local maxCurvature=0.0025
  local spdSq=(ego.speed or 0)^2
  for i=1,plan.planCount do
    local n=plan[i]
    if n then
      dist=dist+(n.length or 0)
      local c=abs(n.curvature or 0)
      if c>maxCurvature then return false end
      if c*spdSq>0.30*9.80665 then return false end
      if (n.halfWidth or 4)<3.2 then return false end
      if dist>=lookaheadDist then break end
    end
  end
  return dist>=lookaheadDist
end
local function upcomingInside(plan)
  -- The target offset is applied along the plan's normal. At BeamNG plan
  -- nodes this can point opposite to the car's right vector.
  local a,b=plan[1],plan[2]
  local start,nextPoint=a.posOrig or a.pos,b.posOrig or b.pos
  if not start or not nextPoint or not b.normal then return nil end
  local dx,dy=nextPoint.x-start.x,nextPoint.y-start.y
  local length=math.sqrt(dx*dx+dy*dy)
  if length<.1 then return nil end
  local nx,ny=-dy/length,dx/length
  if nx*b.normal.x+ny*b.normal.y<0 then nx,ny=-nx,-ny end
  local distance=0
  for i=2,plan.planCount do
    distance=distance+(plan[i-1].length or 0)
    if distance>100 then break end
    local point=plan[i].posOrig or plan[i].pos
    if point and distance>25 then
      local turn=(point.x-start.x)*nx+(point.y-start.y)*ny
      if abs(turn)>2 then return turn>0 and 1 or -1 end
    end
  end
end
function M.update(plan,ego,parameters,objects,dt)
  if not parameters.gt3RaceEnabled then M.reset();return nil end
  local behind,alongside=false,false
  local threatScore=0
  M.defendHold=max(0,M.defendHold-max(0,dt))
  for _,car in ipairs(objects or {}) do
    local p=car.posMiddle or car.pos
    if p then
      local dx,dy,dz=p.x-ego.pos.x,p.y-ego.pos.y,p.z-ego.pos.z
      -- ego.pos is the front; compare body centres for symmetric overlap.
      local longitudinal=dx*ego.dirVec.x+dy*ego.dirVec.y+dz*ego.dirVec.z+ego.length*.5
      local lateral=dx*ego.rightVec.x+dy*ego.rightVec.y+dz*ego.rightVec.z
      if M.withinRoadHeight(ego,p,ROAD_HEIGHT) then
        local bodyWidth=(ego.width+(car.width or ego.width))*.5
        local overlap=(ego.length+(car.length or ego.length))*.5+2
        -- Keep the passing path through the clearance margin too. Rejoining
        -- as soon as bodies are barely separated can steer into the other car.
        -- A close car directly in the tow is still following, not alongside.
        -- Freezing both cars into that same narrow lane blocks the pull-out
        -- and can hold the attacker behind a braking defender into contact.
        -- Leave following/closing-speed protection active until lateral
        -- overlap is meaningful; genuine side-by-side cars still hold lane.
        if abs(longitudinal)<overlap and abs(lateral)>bodyWidth*.5 and abs(lateral)<bodyWidth+3.2 then
          alongside=true
          local normal=plan[2].normal or ego.rightVec
          local side=(dx+ego.dirVec.x*ego.length*.5)*normal.x
            +(dy+ego.dirVec.y*ego.length*.5)*normal.y+(dz+ego.dirVec.z*ego.length*.5)*normal.z
          if side>=0 then M.holdPositive=true else M.holdNegative=true end
        end
        local score=M.defenseThreat(ego,car)
        if score>=M.THREAT_SCORE then behind=true;threatScore=max(threatScore,score) end
      end
    end
  end
  local threat=behind and parameters.gt3RacecraftDefend==true and not parameters.gt3RacecraftAttack
  if alongside then
    M.holdClear=0
    if M.holdBase==nil then
      local a,b=plan[1],plan[2]
      local currentLat=b.lateralXnorm or 0
      local n=plan[2]
      local halfWidth=(n and n.halfWidth) or 4
      local edgeClearance=parameters.gt3RoadEdgeClearance or .70
      local maxChannel=max(0,halfWidth-ego.width*.5-edgeClearance)
      if a.posOrig and b.posOrig and b.normal then
        local dx,dy,dz=b.posOrig.x-a.posOrig.x,b.posOrig.y-a.posOrig.y,b.posOrig.z-a.posOrig.z
        local lengthSq=dx*dx+dy*dy+dz*dz
        local t=lengthSq>1e-9 and max(0,min(1,((ego.pos.x-a.posOrig.x)*dx+(ego.pos.y-a.posOrig.y)*dy+(ego.pos.z-a.posOrig.z)*dz)/lengthSq)) or 0
        local norm=b.normal;local nn=norm.x*norm.x+norm.y*norm.y+norm.z*norm.z
        if nn>1e-9 then currentLat=((ego.pos.x-a.posOrig.x-t*dx)*norm.x+(ego.pos.y-a.posOrig.y-t*dy)*norm.y+(ego.pos.z-a.posOrig.z-t*dz)*norm.z)/nn end
      end
      M.holdBase=max(-maxChannel,min(maxChannel,currentLat))
    end
  elseif M.holdBase~=nil then
    -- One second of continuous clearance is enough to rejoin: waiting longer
    -- leaves the car parked on the defensive line through the following
    -- corner, which is slower and exposes it to the next car.
    M.holdClear=M.holdClear+max(0,dt)
    if M.holdClear>=1.0 then M.holdBase=nil;M.holdPositive=false;M.holdNegative=false end
  end
  if threat or alongside then M.clearTime=0 else M.clearTime=M.clearTime+dt end
  -- Choose one inside cover before the opponent overlaps, then keep that lane.
  -- Defense is strictly gated to verified defensible straightaways to prevent
  -- defensive swerves in chicanes, esses, or high-curvature complexes.
  -- The low-speed gate only blocks a NEW move: a car already alongside still
  -- holds its actual lane (below), so slowing for traffic does not erase
  -- side-by-side awareness.
  if threat and ego.speed>=12 and M.holdBase==nil and not M.side and M.defendHold==0 and M.isDefensibleStraight(plan,ego,40) then
    local side=upcomingInside(plan)
    if side then
      M.side=side
      M.base=plan[2].lateralXnorm or 0
      M.defendHold=DEFEND_HOLD
    end
  end
  local n=plan[2]
  local halfWidth=(n and n.halfWidth) or 4
  local edgeClearance=parameters.gt3RoadEdgeClearance or .70
  local available=max(0,halfWidth-ego.width*.5-edgeClearance)
  -- Decisive inside line cover: 50-55% of track width toward inside, maintaining edge buffer
  local insideMargin=parameters.gt3DefensiveInsideOffset or min(available,max(1.8,halfWidth*.55))
  local desired=M.side and (M.clearTime<1 or M.defendHold>0) and (M.side*insideMargin) or 0
  if not alongside then
    local step=max(0,dt)*2.0 -- 2.0 m/s decisive move into defensive position
    M.offset=M.offset+max(-step,min(step,desired-M.offset))
  end
  if abs(M.offset)<1e-5 and desired==0 then M.side=nil;M.base=nil end
  M.state={mode=alongside and 'hold_lane' or (M.holdBase~=nil and 'hold_lane_clearance' or (M.side and 'cover_inside' or 'racing_line')),
    side=M.side,offsetM=M.offset,alongside=alongside,threatBehind=behind,threatScore=threatScore,laneTargetM=M.holdBase}
  if M.holdBase~=nil then
    return max(-available,min(available,M.holdBase))
  end
  if not M.side then return nil end
  return max(-available,min(available,(M.base or 0)+M.offset))
end
return M
