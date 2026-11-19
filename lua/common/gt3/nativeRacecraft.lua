-- Tactical lane intent. Tyre-force and obstacle limits remain with the planner.
local M={}
local abs,min,max=math.abs,math.min,math.max
function M.reset() M.side=nil;M.base=nil;M.offset=0;M.clearTime=0;M.passOpponent=nil;M.passAge=0;M.state={mode='racing_line'} end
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
  if min(separation,M.roadLength-separation)<=150 then return true end
  if a.preferred and b.preferred and abs(a.preferred[3]-b.preferred[3])>4 then return false end
  return nil
end
-- Compare separation normal to the car's road plane, not global altitude.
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
  if parameters.gt3RaceEnabled and parameters.gt3RacecraftAttack then return .6,.15 end
  return 2,1
end
function M.allowPassThrottle(parameters,plan,lastThrottle,currentThrottle,alternativeThrottle,delta)
  local trafficLimited=(plan.trafficTargetSpeed or math.huge)+.5<(plan.originaltargetSpeed or 0)
  -- Allow a traffic-limited attack to pass the throttle gates while keeping
  -- speed, time, clearance and grip checks. When attacking in traffic, the
  -- alternative throttle should not be blocked just because it differs from
  -- the current throttle by a fixed delta.
  if parameters.gt3RaceEnabled and parameters.gt3RacecraftAttack and trafficLimited then
    -- Traffic braking is a reason to pass, and a full-throttle alternative
    -- cannot request more than the already-saturated main throttle.
    return alternativeThrottle>=currentThrottle-.02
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
function M.commitPass(objects,ego)
  if M.passOpponent then return end
  local nearest=math.huge
  for _,car in ipairs(objects or {}) do
    local p=car.posMiddle or car.pos
    if p then
      local forward=(p.x-ego.pos.x)*ego.dirVec.x+(p.y-ego.pos.y)*ego.dirVec.y+(p.z-ego.pos.z)*ego.dirVec.z
      if car.id and forward>-ego.length and forward<nearest then nearest=forward;M.passOpponent=car.id;M.passAge=0 end
    end
  end
end
function M.holdPass(objects,ego,dt)
  M.passAge=M.passAge+max(0,dt)
  if M.passOpponent and M.passAge<8 then
    for _,car in ipairs(objects or {}) do
      if car.id==M.passOpponent then
        local p=car.posMiddle or car.pos
        if p then
          local forward=(p.x-ego.pos.x)*ego.dirVec.x+(p.y-ego.pos.y)*ego.dirVec.y+(p.z-ego.pos.z)*ego.dirVec.z
          if forward>-(ego.length+(car.length or ego.length))*.5-3 and forward<100 then return true end
        end
      end
    end
  end
  M.passOpponent=nil;return false
end
function M.followingLimit(objects,ego,braking)
  local limit,reading=math.huge,nil
  local a=max(.5,braking)
  for _,car in ipairs(objects or {}) do
    local p=car.posMiddle or car.pos
    if p and car.vel then
      local dx,dy,dz=p.x-ego.pos.x,p.y-ego.pos.y,p.z-ego.pos.z
      local forward=dx*ego.dirVec.x+dy*ego.dirVec.y+dz*ego.dirVec.z
      local lateral=dx*ego.rightVec.x+dy*ego.rightVec.y+dz*ego.rightVec.z
      local otherHalf=(car.length or ego.length)*.5
      -- Two gates that the old cone test lacked, both from the cockpit
      -- complaints (phantom braking, and braking the moment a pass overlaps):
      --
      -- 1. Same road only. A car on a stacked or parallel piece of tarmac
      --    that happens to sit inside the forward cone is not in our path.
      --    The Nordschleife doubles back on itself constantly and the
      --    elevation test alone (|dz|<3) does not separate every switchback.
      --    roadRelation returns nil when no projection is loaded, so unknown
      --    is still allowed - this only ever removes known-alien traffic.
      --
      -- 2. A car whose rear bumper is not yet ahead of ours is alongside, not
      --    a leader. ego.pos is the front reference, so the old forward>0
      --    test already admitted cars overlapping our front axle, and the
      --    gap then collapsed to zero: the target dropped to the other car's
      --    speed and the pass died exactly when overlap was achieved.
      if M.roadRelation(ego,p)~=false and forward>otherHalf+.8 then
        local leading=max(0,car.vel.x*ego.dirVec.x+car.vel.y*ego.dirVec.y+car.vel.z*ego.dirVec.z)
        local closing=max(0,(ego.speed or 0)-leading)
        local horizon=min(1.5,max(0,forward)/max(1,closing))
        local ev=ego.vel or {x=0,y=0,z=0}
        local relativeLateral=(car.vel.x-ev.x)*ego.rightVec.x+(car.vel.y-ev.y)*ego.rightVec.y+(car.vel.z-ev.z)*ego.rightVec.z
        local projected=lateral+relativeLateral*horizon
        local swept=lateral*projected<=0 and 0 or min(abs(lateral),abs(projected))
        if forward<100 and abs(dz)<3 and swept<(ego.width+(car.width or ego.width))*.5+.2 then
          -- ego.pos is the front reference; subtract only the other half-body.
          local gap=max(0,forward-otherHalf-.8)
          -- Relative closing distance: reaction*vRel + vRel^2/(2*a).
          -- A nearby car at the same speed is not a reason to brake. Once
          -- laterally clear, the overtaking car has no following constraint.
          local relative=math.sqrt((a*.35)^2+2*a*gap)-a*.35
          local candidate=leading+relative
          if candidate<limit then limit=candidate;reading={speedMps=candidate,gapM=gap,vehicleId=car.id} end
        end
      end
    end
  end
  return reading
