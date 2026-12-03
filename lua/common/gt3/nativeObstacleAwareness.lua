-- Static collision corridor sensing. No steering-target or input mutation.
-- Hits beyond the plan segment's usable road corridor are trackside furniture
-- (edge barriers, pit-entry booms, fences, walls hugging the asphalt) that the
-- car can legally pass; they must never clamp the race target to a stop.
local M={}
local min,max=math.min,math.max
-- Evaluate a vehicle against the swept lane. Stationary track obstructions
-- are still independently detected by the static corridor scan.
function M.vehicleThreat(closing,lateralDistance,lateralReach)
  if closing<=2 or lateralReach<=0 then return 0 end
  return closing*max(0,1-lateralDistance/lateralReach)
end
function M.scan(plan,ego,cast)
  if not plan or not ego.pos or not ego.upVec or not ego.rightVec then return {available=false,reason='missing_pose'} end
  local half=(ego.width or 2)*0.5+0.15
  local height=0.55
  local horizon=min(160,max(35,(ego.speed or 0)^2/(2*6)+15))
  -- Same reserve the road guard uses: half body width plus road-edge clearance.
  local bodyMargin=(ego.width or 2)*0.5+0.5
  local last=ego.pos;local walked=0;local probes=0;local nearest;local ignored=0
  -- Follow the planned 3D path, rather than casting a long tangent through
  -- the outside wall of an otherwise valid bend.
  for i=2,min(plan.planCount or #plan,11) do
    local nextPos=plan[i] and plan[i].pos
    if not nextPos then break end
    local delta=nextPos-last;local length=delta:length()
    if length>0.05 then
      local direction=delta/length
      local right=direction:cross(ego.upVec):normalized()
      local distance=min(length,horizon-walked)
      if distance<=0 then break end
      -- Corridor frame for this segment, from the plan's own road geometry.
      -- Anchor on posOrig (road-graph center), not pos: the racing line may be
      -- displaced several metres laterally, and the corridor must not drift
      -- with it. Fail open when the geometry is missing.
      local node=plan[i]
      local usable,normal,n2,anchor
      if node and node.posOrig and node.normal and node.halfWidth then
        normal=node.normal
        n2=normal.x*normal.x+normal.y*normal.y+normal.z*normal.z
        if n2>1e-9 then
          usable=max(0,node.halfWidth-bodyMargin)
          anchor=node.posOrig
        end
      end
      for _,side in ipairs({-1,0,1}) do
        local origin=last+ego.upVec*height+right*(half*side)
        local hit=cast(origin,direction,distance);probes=probes+1
        if type(hit)=='number' and hit==hit and hit>=0 and hit<distance-0.05 then
          local accept=true
          if usable then
            local hx=origin.x+direction.x*hit
            local hy=origin.y+direction.y*hit
            local hz=origin.z+direction.z*hit
            local offset=((hx-anchor.x)*normal.x+(hy-anchor.y)*normal.y+(hz-anchor.z)*normal.z)/n2
            if offset>usable or offset<-usable then
              accept=false;ignored=ignored+1
            end
          else
            -- No corridor data (missing posOrig/normal/halfWidth on plan node).
            -- Fail open: without knowing the usable road width we cannot tell
            -- whether a hit is off-road furniture or something on the racing
            -- line. Never clamp the race target on an uncertain hit.
            accept=true
          end
          if accept then
            nearest=min(nearest or math.huge,walked+hit)
          end
        end
      end
      walked=walked+distance
      if nearest or walked>=horizon then break end
    end
    last=nextPos
  end
  local target
  if nearest then
    -- Reserve time for sampling and actuator response, then stop short.
    local reserve=2+(ego.speed or 0)*0.35
    target=math.sqrt(2*6*math.max(0,nearest-reserve))
  end
  return {available=probes>0,distanceM=nearest,targetSpeed=target,probes=probes,ignoredHits=ignored,previewDistanceM=walked,
    source='three height-offset static collision rays along native planned segments, clipped to each segment\'s usable road corridor; not a complete swept-volume guarantee'}
end
return M
