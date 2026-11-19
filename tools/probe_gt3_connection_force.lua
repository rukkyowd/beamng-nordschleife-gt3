-- Read-only snapshot of our own planner closure; no controls or hooks changed.
local vehicle=assert(be:getPlayerVehicle(0))
vehicle:queueLuaCommand([[
  local route
  for i=1,100 do
    local name,value=debug.getupvalue(ai.getFullTelemetryState,i)
    if not name then break end
    if name=='currentRoute' then route=value;break end
  end
  local plan=route and route.plan
  local parameters=ai.getParameters()
  local out={vehicleId=obj:getID(),revision=ai.gt3NativeRaceVersion,
    connectionAllowedByConfiguration=parameters.gt3SurfaceConnectionEnabled~=false,
    reportedConnectionEnabled=ai.getFullTelemetryState().surfaceConnectionEnabled,
    joinFraction=plan and plan.gt3SurfaceJoinFraction,points={}}
  if plan then for i=2,math.min(plan.planCount-1,12) do
    local a,b,c=plan[i-1],plan[i],plan[i+1]
    local force=b.gt3SurfaceForce
    if force and b.gt3SurfaceSample then
      local ab,bc=b.pos-a.pos,c.pos-b.pos
      local la,lb=ab:length(),bc:length()
      local curvature=(bc/lb-ab/la)*(2/(la+lb))
      local preferred=vec3(b.gt3SurfaceSample.preferred)
      out.points[#out.points+1]={pathIndex=b.pathidx,connectionActive=b.gt3ConnectionActive,
        blend=b.gt3SurfaceBlend,preferredDisplacementM=b.pos:distance(preferred),
        modelLateralCurvature=force.kL,actualThreePointLateralCurvature=curvature:dot(vec3(force.lateral)),
        modelNormalCurvature=force.kN,actualThreePointNormalCurvature=curvature:dot(vec3(force.up))}
    end
  end end
  obj:queueGameEngineLua('__gt3ConnectionForceAudit='..serialize(out))
]])
return true