end
function M.update(plan,ego,parameters,objects,dt)
  if not parameters.gt3RaceEnabled or ego.speed<12 then M.reset();return nil end
  local behind,alongside,established=false,false,false
  for _,car in ipairs(objects or {}) do
    local p=car.posMiddle or car.pos
    if p then
      local dx,dy,dz=p.x-ego.pos.x,p.y-ego.pos.y,p.z-ego.pos.z
      local longitudinal=dx*ego.dirVec.x+dy*ego.dirVec.y+dz*ego.dirVec.z
      local lateral=dx*ego.rightVec.x+dy*ego.rightVec.y+dz*ego.rightVec.z
      if abs(dz)<3 then
        local bodyWidth=(ego.width+(car.width or ego.width))*.5
        local overlap=(ego.length+(car.length or ego.length))*.5+2
        -- Keep the passing path through the clearance margin too. Rejoining
        -- as soon as bodies are barely separated can steer into the other car.
        if abs(longitudinal)<overlap and abs(lateral)<bodyWidth+2.5 then
          alongside=true
          -- Established: their centre is level with ours and there is real
          -- body overlap. The cover move has already failed at that point;
          -- holding it just squeezes both cars, so stop fighting and let the
          -- racing line come back. Defence is one move, then hold.
          if abs(longitudinal)<max(2,ego.length*.3) and abs(lateral)>bodyWidth*.75 then established=true end
        end
        local gap=-longitudinal/max(10,ego.speed)
        if abs(lateral)<bodyWidth+1 and longitudinal < -max(12,ego.length*2) and gap>.4 and gap<1.25 then behind=true end
      end
    end
  end
  local threat=behind and parameters.gt3RacecraftDefend==true and not parameters.gt3RacecraftAttack
  if threat or alongside then M.clearTime=0 else M.clearTime=M.clearTime+dt end
  -- Choose one inside cover before the opponent overlaps, then keep that lane.
  -- Native side avoidance can still create room; this policy never chooses a
  -- fresh blocking direction once a car is alongside.
  if threat and not alongside and not M.side and abs(plan[1].curvature or 0)*ego.speed^2<.35*9.80665 then
    local distance=0
    for i=2,plan.planCount do
      distance=distance+(plan[i-1].length or 0)
      local p=plan[i].posOrig or plan[i].pos
      if p and distance>25 then
        local turn=(p.x-ego.pos.x)*ego.rightVec.x+(p.y-ego.pos.y)*ego.rightVec.y
        if abs(turn)>2 then
          M.side=turn>0 and 1 or -1
          M.base=plan[2].lateralXnorm or 0
          break
        end
      end
      if distance>100 then break end
    end
  end
  local desired=M.side and M.clearTime<1 and not established and M.side*.7 or 0
  if not alongside or established then
    local step=max(0,dt)*.6
    M.offset=M.offset+max(-step,min(step,desired-M.offset))
  end
  if abs(M.offset)<1e-5 and desired==0 then M.side=nil;M.base=nil end
  M.state={mode=established and 'yield_alongside' or (alongside and 'hold_lane' or (M.side and 'cover_inside' or 'racing_line')),
    side=M.side,offsetM=M.offset,alongside=alongside,established=established,threatBehind=behind}
  if not M.side then return nil end
  local n=plan[2]
  local available=max(0,(n.halfWidth or 0)-ego.width*.5-(parameters.gt3RoadEdgeClearance or .5))
  return max(-available,min(available,(M.base or 0)+M.offset))
end
return M
