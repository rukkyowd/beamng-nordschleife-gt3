-- Read-only supported KTS snapshot. No tyre settings or physics are changed.
local vehicle=assert(be:getPlayerVehicle(0))
vehicle:queueLuaCommand([[
  local tyre=assert(extensions.luukstyrethermalsandwear)
  local snapshot=assert(tyre.forzaRewindCaptureState())
  local native=ai.getFullTelemetryState()
  local out={vehicleId=obj:getID(),revision=ai.gt3NativeRaceVersion,speedKph=obj:getVelocity():length()*3.6,
    staticGetter=obj:getStaticFrictionCoef(),plannerMultiplier=native.nativeThermalGripMultiplier,
    plannerMeasuredGrip=native.measuredGrip,wheels={}}
  for id,state in pairs(snapshot.wheelFlashGripState or {}) do
    local target=snapshot.tyreGripTable and snapshot.tyreGripTable[id]
    local mechanical=state.gripMultiplier
    local applied=tyre._gripRefresh.applied[id]
    out.wheels[#out.wheels+1]={wheelId=id,applied=applied,target=target,mechanicalMultiplier=mechanical,
      modelCurveEnabled=state.modelCurveEnabled,profile=state.modelCurveProfile,
      nativePatchRatio=state.nativeDryPatchRatio,commandedPatchRatio=state.modelCurveCommandedPatchRatio,
      nativeTyreStatic=state.nativeDryTyreStaticCoef,nativeTyreSliding=state.nativeDryTyreSlidingCoef,
      brushUtilization=state.brushUtilization,slipSpeed=state.slipSpeed,
      slowPhysicalBaseMultiplier=target and mechanical and mechanical>0 and target/mechanical or nil,
      estimatedCurrentPatchMultiplier=applied and state.nativeDryPatchRatio and applied*state.nativeDryPatchRatio or nil}
  end
  obj:queueGameEngineLua('__gt3TyreAuthorityAudit='..serialize(out))
]])
return vehicle:getID()
