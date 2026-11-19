-- Road-boundary guard for opted-in native GT3 racers. No pedal overrides.
local M = {}
local min, max, sqrt = math.min, math.max, math.sqrt

function M.margin(width, parameters, original)
  if not parameters.gt3RaceEnabled then return original end
  return max(original, width * 0.5 + max(0, parameters.gt3RoadEdgeClearance or 0.5))
end

function M.bounds(halfWidth,width,parameters,laneLow,laneHigh)
  local usable=max(0,halfWidth-M.margin(width,parameters,0))
  local low=max(-usable,(laneLow or -math.huge)+width*.4)
  local high=min(usable,(laneHigh or math.huge)-width*.4)
  if low>high then
    -- A pinched/inconsistent lane must never widen the physical road corridor.
    local center=max(-usable,min(usable,(low+high)*.5))
    return center,center
  end
  return low,high
end

function M.enforcePlan(plan,ego,parameters)
  if not parameters.gt3RaceEnabled then return 0 end
  local apply=parameters.gt3EnforceFinalCorridor==true
  local changed=0
  -- Node 1 follows the actual car. Constrain the future path, not that anchor.
  for i=2,plan.planCount do
    local n=plan[i]
    if n.pos and n.posOrig and n.normal and n.halfWidth then
      local normal=n.normal
      local norm2=normal.x*normal.x+normal.y*normal.y+normal.z*normal.z
      if norm2>1e-9 then
        local offset=((n.pos.x-n.posOrig.x)*normal.x+(n.pos.y-n.posOrig.y)*normal.y+(n.pos.z-n.posOrig.z)*normal.z)/norm2
        local low,high=M.bounds(n.halfWidth,ego.width or 2,parameters,n.laneLimLeft,n.laneLimRight)
        local clipped=max(low,min(high,offset))
        local delta=clipped-offset
        if math.abs(delta)>1e-6 then
          if apply then
            n.pos.x=n.pos.x+normal.x*delta
            n.pos.y=n.pos.y+normal.y*delta
            n.pos.z=n.pos.z+normal.z*delta
            -- A clipped preferred point follows a different curve. Make the
            -- force solver evaluate that actual path rather than granting
            -- the original spline's cornering/braking authority.
            n.gt3SurfaceBlend=0
            if plan[i-1] then plan[i-1].gt3SurfaceBlend=0 end
            if plan[i+1] then plan[i+1].gt3SurfaceBlend=0 end
          end
          changed=changed+1
        end
        if apply then n.lateralXnorm=clipped end
      end
    end
  end
  -- Native curvature consumes these backward-facing segment vectors.
  if apply and changed>0 then
    for i=2,plan.planCount do
      local n=plan[i]
      n.vec:setSub2(plan[i-1].pos,n.pos);n.vec.z=0
      n.dirVec:setScaled2(n.vec,1/n.vec:lengthGuarded())
    end
  end
  plan.gt3CorridorMode=apply and 'experimental_apply' or 'shadow'
  plan.gt3CorridorProposedCorrections=changed
  plan.gt3CorridorCorrections=apply and changed or 0
  return plan.gt3CorridorCorrections
end

local function projection(p, a, b)
  local dx, dy = b.x-a.x, b.y-a.y
  local l2 = dx*dx+dy*dy
  local t = l2 > 1e-8 and max(0, min(1, ((p.x-a.x)*dx+(p.y-a.y)*dy)/l2)) or 0
  local x, y = a.x+t*dx, a.y+t*dy
  return t, x, y, (p.x-x)^2+(p.y-y)^2
end

local function roadDistance(point, plan, last, width, parameters)
  local bestDistance, allowed
  for i=1, min(plan.planCount-1,last+1) do
    local a,b = plan[i],plan[i+1]
    if a.posOrig and b.posOrig and a.halfWidth and b.halfWidth then
      local t,_,_,d2 = projection(point,a.posOrig,b.posOrig)
      if not bestDistance or d2 < bestDistance then
        bestDistance = d2
        allowed = max(0,a.halfWidth*(1-t)+b.halfWidth*t-M.margin(width,parameters,0))
      end
    end
  end
  return bestDistance and sqrt(bestDistance), allowed
end

-- The native smoothers already enforce the configured road margin before
-- calculating path curvature and the backward speed envelope. Do not alter the
-- steering target afterward: shortening its sightline changes steering demand
-- without replanning braking, and can introduce abrupt target jumps at speed.
-- Retain this entry point for already-loaded native AI instances.
function M.constrainTarget(plan, ego, parameters)
  return 0
end

function M.diagnostics(plan, ego, parameters, correction)
  if not parameters.gt3RaceEnabled then return nil end
  local n = plan[1] or {}
  local roadDistanceValue, allowed
  if ego.pos then
    roadDistanceValue, allowed = roadDistance(ego.pos,plan, max(1,(plan.egoSeg or 1)+1),ego.width or 2,parameters)
  end
  return {
    speed = ego.speed, targetSpeed = plan.targetSpeed,
    x = ego.pos and ego.pos.x, y = ego.pos and ego.pos.y, z = ego.pos and ego.pos.z,
    headingX = ego.dirVec and ego.dirVec.x, headingY = ego.dirVec and ego.dirVec.y,
    lateralG = sensors and sensors.gx2, longitudinalG = sensors and sensors.gy2,
    geometryTargetSpeed = plan.originaltargetSpeed,
    trafficTargetSpeed = plan.trafficTargetSpeed,
    curvature = n.curvature, verticalCurvature = n.curvatureZ,
    measuredGrip = ego.staticFrictionCoef,
    roadReserve = roadDistanceValue and allowed-roadDistanceValue,
    bodyClearance = roadDistanceValue and allowed-roadDistanceValue+(parameters.gt3RoadEdgeClearance or 0.5),
    targetCorrection = correction, clearance = parameters.gt3RoadEdgeClearance,
    targetSeg = plan.targetSeg, planCount = plan.planCount
  }
end

return M
